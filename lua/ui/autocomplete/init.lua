local M = {}
M.__index = M

local Textbox = require("utils.ui.textbox")

---@class Option
---@field label string
---@field value string

---@class AutocompleteArgs
---@field buffer utils.ui.Buffer
---@field max_visible_options integer

---@param args AutocompleteArgs
function M.new(args)
  local self = setmetatable({
    buffer = args.buffer,
    max_visible_options = args.max_visible_options or 10,
  }, M)

  ---@type Option[]
  local opts = {}
  local query = ""

  local textbox = Textbox.new({
    on_change = function(value)
      query = value
      self.render()
    end,
  })

  ---@param options Option[]
  function self.options(options)
    opts = options
  end

  function self.focus()
    textbox.focus()
  end

  function self.blur()
    textbox.blur()
  end

  function self.render()
    local labels = {}

    for _, option in ipairs(opts) do
      table.insert(labels, option.label)
    end

    labels = table.slice(labels, 1, self.max_visible_options)

    local lines = table.merge(labels, { "--------------", ">>> " .. query .. " " })

    self.buffer.write(lines)
  end

  return self
end

return M
