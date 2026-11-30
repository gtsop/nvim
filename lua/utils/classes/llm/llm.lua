local Llm = {}
Llm.__index = Llm

local Ollama = require("utils.classes.llm.ollama")
local Xai = require("utils.classes.llm.xai")

local function is_xai_model(name)
  if type(name) ~= "string" then
    return false
  end
  return name:match("^grok") ~= nil or name:match("^xai/") ~= nil
end

local function normalize_xai_model(name)
  return name:gsub("^xai/", "")
end

function Llm:new(args)
  args = args or {}

  local self = setmetatable({
    ollama = Ollama:new(),
    xai = Xai:new(),
    active = nil,
  }, Llm)

  self.active = self.ollama
  return self
end

function Llm:select_model(model)
  if is_xai_model(model) then
    local xai_model = normalize_xai_model(model)
    self.xai:select_model(xai_model)
    self.active = self.xai
  else
    self.ollama:select_model(model)
    self.active = self.ollama
  end
end

function Llm:get_model()
  return self.active:get_model()
end

function Llm:prompt(args)
  return self.active:prompt(args)
end

function Llm:cancel()
  return self.active:cancel()
end

function Llm:get_context_usage()
  return self.active:get_context_usage()
end

function Llm:get_tokens_per_second()
  return self.active:get_tokens_per_second()
end

---Routes decide to the active backend.
function Llm:decide(args)
  return self.active:decide(args)
end

function Llm:fetch_models(callback)
  local pending = 2
  local ollama_models = {}
  local xai_models = {}

  local function done()
    pending = pending - 1
    if pending > 0 then
      return
    end

    local models = {}
    for _, name in ipairs(ollama_models) do
      models[#models + 1] = name
    end
    for _, name in ipairs(xai_models) do
      models[#models + 1] = name
    end
    callback(models)
  end

  self.ollama:fetch_models(function(models)
    ollama_models = models or {}
    done()
  end)

  self.xai:fetch_models(function(models)
    xai_models = models or {}
    done()
  end)
end

return Llm
