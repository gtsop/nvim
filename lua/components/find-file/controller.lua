local M = {}
M.__index = M

local Model = require("components.find-file.model")
local View = require("components.find-file.view")
local TextBox = require("utils.ui.textbox")

function M.new(opts)
  opts = opts or {}

  local self = setmetatable({ panel = opts.panel }, M)

  local model = Model.new()
  local view = View.new({ panel = opts.panel })

  local textbox = TextBox.new({
    on_leave = function()
      self.close()
    end,
    on_change = function()
      self.render()
    end,
  })

  function self.show()
    view.show()
    textbox.focus()
    self.render()
  end

  function self.render()
    view.render(model.get_files(), textbox.value())
  end

  function self.close()
    textbox.blur()
    self.panel:close()
  end

  vim.api.nvim_create_user_command("FindFileShow", function()
    self.show()
  end, { nargs = 0 })

  return self
end

return M
