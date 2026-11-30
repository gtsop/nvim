local Ollama = require("utils.classes.ollama")

local PromptParser = {}
PromptParser.__index = PromptParser

---Create a new prompt parser instance with JEV model for intent detection
function PromptParser.new(opts)
  opts = opts or {}

  return setmetatable({
    ollama = Ollama:new(),
    model = "tev1",
  }, PromptParser)
end

---Select the JEV model for fast intent classification
function PromptParser:select_model()
  self.ollama:select_model("tev1")
end

---Quick classify user prompt intent: "ask" (question) vs "agent" (implementation task)
-- Returns: "ask", "agent", or nil if model unavailable
function PromptParser:classify_prompt(prompt, callback)
  -- Check if manual override is present first
  local manual_mode = self:get_manual_mode(prompt)

  if manual_mode then
    return callback(manual_mode)
  end

  -- Use JEV model for automatic classification
  self:call_jev_classification(prompt, callback)
end

---Get manual override mode from prompt prefix (a: or q:)
function PromptParser:get_manual_mode(prompt)
  if prompt:match("^a:") then
    return "agent"
  elseif prompt:match("^q:") then
    return "ask"
  end
  return nil
end

---Call JEV model for intent classification
function PromptParser:call_jev_classification(prompt, callback)
  self.ollama:decide({
    state = "The user entered this prompt into their IDE's LLM prompt input: " .. prompt,
    questions = {
      mode = {
        type = "choice",
        instructions = "Which LLM mode should handle this query?",
        criteria = {
          ask = "The agent is only meant to figure out the answer to a question",
          agent = "The agent is meant to act on behalf of the user and perform mutation operations",
        },
      },
    },
    on_end = function(answers)
      local trimmed = answers.mode.choice:gsub("^%s*(.-)%s*$", "%1"):lower()

      if trimmed == "agent" or trimmed == "ask" then
        callback(trimmed)
      else
        callback("agent")
      end
    end,
  })
end

---Get current model name
function PromptParser:get_model()
  return self.ollama:get_model() or "tev1"
end

return PromptParser
