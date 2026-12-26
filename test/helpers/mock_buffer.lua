local stub = require("luassert.stub")
local spy = require("luassert.spy")
local mock_require = require("test.helpers.mock_require")

local mockBuffer = {
  id = 1,
}

mock_require("utils.ui.buffer", {
  new = stub().returns(mockBuffer),
})

local function create_mock_buffer(before_each, after_each)
  before_each(function()
    mockBuffer.write = spy.new(function() end)
    mockBuffer.set_cursor = spy.new(function() end)
  end)

  after_each(function() end)

  return mockBuffer
end

return create_mock_buffer
