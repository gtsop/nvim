local M = {}

local selection = require("utils.selection")

local function notify(message, level)
  vim.schedule(function()
    vim.notify(message, level)
  end)
end

function M.create(_, _, c)
  return function()
    local pin, err = selection.pin()
    if not pin then
      notify(err or "Failed to pin selection", vim.log.levels.WARN)
      return
    end
    notify(
      string.format(
        "Pinned %s:%d:%d-%d:%d (%s). gtL to clear.",
        pin.relpath,
        pin.start_line,
        pin.start_col,
        pin.end_line,
        pin.end_col,
        pin.mode_name
      ),
      vim.log.levels.INFO
    )
    c.show()
  end
end

return M
