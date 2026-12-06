# obsidian-bases.nvim

Query your notes with Obsidian Bases-style YAML and view the results in Neovim.
The plugin queries obsidian.nvim's existing note cache and opens a read-only
table viewer. Choose plain text or optional Markview styling. The experimental
release supports the query and table features in the [Bases guide](docs/Bases.md).

![Inline tables, note navigation, and a standalone Base in Ghostty](docs/images/bases-demo.gif)

## Install

- **Neovim 0.11+ with LuaJIT** (tested on 0.12.6).
- **[frisitano/obsidian.nvim](https://github.com/frisitano/obsidian.nvim)**,
  configured with its cache enabled and ready. The current fork provides the
  nested YAML, dotted-key, timestamp and cache-generation APIs this plugin uses.
  The supported checkout tested here is `460954503ba9c1fc853facbc230586a51968486a`.
  This commit defines the supported obsidian.nvim integration for this release.
- **Penlight 1.15.0 for Lua 5.1**, with its Lua paths visible to Neovim. For
  example, install it with `luarocks --lua-version=5.1 install penlight 1.15.0`
  and start Neovim from a shell configured with
  `eval "$(luarocks --lua-version=5.1 path)"`.
  Provision these Lua modules before loading Bases; queries use Penlight’s
  `pl.data` path.
- **Markview** is optional; install its Markdown parsers to use table styling.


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
Bases after it. For direct runtime-path setup, call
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
with `![[reading.base#Reading]]`. Bases owns the `:ObsidianBases render` command
and routes source, table and link navigation through the configured vault.

| Key | Action |
| --- | --- |
| Enter | Follow the selected cell's link, or open the row's note |
| Tab | Choose a saved view |
| `]b` / `[b` | Next / previous page |
| `r` | Refresh the query |
| `q` | Return to source for this visit |

Each table has its own help line. These table controls work only while the cursor
is in that table's help/title, rows or summary. Paging, view selection and refresh
target the table under the cursor. In surrounding prose, use `gx` to follow
an authored link or an edit key to return to source. Bases owns this routing in both renderers, independently
of Markview and obsidian.nvim's default Markdown actions.

Set `auto_render = true` for automatic reading views. Edit keys return to the
actual source; Escape restores the reading view. Table rows map to their
embed/fence start. Source text, modified state and save decisions stay with the
original buffer. Enter follows available links and retains ordinary prose. Links use the
themeable `ObsidianBasesLink` highlight (default: `Special`); underline styling follows your theme. Table borders use one consistent color; header and link text retain
their theme styling. Navigation retains link aliases and fragments, including multiple links per cell;
`:Obsidian links` includes the visible table links as generated navigation
metadata; the backlink index remains tied to authored note content.

For headless queries, use `require("obsidian_bases").parse()` and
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
rendered while moving or selecting rows; link conceal stays stable under the cursor. `q` returns to the unchanged source from a table section.

## Limits

Queries run synchronously on Neovim’s main thread. A bounded AST interpreter
evaluates expressions through a fixed function allowlist. Expressions accept
up to 16 KiB, 2048 tokens and nesting depth 64. Work and output budgets bound
evaluation; vault size and host load determine wall-clock latency.
Cache freshness depends on obsidian.nvim; missed external events may require a
refresh or reindex. A rendered view stays bound to its original vault.

See [supported operations, resource bounds and compatibility](docs/Bases.md) for
formulas, sorting, grouping, summaries, navigation and compatibility details.

For the data path and reading-view lifecycle, see [How it works](docs/Bases.md#how-it-works).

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
precedence and structured errors. Run StyLua, Selene, typos and EmmyLua explicitly as development checks.

### Documentation

Edit the full guide in [docs/source/Bases.md](docs/source/Bases.md), then run
`make docs` with Python 3, `documd` 6.0.0 and FFmpeg available on PATH. The command renders the
figures and generates [docs/Bases.md](docs/Bases.md) for GitHub, with PNG previews
and scalable SVG links. Commit the source, generated Markdown and figures
together.

## License

[Apache-2.0](LICENSE), with source adapted from obsidian.nvim. Penlight and
LuaFileSystem are external MIT dependencies; retain their notices if distributing
those sources.
