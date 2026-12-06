# obsidian-bases.nvim

Query your notes with Obsidian Bases-style YAML and view the results in Neovim.
The plugin uses obsidian.nvim's existing cache: no Obsidian Desktop process or
second vault index. Tables are read-only, with optional Markview styling and a
plain-text fallback.

This is an experimental subset of Bases, not full Desktop compatibility.

![Inline tables, note navigation, and a standalone Base in Ghostty](docs/images/bases-demo.gif)

## Install

- **Neovim 0.11+ with LuaJIT** (tested on 0.12.6).
- **[frisitano/obsidian.nvim](https://github.com/frisitano/obsidian.nvim)**,
  configured with its cache enabled and ready. The current fork provides the
  nested YAML, dotted-key, timestamp and cache-generation APIs this plugin uses.
  The supported checkout tested here is `460954503ba9c1fc853facbc230586a51968486a`.
  Compatibility with arbitrary upstream obsidian.nvim releases is not established.
- **Penlight 1.15.0 for Lua 5.1**, with its Lua paths visible to Neovim. For
  example, install it with `luarocks --lua-version=5.1 install penlight 1.15.0`
  and start Neovim from a shell configured with
  `eval "$(luarocks --lua-version=5.1 path)"`.
  Nothing is installed automatically. The query path does not need LuaFileSystem.
- **Markview** is optional; install its Markdown parsers to use table styling.
  Neither Snacks nor Documd is required.

Example with lazy.nvim, after making Penlight available:

```lua
{
  "frisitano/obsidian-bases.nvim",
  main = "obsidian_bases",
  dependencies = {
    {
      "frisitano/obsidian.nvim",
      commit = "460954503ba9c1fc853facbc230586a51968486a",
      opts = {
        workspaces = { { name = "notes", path = "~/notes" } },
        cache = { enabled = true },
      },
    },
  },
  opts = {
    renderer = "auto", -- "plain" or "markview" are also available
    auto_render = false,
    page_size = 20,
    max_width = 32,
  },
}
```

If obsidian.nvim is already configured, keep that configuration and configure
Bases after it. Without a plugin manager, call
`require("obsidian_bases").setup({ renderer = "auto" })` once dependencies are on
the runtime path. For lazy Markview integration, see [attachment ordering](docs/Bases.md#markview-attachment).

## Use

Put this in a `.base` file or a `base` fence inside a note:

```yaml
filters:
  and:
    - 'file.inFolder("Books")'
    - 'status != "finished"'
views:
  - type: table
    name: Reading
    order: [file.name, author, status]
```

Run **`:ObsidianBases render`** on that file. You can also embed a saved definition
with `![[reading.base#Reading]]`. Obsidian.nvim does not need an `Obsidian render`
bridge; Bases owns its command.

| Key | Action |
| --- | --- |
| Enter | Follow the selected cell's link, or open the row's note |
| Tab | Choose a saved view |
| `]b` / `[b` | Next / previous page |
| `r` | Refresh the query |
| `q` | Return to source for this visit |

Each table has its own help line. These table controls work only while the cursor
is in that table's help/title, rows or summary. Paging, view selection and refresh
target that table, with no fallback to the first table elsewhere in the note.
Outside table sections they do nothing; use `gx` to follow an authored link or an
edit key to return to source. Bases owns this routing in both renderers, independently
of Markview and obsidian.nvim's default Markdown actions.

Set `auto_render = true` for automatic reading views. Edit keys return to the
actual source; Escape restores the reading view. Table rows map to their
embed/fence start, not editable cells. No source is saved or rewritten.
Enter on ordinary text without a link leaves the view unchanged. Links use the
themeable `ObsidianBasesLink` highlight (default: `Special`), without forcing an
underline. Table borders use one consistent color; header and link text retain
their theme styling. Navigation retains link aliases and fragments, including multiple links per cell;
`:Obsidian links` includes the visible table links without creating backlinks.

For queries without a viewer, use `require("obsidian_bases").parse()` and
`.query()`. See [the API and examples](docs/Bases.md#headless-query-api).

### Inline Base in a note

Wrap the definition above in a `base` fence inside a Markdown note, then run
`:ObsidianBases render`. The query becomes a table while surrounding note text
stays visible. Each table has its own help line and controls; table shortcuts
are inactive in the prose between tables.

### Standalone Base in a buffer

Save the same YAML as `reading.base`, open it with `:edit reading.base`, and run
`:ObsidianBases render`. Split the window first to keep the YAML beside its
rendered table.

The silent demo above shows both forms: render two inline tables, select a row,
press Enter to open its book note, then open a standalone Base beside its source.
It was recorded continuously in Ghostty with native macOS window recording and
converted to GIF, using TokyoNight and optional Markview styling. The plain
renderer provides the same query and navigation behavior. Read-only tables stay
rendered while moving or selecting rows; hidden link destinations do not expand
under the cursor. `q` returns to the unchanged source from a table section.

## Limits

Queries are synchronous and can block Neovim. Expressions are interpreted as data,
never compiled as Lua, and are limited to 16 KiB, 2048 tokens and nesting depth 64.
Evaluation and output budgets are defensive bounds, not a wall-clock timeout.
Cache freshness depends on obsidian.nvim; missed external events may require a
refresh or reindex. A rendered view stays bound to its original vault.

See [supported operations, resource limits and known gaps](docs/Bases.md) for
formulas, sorting, grouping, summaries, navigation and compatibility details.

## Development

Explicit checks: `make test`, `make lint`, `make types`, `make style`. Development
requires MiniTest at `deps/mini.test`, Penlight at `deps/penlight` (or normal Lua
paths), and the supported obsidian.nvim checkout at `deps/obsidian.nvim`.
`OBSIDIAN_NVIM_PATH` can select a different runtime checkout; keep the `deps` path
for static analysis and child-process tests. Tests use disposable vaults.

The expression API is in [expression.lua](lua/obsidian_bases/expression.lua).
Its implementation separates [tokenization](lua/obsidian_bases/expression/tokenizer.lua),
[parsing](lua/obsidian_bases/expression/parser.lua) and
[evaluation](lua/obsidian_bases/expression/evaluator.lua), with shared operator
precedence and structured errors. StyLua, Selene, typos and EmmyLua are development
checks, not runtime dependencies. No automatic Git hooks are required.

## License

[Apache-2.0](LICENSE), with source adapted from obsidian.nvim. Penlight and
LuaFileSystem are external MIT dependencies; retain their notices if distributing
those sources.
