local Ollama = {}
Ollama.__index = Ollama

local http = require("utils.http")

local BASE_URL = "http://localhost:11434"

local function get_context_length(model_info)
  if type(model_info) ~= "table" then
    return nil
  end

  for key, value in pairs(model_info) do
    if type(key) == "string" and key:match("%.context_length$") and type(value) == "number" then
      return value
    end
  end

  return nil
end

local function curl(endpoint, data, on_stdout, stdout_buffered)
  return http.curl({
    url = BASE_URL .. endpoint,
    data = data,
    stdout_buffered = stdout_buffered,
    on_stdout = on_stdout,
  })
end

function Ollama:new(args)
  args = args or {}

  return setmetatable({
    model = nil,
    on_end = nil,
    on_stream = nil,
    prompt_job_id = nil,
    response = "",
    _cancelled = false,
  }, Ollama)
end

function Ollama:select_model(model)
  self.model = model
  self:get_model_capabilities()
end

function Ollama:get_model()
  return self.model
end

function Ollama:prompt(args)
  if not self.model then
    vim.print('Ollama: please select a model (ollama:select_model("model_name")')
    return
  end

  self.on_end = args.on_end
  self.on_stream = args.on_stream
  self.response = ""
  self.tool_calls = {}
  self._cancelled = false

  -- REVIEW(chat-tools): tool loop is sync-only today; async tools (grep via vim.system)
  -- need continuation support. Also consider per-model tool subsets, result truncation,
  -- and optional user confirmation / allowlist for shell.run.
  self.prompt_job_id = curl("/api/chat", {
    format = args.format,
    messages = args.messages,
    model = self.model,
    options = { temperature = 0.2, num_ctx = 32768 },
    stream = true,
    -- think = true,
    tools = args.tools,
  }, function(_, data)
    if self._cancelled then
      return
    end

    for _, line in ipairs(data) do
      if line and line ~= "" then
        local ok, decoded = pcall(vim.fn.json_decode, line)
        if ok and type(decoded) == "table" then
          -- Message response parsing
          local message = decoded.message or {}
          if message.content and message.content ~= "" then
            local token = decoded.message.content
            self.response = self.response .. token
            if args.on_stream then
              args.on_stream(self.response, token)
            end
          end

          -- Tool call response parsing
          if message.tool_calls then
            for _, call in ipairs(message.tool_calls) do
              table.insert(self.tool_calls, call)
            end
          end

          if decoded.done then
            self.prompt_eval_count = decoded.prompt_eval_count
            self.eval_count = decoded.eval_count
            self.eval_duration = decoded.eval_duration
            self.prompt_job_id = nil

            if self._cancelled then
              return
            end

            if #self.tool_calls > 0 then
              table.insert(args.messages, {
                role = "assistant",
                content = self.response,
                tool_calls = self.tool_calls,
              })

              for _, call in ipairs(self.tool_calls) do
                if self._cancelled then
                  return
                end
                local name = call["function"].name
                local tool_args = call["function"].arguments or {}

                local result = args.on_call_tool(name, tool_args)

                table.insert(args.messages, {
                  role = "tool",
                  tool_name = name,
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
        end
      end
    end
  end, false)
end

function Ollama:decide(args)
  if not self.model then
    vim.print('Ollama: please select a model (ollama:select_model("model_name")')
    return
  end

  self.on_end = nil
  self._cancelled = false

  self.prompt_job_id = curl("/v1/systemone", {
    state = args.state,
    model = self.model,
    questions = args.questions,
  }, function(_, data)
    if self._cancelled then
      return
    end
    if type(data[1]) == "string" then
      local ok, decoded = pcall(vim.json.decode, data[1])
      if not ok then
        return
      end
      data = decoded
    end
    self.prompt_job_id = nil
    if args.on_end then
      args.on_end(data.answers, data)
    end
  end, false)
end

function Ollama:cancel()
  if not self.prompt_job_id then
    self._cancelled = true
    return
  end

  self._cancelled = true
  vim.fn.jobstop(self.prompt_job_id)
  self.prompt_job_id = nil

  local on_end = self.on_end
  self.on_end = nil
  if on_end then
    on_end(self.response)
  end
end

function Ollama:get_model_capabilities()
  curl("/api/show", { model = self.model }, function(_, data)
    local json_string = data[1]
    local ok, decoded = pcall(vim.fn.json_decode, json_string)
    if ok and decoded.model_info then
      self.model_info = decoded.model_info
    end
  end)
end

function Ollama:get_context_usage()
  local context_length = get_context_length(self.model_info)
  local latest_tokens = self.prompt_eval_count
  if not context_length or not latest_tokens then
    return 0
  end
  return latest_tokens / context_length * 100
end

--- Tokens generated per second from the last completed response (Ollama eval_*).
function Ollama:get_tokens_per_second()
  local count = self.eval_count
  local duration_ns = self.eval_duration
  if type(count) ~= "number" or type(duration_ns) ~= "number" then
    return 0
  end
  if count <= 0 or duration_ns <= 0 then
    return 0
  end
  return count / (duration_ns / 1e9)
end

function Ollama:fetch_models(callback)
  curl("/api/tags", nil, function(_, data)
    local models = {}

    local response = table.concat(data, "")
    local decoded = vim.json.decode(response)

    for _, model in ipairs(decoded.models or {}) do
      models[#models + 1] = model.name
    end

    callback(models)
  end, true)
end

return Ollama
