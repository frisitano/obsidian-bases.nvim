# Bases design

These editable docu.md figures describe the supported runtime ownership, query
pipeline and source-aware reading view. The exported PNGs provide the GitHub
preview; the SVGs retain scalable labels and edges.

## Runtime ownership

Bases connects the configured cache and tabular adapter to a Neovim reading view.
Markview supplies optional Markdown-table styling.

[PNG](../images/bases-dependencies.png) · [SVG](../images/bases-dependencies.svg)

```plantuml
@startuml
top to bottom direction
skinparam ComponentBackgroundColor #eef2fb
skinparam ComponentBorderColor #5b6b8c
skinparam ComponentFontColor #1f2937
skinparam ArrowColor #5b6b8c
skinparam ArrowFontColor #1f2937
component "Neovim + LuaJIT\nBuffers, mappings, extmarks\nLua 5.1 module paths" as nvim
component "obsidian-bases.nvim\nView plan + interpreted expressions\nDetached results + reading-view routing" as bases
component "obsidian.nvim\nYAML / note cache / generation\nWatchers + note/link navigation" as obsidian
component "Penlight pl.data\nTabular row adapter\nTrusted filter closures" as penlight
component "Markview (optional)\nMarkdown table styling" as markview
nvim --> bases : load module / render command
bases --> obsidian : cache reads + native APIs
bases --> penlight : adapt and filter cached rows
bases --> markview : style reading-buffer tables
@enduml
```

## Query pipeline

The planner selects and validates a view. Cached records enter a trusted
Penlight adapter, with filter/formula evaluation owned by the AST interpreter.
The returned values and summaries are detached projections.

[PNG](../images/bases-query-pipeline.png) · [SVG](../images/bases-query-pipeline.svg)

```plantuml
@startuml
top to bottom direction
skinparam ComponentBackgroundColor #eef2fb
skinparam ComponentBorderColor #5b6b8c
skinparam ComponentFontColor #1f2937
skinparam ArrowColor #5b6b8c
skinparam ArrowFontColor #1f2937
component "Definition\n.base / Base fence / saved view\nSource properties as this" as definition
component "Parse + plan\nYAML / view validation\nExpression ASTs + function allowlist" as plan
component "Cache snapshot\nReady note records + generation\nBorrowed path/record references" as cache
component "Filter + project\nPenlight adapter + AST evaluation\nPer-row formulas / typed values" as evaluate
component "Order + aggregate\nGroup order / row sort / limit\nDetached columns / groups / summaries" as result
component "Reading buffer\nPaged real lines + source mappings\nPlain extmarks or Markview tables" as render
definition --> plan : parse YAML or accept parsed definition
plan --> evaluate : selected view / compiled filter closures
cache --> evaluate : ready generation
evaluate --> result : filtered projections / sort and group keys
result --> render : query result / generation check
@enduml
```

## Reading-view lifecycle

The original buffer owns authored content. The scratch buffer owns presentation
and source/link mappings for the current visit. Automatic restoration follows the
configured `auto_render` mode.

[PNG](../images/bases-reading-view.png) · [SVG](../images/bases-reading-view.svg)

```plantuml
@startuml
top to bottom direction
skinparam StateBackgroundColor #eef2fb
skinparam StateBorderColor #5b6b8c
skinparam StateFontColor #1f2937
skinparam ArrowColor #5b6b8c
skinparam ArrowFontColor #1f2937
state "Source buffer\nAuthored text / unsaved edits\nOriginal note URI" as source
state "Reading buffer\nRead-only scratch / real table lines\nCaptured vault + source/link mappings" as reading
state "Selected note or link\nNative navigation from source context" as target
state "Disposed viewer\nHandlers and timers released" as disposed
[*] --> source
source --> reading : render command or verified automatic visit
reading --> source : q / edit keys via source mapping
source --> reading : auto_render: return to Normal after editing
reading --> reading : r / coalesced cache, source or definition event
reading --> target : Enter selected cell / row link
reading --> disposed : close / wipeout
@enduml
```

Page reuse checks cache generation, source changedtick and referenced-definition
content. Base references and opened row paths resolve inside the captured vault.

## Source map

| Module | Responsibility |
| --- | --- |
| [init.lua](../../lua/obsidian_bases/init.lua) | YAML/view validation, cache adaptation, query orchestration and detached results. |
| [expression.lua](../../lua/obsidian_bases/expression.lua) | Expression parsing/evaluation facade and value semantics. |
| [tokenizer.lua](../../lua/obsidian_bases/expression/tokenizer.lua) | Tokenization and input bounds. |
| [parser.lua](../../lua/obsidian_bases/expression/parser.lua) | Operator precedence and AST construction. |
| [evaluator.lua](../../lua/obsidian_bases/expression/evaluator.lua) | Bounded AST evaluation, formula memoization and locals. |
| [functions.lua](../../lua/obsidian_bases/functions.lua) | Callable allowlist and explicit typed values. |
| [summary.lua](../../lua/obsidian_bases/summary.lua) | Built-in and custom column aggregation. |
| [render.lua](../../lua/obsidian_bases/render.lua) | Real buffer rows, navigation, reference paths, refresh and cleanup. |
| [table.lua](../../lua/obsidian_bases/table.lua) | Display-cell sizing and table lines. |
| [auto.lua](../../lua/obsidian_bases/auto.lua) | Verified automatic attachment and source/reading transitions. |

Source baseline: `4b2462920900e276235ea593dda8615d17b59388`. This documentation
commit covers the restored modular implementation. Diagram review compares
module ownership, cache/read boundaries, interpreter stages and reading-view
transitions against that source. The selected dependency/host configuration and
resource budgets are documented in the [Bases guide](../Bases.md).
