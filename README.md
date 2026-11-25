# obsidian-bases.nvim

Practical Obsidian Bases queries over obsidian.nvim's existing note cache, with an
optional Markview table viewer and a plain text fallback. No Desktop process or
second vault index is required. This is an experimental compatible subset, not
full Desktop Bases compatibility or a cell editor.

## Dependencies

| Dependency | Requirement |
| --- | --- |
| Neovim / LuaJIT | Neovim 0.11+; tested locally on 0.12.6. Standalone Lua is unsupported. |
| obsidian.nvim | Required, configured with its cache enabled and ready. Requires the cache/parser prerequisites below; ordinary upstream release compatibility is not yet established. |
| Penlight | Required for queries: 1.15.0, installed for Lua 5.1 with its Lua paths visible to Neovim. The selected query modules are Lua-only; LuaFileSystem is not required by this query path (the tested distribution also includes 1.9.0). No runtime auto-install. |
| Markview | Optional presentation only. Uses documented `strict_render:clear/render` APIs; its Markdown parsers must be installed. Missing or failed rendering falls back to plain real buffer rows. |
| Documd / Snacks | Not dependencies of this plugin. |

The obsidian.nvim prerequisite changes preserve nested YAML metadata and dotted/path
keys, advance cache generations on replacement, expose creation timestamps and
invalidate older cache indexes. The tested prerequisite source is obsidian.nvim commit
`fa6192e4691453ac6c944f8751ccf0a9dd745956` in the accompanying development checkout;
this is not a claim that the commit has been published or installed.
The plugin consumes `obsidian.cache`, `obsidian.yaml`, `obsidian.date`, note/Markdown
parsing, note opening and watchfile APIs directly. These internal API dependencies
are explicit; arbitrary obsidian.nvim versions are not promised compatible.

## Setup

Install the plugin and its required dependencies, then configure obsidian.nvim first:

```lua
require("obsidian_bases").setup({
  renderer = "auto", -- Markview when available; otherwise plain. Also: "plain", "markview".
  page_size = 20,
  max_width = 32,
})
```

Run `:ObsidianBases render` on a note or `.base`. An accompanying optional
`:Obsidian render` bridge delegates to this plugin. Nothing changes a user's
existing mappings or enables automatic rendering when files open.

Enter follows a selected cell's structured link, otherwise opens the row's note.
Multiple links in one cell use a native selection prompt. Headings and block
fragments are retained separately from truncated labels. Other keys: Tab selects
saved views, ]b/[b page, r refreshes and q returns to source. `require("obsidian_bases").metadata(bufnr)` exposes detached cell byte ranges and
link targets. `vim.b[bufnr].document_source` maps preserved document lines back to
the source buffer for independent preview integrations. Normal buffer movement,
selection and copying remain available. Generated links are navigation metadata,
not authored backlinks. Paths opened by the viewer stay inside its captured vault. A view remains bound
to that vault; reopen after switching workspace to query another vault.

`require("obsidian_bases").parse/query` are independent of presentation and do not
load Markview, Documd or Snacks. `render(source_buf, opts)` opens the viewer.
See [Bases documentation](docs/Bases.md) for examples, exact supported operations,
resource limits, freshness behavior, performance methodology and first-version gaps.

## Development

MiniTest, StyLua, Selene, typos and EmmyLua are development-only dependencies.
Tests need an obsidian.nvim source checkout (including its runtime types), MiniTest
at `deps/mini.test` and pinned Penlight at `deps/penlight` or normal Lua paths.
Set `OBSIDIAN_NVIM_PATH` to the dependency checkout, or use the runtime fallback
`deps/obsidian.nvim`. Keep that symlink for static analysis and the independent
child-process fallback regression. `make test`, `make lint`, `make types` and
`make style` are explicit checks; no automatic Git hooks are installed. Synthetic
fixtures and build output belong outside a live vault. Benchmark output is not a
speed guarantee; queries remain synchronous and can block the editor.

Apache-2.0, with source adapted from obsidian.nvim. Penlight and LuaFileSystem are
external MIT dependencies; retain their notices if distributing their source.
