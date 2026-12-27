local M = {}
M.__index = M

local Model = require("components.find-file.model")
local View = require("components.find-file.view")
local TextBox = require("utils.ui.textbox")
local Autocomplete = require("ui.autocomplete")
local Buffer = require("utils.ui.buffer")

function M.new(opts)
  opts = opts or {}

  local self = setmetatable({ panel = opts.panel }, M)

  local model = Model.new()
  -- local view = View.new({ panel = opts.panel })
  local buffer = Buffer.new({
    filetype = "find-file",
    modifiable = false,
  })

  local autocomplete = Autocomplete.new({
    buffer = buffer,
    on_leave = function()
      self.panel:close()
    end,
  })

  function self.show()
    autocomplete.focus()
    self.render()
  end

  function self.render()
    autocomplete.options(table.map(model.get_files(), function(file)
      return {
        label = file,
        value = file,
      }
    end))
    autocomplete.render()
    self.panel:register("find-file", {
      buffer = buffer.id,
    })
  end

  function self.close()
    autocomplete.blur()
    self.panel:close()
  end

  vim.api.nvim_create_user_command("FindFileShow", function()
    self.show()
  end, { nargs = 0 })

  return self
end

return M
