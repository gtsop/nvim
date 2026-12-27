local M = {}
M.__index = M

local esc_code = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
local cr_code = vim.api.nvim_replace_termcodes("<CR>", true, false, true)
local bs_code = vim.api.nvim_replace_termcodes("<BS>", true, false, true)
local up_code = vim.api.nvim_replace_termcodes("<Up>", true, false, true)
local down_code = vim.api.nvim_replace_termcodes("<Down>", true, false, true)
local ctrl_c = vim.api.nvim_replace_termcodes("<C-C>", true, false, true)

---@class TextboxArgs
---@field on_change? fun(value: string)
---@field on_key_pressed? fun(raw: string)
---@field on_leave? fun()
---@field on_submit? fun(value: string)

---@param args TextboxArgs
function M.new(args)
  local self = setmetatable({}, M)

  args = args or {}

  local input_on_key_ns = nil
  local input_str = ""

  local function cleanup()
    if not input_on_key_ns then
      return
    end

    vim.on_key(nil, input_on_key_ns)
  end

  local function on_change()
    if args.on_change then
      args.on_change(input_str)
    end
  end

  local function on_key_pressed(raw)
    if args.on_key_pressed then
      args.on_key_pressed(raw)
    end
  end

  local function on_leave()
    if args.on_leave then
      args.on_leave()
      cleanup()
    end
  end

  function self.value()
    return input_str
  end

  function self.focus()
    input_on_key_ns = vim.on_key(function(key, raw)
      if raw == cr_code then
        if args.on_submit then
          args.on_submit()
        end
      elseif raw == esc_code or raw == ctrl_c then
        on_leave()
      elseif raw == bs_code then
        if #input_str > 0 then
          input_str = input_str:sub(1, -2)
          on_change()
        end
      else
        input_str = input_str .. raw
        on_change()
      end

      on_key_pressed(raw)

      return ""
    end, nil, { allow_mapping = false })
  end

  function self.blur()
    on_leave()
  end

  return self
end

return M
