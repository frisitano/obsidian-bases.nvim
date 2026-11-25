local T = MiniTest.new_set()
local eq = MiniTest.expect.equality
local Path = require "obsidian.path"
local h = require "tests.helpers"
local cache = require "obsidian.cache"
local render = require "obsidian_bases.render"
local dir, source, viewer, original, referenced
local yaml =
  "filters: 'type == \"task\"'\nproperties:\n  note.title:\n    displayName: Title\nviews:\n  - type: table\n    name: Tasks\n    order: [title, status]\n  - type: table\n    name: Names\n    order: [file.name]"
T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      dir = Path.temp { suffix = "-bases-render" }
      dir:mkdir { parents = true }
      Obsidian = { dir = dir, opts = {} }
      h.write("---\ntype: task\ntitle: 界 wide title\nstatus: active\n---\n", dir / "A.md")
      h.write("---\ntype: task\ntitle: Second\nstatus: todo\n---\n", dir / "B.md")
      cache.setup { enabled = true, backend = "memory" }
      h.wait(cache.is_ready, { desc = "renderer fixture cache" })
      original = vim.api.nvim_get_current_buf()
      source = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_name(source, tostring(dir / "Source.md"))
      vim.api.nvim_set_current_buf(source)
    end,
    post_case = function()
      if viewer and vim.api.nvim_buf_is_valid(viewer) then
        vim.api.nvim_buf_delete(viewer, { force = true })
      end
      if vim.api.nvim_buf_is_valid(source) then
        vim.api.nvim_buf_delete(source, { force = true })
      end
      if vim.api.nvim_buf_is_valid(original) then
        vim.api.nvim_set_current_buf(original)
      end
      if referenced and vim.api.nvim_buf_is_valid(referenced) then
        vim.api.nvim_buf_delete(referenced, { force = true })
      end
      referenced = nil
      viewer = nil
      cache.shutdown()
      vim.fn.delete(tostring(dir), "rf")
    end,
  },
}
local function content(buf)
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
end
local function note()
  vim.api.nvim_buf_set_lines(
    source,
    0,
    -1,
    false,
    vim.split("# Project\n\n```base\n" .. yaml .. "\n```\n\nAfter", "\n")
  )
end
T["real navigable rows styled with extmarks preserve modified source"] = function()
  note()
  local before, tick = content(source), vim.api.nvim_buf_get_changedtick(source)
  viewer = render.open(source, { page_size = 1, max_width = 12 })
  eq(true, content(viewer):find("界 wide", 1, true) ~= nil)
  eq(true, content(viewer):find("After", 1, true) ~= nil)
  eq(before, content(source))
  eq(tick, vim.api.nvim_buf_get_changedtick(source))
  eq(true, vim.bo[source].modified)
  eq(false, vim.bo[viewer].modifiable)
  eq("nofile", vim.bo[viewer].buftype)
  local marks = vim.api.nvim_buf_get_extmarks(viewer, render.namespace, 0, -1, { details = true })
  eq(true, #marks > 0)
  for _, mark in ipairs(marks) do
    eq(nil, mark[4].virt_lines)
  end
  render.page(viewer, 1)
  eq(true, content(viewer):find("Second", 1, true) ~= nil)
  eq(false, content(viewer):find("界 wide", 1, true) ~= nil)
end
T["standalone bases and reference embeds choose named views"] = function()
  h.write(yaml, dir / "tasks.base")
  vim.api.nvim_buf_set_lines(source, 0, -1, false, { "# Note", "![[tasks.base#Names]]" })
  viewer = render.open(source)
  assert(content(viewer):find("Names —", 1, true), content(viewer))
  eq(true, content(viewer):find("A", 1, true) ~= nil)
  vim.api.nvim_buf_delete(viewer, { force = true })
  viewer = nil
  vim.api.nvim_buf_set_name(source, tostring(dir / "Open.base"))
  vim.api.nvim_buf_set_lines(source, 0, -1, false, vim.split(yaml, "\n"))
  viewer = render.open(source)
  eq(true, content(viewer):find("Tasks —", 1, true) ~= nil)
end
T["examples inline text and comments remain source instead of queries"] = function()
  vim.api.nvim_buf_set_lines(source, 0, -1, false, {
    "````markdown",
    "```base",
    "bad",
    "```",
    "````",
    "<!--",
    "![[tasks.base]]",
    "-->",
    "Text ![[tasks.base]] beside embed",
  })
  eq(0, #render.blocks(source, vim.api.nvim_buf_get_lines(source, 0, -1, false)))
end
T["watcher changes refresh rendered rows"] = function()
  note()
  viewer = render.open(source)
  h.write("---\ntype: task\ntitle: Updated\nstatus: done\n---\n", dir / "A.md")
  require("obsidian.lsp.watchfiles").handle { { type = "changed", path = tostring(dir / "A.md") } }
  h.wait(function()
    return content(viewer):find("Updated", 1, true) ~= nil
  end, { desc = "watched table refresh" })
end
T["row opening resolves only existing vault notes"] = function()
  note()
  viewer = render.open(source)
  for row, line in ipairs(vim.api.nvim_buf_get_lines(viewer, 0, -1, false)) do
    if line:find("Second", 1, true) then
      vim.api.nvim_win_set_cursor(0, { row, 0 })
      render.open_row(viewer)
      break
    end
  end
  eq(vim.uv.fs_realpath(tostring(dir / "B.md")), vim.api.nvim_buf_get_name(0))
  vim.api.nvim_buf_delete(0, { force = true })
end
T["missing dependency cache and invalid queries show errors without source writes"] = function()
  vim.api.nvim_buf_set_lines(source, 0, -1, false, { "```base", "filters: 'os.execute(1)'", "views: []", "```" })
  local before = content(source)
  viewer = render.open(source)
  eq(true, content(viewer):find("Bases:", 1, true) ~= nil)
  eq(before, content(source))
end
T["saved view selection refreshes without taking native visual keys"] = function()
  note()
  viewer = render.open(source)
  local previous = vim.ui.select
  vim.ui.select = function(choices, _, choose)
    eq({ "Tasks", "Names" }, choices)
    choose "Names"
  end
  local ok, err = pcall(render.select_view, viewer)
  vim.ui.select = previous
  assert(ok, err)
  eq(true, content(viewer):find("Names —", 1, true) ~= nil)
  for _, mapping in ipairs(vim.api.nvim_buf_get_keymap(viewer, "n")) do
    eq(false, mapping.lhs == "v")
  end
  eq(viewer, render.open(viewer))
end

T["closing the projection restores window wrapping and detaches refresh"] = function()
  note()
  local wrap = vim.wo.wrap
  viewer = render.open(source)
  eq(false, vim.wo.wrap)
  vim.api.nvim_set_current_buf(source)
  eq(wrap, vim.wo.wrap)
  eq(false, vim.api.nvim_buf_is_valid(viewer))
  require("obsidian.lsp.watchfiles").handle { { type = "changed", path = tostring(dir / "A.md") } }
end

T["unsaved referenced definitions refresh dependents and invalidate paging snapshots"] = function()
  local path = tostring(dir / "tasks.base")
  h.write(yaml, path)
  referenced = vim.fn.bufadd(path)
  vim.fn.bufload(referenced)
  vim.api.nvim_buf_set_lines(source, 0, -1, false, { "# Note", "![[tasks.base]]" })
  local host_tick = vim.api.nvim_buf_get_changedtick(source)
  viewer = render.open(source, { page_size = 1 })
  local updated = yaml:gsub("name: Tasks", "name: Unsaved")
  vim.api.nvim_buf_set_lines(referenced, 0, -1, false, vim.split(updated, "\n"))
  vim.api.nvim_exec_autocmds("TextChanged", { buffer = referenced })
  h.wait(function()
    return content(viewer):find("Unsaved —", 1, true) ~= nil
  end, { desc = "referenced Base text refresh" })
  eq(host_tick, vim.api.nvim_buf_get_changedtick(source))
  -- Even before a TextChanged notification is delivered, paging must not reuse
  -- a result compiled from an older loaded definition.
  updated = updated:gsub("name: Unsaved", "name: PagingFresh")
  vim.api.nvim_buf_set_lines(referenced, 0, -1, false, vim.split(updated, "\n"))
  render.page(viewer, 1)
  eq(true, content(viewer):find("PagingFresh —", 1, true) ~= nil)
  eq(true, vim.bo[referenced].modified)
end

T["group rows and global summaries retain borders and explicit scope across pages"] = function()
  local result = {
    view = "Tasks",
    columns = { "title", "effort" },
    labels = { "Title", "Estimate" },
    rows = {
      { path = "A.md", values = { "界 title", 4 } },
      { path = "B.md", values = { "Second", 6 } },
    },
    groups = { { key = "todo", first = 1, count = 2 } },
    summaries = { effort = 5 },
    summary_names = { effort = "Average" },
  }
  local formatted = require("obsidian_bases.table").format(result, { page_size = 1, page = 2 })
  local text = table.concat(formatted.lines, "\n")
  eq(true, text:find("Group: todo · 2 rows", 1, true) ~= nil)
  eq(true, text:find("Summary · all 2 rows", 1, true) ~= nil)
  eq(true, text:find("Average: 5", 1, true) ~= nil)
  local width = vim.fn.strdisplaywidth(formatted.lines[2])
  for i = 2, #formatted.lines do
    eq(width, vim.fn.strdisplaywidth(formatted.lines[i]))
  end
  for row, path in pairs(formatted.targets) do
    eq("B.md", path)
    eq(true, formatted.lines[row]:find("Second", 1, true) ~= nil)
  end
end

T["optional Markview uses Markdown and clears on refresh and disposal"] = function()
  local prior_markview = package.loaded.markview
  local renders, clears = 0, 0
  package.loaded.markview = {
    strict_render = {
      clear = function()
        clears = clears + 1
      end,
      render = function(_, buf)
        renders = renders + 1
        eq("markdown", vim.bo[buf].filetype)
        eq(true, content(buf):find("| Title", 1, true) ~= nil)
        eq(false, content(buf):find("│", 1, true) ~= nil)
      end,
    },
  }
  local ok, err = pcall(function()
    note()
    viewer = render.open(source, { renderer = "markview", page_size = 1 })
    render.page(viewer, 1)
    eq(2, renders)
    render.detach(viewer)
    eq(3, clears)
  end)
  package.loaded.markview = prior_markview
  assert(ok, err)
end

T["Markview errors fall back to real plain rows without changing source"] = function()
  local prior_markview = package.loaded.markview
  package.loaded.markview = {
    strict_render = {
      clear = function() end,
      render = function()
        error "renderer unavailable"
      end,
    },
  }
  local ok, err = pcall(function()
    note()
    local before = content(source)
    viewer = render.open(source, { renderer = "markview" })
    eq("obsidian-bases", vim.bo[viewer].filetype)
    eq(true, content(viewer):find("│", 1, true) ~= nil)
    eq(before, content(source))
  end)
  package.loaded.markview = prior_markview
  assert(ok, err)
end

T["cell metadata follows a truncated explicit link to a heading"] = function()
  h.write("---\ntype: task\ntitle: Second\n---\n# Target\nParagraph ^block\n", dir / "B.md")
  local definition = [[formulas:
  target: 'link("B#Target", "Open target label")'
views:
  - type: table
    order: [file.name, formula.target] ]]
  vim.api.nvim_buf_set_lines(source, 0, -1, false, vim.split("```base\n" .. definition .. "\n```", "\n"))
  viewer = render.open(source, { renderer = "plain", max_width = 8 })
  for row, line in ipairs(vim.api.nvim_buf_get_lines(viewer, 0, -1, false)) do
    local col = line:find("Open", 1, true)
    if col then
      vim.api.nvim_win_set_cursor(0, { row, col - 1 })
      break
    end
  end
  render.open_row(viewer)
  eq(tostring(dir / "B.md"), vim.api.nvim_buf_get_name(0))
  eq(5, vim.api.nvim_win_get_cursor(0)[1])
end

T["Markdown table values cannot inject extra cells or markup"] = function()
  local formatted = require("obsidian_bases.table").format({
    columns = { "value" },
    rows = { { path = "A.md", values = { "a|<b>![]*`" } } },
  }, { markdown = true })
  local text = table.concat(formatted.lines, "\n")
  eq(true, text:find("&#124;", 1, true) ~= nil)
  eq(true, text:find("&lt;b&gt;", 1, true) ~= nil)
  eq(false, text:find("![]", 1, true) ~= nil)
  eq(false, text:find("a|<b>", 1, true) ~= nil)
end

T["cell links preserve block fragments and reject symlink escapes"] = function()
  h.write("# Destination\nParagraph ^block\n", dir / "B.md")
  local definition = [[formulas:
  target: 'link("B#^block", "Block")'
views:
  - type: table
    order: [formula.target] ]]
  vim.api.nvim_buf_set_lines(source, 0, -1, false, vim.split("```base\n" .. definition .. "\n```", "\n"))
  viewer = render.open(source, { renderer = "plain" })
  local metadata = render.metadata(viewer)
  eq(source, metadata.source)
  for row, cells in pairs(metadata.cells) do
    eq("^block", cells[1].links[1].fragment)
    vim.api.nvim_win_set_cursor(0, { row, cells[1].first_col })
    break
  end
  render.open_row(viewer)
  eq(tostring(dir / "B.md"), vim.api.nvim_buf_get_name(0))
  eq(2, vim.api.nvim_win_get_cursor(0)[1])

  local outside = vim.fn.tempname()
  h.write("Outside", outside)
  assert(vim.uv.fs_symlink(outside, tostring(dir / "Unsafe.md")))
  vim.api.nvim_set_current_buf(source)
  definition = definition:gsub("B#%^block", "Unsafe")
  vim.api.nvim_buf_set_lines(source, 0, -1, false, vim.split("```base\n" .. definition .. "\n```", "\n"))
  viewer = render.open(source, { renderer = "plain" })
  for row, cells in pairs(render.metadata(viewer).cells) do
    vim.api.nvim_win_set_cursor(0, { row, cells[1].first_col })
    break
  end
  render.open_row(viewer)
  vim.fn.delete(outside)
  eq(viewer, vim.api.nvim_get_current_buf())
end

T["multiple structured links in a cell use native selection"] = function()
  local definition = [[formulas:
  targets: '[link("A"), link("B")]'
views:
  - type: table
    order: [formula.targets] ]]
  vim.api.nvim_buf_set_lines(source, 0, -1, false, vim.split("```base\n" .. definition .. "\n```", "\n"))
  viewer = render.open(source, { renderer = "plain" })
  for row, cells in pairs(render.metadata(viewer).cells) do
    eq(2, #cells[1].links)
    vim.api.nvim_win_set_cursor(0, { row, cells[1].first_col })
    break
  end
  local prior_select, count = vim.ui.select, 0
  vim.ui.select = function(items, _, callback)
    count = #items
    callback(items[2])
  end
  local ok, err = pcall(render.open_row, viewer)
  vim.ui.select = prior_select
  assert(ok, err)
  eq(2, count)
  eq(tostring(dir / "B.md"), vim.api.nvim_buf_get_name(0))
end

T["query diagnostics remain literal single-line text in Markdown output"] = function()
  local api = require "obsidian_bases"
  local prior_query, prior_markview = api.query, package.loaded.markview
  api.query = function()
    return nil, { code = "schema", location = "$", message = "bad\n```vega\n{}\n```\n<div>data</div>" }
  end
  package.loaded.markview = { strict_render = { clear = function() end, render = function() end } }
  local ok, err = pcall(function()
    note()
    viewer = render.open(source, { renderer = "markview" })
    local text = content(viewer)
    eq(false, text:find("<div>", 1, true) ~= nil)
    eq(true, text:find("&lt;div&gt;", 1, true) ~= nil)
    eq(false, text:find("\n```vega", 1, true) ~= nil)
  end)
  api.query, package.loaded.markview = prior_query, prior_markview
  assert(ok, err)
end

T["workspace changes cannot redirect a snapshot row into another vault"] = function()
  note()
  viewer = render.open(source, { renderer = "plain" })
  local row
  for candidate, path in pairs(render.metadata(viewer).rows) do
    if path == "A.md" then
      row = candidate
      break
    end
  end
  assert(row, "expected A.md in the original vault snapshot")
  local before = content(viewer)
  local other = Path.temp { suffix = "-other-bases-vault" }
  other:mkdir { parents = true }
  h.write("---\ntype: task\ntitle: Other vault\n---\n", other / "A.md")
  local ok, err = pcall(function()
    Obsidian.dir = other
    cache.setup { enabled = true, backend = "memory" }
    h.wait(cache.is_ready, { desc = "other vault cache" })
    render.refresh(viewer, true)
    eq(before, content(viewer))
    vim.api.nvim_win_set_cursor(0, { row, 0 })
    render.open_row(viewer)
    eq(tostring(dir / "A.md"), vim.api.nvim_buf_get_name(0))
  end)
  vim.fn.delete(tostring(other), "rf")
  assert(ok, err)
end

T["empty markdown results have no incomplete header table"] = function()
  local formatted = require("obsidian_bases.table").format({ columns = { "x" }, rows = {} }, { markdown = true })
  local text = table.concat(formatted.lines, "\n")
  eq(true, text:find("No matching notes", 1, true) ~= nil)
  eq(false, text:find("|", 1, true) ~= nil)
  eq({}, formatted.targets)
end

T["empty plain results retain the complete empty message"] = function()
  local formatted = require("obsidian_bases.table").format({ columns = { "x" }, rows = {} }, {})
  eq(true, table.concat(formatted.lines, "\n"):find("No matching notes", 1, true) ~= nil)
end

T["raw cell links retain targets aliases fragments and entry source"] = function()
  local formatted = require("obsidian_bases.table").format({
    columns = { "links" },
    rows = { { path = "Folder/Entry.md", values = { "[[../Target#Heading|Alias]] and [[Other#^block]]" } } },
  }, { markdown = true, max_width = 12 })
  local found
  for _, cells in pairs(formatted.cell_targets) do
    found = cells[1].links
  end
  eq(2, #found)
  eq("../Target", found[1].path)
  eq("Heading", found[1].fragment)
  eq("Alias", found[1].display)
  eq("Folder/Entry.md", found[1].source)
  eq("^block", found[2].fragment)
  eq(true, table.concat(formatted.lines, "\n"):find("[Alias](../Target#Heading)", 1, true) ~= nil)
end

T["code and comments do not become cell links"] = function()
  local formatted = require("obsidian_bases.table").format({
    columns = { "links" },
    rows = { { path = "Entry.md", values = { "`[[Code]]` <!-- [[Comment]] -->" } } },
  }, { markdown = true })
  for _, cells in pairs(formatted.cell_targets) do
    eq({}, cells[1].links)
  end
end

T["file names expose row links without changing query values"] = function()
  local formatted = require("obsidian_bases.table").format({
    columns = { "file.name" },
    rows = { { path = "Folder/Entry.md", values = { "Entry" } } },
  }, { markdown = true })
  for _, cells in pairs(formatted.cell_targets) do
    eq("Folder/Entry.md", cells[1].links[1].path)
  end
  eq(true, table.concat(formatted.lines, "\n"):find("[Entry](Folder/Entry.md)", 1, true) ~= nil)
end

T["empty summaries keep their all-zero-rows scope"] = function()
  for _, markdown in ipairs { false, true } do
    local formatted = require("obsidian_bases.table").format({
      columns = { "effort" },
      rows = {},
      summaries = { effort = 0 },
      summary_names = { effort = "Sum" },
    }, { markdown = markdown, max_width = 4 })
    local text = table.concat(formatted.lines, "\n")
    eq(true, text:find("No matching notes", 1, true) ~= nil)
    eq(true, text:find("Sum: 0", 1, true) ~= nil)
    eq(true, text:find("all 0 rows", 1, true) ~= nil)
    eq({}, formatted.targets)
  end
end

T["property cell navigation delegates to native actions with the entry buffer"] = function()
  vim.api.nvim_buf_set_lines(source, 0, -1, false, {
    "```base",
    'filters: file.name == "A"',
    "formulas:",
    "  related: '\"[[B#Heading|Related]]\"'",
    "views:",
    "  - type: table",
    "    order: [formula.related]",
    "```",
  })
  viewer = render.open(source)
  local metadata = render.metadata(viewer)
  local row, cell
  for line, cells in pairs(metadata.cells) do
    row, cell = line, cells[1]
  end
  eq("A.md", cell.links[1].source)
  local actions = require "obsidian.actions"
  local prior = actions.follow_link
  local opened
  actions.follow_link = function(raw, opts)
    opened = { raw, vim.api.nvim_buf_get_name(opts.bufnr) }
  end
  local ok, err = pcall(function()
    vim.api.nvim_win_set_cursor(0, { row, cell.first_col })
    render.open_row(viewer)
  end)
  actions.follow_link = prior
  assert(ok, err)
  eq({ "[[B#Heading|Related]]", tostring(dir / "A.md") }, opened)
end

T["linked lists keep surrounding scalar values"] = function()
  local formatted = require("obsidian_bases.table").format({
    columns = { "values" },
    rows = { { path = "Entry.md", values = { { "before", "[[Target|Alias]]", false, 7 } } } },
  }, { markdown = true, max_width = 32 })
  local text = table.concat(formatted.lines, "\n")
  eq(true, text:find("before", 1, true) ~= nil)
  eq(true, text:find("[Alias](Target)", 1, true) ~= nil)
  eq(true, text:find("false, 7", 1, true) ~= nil)
end

T["links command metadata follows the visible page and clears for empty results"] = function()
  vim.api.nvim_buf_set_lines(source, 0, -1, false, {
    "```base",
    'filters: type == "task"',
    "views:",
    "  - type: table",
    "    order: [file.name]",
    "```",
  })
  viewer = render.open(source, { page_size = 1 })
  local first = vim.b[viewer].document_source.links
  eq(1, #first)
  eq(true, first[1].link:find("A.md", 1, true) ~= nil)
  render.page(viewer, 1)
  local second = vim.b[viewer].document_source.links
  eq(1, #second)
  eq(true, second[1].link:find("B.md", 1, true) ~= nil)
  vim.api.nvim_buf_set_lines(source, 1, 2, false, { 'filters: type == "absent"' })
  render.refresh(viewer)
  eq({}, vim.b[viewer].document_source.links)
  eq(nil, vim.b[source].document_source)
end

return T
