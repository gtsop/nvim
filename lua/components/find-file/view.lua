local M = {}
M.__index = M

function M.new(opts)
  local self = setmetatable({}, M)

  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_option(buffer, "filetype", "find-file")
  vim.api.nvim_buf_set_option(buffer, "modifiable", false)

  function self.render(files)
    vim.api.nvim_buf_set_option(buffer, "modifiable", true)
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, files)
    vim.api.nvim_buf_set_option(buffer, "modifiable", false)
  end

  return self
end

return M
