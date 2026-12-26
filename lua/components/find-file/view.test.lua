local assert = require("luassert")
local spy = require("luassert.spy")
local create_mock_buffer = require("test.helpers.mock_buffer")

local View = require("components.find-file.view")

describe("FindFile View", function()
  local buffer = create_mock_buffer(before_each, after_each)

  it("instanciates", function()
    local v = View.new()

    assert.is_table(v)
  end)

  it("renders the project files", function()
    local v = View.new()

    v.render({
      "foo.lua",
      "bar.lua",
    })

    assert.spy(buffer.writeLines).was_called_with({
      "foo.lua",
      "bar.lua",
    })
  end)
end)
