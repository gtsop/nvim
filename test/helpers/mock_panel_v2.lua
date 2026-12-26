local stub = require("luassert.stub")
local spy = require("luassert.spy")
local mock_require = require("test.helpers.mock_require")

local mockPanel = {
  register = spy.new(function() end),
  open = spy.new(function() end),
}

mock_require("utils.ui.panel_v2", {
  new = stub().returns(mockPanel),
})

local function create_mock_panel(before_each, after_each)
  before_each(function()
    mockPanel.register = spy.new(function() end)
    mockPanel.open = spy.new(function() end)
  end)

  after_each(function() end)

  return mockPanel
end

return create_mock_panel
