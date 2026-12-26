local M = {}
M.__index = M

local Buffer = require("utils.ui.buffer")

function M.new(opts)
  opts = opts or {}

  local self = setmetatable({ panel = opts.panel }, M)

  local buffer = Buffer.new({ filetype = "find-file", modifiable = false })

  self.panel:register("find-file", {
    buffer = buffer.id,
  })

  function self.render(files)
    buffer.write(files)
  end

  function self.show()
    self.panel:open("find-file")
  end

  return self
end

return M
