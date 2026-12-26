local assert = require("luassert")
local spy = require("luassert.spy")
local mock_vim_api_nvim_create_buf = require("test.helpers.mock_vim_api_nvim_create_buf")

local Buffer = require("utils.ui.buffer")

describe("Buffer", function()
  local fake_buffer = 1
  mock_vim_api_nvim_create_buf(fake_buffer, before_each, after_each)

  it("instanciates", function()
    local buffer = Buffer.new()

    assert.is_table(buffer)
  end)

  it("creates a new vim buffer", function()
    local s = spy.on(vim.api, "nvim_create_buf")

    local buffer = Buffer.new()

    assert.spy(s).was_called_with(false, true)

    assert.equal(buffer.id, fake_buffer)
  end)

  it("sets the filetype option", function()
    local s = spy.on(vim.api, "nvim_buf_set_option")

    local buffer = Buffer.new({ filetype = "foo" })

    assert.spy(s).was_called_with(fake_buffer, "filetype", "foo")
  end)

  it("sets the modifiable option", function()
    local s = spy.on(vim.api, "nvim_buf_set_option")

    local buffer = Buffer.new({ modifiable = false })

    assert.spy(s).was_called_with(fake_buffer, "modifiable", false)
  end)

  test(".write() calls nvim_buf_set_lines", function()
    local s = spy.on(vim.api, "nvim_buf_set_lines")

    local buffer = Buffer.new()

    buffer.write({ "hello" })

    assert.spy(s).was_called_with(fake_buffer, 0, -1, false, { "hello" })
  end)

  test(".write() preserves the modifiable state", function()
    local s = spy.on(vim.api, "nvim_buf_set_option")

    local writable = Buffer.new({ modifiable = false })

    writable.write({ "test" })

    assert.spy(s).was_last_called_with(fake_buffer, "modifiable", false)
  end)
end)
