local stub = require("luassert.stub")
local spy = require("luassert.spy")
local mock_require = require("test.helpers.mock_require")

local mockBuffer = {
  id = 1,
  writeLines = spy.new(function() end),
}

mock_require("utils.ui.buffer", {
  new = stub().returns(mockBuffer),
})

local function create_mock_buffer(before_each, after_each)
  before_each(function()
    local write = spy.new(function() end)
    mockBuffer.write = write
    mockBuffer.writeLines = spy.new(function(lines)
      write(table.concat(lines, "\n"))
    end)
  end)

  after_each(function() end)

  return mockBuffer
end

return create_mock_buffer
