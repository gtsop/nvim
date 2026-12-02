local assert = require("luassert")

local utf8util = require("utils.utf8")

describe("utf8", function()
  it("leaves valid text unchanged", function()
    assert.equal("hello", utf8util.sanitize("hello"))
    assert.equal("caf\195\169", utf8util.sanitize("caf\195\169"))
    assert.equal("\240\159\152\128", utf8util.sanitize("\240\159\152\128"))
  end)

  it("replaces invalid bytes and NULs", function()
    local repl = "\239\191\189"
    assert.equal("a" .. repl .. "b", utf8util.sanitize("a\255b"))
    assert.equal(repl .. "abc", utf8util.sanitize("\0abc"))
    assert.equal(repl, utf8util.sanitize("\195"))
  end)

  it("truncates on a codepoint boundary", function()
    local s = "ab\195\169cd"
    assert.equal(2, utf8util.prefix_len(s, 3))
    assert.equal(4, utf8util.prefix_len(s, 4))
    assert.equal(0, utf8util.prefix_len("\195\169", 1))
  end)

  it("detects binary samples", function()
    assert.is_false(utf8util.is_binary("hello"))
    assert.is_true(utf8util.is_binary("a\0b"))
    assert.is_true(utf8util.is_binary(string.rep("\255", 32)))
    assert.is_false(utf8util.is_binary("hello\255"))
  end)

  it("sanitizes nested tables in place", function()
    local t = { msg = { content = "a\255" } }
    utf8util.sanitize_deep(t)
    assert.equal("a\239\191\189", t.msg.content)
  end)
end)
