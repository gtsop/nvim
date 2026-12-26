local M = {}
M.__index = M

local Buffer = require("utils.ui.buffer")

function M.new(opts)
  local self = setmetatable({}, M)

  local buffer = Buffer.new({ filetype = "find-file", modifiable = false })

  function self.render(files)
    buffer.writeLines(files)
  end

  return self
end

return M
