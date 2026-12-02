local fake_rex = require("support.fake_rex")

describe("pane", function()
  local r, pane

  before_each(function()
    r = fake_rex.new()
    pane = require("rex_presets.lib.pane")
  end)

  it("strips the host and decodes escapes", function()
    assert.equal("/Users/me/a b", pane.file_url_path("file://host/Users/me/a%20b"))
  end)

  it("accepts a file URL with an empty host", function()
    assert.equal("/tmp", pane.file_url_path("file:///tmp"))
  end)

  it("removes the leading slash from a Windows drive path", function()
    assert.equal("C:/Users/me", pane.file_url_path("file://host/C:/Users/me"))
  end)

  it("returns nil for a non-file URL, empty string and nil", function()
    assert.is_nil(pane.file_url_path("http://x/y"))
    assert.is_nil(pane.file_url_path(""))
    assert.is_nil(pane.file_url_path(nil))
  end)

  it("returns nil after a failed pwd lookup", function()
    r:handle("block.method", function(params)
      assert.same({ session_id = "session:1", block_id = "block:1", method = "pwd" }, params)
      return nil, "not found"
    end)

    assert.is_nil(pane.cwd("session:1", "block:1"))
  end)

  it("skips the pwd lookup when the block id is nil", function()
    assert.is_nil(pane.cwd("session:1", nil))
    assert.same({}, r.calls)
  end)
end)
