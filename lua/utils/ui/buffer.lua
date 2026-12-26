local M = {}
M.__index = M

function M.new(opts)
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

  function self.write(text)
    set_modifiable(true)

    vim.api.nvim_buf_set_lines(self.id, 0, -1, false, text)

    if opts.modifiable ~= nil then
      set_modifiable(opts.modifiable)
    end
  end

  function self.writeLines(lines)
    self.write(table.concat(lines, "\n"))
  end

  return self
end

return M
