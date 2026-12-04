local M = {}

local selection = require("utils.selection")

local function notify(message, level)
  vim.schedule(function()
    vim.notify(message, level)
  end)
end

function M.create(_, _, _)
  return function()
    if not selection.get() then
      notify("No pinned selection", vim.log.levels.INFO)
      return
    end
    selection.clear()
    notify("Cleared pinned selection", vim.log.levels.INFO)
  end
end

return M
