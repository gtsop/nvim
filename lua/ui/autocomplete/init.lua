local M = {}
M.__index = M

local utils = require("utils")

local Textbox = require("utils.ui.textbox")

---@class RankedItem
---@field score integer
---@field matches integer[]
---@field value string
---@field label string

---@param tbl table
---@param subsequence string
---@returns RankedItem[]
local function rank_by_subsequence(tbl, subsequence)
  local rank = {}

  for _, item in ipairs(tbl) do
    local result = utils.subsequence_score(item.label, subsequence)

    if result then
      if result.is_subsequence then
        table.insert(rank, { score = result.score, matches = result.matches, value = item.value, label = item.label })
      end
    end
  end

  table.sort(rank, function(a, b)
    return a.score > b.score
  end)

  return rank
end

---@class Option
---@field label string
---@field value string

---@class AutocompleteArgs
---@field buffer utils.ui.Buffer
---@field max_visible_options? integer
---@field on_change? fun(value: string)
---@field on_key_pressed? fun(raw: string)
---@field on_leave? fun()
---@field on_submit? fun(value: string)

---@param args AutocompleteArgs
function M.new(args)
  local self = setmetatable({
    buffer = args.buffer,
    max_visible_options = args.max_visible_options or 10,
  }, M)

  local query = ""
  ---@type Option[]
  local options = {}
  ---@type Option[]
  local filtered_options = {}

  local function filter_options()
    if #query == 0 then
      filtered_options = options
    end

    filtered_options = utils.tbl_slice(rank_by_subsequence(options, query), 1, self.max_visible_options)
  end

  local textbox = Textbox.new({
    on_change = function(value)
      query = value
      filter_options()
      self.render()
    end,
    on_leave = function()
      if args.on_leave then
        args.on_leave()
      end
    end,
    on_submit = function(value)
      if args.on_submit then
        args.on_submit(value)
      end
    end,
  })

  ---@param new_options Option[]
  function self.options(new_options)
    options = new_options
    filtered_options = new_options
  end

  function self.focus()
    textbox.focus()
  end

  function self.blur()
    textbox.blur()
  end

  function self.render()
    local labels = {}

    for _, option in ipairs(filtered_options) do
      table.insert(labels, option.label)
    end

    labels = table.slice(labels, 1, self.max_visible_options)

    local lines = table.merge(labels, { "--------------", ">>> " .. query .. " " })

    --vim.print("line count:", #lines + 2)
    self.buffer.set_height(#lines)
    self.buffer.write(lines)
  end

  return self
end

return M
