vim.opt.rtp:prepend(vim.uv.cwd())
local mini = require "mini.test"
mini.setup()
local child = mini.new_child_neovim()
local out = assert(vim.env.BASES_EVIDENCE_PATH)
local fixture = out .. "/screen-fixture"
vim.fn.mkdir(fixture, "p")
for i = 1, 6 do
  vim.fn.writefile({
    "---",
    "type: task",
    "task_project: example",
    "task_id: DEMO-" .. i,
    "title: '界 Unicode task " .. i .. " with a long label'",
    "status: " .. (i <= 3 and "active" or "todo"),
    "effort: " .. i,
    "---",
    "# Demo " .. i,
  }, fixture .. "/Task-" .. i .. ".md")
end
local yaml = [[filters:
  and:
    - type == "task"
    - task_project == this.project_id
formulas:
  note_link: 'file.asLink(task_id)'
properties:
  formula.note_link:
    displayName: Task
  title:
    displayName: Title
  status:
    displayName: Status
  effort:
    displayName: Estimate
views:
  - type: table
    name: Project Tasks
    order: [formula.note_link, title, status, effort]
    groupBy:
      property: status
      direction: ASC
    summaries:
      effort: Average]]
local source = { "---", "project_id: example", "---", "# Project", "", "```base" }
vim.list_extend(source, vim.split(yaml, "\n"))
vim.list_extend(source, { "```", "", "This paragraph remains in the rendered note." })
local function capture(name)
  local screenshot = child.get_screenshot()
  local colors = child.lua [[local out = {}
    for _, name in ipairs {"Normal", "Title", "Comment", "Special", "NonText", "ObsidianBasesHeader", "DiagnosticError", "MarkviewTableHeader", "MarkviewTableBorder", "MarkviewHeading3", "MarkviewHeading4"} do
      out[name] = vim.api.nvim_get_hl(0, { name = name, link = false })
    end
    return out]]
  vim.fn.writefile(vim.split(tostring(screenshot), "\n"), out .. "/" .. name .. ".screen.txt")
  vim.fn.writefile(
    { vim.json.encode { text = screenshot.text, attr = screenshot.attr, colors = colors } },
    out .. "/" .. name .. ".screen.json"
  )
end
local ok, err = pcall(function()
  child.start { "-u", "NONE", "--cmd", "set lines=32 columns=110 laststatus=0 noruler noshowcmd" }
  child.lua("vim.opt.rtp:prepend(...)", { vim.uv.cwd() })
  child.lua [[vim.opt.rtp:append(vim.env.OBSIDIAN_NVIM_PATH)
    vim.opt.rtp:append(vim.env.DOCUMD_MARKVIEW_PATH)
    vim.opt.rtp:append(vim.env.DOCUMD_PARSERS_PATH)
    vim.cmd("runtime plugin/markview.lua")
    require("markview").setup { preview = { hybrid_modes = {} } }]]
  child.lua(
    [[Obsidian = { dir = require("obsidian.path").new(...), opts = {} }
    require("obsidian.cache").setup { enabled = true, backend = "memory" }]],
    { fixture }
  )
  require("tests.helpers").child_wait(
    child,
    'return require("obsidian.cache").is_ready()',
    { desc = "screen fixture cache" }
  )
  child.lua(
    [[local path, lines = ...
    source_buf = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_name(source_buf, path)
    vim.api.nvim_buf_set_lines(source_buf, 0, -1, false, lines)
    source_tick = vim.api.nvim_buf_get_changedtick(source_buf)
    source_lines = vim.deepcopy(lines)
    viewer_buf = require("obsidian_bases.render").open(source_buf, { renderer = "markview", page_size = 3, max_width = 24 })]],
    { fixture .. "/Project.md", source }
  )
  capture "markview-page-1"
  child.lua 'require("obsidian_bases.render").page(viewer_buf, 1)'
  capture "markview-page-2"
  child.type_keys "q"
  local proof = child.lua [[return { source_return = vim.api.nvim_get_current_buf() == source_buf,
    source_unchanged = vim.deep_equal(source_lines, vim.api.nvim_buf_get_lines(source_buf, 0, -1, false)),
    changedtick_preserved = source_tick == vim.api.nvim_buf_get_changedtick(source_buf),
    unsaved_preserved = vim.bo[source_buf].modified,
    viewer_disposed = not vim.api.nvim_buf_is_valid(viewer_buf) }]]
  assert(
    proof.source_return
      and proof.source_unchanged
      and proof.changedtick_preserved
      and proof.unsaved_preserved
      and proof.viewer_disposed,
    vim.inspect(proof)
  )
  child.lua [[viewer_buf = require("obsidian_bases.render").open(source_buf)
    for row, line in ipairs(vim.api.nvim_buf_get_lines(viewer_buf, 0, -1, false)) do
      if line:find("DEMO-2", 1, true) then vim.api.nvim_win_set_cursor(0, {row, 0}); break end
    end]]
  child.type_keys "<CR>"
  proof.opened_note = child.api.nvim_buf_get_name(0)
  assert(proof.opened_note:match "Task%-2.md$", vim.inspect(proof))
  vim.fn.writefile({ vim.json.encode(proof) }, out .. "/viewer-navigation.json")
end)
child.stop()
assert(ok, err)
print "Captured native Neovim screen text/attributes, paging, note opening and source-return proof"
