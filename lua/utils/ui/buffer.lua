---@class utils.ui.Buffer

local M = {}
M.__index = M

---@return utils.ui.Buffer
function M.new(opts)
  ---@class utils.ui.Buffer
  local self = setmetatable({}, M)

  if not opts then
    opts = {}
  end

  self.id = vim.api.nvim_create_buf(false, true)

  local function set_option(option, value)
    vim.api.nvim_buf_set_option(self.id, option, value)
  end
  local function set_filetype(filetype)
    set_option("filetype", filetype)
  end
  local function set_modifiable(modifiable)
    set_option("modifiable", modifiable)
  end

  -- Set options
  if opts.filetype then
    set_filetype(opts.filetype)
  end
  if opts.modifiable ~= nil then
    set_modifiable(opts.modifiable)
  end

  function self.write(lines)
    set_modifiable(true)

    vim.api.nvim_buf_set_lines(self.id, 0, -1, false, lines)

    if opts.modifiable ~= nil then
      set_modifiable(opts.modifiable)
    end
  end

  function self.set_cursor(position)
    local lines = vim.api.nvim_buf_get_lines(self.id, 0, -1, false)
    local win_id = vim.api.nvim_get_current_win()

    if position == "end" then
      local last_row = #lines
      local last_col = #lines[last_row]

      vim.api.nvim_win_set_cursor(win_id, { last_row, last_col })
    end
  end

  return self
end

return M
