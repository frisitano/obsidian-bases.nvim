---
title: Experimental Bases queries and viewer
tags:
  - bases
  - queries
---

This first version evaluates a broad practical subset of `.base` YAML and embedded
`base` fences over the existing obsidian.nvim note cache. It uses Penlight `pl.data`
and an explicit AST interpreter, with no Desktop dependency or second vault index.
It also provides a navigable read-only table viewer, optionally styled by Markview. It is not complete Bases or
JavaScript compatibility. The supported operations and deliberate gaps are below.

## Render a note or base

Run `:ObsidianBases render` on a Markdown note or `.base` buffer. The command opens a
rendered document in a separate scratch buffer in the same window. A Base fence,
standalone Base, or standalone-line `![[folder/tasks.base#View Name]]` becomes an
aligned table. Other note text is retained as text. Rows are **real buffer lines**:
normal cursor movement, visual selection, copying and horizontal scrolling work.
The plain renderer styles real lines with extmarks. Optional Markview renders genuine Markdown tables in the same result buffer. Data rows are never virtual lines.

| Key | Action |
| --- | --- |
| Enter | Follow the selected cell link or open its row note; ordinary text without a link does nothing |
| Tab | Choose a saved, named view for the table under the cursor |
| `]b` / `[b` | Next / previous page of that table |
| `r` | Requery and refresh |
| `q` | Return to the original source buffer for this visit |
| `i/I/a/A/o/O/c/C/s/S/R` | Execute editing in the original source; table rows use the embed/fence start |

A help line appears above each table, including empty or diagnostic sections.
Its controls are scoped to that table's help/title, data, group and summary rows.
`Tab`, paging and `r` target the current table; they never select the first table
when the cursor is elsewhere. `q` returns to that table's source embed/fence.
Outside these sections, table keys are no-ops; `gx` still follows actual authored
links and edit keys return to the corresponding source. Bases owns these mappings
and section boundaries for both plain and Markview output. Automatic source/cache
refresh still updates invalidated results across the document.

With `auto_render=true`, normal file/window events open this whole-note reading
view automatically for supported Base constructs in the active vault. The cache
readiness callback is cancelled logically after navigation/vault changes and never
steals another window. Generated buffers cannot recursively become sources. Editing
returns to the real file at the embed/fence top (or the corresponding authored
line); Escape restores reading mode. There is no automatic save or manufactured
undo history. Ordinary authored links use the original note URI for native link
resolution.

The source text, modified flag and unsaved changes are preserved. The rendered
buffer is read-only and not written to disk. There are at most 20 rows per page
by default, capped at 100; cells truncate at 32 display columns by default. Group
headings appear as bordered full-width rows. Summary footers name the aggregation
and explicitly describe all result rows across pages, rather than just the visible
page. Enter opens the note to read full truncated values. Display names become
column headers. Automatic reading is optional (`auto_render`, default false), with no global editing mappings changed.

The Lua entry is `require("obsidian_bases.render").open(bufnr, opts)`, with optional
`page_size` and `max_width`. No live plugin/configuration is activated by this
source change. Enable the normal note cache and install the optional dependency
before using the new command.

Embedded queries receive the source note's properties as `this`; standalone Bases
use their own source properties. Referenced definitions resolve first relative
to the note's directory, then the vault root, and may specify `#View Name`. Loaded
Base buffers supply unsaved definitions; unopened definitions are read from disk.
Realpath containment prevents embeds or opened rows from escaping the vault.
Fences inside code examples and embeds inside comments/inline text stay source.

Cache watcher events and source/referenced-definition text/write events refresh the view with a 100ms
coalescing interval. Paging reuses only the displayed query snapshot while its
cache generation, source changedtick and referenced definition contents match; explicit refresh requeries. Viewer
buffers, handlers and pending refresh timers are disposed when closed. Missed
external events still require manual refresh/reindex; this is not a live database.

## Markview attachment

Configure Bases before Markview renders Markdown source, so two reading-view
integrations do not compete. If Markview is loaded lazily, invoke
`require("obsidian_bases").on_markview_attach(buf)` after its existing/default
native `on_attach` callback. This loads the configured Bases integration only for
Markdown source attachment. Generated reading buffers disable per-buffer hybrid preview and keep concealed
link syntax hidden in normal, visual, insert and command modes. Editable source
buffers retain their preview settings. Missing or failed Markview rendering falls back to
plain real buffer rows; no figure exporter is started by Bases.

`require("obsidian_bases").metadata(bufnr)` exposes detached cell byte ranges and
link targets. `vim.b[bufnr].document_source` maps preserved document lines back to
the source buffer for independent preview integrations. Generated links remain
navigation metadata, not authored backlinks. Multiple links in a selected cell
use a native selection prompt and retain heading/block fragments despite label
truncation. Relative property links resolve from the result entry's note;
`file.name` links to that entry. Empty results expose no stale table entries.

## Headless query API

Neovim/LuaJIT is the supported host; standalone Lua is not supported. Existing
plugin minimum is Neovim 0.11; local validation uses 0.12.6, with other versions and
platforms still requiring CI. Install Penlight 1.15.0 through a Lua 5.1 dependency
manager and expose its Lua paths, for example through `luarocks path` before
starting Neovim. Querying never installs dependencies automatically.

```lua
local bases = require "obsidian_bases"
require("obsidian.cache").when_ready(function()
  local result, err = bases.query([[
filters:
  and:
    - type == "task"
    - task_project == this.project_id
    - file.hasTag("work")
formulas:
  label: 'if(title, title + " · " + task_status, file.name)'
  estimate: '(number(effort) * 1.2).round(1)'
properties:
  formula.label:
    displayName: Title
views:
  - type: table
    name: Tasks
    order: [formula.label, task_status, formula.estimate]
    sort:
      - property: task_status
        direction: DESC
    limit: 50
    summaries:
      formula.estimate: Sum
]], { view = "Tasks", this = { project_id = "example" } })
  if not result then
    vim.notify(err.code .. " at " .. err.location .. ": " .. err.message)
    return
  end
  -- result.rows[i] = { path = "relative/note.md", values = { ... } }
  -- result.columns: source column names; result.labels: display names.
  -- result.groups: contiguous { key, first, count } ranges.
  -- result.summaries: values by column name, over the returned rows.
  -- result.summary_names: aggregation names by column name.
  -- result.total: rows matching filters before groupOrder/limit.
  -- result.generation: same-process cache version, never a durable snapshot ID.
end)
```

`parse(yaml)` returns a definition or `nil, error`. `query(definition_or_yaml, opts)`
returns rows or `nil, error`. The caller reads a file or extracts fence contents;
the query API itself does not discover/open a Base or infer active-buffer context.
Pass host properties in `opts.this`, including `this.file` when needed. The first
view is selected by default, or a named view with `opts.view`. `opts.now` can pin
Unix seconds for repeatable date expressions; otherwise now is captured once per
query. `opts.generation` can reject an outdated same-process cache version.

Errors have `code`, `location` (YAML field path), `message`, and expression syntax
errors also have a one-based byte `offset`. Codes include `yaml`, `schema`, `view`,
`expression`, `unsupported`, `type`, `resource`, `dependency`, `not_ready`, `stale`
and `internal`. Unsupported syntax/calls never fall through to Lua evaluation.

## Supported language

| Area | First-version behavior |
| --- | --- |
| Filter composition | Global/view filters are ANDed. String expressions and nested `and`, `or`, `not` lists; `not` matches none of its children. Empty AND/NOT true, empty OR false. |
| Literals/access | Strings with common escapes, finite decimal/exponent numbers, booleans, null, list and object literals, parentheses, dotted properties and bracket access. List indices are zero-based. No computed function calls or user callables. |
| Operators | `+ - * / %`, unary `+ - !`, comparisons `== != < > <= >=`, short-circuit `&& ||`. Multiplication precedes addition. Division by zero/non-finite arithmetic errors. Remainder uses truncation toward zero, not Lua's negative modulo. |
| Properties | Bare or `note.` frontmatter, nested properties, `formula.name`, supplied `this`, plus `value`, `index`, `acc` within list transformations and `values` within custom summaries. Missing traversal yields null. |
| Values | Null/false/zero/empty string are falsey. Empty collections are truthy. Equality compares values, including lists/objects and explicit date/link values, without numeric/string coercion. Ordering requires matching scalar types in expressions. |
| Addition | Two numbers add or two strings concatenate. Mixed text/numeric addition requires explicit `.toString()`/`number()`. |
| Columns | `order` projects columns; it never sorts rows. Missing projections preserve position as `vim.NIL`/JSON null. Projected compound values are detached from the cache. |
| Row sorting | Multiple explicit ASC/DESC keys, then relative path ascending for deterministic ties. Total sort order: null, boolean, number, date, duration, string, link, file. String/path comparison is bytewise. Lists/objects cannot be sort/group keys. |
| Grouping | One scalar `groupBy` with ASC/DESC. Optional `groupOrder` selects/orders groups; empty hides all, null selects missing values. Duplicate/compound keys error. Groups sort before row sort keys. |
| Limit | Nonnegative integer applied after filtering/group order/sorting. It limits output, not scan/index cost. Summaries and group ranges describe the returned rows. |
| Formulas | Named expressions, references, lazy conditionals, cycle detection and local per-row memoization. Unknown references fail when evaluated. No persistent expression/result cache. Named formulas always use row lexical scope; list transformation locals never enter their memoized evaluation. |
| Presentation metadata | `properties.*.displayName` supplies labels. Pixel `columnSize` is accepted but not converted into terminal widths. Other semantic view fields error. |

### Functions and methods

Only this explicit set is callable:

- Globals: `if(condition, yes, no?)`, `list`, `number`, `min`, `max`, `date`,
  `duration`, `now`, `today`, `link`, `file`, `escapeHTML`.
- Any value: `isTruthy`, `isType`, `isEmpty`, `toString`.
- Strings: `contains`, `containsAll`, `containsAny`, `startsWith`, `endsWith`,
  `lower`, `upper`, `trim`, `title`, literal `replace`, `repeat`, `reverse`,
  `slice`, literal `split`; `.length`.
- Numbers: `abs`, `ceil`, `floor`, `round`, `toFixed`.
- Lists: `contains`, `containsAll`, `containsAny`, `join`, `flat`, `unique`,
  `reverse`, `slice`, `sort`, `map`, `filter`, `reduce`; `.length`.
  Numeric `sum`, `mean`, `min`, `max`, `median`, population `stddev` also support
  custom summaries. Operations return new lists, never mutate cached lists.
- Objects: `keys`, `values` in deterministic key order.
- Dates: `date`, `format` using the existing Moment-style formatter, `time`;
  year/month/day/hour/minute/second/millisecond fields.
- Files: `inFolder`, `hasTag` (including child tags), `hasProperty`, `hasLink`,
  `asLink`; name/basename/path/folder/ext/size/properties/tags/links/mtime/ctime.
- Links: `asFile`, `linksTo`.

Examples: `tags.contains("work")`, `file.hasTag("work")`,
`items.filter(value > 0).map(value * 2)`,
`items.reduce(acc + value, 0)`, `note["due-date"]`,
`file.mtime > now() - "7d"`, `date(due).format("YYYY-MM-DD")`.

### Dates, links, types and summaries

`date()` accepts ISO `YYYY-MM-DD` and dates with `HH:mm:ss`, optional fractional
seconds and `Z`/numeric offset. Unzoned input and date fields/formatting use the
host's local timezone. Invalid calendar dates and nonexistent local times error.
Fixed durations support seconds/minutes/hours/days/weeks, including named units.
Add/subtract them from dates, subtract two dates for a duration, and multiply or
divide a duration by a number. A day is exactly 86400 seconds, including across DST.
`number(date(...))` returns Unix milliseconds. File timestamps are explicit date
values; ctime uses cached filesystem birthtime when available, not inode-change
time. Cache indexer v8 reparses older rows for creation time and YAML key fixes.

Raw frontmatter dates and wikilinks remain strings because the cache does not
carry Desktop's property-type registry. Use `date(property)` or `link(property)`
explicitly. Structured date/duration/link/file projections contain `_bases_type`
and their data, so JSON consumers can distinguish them; these tags cannot make
arbitrary frontmatter maps executable or impersonate internal values.

`file()`/`asFile()` resolve exact vault-relative cached note paths, optionally
adding `.md`. `hasLink` compares stored targets after stripping wiki wrappers,
anchors, display aliases and `.md`; fragments remain navigation metadata while equality compares file paths; it does not resolve ambiguous basename links,
relative-link aliases or external URLs like Desktop. File name/basename both use
the existing extension-free note name. Only cached notes participate, including
configured note-like extensions; attachments and full Desktop file objects do not.

Built-in column summaries: Average, Sum, Min, Max, Range, Median, Stddev, Checked,
Unchecked, Empty, Filled, Unique, Earliest, Latest. Numeric summaries ignore
non-number cells; Earliest/Latest use explicit date values. Empty numeric input
returns null except Sum=0. Custom top-level `summaries` define expressions with a
`values` list, referenced by name in the view's `summaries` mapping. Summaries
require a projected column and operate on returned rows after groupOrder/limit;
per-group summaries are not implemented.

## Deliberate first-version gaps

| Deferred feature | Reason / current alternative |
| --- | --- |
| Full JS/Obsidian type coercion and Unicode equivalence | No JS runtime is embedded. String indices/length use Unicode code points, not UTF-16 units; title casing is basic. Numeric rounding has normal floating-point limits. Use explicit conversions. |
| Calendar month/year arithmetic, locale calendars, relative date strings | Correct month-end/DST/locale rules warrant a dedicated calendar contract. Fixed durations and existing date formatting cover common filters. |
| JS regular expressions, replacement capture syntax | Lua patterns are not JS regex. Literal string operations cover common searches without introducing incompatible regex behavior or unbounded backtracking. |
| Automatic typed property/link recognition and complete link resolver | Existing cache lacks Desktop type/alias authority. Explicit constructors and exact cached paths avoid guessing. |
| Plugin/custom functions, arbitrary code, HTML/images/icons/URL objects | Keeping a small audited interpreter and text viewer is intentional. No user function or HTML execution. |
| Non-table views, nested/multi-value grouping, per-group summaries | The first renderer presents scalar groups and tables; cards/kanban/maps require different layout and interaction models. |
| Inline embeds mixed with surrounding text, blockquote/list-contained Base fences, arbitrary embed resolution | First renderer supports ordinary top-level fences and full-line `.base` references, preserving other Markdown exactly instead of dropping surrounding text. |
| Cell editing, property creation, checkbox toggles, create/delete notes from tables | These require typed write-back, source locations, conflict handling and undo. The viewer is read-only; Enter opens the authoritative note. |
| Interactive column sorting/filter building, resizing/reordering, mouse hit testing | YAML/saved views supply these choices initially. Native buffer navigation/copying, paging and view selection remain usable without a UI framework. |
| Frozen headings/columns, viewport virtualization, background query workers | More window/thread/state machinery than this version needs. Output is paged and truncated; queries still block Neovim while evaluating. |
| Full YAML 1.2 and Desktop layout parity | The shared obsidian.nvim parser remains the authority. This version preserves dotted/path-shaped keys; other unsupported YAML forms remain parser limitations. |

The expression parser bounds input to 16 KiB/2048 tokens/depth 64; YAML input is
at most 1 MiB; filter depth is 64. Each row evaluation environment has an AST/collection budget of
100000 units; expanded values are limited to 100000 nodes / 1 MiB of string data / depth 64. Cached shapes include subtree height. Literal replacement and HTML escaping preflight growth, while list/object/map/split builders enforce size incrementally before accumulating output. Shared subtrees count by their expanded size, so reduce/map cannot hide exponential output. Projection copying across the query is limited to 1000000 nodes / 16 MiB of string data. String output is bounded for concatenation/repeat/join, and recursive flattening is bounded. Numeric aggregation overflow returns a typed error, never Infinity/NaN. Expensive unique operations may hit the work limit even
on lists other operations can handle. These are defensive limits, not a hard
memory/latency sandbox for arbitrary vault sizes or host-supplied Lua records.

## Freshness, tests and performance

The existing cache owns parsing/readiness/watchers/persistence. Queries adapt row
references without full metadata copies or a second vault index. Replacing a
cache advances its generation. Queries are synchronous and verify generation and
readiness before/after evaluation; callers must not mutate borrowed cache rows or
backends directly. Unsaved note contents are not the disk cache; only renderer
host context and loaded Base definitions use unsaved source text.

Each process needs its own create/update/delete/rename/save/external watcher
events. Missed events can leave stale rows until refresh/reindex/startup validation.
JSON persistence is an optimization with existing last-writer replacement, not
cross-process transaction/merge isolation. No database or durable result cache is
added to disguise those limitations.

Development tests use pinned Penlight source and MiniTest in ignored `deps/`;
see the README for explicit dependency setup. Runtime installs remain separate. Penlight 1.15.0 and its LuaFileSystem dependency use MIT/X11
licenses; retain their notices when distributing them. The plugin remains
Apache-2.0. Tests exercise API/evaluator safety and semantics, cache freshness,
independent instances, shared YAML keys, native rendered buffers/extmarks, Unicode
cell widths, paging, reference views, row opening and source preservation.

Run from the plugin checkout after the README's development dependencies are set
up. `scripts/runtime_init.lua` adds this plugin and `OBSIDIAN_NVIM_PATH` (or
`deps/obsidian.nvim`) to Neovim's runtime path; expose Penlight through `LUA_PATH`.

```sh
BASES_BENCH_ROOT=/external/scratch nvim --headless --clean --noplugin -u scripts/runtime_init.lua -l scripts/benchmark_bases.lua
BASES_BENCH_COLD=1 BASES_BENCH_ROOT=/external/scratch nvim --headless --clean --noplugin -u scripts/runtime_init.lua -l scripts/benchmark_bases.lua
```

Set `BASES_BENCH_SMOKE=1` with either command to check the actual entrypoint on
10 synthetic notes; smoke timings are not performance evidence.

Warm runs use a ready in-memory cache, three warmups and 20 measured repetitions
at 1k/10k/50k/100k notes. They measure the full API, an equivalent plain Lua baseline,
adaptation/copying, grouping/formulas, serialization, Lua heap and scheduled callback
delay. They exclude process startup, real indexing and YAML decoding when passed
an already-parsed definition. Cold mode separately indexes 1k/10k/50k real files
seven times with fresh memory caches, without evicting OS caches. It excludes
process startup. Tail latency and event-loop blocking matter as much as medians;
no library-only speedup or Desktop-equivalence claim follows from these tests.

The compatibility reference is the official [Bases syntax](https://obsidian.md/help/bases/syntax)
and [functions](https://obsidian.md/help/bases/functions). First-version choices
above remain explicit wherever complete semantic equivalence has not been tested.
