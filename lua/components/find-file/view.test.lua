local assert = require("luassert")
local spy = require("luassert.spy")
local mock_vim_api_nvim_create_buf = require("test.helpers.mock_vim_api_nvim_create_buf")

local View = require("components.find-file.view")

describe("FindFile View", function()
  local fake_buffer = 1
  mock_vim_api_nvim_create_buf(fake_buffer, before_each, after_each)

  it("instanciates", function()
    local v = View.new()

    assert.is_table(v)
  end)

  it("renders the project files", function()
    local s = spy.on(vim.api, "nvim_buf_set_lines")

    local v = View.new()

    v.render({
      "foo.lua",
      "bar.lua",
    })

    assert.spy(s).was_called_with(fake_buffer, 0, -1, false, {
      "foo.lua",
      "bar.lua",
    })
  end)
end)
