local M = {}
M.__index = M

local state = require("state")

function M.new(args)
  local self = setmetatable({}, M)

  function self.get_files()
    return state.get_project_files()
  end

  return self
end

return M
