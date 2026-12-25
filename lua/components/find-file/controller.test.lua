local assert = require("luassert")

local Controller = require("components.find-text.controller")

describe("FindFile Controller", function()
  it("instanciates", function()
    local c = Controller.new({})

    assert.is_table(c)
  end)
end)
