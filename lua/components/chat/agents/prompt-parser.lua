local Llm = require("utils.classes.llm.llm")

local PromptParser = {}
PromptParser.__index = PromptParser

---Create a new prompt parser with a dedicated LLM for intent classification.
function PromptParser:new(opts)
  opts = opts or {}

  local llm = Llm:new()
  llm:select_model("tev1")

  return setmetatable({
    llm = llm,
  }, PromptParser)
end

---Quick classify user prompt intent: "ask" (question) vs "agent" (implementation task)
-- Returns: "ask", "agent", or nil if model unavailable
function PromptParser:classify_prompt(prompt, callback)
  -- Check if manual override is present first
  local manual_mode = self:get_manual_mode(prompt)

  if manual_mode then
    return callback(manual_mode)
  end

  self:call_classification(prompt, callback)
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

---Call the active LLM decide endpoint for intent classification.
function PromptParser:call_classification(prompt, callback)
  self.llm:decide({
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
      if not answers or not answers.mode or not answers.mode.choice then
        return callback("agent")
      end

      local trimmed = answers.mode.choice:gsub("^%s*(.-)%s*$", "%1"):lower()

      if trimmed == "agent" or trimmed == "ask" then
        callback(trimmed)
      else
        callback("agent")
      end
    end,
  })
end

function PromptParser:get_model()
  return self.llm:get_model()
end

function PromptParser:cancel()
  self.llm:cancel()
end

return PromptParser
