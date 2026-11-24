-- Run from repository root: nvim --headless --clean --noplugin -u scripts/runtime_init.lua -l scripts/benchmark_bases.lua
-- Penlight must be on package.path. Output is JSON, one record per size.
vim.opt.rtp:append(vim.uv.cwd())
local cache = require "obsidian.cache"
local bases = require "obsidian_bases"
local data = require "pl.data"
local smoke = vim.env.BASES_BENCH_SMOKE == "1"
local root = assert(vim.env.BASES_BENCH_ROOT, "Set BASES_BENCH_ROOT to an external scratch directory")
vim.fn.mkdir(root, "p")
local function time(fn)
  local start = vim.uv.hrtime()
  local value = fn()
  return (vim.uv.hrtime() - start) / 1e6, value
end
local function stats(samples)
  table.sort(samples)
  return {
    median_ms = (samples[math.floor((#samples + 1) / 2)] + samples[math.ceil((#samples + 1) / 2)]) / 2,
    p95_ms = samples[math.ceil(#samples * 0.95)],
    repetitions = #samples,
    samples_ms = samples,
  }
end
local function sample(fn)
  for _ = 1, 3 do
    fn()
  end
  local samples = {}
  for i = 1, 20 do
    samples[i] = time(fn)
  end
  return stats(samples)
end
local definition = {
  filters = 'type == "task" && status != "done"',
  formulas = { label = 'if(title, title + " · " + status, "Missing")' },
  views = {
    {
      type = "table",
      name = "Tasks",
      order = { "file.name", "status", "formula.label" },
      sort = { { property = "status", direction = "DESC" } },
    },
  },
}
local function run(d)
  local result, err = bases.query(d)
  assert(result, vim.inspect(err))
  return result
end
if vim.env.BASES_BENCH_COLD then
  for _, n in ipairs(smoke and { 10 } or { 1000, 10000, 50000 }) do
    local vault = root .. "/cold-" .. n
    vim.fn.mkdir(vault, "p")
    local generate_ms = time(function()
      for i = 1, n do
        local f = assert(io.open(vault .. "/Note-" .. i .. ".md", "w"))
        f:write("---\ntype: task\nstatus: active\ntitle: Item " .. i .. "\n---\n# Synthetic\n")
        f:close()
      end
    end)
    Obsidian = { dir = require("obsidian.path").new(vault), opts = {} }
    local samples = {}
    for i = 1, 7 do
      samples[i] = time(function()
        cache.setup { enabled = true, backend = "memory" }
        assert(vim.wait(120000, cache.is_ready), "cold index timed out")
      end)
      assert(cache.notes.count() == n, "cold fixture count mismatch")
      cache.shutdown()
    end
    print(vim.json.encode {
      notes = n,
      generate_ms = generate_ms,
      cold_memory_index = stats(samples),
      limitation = "fresh in-process memory cache, repeated OS filesystem caches; excludes Neovim process startup",
    })
  end
  return
end
print(vim.json.encode {
  machine = vim.uv.os_uname(),
  runtime = vim.version(),
  jit = jit.version,
  seed = 95,
  smoke = smoke,
  repetitions = 20,
  warmups = 3,
  fixture = "deterministic i%3 status, i%5 type; no live vault input",
  memory_unit = "Lua heap KiB",
})
for _, n in ipairs(smoke and { 10 } or { 1000, 10000, 50000, 100000 }) do
  local vault = root .. "/warm-" .. n
  vim.fn.mkdir(vault, "p")
  Obsidian = { dir = require("obsidian.path").new(vault), opts = {} }
  cache.setup { enabled = true, backend = "memory" }
  assert(vim.wait(10000, cache.is_ready))
  local populate = time(function()
    for i = 1, n do
      cache.notes.upsert {
        path = vault .. "/Note-" .. string.format("%06d", i) .. ".md",
        properties = {
          type = i % 5 == 0 and "project" or "task",
          status = ({ "active", "todo", "done" })[i % 3 + 1],
          title = "Item " .. i,
          nested = { id = i },
          tags = { "synthetic", "seed95" },
        },
        stat = { mtime_sec = 1730000000 + i, mtime_nsec = 0, size = 128 },
      }
    end
  end)
  collectgarbage "collect"
  local indexed_heap = collectgarbage "count"
  local all = cache.notes.all()
  local function baseline()
    local rows = {}
    for path, row in pairs(all) do
      local p = row.properties
      if p.type == "task" and p.status ~= "done" then
        local name = path:match "([^/]+)%.md$"
        rows[#rows + 1] = { path = name .. ".md", values = { name, p.status, p.title .. " · " .. p.status } }
      end
    end
    table.sort(rows, function(a, b)
      if a.values[2] ~= b.values[2] then
        return a.values[2] > b.values[2]
      end
      return a.path < b.path
    end)
    return rows
  end
  local result = run(definition)
  assert(vim.deep_equal(baseline(), result.rows), "Lua baseline mismatch")
  collectgarbage "collect"
  local before = collectgarbage "count"
  local retained = run(definition)
  collectgarbage "collect"
  local retained_heap = collectgarbage "count" - before
  local report = {
    notes = n,
    populate_ms = populate,
    indexed_heap_kib = indexed_heap,
    result_rows = #result.rows,
    result_heap_delta_kib = retained_heap,
  }
  report.filter_sort_formula = sample(function()
    return run(definition)
  end)
  local filter_only = vim.deepcopy(definition)
  filter_only.views[1].sort, filter_only.formulas = nil, nil
  filter_only.views[1].order = { "file.name" }
  report.filter_project_path_ties = sample(function()
    return run(filter_only)
  end)
  local grouped = vim.deepcopy(definition)
  grouped.views[1].groupBy = { property = "status", direction = "ASC" }
  report.group_formula_sort = sample(function()
    return run(grouped)
  end)
  report.plain_lua_equivalent = sample(baseline)
  report.shallow_adaptation = sample(function()
    local adapted = {}
    for path, row in pairs(cache.notes.all()) do
      adapted[#adapted + 1] = { path, row }
    end
    return data.new(adapted, { "path", "record" })
  end)
  report.metadata_deepcopy = sample(function()
    return vim.deepcopy(all)
  end)
  report.serialization = sample(function()
    return vim.json.encode(retained)
  end)
  local fired, delay
  local start = vim.uv.hrtime()
  vim.schedule(function()
    delay = (vim.uv.hrtime() - start) / 1e6
    fired = true
  end)
  run(definition)
  assert(vim.wait(10000, function()
    return fired
  end))
  report.scheduled_callback_delay_ms = delay
  report.serialized_bytes = #vim.json.encode(retained)
  print(vim.json.encode(report))
  cache.shutdown()
end
