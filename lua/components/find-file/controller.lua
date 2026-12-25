local M = {}
M.__index = M

local Model = require("components.find-file.model")
local View = require("components.find-file.view")

function M.new(opts)
  local self = setmetatable({ di = { providers = {}, instances = {} } }, M)

  local model = Model.new()
  local view = View.new()

  function self.show()
    view.show()
  end

  function self.render()
    view.render(model.get_files())
  end

  vim.api.nvim_create_user_command("FileFinderShow", function()
    self.show()
  end, { nargs = 0 })

  return self
end

return M
