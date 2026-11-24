-- Verify the selected Penlight query modules work without a LuaFileSystem C module.
package.loaded.lfs = nil
package.preload.lfs = function()
  error "LuaFileSystem is deliberately unavailable in this check"
end
local root = vim.fn.tempname()
vim.fn.mkdir(root, "p")
Obsidian = { dir = require("obsidian.path").new(root), opts = {} }
local cache = require "obsidian.cache"
cache.setup { enabled = true, backend = "memory" }
assert(vim.wait(3000, cache.is_ready), "Cache did not initialize")
cache.notes.upsert { path = root .. "/Fixture.md", properties = { type = "task", title = "Fixture" } }
local result, err = require("obsidian_bases").query {
  filters = 'type == "task"',
  views = {
    { type = "table", order = { "title" } },
  },
}
cache.shutdown()
vim.fn.delete(root, "rf")
assert(result, vim.inspect(err))
assert(result.rows[1].values[1] == "Fixture")
assert(
  package.loaded.markview == nil and package.loaded.snacks == nil and package.loaded.documd == nil,
  "A headless query loaded presentation dependencies"
)
print "Standalone query works without LuaFileSystem or presentation plugins"
