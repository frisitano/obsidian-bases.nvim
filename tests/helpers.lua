-- Test helpers adapted from obsidian.nvim (Apache-2.0).
local M = {}
function M.write(text, path)
  vim.fn.writefile(vim.split(text, "\n"), tostring(path))
end
function M.wait(predicate, opts)
  opts = opts or {}
  assert(vim.wait(opts.timeout or 3000, predicate, 20), "Timed out waiting for " .. (opts.desc or "condition"))
end
function M.child_wait(child, predicate, opts)
  opts = opts or {}
  child.lua(
    ("assert(vim.wait(%d, function() %s end, 20), %q)"):format(
      opts.timeout or 3000,
      predicate,
      "Timed out waiting for " .. (opts.desc or "child condition")
    )
  )
end
return M
