local Xai = {}
Xai.__index = Xai

local http = require("utils.http")

local BASE_URL = "https://api.x.ai/v1"
local DEFAULT_CONTEXT_LENGTH = 128000
local FALLBACK_MODELS = {
  "grok-4",
  "grok-3",
  "grok-3-mini",
  "grok-2",
  "grok-2-mini",
}

local function api_key()
  return vim.env.XAI_API_KEY
end

local function auth_headers()
  local key = api_key()
  if not key or key == "" then
    return nil
  end
  return {
    "Authorization: Bearer " .. key,
  }
end

local function encode_tool_arguments(arguments)
  if type(arguments) == "string" then
    return arguments
  end
  if arguments == nil then
    return "{}"
  end
  return vim.fn.json_encode(arguments)
end

local function decode_tool_arguments(arguments)
  if type(arguments) == "table" then
    return arguments
  end
  if type(arguments) ~= "string" or arguments == "" then
    return {}
  end
  local ok, decoded = pcall(vim.fn.json_decode, arguments)
  if ok and type(decoded) == "table" then
    return decoded
  end
  return {}
end

---Normalize chat history for the OpenAI-compatible chat completions API.
local function normalize_messages(messages)
  local out = {}
  for _, msg in ipairs(messages) do
    local copy = {
      role = msg.role,
      content = msg.content,
    }

    if msg.tool_calls then
      copy.tool_calls = {}
      for _, call in ipairs(msg.tool_calls) do
        local fn = call["function"] or {}
        table.insert(copy.tool_calls, {
          id = call.id,
          type = call.type or "function",
          ["function"] = {
            name = fn.name,
            arguments = encode_tool_arguments(fn.arguments),
          },
        })
      end
    end

    if msg.role == "tool" then
      copy.tool_call_id = msg.tool_call_id
      -- Drop Ollama-only tool_name; OpenAI requires tool_call_id.
    end

    table.insert(out, copy)
  end
  return out
end

local function merge_tool_call_delta(acc, delta_calls)
  for _, delta in ipairs(delta_calls) do
    local index = (delta.index or 0) + 1
    local entry = acc[index]
    if not entry then
      entry = {
        id = delta.id,
        type = delta.type or "function",
        ["function"] = {
          name = "",
          arguments = "",
        },
      }
      acc[index] = entry
    end
    if delta.id then
      entry.id = delta.id
    end
    if delta.type then
      entry.type = delta.type
    end
    local fn = delta["function"] or {}
    if fn.name then
      entry["function"].name = entry["function"].name .. fn.name
    end
    if fn.arguments then
      entry["function"].arguments = entry["function"].arguments .. fn.arguments
    end
  end
end

function Xai:new(args)
  args = args or {}

  return setmetatable({
    model = nil,
    context_length = DEFAULT_CONTEXT_LENGTH,
    on_end = nil,
    on_stream = nil,
    prompt_job_id = nil,
    response = "",
    prompt_tokens = nil,
    completion_tokens = nil,
    started_at = nil,
    finished_at = nil,
    _sse_buf = "",
  }, Xai)
end

function Xai:select_model(model)
  self.model = model
  self.context_length = DEFAULT_CONTEXT_LENGTH
  self.model_info = { ["xai.context_length"] = DEFAULT_CONTEXT_LENGTH }
end

function Xai:get_model()
  return self.model
end

function Xai:prompt(args)
  if not self.model then
    vim.print('Xai: please select a model (xai:select_model("model_name")')
    return
  end

  local headers = auth_headers()
  if not headers then
    vim.notify("Xai: XAI_API_KEY is not set", vim.log.levels.ERROR)
    if args.on_end then
      args.on_end("")
    end
    return
  end

  self.on_end = args.on_end
  self.on_stream = args.on_stream
  self.response = ""
  self.tool_calls = {}
  self._sse_buf = ""
  self._cancelled = false
  self.prompt_tokens = nil
  self.completion_tokens = nil
  self.started_at = vim.uv.hrtime()
  self.finished_at = nil

  local body = {
    model = self.model,
    messages = normalize_messages(args.messages),
    stream = true,
    temperature = 0.2,
    tools = args.tools,
    -- stream_options.include_usage has caused empty/failed streams on some Grok models
  }

  local finished = false
  local function finish_once()
    if finished or self._cancelled then
      return
    end
    finished = true
    self:_finish_stream(args)
  end

  self.prompt_job_id = http.curl({
    url = BASE_URL .. "/chat/completions",
    headers = headers,
    data = body,
    stdout_buffered = false,
    on_stdout = function(_, data)
      self:_on_stream_chunk(args, data, finish_once)
    end,
    on_exit = function()
      finish_once()
    end,
  })
end

function Xai:_on_stream_chunk(args, data, finish_once)
  if self._cancelled then
    return
  end

  -- jobstart splits on newlines and drops them; re-join so SSE framing stays intact.
  self._sse_buf = self._sse_buf .. table.concat(data, "\n")

  while true do
    local newline_at = self._sse_buf:find("\n")
    if not newline_at then
      break
    end

    local line = self._sse_buf:sub(1, newline_at - 1):gsub("\r$", "")
    self._sse_buf = self._sse_buf:sub(newline_at + 1)

    if line ~= "" then
      local payload = line:match("^data:%s*(.*)$")
      if payload == "[DONE]" then
        finish_once()
        return
      elseif payload then
        local ok, decoded = pcall(vim.fn.json_decode, payload)
        if ok and type(decoded) == "table" then
          if decoded.error then
            local message = decoded.error.message or vim.fn.json_encode(decoded.error)
            self.response = "Xai error: " .. tostring(message)
            if args.on_stream then
              args.on_stream(self.response, self.response)
            end
            finish_once()
            return
          end

          if decoded.usage then
            self.prompt_tokens = decoded.usage.prompt_tokens
            self.completion_tokens = decoded.usage.completion_tokens
          end

          local choice = (decoded.choices or {})[1]
          if choice then
            local delta = choice.delta or {}
            if delta.content and delta.content ~= "" then
              local token = delta.content
              self.response = self.response .. token
              if args.on_stream then
                args.on_stream(self.response, token)
              end
            end

            if delta.tool_calls then
              merge_tool_call_delta(self.tool_calls, delta.tool_calls)
            end
          end
        end
      elseif line:match("^%s*{") then
        -- Non-SSE JSON error body (common when the request is rejected).
        local ok, decoded = pcall(vim.fn.json_decode, line)
        if ok and type(decoded) == "table" and decoded.error then
          local message = decoded.error.message or vim.fn.json_encode(decoded.error)
          self.response = "Xai error: " .. tostring(message)
          if args.on_stream then
            args.on_stream(self.response, self.response)
          end
          finish_once()
          return
        end
      end
    end
  end
end

function Xai:_finish_stream(args)
  self.finished_at = vim.uv.hrtime()
  self.prompt_job_id = nil

  if self._cancelled then
    return
  end

  -- Flush a trailing non-SSE error body that never ended with a newline.
  if self.response == "" and self._sse_buf ~= "" and not self._sse_buf:match("^data:") then
    local ok, decoded = pcall(vim.fn.json_decode, self._sse_buf)
    if ok and type(decoded) == "table" and decoded.error then
      local message = decoded.error.message or vim.fn.json_encode(decoded.error)
      self.response = "Xai error: " .. tostring(message)
    end
  end

  local max_index = 0
  for index in pairs(self.tool_calls) do
    if type(index) == "number" and index > max_index then
      max_index = index
    end
  end

  local calls = {}
  for i = 1, max_index do
    if self.tool_calls[i] then
      calls[#calls + 1] = self.tool_calls[i]
    end
  end

  if #calls > 0 then
    table.insert(args.messages, {
      role = "assistant",
      content = self.response ~= "" and self.response or nil,
      tool_calls = calls,
    })

    for _, call in ipairs(calls) do
      if self._cancelled then
        return
      end
      local name = call["function"].name
      local tool_args = decode_tool_arguments(call["function"].arguments)
      local ok, result = pcall(args.on_call_tool, name, tool_args)
      if not ok then
        result = "ToolError: " .. tostring(result)
      end

      table.insert(args.messages, {
        role = "tool",
        tool_call_id = call.id,
        content = tostring(result),
      })
    end

    if self._cancelled then
      return
    end
    self:prompt(args)
  else
    table.insert(args.messages, {
      role = "assistant",
      content = self.response,
    })
    if args.on_end then
      args.on_end(self.response)
    end
  end
end

function Xai:decide(args)
  local err = "Xai: decide is not supported"
  vim.notify(err, vim.log.levels.ERROR)
  if args and args.on_end then
    args.on_end(nil, { error = err })
  end
end

function Xai:cancel()
  self._cancelled = true
  if not self.prompt_job_id then
    return
  end

  vim.fn.jobstop(self.prompt_job_id)
  self.prompt_job_id = nil

  local on_end = self.on_end
  self.on_end = nil
  if on_end then
    on_end(self.response)
  end
end

function Xai:get_context_usage()
  local latest_tokens = self.prompt_tokens + self.completion_tokens
  if not self.context_length or not latest_tokens then
    return 0
  end
  return latest_tokens / self.context_length * 100
end

function Xai:get_tokens_per_second()
  local count = self.completion_tokens
  if type(count) ~= "number" or count <= 0 then
    return 0
  end
  if not self.started_at or not self.finished_at then
    return 0
  end
  local duration_s = (self.finished_at - self.started_at) / 1e9
  if duration_s <= 0 then
    return 0
  end
  return count / duration_s
end

function Xai:fetch_models(callback)
  local headers = auth_headers()
  if not headers then
    callback(vim.deepcopy(FALLBACK_MODELS))
    return
  end

  http.curl({
    url = BASE_URL .. "/models",
    headers = headers,
    data = nil,
    stdout_buffered = true,
    on_stdout = function(_, data)
      local models = {}
      local response = table.concat(data, "")
      local ok, decoded = pcall(vim.json.decode, response)
      if ok and type(decoded) == "table" then
        for _, model in ipairs(decoded.data or {}) do
          if type(model.id) == "string" and model.id:match("^grok") then
            models[#models + 1] = model.id
          end
        end
      end

      if #models == 0 then
        models = vim.deepcopy(FALLBACK_MODELS)
      end

      table.sort(models)
      callback(models)
    end,
  })
end

return Xai
