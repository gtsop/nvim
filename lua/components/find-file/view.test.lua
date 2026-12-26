local assert = require("luassert")
local spy = require("luassert.spy")
local create_mock_buffer = require("test.helpers.mock_buffer")
local create_mock_panel = require("test.helpers.mock_panel_v2")

local View = require("components.find-file.view")

describe("FindFile View", function()
  local buffer = create_mock_buffer(before_each, after_each)
  local panel = create_mock_panel(before_each, after_each)

  it("instanciates", function()
    local v = View.new({ panel = panel })

    assert.is_table(v)
  end)

  it("renders the project files", function()
    local v = View.new({ panel = panel })

    v.render({
      "foo.lua",
      "bar.lua",
    })

    assert.spy(buffer.write).was_called_with({
      "foo.lua",
      "bar.lua",
      "-------",
      ">>>  ",
    })
  end)

  it(".show() opens the panel", function()
    local v = View.new({ panel = panel })

    v.show()

    assert.spy(panel.register).was_called()
  end)
end)
