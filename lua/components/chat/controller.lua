local ChatController = {}
ChatController.__index = ChatController

local Toolkit = require("components.chat.toolkit")
local PromptParser = require("components.chat.agents.prompt-parser")
local selection = require("utils.selection")
local log = require("utils.log")
local Panel = require("utils.ui.panel")
local Llm = require("utils.classes.llm.llm")
local http = require("utils.http")
local input = require("input")

local toolkit = Toolkit:new()
-- REVIEW(chat-tools): consider per-model tool subsets when wiring toolkit.list()
-- into Ollama for small-context models. Arbitrary shell is forbidden by toolkit/_shared.
local llm = Llm:new()
local parser = PromptParser:new()

--llm:select_model("gemma4:31b")
--llm:select_model("qwen2.5-coder:3b")
--llm:select_model("qwen3.5:9b")
--llm:select_model("qwen3:4b")
--llm:select_model("gemma3:1b")
llm:select_model("qwen3.5:9b")

local engine_prompt = {
  role = "system",
  content = [[
You are an IDE integrated coding assistant.
When asked reply with concice answers, don't be overly verbose unless explicitly asked so by the user
When writting code, refrain from writting too many explanatory comments
When a user message includes a "[pinned selection]" note, call ide.get_selection and use that text as the selected code.
]],
}

local chat_history = { engine_prompt }

function ChatController.new(opts)
  local self = setmetatable({ ide = opts.ide, panel = opts.panel }, ChatController)
  local window_width = opts.window_width or 100

  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buffer, "chat")
  vim.api.nvim_buf_set_option(buffer, "filetype", "chat")
  vim.api.nvim_buf_set_option(buffer, "modifiable", true)

  local engine = { llm = llm }
  function engine.replace_variables(str, vars)
    return self.replace_variables(str, vars)
  end
  function engine.print_text(str)
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, vim.split(str, "\n"))
  end
  function engine.append_chat_history(obj)
    table.insert(chat_history, obj)
  end

  function self.expand()
    self.panel:set_width(math.floor(vim.o.columns / 2))
  end

  function self.collapse()
    self.panel:set_width(window_width)
  end

  local panel = self.panel:register("chat", {
    buffer = buffer,
    on_enter = function()
      vim.api.nvim_set_option_value("wrap", true, {
        win = self.panel.window,
      })
      self.expand()
    end,
    on_leave = function()
      self.collapse()
    end,
    on_close = function() end,
  })

  function self.show()
    self.panel:open("chat")
  end

  vim.api.nvim_create_user_command("ChatShow", self.show, { nargs = 0 })

  self.pin_selection = require("components.chat.actions.pin-selection").create(nil, nil, self)
  self.clear_selection = require("components.chat.actions.clear-selection").create(nil, nil, self)

  vim.api.nvim_create_user_command("ChatPinSelection", self.pin_selection, {
    range = true,
    desc = "Pin the visual selection for the LLM",
  })
  vim.api.nvim_create_user_command("ChatClearSelection", self.clear_selection, {
    nargs = 0,
    desc = "Clear the pinned visual selection",
  })

  local mode = "agent"
  local request_id = 0

  vim.keymap.set("n", "<CR>", function()
    request_id = request_id + 1
    local this_request = request_id

    self.update_status("reasoning...")
    local prompt = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")

    -- Detect intent: manual override (a:/q:) takes precedence, otherwise classify via LLM
    parser:classify_prompt(prompt, function(detected_mode)
      if this_request ~= request_id then
        return
      end

      -- Default to agent mode if classification fails or returns nil
      mode = detected_mode or "agent"

      local content = prompt
      local hint = selection.hint()
      if type(hint) == "string" and hint ~= "" then
        content = hint .. "\n\n" .. prompt
      end

      table.insert(chat_history, {
        role = "user",
        content = content,
      })
      llm:prompt({
        tools = toolkit.list(mode),
        messages = chat_history,
        on_stream = function(response)
          if this_request ~= request_id then
            return
          end
          engine.print_text(response)
        end,
        on_end = function(response)
          if this_request ~= request_id then
            return
          end
          selection.clear()
          self.update_status("ok")
          engine.print_text(response)
        end,
        on_call_tool = function(tool_name, tool_args)
          if this_request ~= request_id then
            return "cancelled"
          end
          self.update_status("[tool][start] " .. tool_name)
          local result = toolkit.exec(tool_name, tool_args, self.ide)
          self.update_status("[tool][end] " .. tool_name)
          return result
        end,
      })
    end)
  end, {
    buffer = buffer,
  })

  vim.keymap.set({ "n", "i" }, "<C-c>", function()
    request_id = request_id + 1
    parser:cancel()
    llm:cancel()
    self.update_status("cancelled")
  end, {
    buffer = buffer,
    silent = true,
    nowait = true,
  })

  function self.print_history()
    vim.print(chat_history)
  end

  function self.update_status(status)
    status = status or ""
    vim.wo.winbar = "("
      .. "["
      .. mode
      .. "]"
      .. llm:get_model()
      .. " - "
      .. string.format("%.1f%%%%", llm:get_context_usage())
      .. " - "
      .. string.format("%.1f t/s", llm:get_tokens_per_second())
      .. " ): "
      .. status
  end

  function self.show_model_selection_ui()
    llm:fetch_models(function(models)
      vim.ui.select(models, {
        prompt = "Select model:",
      }, function(choice)
        if choice then
          llm:select_model(choice)
        end
      end)
    end)
  end

  function self.set_model(model)
    if model and #model.args then
      llm:select_model(model.args)
    end
  end

  function self.clear_chat_history()
    chat_history = { engine_prompt }
  end

  vim.api.nvim_create_user_command("ChatDebugHistory", self.print_history, { nargs = 0 })
  vim.api.nvim_create_user_command("ChatSelectModel", self.show_model_selection_ui, { nargs = 0 })
  vim.api.nvim_create_user_command("ChatSetModel", self.set_model, { nargs = 1 })
  vim.api.nvim_create_user_command("ChatNew", self.clear_chat_history, { nargs = 0 })

  vim.api.nvim_create_user_command("ChatDebugLastCurlRequest", function()
    vim.print(http.get_last_request())
  end, { nargs = 0 })

  vim.api.nvim_create_user_command("ChatDebugLastCurlResponse", function()
    vim.print(http.get_last_response())
  end, { nargs = 0 })

  vim.api.nvim_create_user_command("ChatDebugLastCurl", function()
    local last_curl_request = http.get_last_request()
    if not last_curl_request or not last_curl_request.args then
      vim.notify("No previous curl request", vim.log.levels.WARN)
      return
    end

    local args = vim.deepcopy(last_curl_request.args)
    local json = vim.fn.json_encode(last_curl_request.data)

    for i, arg in ipairs(args) do
      if arg == "@-" then
        args[i] = json
        args[i - 1] = "--data-binary"
        break
      end
    end

    local escaped = {}
    for _, arg in ipairs(args) do
      table.insert(escaped, vim.fn.shellescape(arg))
    end

    local cmd = table.concat(escaped, " ")
    vim.fn.setreg("+", cmd)
    print(cmd)
    vim.notify("Curl command copied to clipboard")
  end, {})
end

return ChatController
