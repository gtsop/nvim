local M = {}
M.__index = M

local Model = require("components.find-file.model")
local View = require("components.find-file.view")

function M.new(opts)
  opts = opts or {}

  local self = setmetatable({ panel = opts.panel }, M)

  local model = Model.new()
  local view = View.new({ panel = opts.panel })

  function self.show()
    view.show()
    self.render()
  end

  function self.render()
    view.render(model.get_files())
  end

  vim.api.nvim_create_user_command("FindFileShow", function()
    self.show()
  end, { nargs = 0 })

  return self
end

return M
