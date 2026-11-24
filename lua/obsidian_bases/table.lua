--- Text tables: real buffer rows with byte ranges for optional extmark styling.
local values = require "obsidian_bases.functions"
local M = {}

local function cell(value, width)
  local text = values.text(value):gsub("[%z\1-\31\127]", " ")
  if vim.fn.strdisplaywidth(text) > width then
    local out = ""
    for i = 0, vim.fn.strchars(text) - 1 do
      local c = vim.fn.strcharpart(text, i, 1)
      if vim.fn.strdisplaywidth(out .. c) > width - 1 then
        break
      end
      out = out .. c
    end
    text = out .. "…"
  end
  return text .. string.rep(" ", math.max(0, width - vim.fn.strdisplaywidth(text)))
end

local function links(value, out, seen)
  out, seen = out or {}, seen or {}
  if type(value) ~= "table" or seen[value] then
    return out
  end
  seen[value] = true
  local kind = values.kind(value)
  if kind == "link" or kind == "file" then
    out[#out + 1] = { path = value.path, fragment = value.fragment, display = values.text(value) }
  elseif kind == "list" or kind == "object" then
    for _, item in pairs(value) do
      links(item, out, seen)
    end
  end
  return out
end

local function escaped(text)
  text = text:gsub("[%z\1-\31\127]", " ")
  return text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub("[\\`*_%[%]~!]", "\\%0"):gsub("|", "&#124;")
end

M.escape_text = escaped

---Bound output independently of query cardinality; no source text is modified.
function M.format(result, opts)
  opts = opts or {}
  if opts.markdown then
    return M.markdown(result, opts)
  end
  local size, page = opts.page_size or 20, opts.page or 1
  local count = #result.rows
  local pages = math.max(1, math.ceil(count / size))
  page = math.max(1, math.min(pages, page))
  local first, last = (page - 1) * size + 1, math.min(page * size, count)
  local summary = {}
  for i, name in ipairs(result.columns) do
    if (result.summaries or {})[name] ~= nil then
      summary[i] = ((result.summary_names or {})[name] or "Summary") .. ": " .. values.text(result.summaries[name])
    end
  end
  local widths = {}
  for i, name in ipairs(result.labels or result.columns) do
    widths[i] = math.min(opts.max_width or 32, math.max(4, vim.fn.strdisplaywidth(name)))
    widths[i] = math.min(opts.max_width or 32, math.max(widths[i], vim.fn.strdisplaywidth(summary[i] or "")))
    for n = first, last do
      widths[i] = math.min(
        opts.max_width or 32,
        math.max(widths[i], vim.fn.strdisplaywidth(values.text(result.rows[n].values[i])))
      )
    end
  end
  local heading_width = next(result.summaries or {}) and vim.fn.strdisplaywidth("Summary · all " .. count .. " rows")
    or 0
  for _, group in ipairs(result.groups or {}) do
    heading_width = math.max(
      heading_width,
      vim.fn.strdisplaywidth("Group: " .. values.text(group.key) .. " · " .. group.count .. " rows")
    )
  end
  ---@type number
  local available = #widths * 3 - 3
  for _, width in ipairs(widths) do
    available = available + width
  end
  for i = #widths, 1, -1 do
    local extra = math.max(0, math.min(heading_width - available, (opts.max_width or 32) - widths[i]))
    widths[i], available = widths[i] + extra, available + extra
  end
  local lines, highlights, targets, cell_targets = {}, {}, {}, {}
  local function line(text, group)
    lines[#lines + 1] = text:gsub("[%z\1-\31\127]", " ")
    if group then
      highlights[#highlights + 1] = { row = #lines - 1, group = group }
    end
  end
  local function cells(items, capture)
    local out = {}
    for i, width in ipairs(widths) do
      out[i] = " " .. cell(items[i], width) .. " "
    end
    if capture then
      local col, metadata = #"│", {}
      for i, text in ipairs(out) do
        metadata[i] = { first_col = col, last_col = col + #text, links = links(items[i]) }
        if #metadata[i].links > 0 then
          highlights[#highlights + 1] = { row = #lines, col = col, end_col = col + #text, group = "Underlined" }
        end
        col = col + #text + #"│"
      end
      cell_targets[#lines + 1] = metadata
    end
    return "│" .. table.concat(out, "│") .. "│"
  end
  local function border(left, middle, right)
    local parts = {}
    for i, width in ipairs(widths) do
      parts[i] = string.rep("─", math.floor(width + 2))
    end
    return left .. table.concat(parts, middle) .. right
  end
  local function spanning(text, group)
    local width = #widths - 1
    for _, w in ipairs(widths) do
      width = width + math.floor(w) + 2
    end
    line("│ " .. cell(text, math.max(1, width - 2)) .. " │", group)
  end
  line(string.format("%s — %d rows · page %d/%d", result.view or "Base", count, page, pages), "Title")
  line(border("┌", "┬", "┐"), "Comment")
  line(cells(result.labels or result.columns), "ObsidianBasesHeader")
  line(border("├", #(result.groups or {}) > 0 and "┴" or "┼", "┤"), "Comment")
  for i = first, last do
    for _, group in ipairs(result.groups or {}) do
      if group.first == i or (i == first and group.first < i and i < group.first + group.count) then
        if i > first then
          line(border("├", "┴", "┤"), "Comment")
        end
        spanning("Group: " .. values.text(group.key) .. " · " .. group.count .. " rows", "Special")
        line(border("├", "┬", "┤"), "Comment")
      end
    end
    line(cells(result.rows[i].values, true))
    targets[#lines] = result.rows[i].path
  end
  if count == 0 then
    spanning("No matching notes", "Comment")
  end
  if next(result.summaries or {}) then
    line(border("├", "┴", "┤"), "Comment")
    spanning("Summary · all " .. count .. " rows", "Special")
    line(border("├", "┬", "┤"), "Comment")
    line(cells(summary), "Special")
  end
  line(border("└", "┴", "┘"), "Comment")
  return {
    lines = lines,
    highlights = highlights,
    targets = targets,
    cell_targets = cell_targets,
    page = page,
    pages = pages,
  }
end
---Produce standard Markdown; Markview owns its visual presentation.
function M.markdown(result, opts)
  local size = opts.page_size or 20
  local pages = math.max(1, math.ceil(#result.rows / size))
  local page = math.max(1, math.min(pages, opts.page or 1))
  local first, last = (page - 1) * size + 1, math.min(page * size, #result.rows)
  local widths, summary = {}, {}
  for i, name in ipairs(result.columns) do
    if (result.summaries or {})[name] ~= nil then
      summary[i] = ((result.summary_names or {})[name] or "Summary") .. ": " .. values.text(result.summaries[name])
    end
    local width = math.max(
      4,
      vim.fn.strdisplaywidth((result.labels or result.columns)[i]),
      vim.fn.strdisplaywidth(summary[i] or "")
    )
    for n = first, last do
      width = math.max(width, vim.fn.strdisplaywidth(values.text(result.rows[n].values[i])))
    end
    widths[i] = math.min(opts.max_width or 32, width)
  end
  local lines, targets, cell_targets, highlights = {}, {}, {}, {}
  local function add(text)
    lines[#lines + 1] = text:gsub("[%z\1-\31\127]", " ")
  end
  local function row(items, capture)
    local parts, metadata, col = {}, {}, 1
    for i = 1, #result.columns do
      local text = " " .. escaped(cell(items[i], widths[i])) .. " "
      parts[i] = text
      metadata[i] = { first_col = col, last_col = col + #text, links = capture and links(items[i]) or {} }
      col = col + #text + 1
    end
    add("|" .. table.concat(parts, "|") .. "|")
    if capture then
      cell_targets[#lines] = metadata
      for _, entry in ipairs(metadata) do
        if #entry.links > 0 then
          highlights[#highlights + 1] = {
            row = #lines - 1,
            col = entry.first_col,
            end_col = entry.last_col,
            group = "Underlined",
          }
        end
      end
    end
  end
  local function header()
    row(result.labels or result.columns)
    local separators = {}
    for i = 1, #result.columns do
      separators[i] = " " .. string.rep("-", widths[i]) .. " "
    end
    add("|" .. table.concat(separators, "|") .. "|")
  end
  add(
    "### " .. escaped(result.view or "Base") .. string.format(" — %d rows · page %d/%d", #result.rows, page, pages)
  )
  add ""
  if #(result.groups or {}) == 0 then
    header()
  end
  for i = first, last do
    for _, group in ipairs(result.groups or {}) do
      if group.first == i or (i == first and group.first < i and i < group.first + group.count) then
        add ""
        add("#### Group: " .. escaped(values.text(group.key)) .. " · " .. group.count .. " rows")
        add ""
        header()
      end
    end
    row(result.rows[i].values, true)
    targets[#lines] = result.rows[i].path
  end
  if #result.rows == 0 then
    add ""
    add "No matching notes"
  end
  if next(result.summaries or {}) then
    add ""
    add("#### Summary · all " .. #result.rows .. " rows")
    add ""
    header()
    row(summary)
  end
  -- Markview may place the closing table border on the following physical line.
  add ""
  return {
    lines = lines,
    highlights = highlights,
    targets = targets,
    cell_targets = cell_targets,
    page = page,
    pages = pages,
  }
end

return M
