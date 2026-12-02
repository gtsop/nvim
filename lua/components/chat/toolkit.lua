local Toolkit = {}
Toolkit.__index = Toolkit

local state = require("state")
local basename = require("utils.fs.path.basename")
local list_dir_contents = require("utils.fs.list_dir_contents")
local utf8util = require("utils.utf8")

-- REVIEW(chat-tools): for small models, support selective tool loading (by name/tag/model)
-- so schemas do not burn context. Consider skipping non-*.lua entries and a result-size
-- budget wrapper around exec(). Async tool results would also need toolkit + ollama changes.
function Toolkit.new(opts)
  local self = setmetatable({}, Toolkit)

  local tool_path = vim.fn.stdpath("config") .. "/lua/components/chat/tools"
  local tool_files = list_dir_contents(tool_path)

  local tools = {}
  local tool_names = {}
  local tool_schemas = {}
  local tool_schemas_immutable = {}

  for _, file in ipairs(tool_files) do
    local tool = require("components.chat.tools." .. basename(file[1], true))
    if tool and type(tool) == "table" and tool._enabled then
      tools[tool.name] = tool
      table.insert(tool_names, tool.name)
      table.insert(tool_schemas, tool.schema)
      if not tool.mutates then
        table.insert(tool_schemas_immutable, tool.schema)
      end
    end
  end

  function self.list(mode)
    mode = mode or "agent"

    if mode == "agent" then
      return tool_schemas
    elseif mode == "ask" then
      return tool_schemas_immutable
    end
  end

  function self.exec(name, args, ide)
    -- Defense in depth: never allow LLM-facing shell tools even if re-enabled by mistake.
    if type(name) == "string" and (name == "shell.run" or name:match("^shell%.")) then
      return "SecurityError: arbitrary shell execution is forbidden"
    end
    local tool = tools[name]
    if not tool then
      return "ArgError: unknown tool: " .. tostring(name)
    end
    local result = tool.exec(args, ide)
    if type(result) ~= "string" then
      result = tostring(result)
    end
    return utf8util.sanitize(result)
  end

  return self
end

return Toolkit
