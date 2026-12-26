local assert = require("luassert")
local mock_require = require("test.helpers.mock_require")

mock_require("state", {
  get_project_files = stub().returns({ "foo.lua", "bar.lua" }),
})

local Model = require("components.find-file.model")

describe("FindFile Model", function()
  it("instanciates", function()
    local m = Model.new({})

    assert.is_table(m)
  end)

  test(".get_files() returns the project files", function()
    local m = Model.new({})

    assert.are.same(m.get_files(), { "foo.lua", "bar.lua" })
  end)
end)
