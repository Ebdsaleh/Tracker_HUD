# Tracker_HUD

By [@Ebdsaleh](https://github.com/Ebdsaleh)

**Documented milestone:** **`v0.9.2` — bounded internal alpha (pre-tag documentation).** The owner has accepted audited code [`2b4dd84`](https://github.com/Ebdsaleh/Tracker_HUD/commit/2b4dd84a6b8cc606e4cfaf769332bcba494b5af1) (tree `0bc1e5156a813d5d20120e1481d64dbb4343938a`) for a restricted internal trial. The `v0.9.2` tag is **not yet created**, and this documentation-only successor has **not** been separately runtime-tested. No public release. See [v0.9.2 milestone notes](docs/v0.9.2_internal_alpha.md) and [changelog](CHANGELOG.md).  
**Historical v0.9.1 milestone:** pre-alpha stabilisation checkpoint (existing annotated tag preserved).  
**Historical milestone native-tested baseline:** [c052115](https://github.com/Ebdsaleh/Tracker_HUD/commit/c05211574ca9582a49af7776d690abf044e8749b) — CH335, 343/343 tests (Windows/Neovim)  
**Frozen milestone target:** [v0.9.1](https://github.com/Ebdsaleh/Tracker_HUD/tree/v0.9.1) → `2aa7915916ff23e925b23ed2b6e265feeac7dc32` (documentation successor, not a fresh native run).  
**Historical CH08 evidence:** [7735429](https://github.com/Ebdsaleh/Tracker_HUD/commit/7735429ac1391960b3cec2348c8af2f1da110ee3) — 349/349 Windows/Neovim tests in the ordinarily updated ecosystem, 2026-12-09 ERIDU local. [Dated audit-remediation notes](AUDIT_NOTES.md) retain their historical findings; they are **not a current findings register**.  
**Accepted bounded-alpha evidence:** 351/351 Windows/Neovim native registrations at audited code `2b4dd84`, with clean matching working/installed revisions; 347/347 independent portable registrations on **each** of two audited Python grammar revisions (694 executions, not 694 distinct tests). The original Windows CMD fixture was reviewed, not independently executed on Linux; no numeric outer process exit was separately captured. THUD-QA-006 is independently resolved within trusted serial local scope; THUD-QA-004 remains deferred.  
**Evidence boundary:** CH334 ran at [fc8b75d](https://github.com/Ebdsaleh/Tracker_HUD/commit/fc8b75d031f666a7fb56ca246118c8591f368011); CH335 ran at its documentation-only successor. [a9a6b0f](https://github.com/Ebdsaleh/Tracker_HUD/commit/a9a6b0f8aa58f20a641ef25f63025e63ed73f0c7) and subsequent documentation-only audit corrections are not new native test runs.  
**Visual-language specification:** [v0.4, updated implementation notes](docs/visual_language.md)

Tracker_HUD is an experimental Neovim plugin that provides a live, cursor-aware code-analysis HUD.

It is built around a **Tree-sitter-first, declarative-adapter architecture**:

```text
Tree-sitter
    -> tells Tracker_HUD what syntax exists

Adapter
    -> tells Tracker_HUD what that syntax means

Tracker_HUD core
    -> turns those facts into scopes, members, state trees, warnings, visual cues, and source-side inspection behavior
```

Tracker_HUD is not intended to be a normal LSP replacement. Its main goal is to act as an **accessibility-first state tracker**: it shows what the program or machine state means at the current cursor position so the user does not need to hold the whole mental model in working memory.

Tracker_HUD remains experimental. The owner has accepted the audited code at `2b4dd84` as a **bounded internal alpha**, not as a public release. Historical CH327–335 stabilisation and post-v0.9.1 audit-remediation campaigns have concluded in their documented scope. The supported display remains a docked text panel. Five built-in adapters expose different levels of source-derived evidence; an exposed section does not imply machine-state analysis.

## v0.9.2 bounded internal alpha — pre-tag highlights

- Python Data Models/Events: audited two-grammar Tree-sitter statement-shape correction, historic baseline omission reproduced in isolation, corrected candidate and source ownership GREEN, and live/API/Recorder parity within scope.
- Native cumulative report publication: unique visible `%USERPROFILE%\Desktop\TrackerHUD_Test_Results` files, directory preflight, separate computation/publication verdicts, binary readback, preserved RED diagnostics and nonzero publication failure. **One trusted serial local writer only**; not concurrent/crash-durable archival.
- Existing Recorder v1, five built-in adapters, source-grounded Inspect and visual modes are retained. Physical input/font/contrast accessibility verification (THUD-QA-004) remains deferred.
- Evidence: 351/351 Windows cumulative registrations at **audited runtime code** `2b4dd84`, independently 347/347 portable registrations under each of two pinned Python grammars. A documentation-only successor is **not** a new native run. See [full v0.9.2 scope](docs/v0.9.2_internal_alpha.md) and [changelog](CHANGELOG.md).

## What's new since v0.8.0

- Shared architecture profiles, exact integer/width semantics, alias-aware register state, partial-known masks, source-memory operands and pre-instruction register evidence for ASM/x86-64.
- Parser-backed Lua, Python, C and C++ scope/member discovery, including supported ownership, lifetime, shadowing and target-standard rules.
- C/C++ source-observed allocation/release relationships in Heap and Events; optional informational source-evidence review notices. No proof of runtime allocation, ownership, liveness or leaks.
- Reversible standard, learning and ASCII register-diagram text presentations, independent of visual colour/tag mode and Inspect.
- Shared discovery/replay caches and opt-in profiling; fixture-specific regression measurements, not a universal latency guarantee.
- Explicit bounded Analysis Recorder v1: single-cursor JSON and inclusive line/native word range JSON, optional section-model text, exclusive file creation and cooperative cancellation.

**Historical milestone validation:** CH335 passed 343/343 unique tests on Windows/Neovim, an independent reliability frontier, an 840-refresh diagnostic workload across five adapters and the ordinary nine-refresh ASM profile. The CH334 handoff reports two matched 840-refresh diagnostic runs on the same production code; the original independent log was checked directly, while the original cumulative/profile logs were unavailable for this audit. The CH335 cumulative suite itself includes 30 integrated Recorder cases (174 paired samples). The CH326 handoff reported physical Ctrl+C cancellation in a separate configured Windows C fixture; the original interactive capture files are not independently verified in this documentation audit. Headless panel evidence and timings do not certify all interactive behaviours, physical accessibility or every language construct. See the [candidate assessment](docs/alpha_candidate.md) for the measured scope, limitations and deferred alpha gate.

**Current direction:** maintain the bounded internal-alpha acceptance and prepare only the v0.9.2 documentation snapshot for owner tagging. Preserve historical `v0.9.1`, Recorder v1 and independent audit boundaries. Trusted Neovim/Lazy dependencies evolve normally and actual selected parser provenance must be recorded. No public release or new feature expansion is authorised. See [trusted profile](docs/trusted_profile.md), [historical stabilisation plan](docs/alpha_stabilisation.md), [recorder contract](docs/analysis_recorder_v1.md), [semantic facts](docs/semantic_fact_contract.md) and [visual language](docs/visual_language.md).

---

## Design goals

Tracker_HUD is designed to answer questions like:

```text
Where am I?
What token/operand/scope am I touching?
What role does it play?
What state exists because of code up to this cursor position?
What changed?
What is unresolved?
What warnings need attention?
```

The project deliberately favors:

- cursor-truth over line guessing
- state-truth over generic syntax help
- declarative adapter specs over hardcoded language behavior
- reusable section/model/tree infrastructure
- semantic visual language over random coloring
- low-color and monochrome survivability
- accessibility through stable, repeated terminology

---

## Retained v0.8.0 feature foundation

`v0.8.0` is the visual-language and accessibility-mode release. It keeps the existing panel, adapter, Inspect Mode, Lua, and ASM/x86-64 work from `v0.7.7`, then adds the first complete visual-language baseline for semantic rendering and low-color/plain terminals.

### User-facing HUD and controls

- Docked panel display as the supported display path
- Left, right, top, and bottom panel positions
- Launch-time automatic panel sizing
- Runtime panel resizing with `:<prefix>Size`
- Runtime panel repositioning with `:<prefix>Pos`
- Mutable command namespace through `namespace.prefix`
- Default `Hud` command family: `:HudSize`, `:HudPos`, and `:HudVisualMode`
- Interactive expandable/collapsible HUD trees
- `<CR>` and double-click panel-row toggling
- HUD statusline showing the active Inspect Mode
- Source focus restoration so the HUD panel does not steal editing focus
- HUD panel cleanup when the tracked source window closes

### Inspect Mode and source-side workflow

- Configurable Inspect Mode cycling with `<leader><leader>`
- Configurable source-side Inspect action with `<leader>t`
- Symmetric Inspect toggling: the same action can reveal/expand or collapse a target
- Tree-aware expand-all and collapse-all for supported Inspect modes
- Scope Members source inspection that is column-aware
- Registers inspection that is occurrence-aware
- Register occurrence state updates proactively as the source cursor moves
- Operand separator/gap behavior that preserves the last reached semantic occurrence until the next operand begins
- Lazy per-line source-index caching for occurrence-aware low-level inspection

### Visual-language and accessibility system

- Central `visual_language.lua` semantic table module
- Runtime visual modes: `auto`, `rich`, `tagged`, `markers`, and `plain`
- Public visual-mode command: `:<prefix>VisualMode auto|rich|tagged|markers|plain`
- Semantic categories for metadata keys, ordinary values, origins, operand roles, registers, memory, immediates, symbols, instructions, warnings, warning subjects, rules, boundaries, resolved states, and unresolved states
- Semantic tags such as `[REG]`, `[SRC]`, `[DST]`, `[WARN]`, `[BOUNDARY]`, `[RULE]`, and `[FAIL]`
- Compact marker vocabulary for narrow or low-color displays
- Deterministic semantic precedence rules for highlight/span resolution
- Role-value styling separation so `role: source` and `source: instruction` are not treated as the same meaning
- Shared semantic detail rendering through `section_tree.lua` and `lookup_tree.lua`
- Highlight colors defined as data and consumed by `highlights.lua`
- Renderer-agnostic visual-language design for future text, ASCII, and graphical HUDs

### Plain mode / monochrome-friendly behavior

- Plain mode for colorless terminals, unreliable ANSI environments, monochrome displays, PuTTY/OpenBSD-style setups, and users who want non-color semantic output
- Bright white HUD text in plain mode
- No semantic colors in plain mode
- No inactive text dimming in plain mode
- No tags or markers in plain mode by default
- Active root-section title underline in plain mode
- Targeted neutral shadow/background emphasis for explicit active/affected low-level rows
- Container/category rows are not shadowed merely because they contain an affected child
- Registers, Events, Stack, Heap, and Warnings share the same targeted active/affected shadow behavior
- Scope and Scope Members are intentionally left quieter for now to avoid noisy structural highlighting

### Lua adapter features

- Tree-sitter-first Lua adapter declarations
- Function and anonymous-function recognition
- Lexical and structural scopes
- Branch alternatives for `if`, `elseif`, and `else`
- Local declarations
- Function parameters
- Assignments
- Table fields
- Return values
- Scalar values including strings, numbers, booleans, and nil
- Function/call values
- Structural table values
- Identifier return-value resolution through visible Scope Members where possible

### ASM / x86-64 features

- Strict source target directives such as `; arch=x86-64;`
- NASM/GAS/MASM-aware directive comment prefixes
- x86-64 target metadata for architecture, platform, ABI, syntax, and mode
- ASM label range scopes and ASM scope members
- Canonical x86-64 register families and aliases
- Register presentation groups for General, Pointers, Flags, and Vector registers
- Categorized mnemonic-indexed register effects
- Categorized mnemonic-indexed instruction Events
- Categorized mnemonic-indexed Stack effects
- Categorized mnemonic-indexed syscall boundary effects
- Heap facts derived from heap-category boundary effects
- Conservative state/syntax Warnings
- Occurrence-aware Register Inspect behavior
- Operation-effect inspection from mnemonics
- Operand role inspection for source and destination operands
- Immediate/source value inspection, including `selected source`, `source role`, and `value flow`
- Static state tracking up to the cursor without pretending to emulate the CPU

### Architecture and documentation

- Tree-sitter-first Adapter Contract v1 for bundled adapters
- Adapter-driven section descriptors and presentation/Inspect order
- Shared Section / Model / Tree infrastructure
- Reusable lookup-style section templates for low-level state sections
- Generic per-buffer source-index infrastructure
- `line_summary` configuration for cursor-state-first leading/trailing whitespace behavior
- Root README updated for `v0.8.0`
- Visual-language documentation finalized as the current v0.4 baseline under `docs/visual_language.md`

---

## Features

This section describes the retained core feature foundation. The current adapter capability table and milestone additions above supersede older scope descriptions.

### Core HUD

- Tree-sitter-powered cursor context tracking
- Docked panel display
- Panel positions: `left`, `right`, `top`, and `bottom`
- Launch-time automatic panel sizing
- Runtime panel resizing and repositioning
- Panel focus restoration so Tracker_HUD does not steal source focus
- HUD panel closes with the tracked source window
- Interactive expandable/collapsible HUD trees
- `<CR>` panel-row toggling
- Double-click panel-row toggling
- Stable current-line, current-scope, and depth status information
- Adapter-driven section layout and Inspect Mode order
- Shared presentation/model/tree infrastructure for reusable section families
- Shared semantic detail rendering through the section-tree/lookup-tree path
- Semantic highlight spans resolved at the final HUD render boundary
- Renderer-agnostic visual-language tables for future text/ASCII/graphical modes

### Source-side Inspect workflow

- Active Inspect Mode shown in the HUD statusline
- Configurable Inspect Mode cycling
- Configurable source-side Inspect action
- Symmetric Inspect toggling: if `<leader>t` can expand/reveal a target, the same action can collapse it
- Tree-aware expand-all / collapse-all for supported Inspect modes
- Column-aware Scope Members inspection
- Occurrence-aware Registers inspection
- Registers semantic state updates proactively as the source cursor moves
- Register expansion/collapse state is independent from current occurrence semantics
- Mnemonic inspection represents **operation effects**
- Operand inspection represents the exact **operand occurrence and role**
- Operand separators/gaps preserve the most recently reached semantic occurrence until the next real operand begins
- Lazy source-index caching for occurrence-aware Registers inspection

### Visual language

- Central `visual_language.lua` semantic tables
- Runtime visual modes: `auto`, `rich`, `tagged`, `markers`, and `plain`
- Mutable command-prefix support through `namespace.prefix`, so the default `:HudVisualMode` can become `:<prefix>VisualMode`
- Semantic categories for roles, registers, memory, immediates, symbols, warnings, boundaries, rules, resolved/unresolved values, metadata, and origins
- Deterministic semantic precedence support
- Role-value styling distinguishes `role: source` from provenance such as `source: instruction`
- Low-color and monochrome fallback design through tags, compact markers, stable labels, and plain-mode structural emphasis
- Plain mode for colorless/unreliable terminals: bright text, no semantic colors, no inactive dimming, active root-section underline, and targeted neutral shadows on explicit active/affected rows
- Width-aware formatting concepts: full, condensed, marker, and plain modes
- Text equivalents for future arrows, such as `value flow: 60 -> rax`
- Highlight colors defined as data, consumed by `highlights.lua`
- Relevance concepts for focused/current/contextual/historical rendering

### Lua adapter

- Functions and anonymous function definitions
- Lexical and structural scopes
- `if` / `elseif` / `else` branch alternatives
- Local declarations
- Function parameters
- Assignments
- Table fields
- Return values
- Scalar values
- Function/call values
- Structural table values
- Identifier return-value resolution through visible Scope Members where possible
- Tree-sitter-first adapter declarations using exact syntax plus Tracker_HUD semantics

### ASM / x86-64 adapter

- Strict source target directives such as `; arch=x86-64;`
- NASM/GAS/MASM-aware directive comment prefixes
- Label range scopes
- ASM scope members such as labels and globals
- Canonical x86-64 register families and aliases
- General, pointer, flags, and vector register presentation groups
- Categorized mnemonic-indexed register effects
- Categorized mnemonic-indexed instruction Events
- Categorized mnemonic-indexed Stack effects
- Categorized mnemonic-indexed syscall boundary effects
- Heap facts derived from heap-category boundary effects
- Conservative state/syntax warnings
- Occurrence-aware Register Inspect behavior
- Operation-effect inspection directly from mnemonic semantics
- Static state tracking up to the cursor without emulating the CPU
- Source/destination role feedback for operands
- Source value metadata such as `selected source`, `source role`, and `value flow`

---

## Requirements

- Neovim with Lua and compatible Tree-sitter APIs (native validation on Neovim 0.12.2 / Windows; a minimum supported version has not yet been certified)
- [`nvim-treesitter`](https://github.com/nvim-treesitter/nvim-treesitter)
- A Tree-sitter parser for each language you want Tracker_HUD to inspect
- A Tracker_HUD adapter for full language-aware context

A Tree-sitter parser and a Tracker_HUD adapter serve different purposes:

```text
Tree-sitter parser
    -> syntax structure

Tracker_HUD adapter
    -> language/architecture meaning

Tracker_HUD core
    -> scopes, state, trees, warnings, visual cues, and Inspect behavior
```

If a parser exists but Tracker_HUD has no adapter for that filetype, the panel can still appear, but language-specific structural analysis will not be available.

---

## Installation

For the audited alpha validation profile, see [trusted dependency and parser provenance](docs/trusted_profile.md). The example below remains a general installation example, not a pinned evidence profile.

### lazy.nvim

```lua
{
    "Ebdsaleh/Tracker_HUD",
    dependencies = {
        "nvim-treesitter/nvim-treesitter",
    },
    config = function()
        require("tracker_hud").setup()
    end,
}
```

A panel-oriented configuration:

```lua
{
    "Ebdsaleh/Tracker_HUD",
    dependencies = {
        "nvim-treesitter/nvim-treesitter",
    },
    config = function()
        require("tracker_hud").setup({
            panel_position = "left",
            panel_size = "auto",
        })
    end,
}
```

Tracker_HUD currently supports the docked **panel** display. Older README examples that used a winbar are no longer representative of the current configuration.

---

## Important leader-key note

If you use Tracker_HUD's default keymaps, set your leader before Lazy loads plugins.

```lua
vim.g.mapleader = " "
vim.g.maplocalleader = " "

require("lazy").setup({
    -- plugins
})
```

If `mapleader` is assigned after plugin setup, mappings such as `<leader>+`, `<leader>t`, or `<leader><leader>` may be registered against a different leader than expected.

---

## Basic setup

Tracker_HUD's current default display is the docked panel:

```lua
require("tracker_hud").setup({
    panel_position = "right",
    panel_size = "auto",
})
```

The panel stays separate from the source buffer and is marked so Tree-sitter/LSP work is not accidentally run against the HUD itself.

---

## Cursor notation used in this README

Examples in this README use vertical bars to show the cursor/selected range:

```asm
mov |rax|, 60
mov rax, |60|
```

The bars are documentation only. They are not part of the source code.

This avoids overloading ASM square brackets, because real ASM brackets mean memory addressing:

```asm
mov rax, [rbx]
mov rax, [rbp + rax*4 - 8]
```

---

## HUD sections

Tracker_HUD has three mandatory core sections:

```text
Scope
Scope Members
Warnings
```

Adapters can add additional sections and define their presentation order.

For Lua, the normal section order is:

```text
Scope
Scope Members
Warnings
```

For Python, the order is Scope, Scope Members, Events, Warnings.

For ASM/x86-64, C and C++, the normal section order is:

```text
Scope
Scope Members
Registers
Events
Stack
Heap
Warnings
```

C/C++ Registers and Stack are persistent inspection surfaces, not evidence of physical registers or runtime stack frames. C/C++ Heap and Events represent supported source observations only.

The same resolved section order also drives Inspect Mode cycling, so Inspect Mode stays aligned with the active adapter rather than relying on one hardcoded global list.

### Panel interaction

| Input | Action |
|---|---|
| `<CR>` | Toggle the section/node under the HUD cursor |
| `<Tab>` | Jump to a Scope Members source location when Show All is enabled |
| Double left click | Toggle the section/control/node under the mouse |

The HUD preserves its panel cursor position during interactive updates where possible.

---

## Inspect Mode

Tracker_HUD treats the source cursor as an inspection point. The active Inspect Mode decides which HUD section interprets that source position.

Default mappings:

```text
<leader><leader>   cycle Inspect Mode
<leader>t          inspect/toggle the source target
<leader>.          expand all for the active Inspect Mode where supported
<leader>,          collapse all for the active Inspect Mode where supported
```

### Inspect is a toggle

`<leader>t` is intentionally symmetric:

```text
first Inspect
    -> reveal / expand the current target

same Inspect again
    -> collapse it
```

For occurrence-aware Registers inspection, moving to another source occurrence updates the semantic role without forcing the register row open or closed. Expansion state is a UI choice; occurrence semantics are source state.

### Register Inspect semantics

The x86-64 Registers section distinguishes three useful inspection levels.

#### 1. Mnemonic: inspect the operation's effects

```asm
|mov| rax, 60
```

Tracker_HUD derives the affected state from the existing instruction-effect specs, so this selects `rax` as the destination without needing a special hardcoded `mov` Inspect scenario.

```asm
|xor| rdi, rdi
```

The operation affects the destination `rdi` and `rflags`, so both can be selected.

```asm
|cmp| rax, rbx
```

`cmp` changes flags but not either source register, so `rflags` is the operation target.

#### 2. Operand: inspect the exact occurrence

```asm
xor |rdi|, rdi
```

The first occurrence is presented as the destination.

```asm
xor rdi, |rdi|
```

The second occurrence is presented as the source.

The underlying register fact remains the same architectural state; the occurrence role is a separate Inspect presentation overlay.

#### 3. Immediate/source value: inspect the value source

```asm
mov rax, |60|
```

The immediate `60` is the source operand. The HUD can still reveal the affected register while presenting the selected occurrence as a source:

```text
role: source
source: instruction
selected source: immediate 60
source role: source value
value flow: 60 -> rax
```

When the cursor is on the destination:

```asm
mov |rax|, 60
```

Tracker_HUD can show:

```text
role: destination
source: instruction
value source: immediate 60
value flow: 60 -> rax
```

When the cursor is past the instruction or on a later line, the carried state can become past-tense/state-oriented:

```text
role: written by mov
source: instruction
value source: immediate 60
value flow: 60 -> rax
```

#### 4. Separator/gap: preserve the most recent occurrence

For:

```asm
xor rdi, rdi
```

cursor movement behaves conceptually like:

```text
|xor| rdi, rdi
    -> operation effects

xor |rdi|, rdi
    -> destination RDI

xor rdi|,| rdi
    -> still destination RDI

xor rdi, |rdi|
    -> source RDI
```

The comma is an operand separator/delimiter. It does not create a new semantic state and it does not jump ahead to the next operand before the cursor reaches that operand.

### Proactive Register cursor state

While Inspect Mode is `Registers`, occurrence semantics stay synchronized with cursor movement even when the row is already expanded.

For example, if `rdi` is open while the cursor is on the destination occurrence and the cursor moves to the source occurrence, the open details update from `destination` to `source` without another `<leader>t` press.

This uses a cached source-index line rather than rescanning the entire x86 rule set on each column movement.

---

## Line summary behavior

Tracker_HUD is cursor-state-first.

By default, it should not pre-read an instruction just because the cursor is on leading whitespace before the instruction.

```asm
| | mov rax, 60
```

Default behavior: do not pretend the cursor is already on `mov`, `rax`, or `60`.

Trailing whitespace after an instruction can show post-instruction state because the cursor has moved past the instruction:

```asm
mov rax, 60 | |
```

This behavior is controlled by:

```lua
line_summary = {
    enabled = true,
    show_before_instruction = false,
    show_after_instruction = true,
}
```

---

## Scope Members

The `Scope Members` section displays statically discovered members described by the active language adapter.

For Lua, this currently includes:

- local declarations
- function parameters
- table fields
- assignments
- return values
- scalar values such as strings, numbers, booleans, and nil
- call values
- structural table values

By default, Scope Members is filtered to the active member-owning scope and current cursor position.

The HUD includes a control:

```text
[ ] Show All Scope Members
```

When enabled:

```text
[+] Show All Scope Members
```

all discovered Scope Members in the file are shown, and `<Tab>` on a supported row jumps the source cursor to that member's source location.

Structural values remain attached to their owning member rather than being rendered as unrelated top-level rows.

### Scope Members source inspection

With Inspect Mode set to `Scope Members`, `<leader>t` targets the member at the source cursor position. Targeting is column-aware. When the cursor is not directly inside a member/value range, Tracker_HUD can fall back to the nearest member on the current line.

Expandable members use symmetric toggle behavior: Inspect can both open and close the selected member.

`<leader>.` and `<leader>,` expand/collapse members inside the current owning scope while preserving cursor-based visibility filtering.

---

## Visual language

Tracker_HUD now has a shared visual-language layer:

```text
semantic fact
    -> semantic style key
        -> visual_language.lua category/tag/marker/priority
            -> highlights.lua public highlight group
                -> text HUD spans now
                -> ASCII/graphical renderers later
```

The visual language is data-first and renderer-agnostic. The text HUD, future ASCII HUD, and any future graphical HUD should consume the same semantic vocabulary instead of inventing unrelated visual meanings in each renderer.

See the fuller project document in:

```text
docs/visual_language.md
```

### Main principles

```text
Semantic identity determines meaning/color family/tag/marker.
Relevance determines intensity/emphasis/focus treatment.
Color is enhancement, not meaning.
```

Meaning should survive without color through:

- stable labels
- semantic tags
- compact markers
- indentation
- ordering
- explicit flow text such as `value flow: 60 -> rax`
- neutral focus cues such as underlines, markers, and background shadows

### Runtime visual modes

The current public visual modes are:

| Mode | Meaning |
|---|---|
| `auto` | Choose annotation behavior from terminal capability and panel width |
| `rich` | Color-first HUD with no semantic tags or markers |
| `tagged` | Explicit semantic tags such as `[SRC]`, `[DST]`, `[REG]`, and `[FAIL]` |
| `markers` | Compact semantic markers such as `<`, `>`, `R`, `x`, `?`, and `@` |
| `plain` | Colorless/plain-text mode with neutral active-path emphasis |

The command uses the configured namespace prefix. With the default prefix, use:

```vim
:HudVisualMode auto
:HudVisualMode rich
:HudVisualMode tagged
:HudVisualMode markers
:HudVisualMode plain
```

If configured with:

```lua
namespace = {
    prefix = "MyHud",
}
```

then the same command becomes:

```vim
:MyHudVisualMode plain
```

### Plain mode

Plain mode is for monochrome terminals, colorless terminal emulators, unreliable `$TERM`/terminfo environments, or users who want the HUD to communicate without semantic color.

Current plain-mode rules:

```text
all HUD text                     -> bright white
semantic colors                  -> disabled
tags / markers                   -> disabled by visual mode
inactive dimming                 -> disabled
active root-section title        -> underlined
affected low-level rows          -> neutral background shadow
container/category rows          -> not shadowed merely because they contain an affected child
```

The neutral shadow is intentionally targeted. For example, when the cursor state affects `rax`, `rcx`, and `r11`, those register rows can receive the shadow, but container rows such as `General`, `Pointers`, `Flags`, and `Vector` should not become shadowed just because `Registers` is the active root section.

The targeted shadow behavior is currently intended for low-level state sections such as:

```text
Registers
Events
Stack
Heap
Warnings
```

`Scope` and `Scope Members` are left quieter for now because shadowing every structurally related scope/member row can become noisy.

### Important distinction: role vs source provenance

These are different meanings:

```text
role: source
source: instruction
```

`role: source` means the selected operand is acting as the source operand.

`source: instruction` means the fact came from instruction analysis.

They should not be styled as the same semantic category.

### Semantic categories

Current visual-language categories include:

| Category | Meaning |
|---|---|
| `metadata_key` | field names such as `role`, `source`, `line` |
| `value` | ordinary values without stronger identity |
| `origin` | provenance such as `instruction`, `analysis`, `declaration` |
| `source` | source operand role |
| `destination` | destination operand role |
| `affected` | affected/changed state |
| `register` | architectural register identity |
| `memory` | memory/address entity |
| `immediate` | immediate value |
| `symbol` | symbolic program entity |
| `instruction` | mnemonic / operation identity |
| `warning` | warning headline/severity |
| `warning_subject` | the thing implicated by a warning |
| `warning_rule` | rule/check identifiers |
| `boundary` | syscall/ABI/system boundary concept |
| `resolved` | safe/resolved state |
| `unresolved` | unresolved/failing state |

### Semantic tags

For low-color or explicit accessibility modes, categories can be represented with tags such as:

| Meaning | Full tag | Condensed tag |
|---|---|---|
| Warning | `[WARN]` | `[W]` |
| Warning subject | `[SUBJECT]` | `[SUBJ]` |
| Failure/unresolved | `[FAIL]` | `[X]` |
| Resolved/safe | `[OK]` | `[OK]` |
| Boundary | `[BOUNDARY]` | `[BND]` |
| Rule/check | `[RULE]` | `[RUL]` |
| Source operand | `[SRC]` | `[S]` |
| Destination operand | `[DST]` | `[D]` |
| Affected state | `[AFFECTED]` | `[A]` |
| Register | `[REG]` | `[R]` |
| Memory | `[MEM]` | `[M]` |
| Immediate | `[IMM]` | `[I]` |
| Symbol | `[SYM]` | `[$]` |
| Instruction | `[INSN]` | `[IN]` |
| Metadata key | `[KEY]` | `[K]` |
| Origin | `[ORIGIN]` | `[O]` |
| Historical | `[PAST]` | `[P]` |
| Focused | `[FOCUS]` | `[F]` |
| Current | `[CURRENT]` | `[C]` |
| Contextual | `[CTX]` | `[CXT]` |

### Compact markers

Compact markers are available for narrow or monochrome output:

| Meaning | Marker |
|---|---|
| Warning | `!` |
| Warning subject | `*` |
| Unresolved/failure | `x` |
| Resolved/safe | `✓` or ASCII `ok` |
| Boundary | `@` |
| Rule/check | `?` |
| Source operand | `<` |
| Destination operand | `>` |
| Affected state | `~` |
| Register | `R` |
| Memory | `M` |
| Immediate | `#` |
| Symbol | `$` |
| Instruction | `I` |
| Metadata key | `:` |
| Origin | `^` |
| Historical | `.` |
| Focused | `|` |
| Current | `+` |
| Contextual | `-` |

### Display capability tiers

Tracker_HUD's visual-language config models display capability tiers:

```text
truecolor
256-color
16-color / ANSI
monochrome
```

Low-color environments can enable tags and markers automatically. This is intended to keep the HUD useful over plain SSH sessions, tmux, OpenBSD/ksh-style terminals, poor ANSI displays, PuTTY configurations, or color-limited setups.

### Width modes

The renderer can choose between:

```text
full
condensed
marker
plain
```

The goal is to preserve meaning without causing excessive wrapping in narrow side panels.

---

## Adapter architecture

Tracker_HUD's current **Adapter Contract v1** is Tree-sitter-first.

The central rule is:

```text
Tree-sitter says what exists syntactically
    ->
adapter says what that syntax means in this language/architecture
    ->
Tracker_HUD says how those semantics behave in the HUD
```

The core should not re-describe grammar facts that Tree-sitter and the adapter already provide.

### Tree-sitter-first construct shape

A construct declaration starts with exact Tree-sitter syntax:

```lua
["function_declaration"] = {
    syntax = {
        node_type = "function_declaration",

        fields = {
            name = "name",
            parameters = "parameters",
            body = "body",
        },

        tokens = {
            start = "function",
            args_open = "(",
            args_close = ")",
            scope_close = "end",
        },
    },

    construct = {
        kind = "function",
        language_term = "function",
        label = "Function",
    },

    scope = {
        kind = "lexical",
        affects_visibility = true,
        owns_members = true,
    },

    value = {
        kind = "function",
        language_term = "function",
        type_label = "function",
    },
}
```

The current syntax contract can describe:

- `syntax.node_type`
- exact Tree-sitter `fields`
- relevant named `children`
- grammar `tokens`
- syntax exclusions such as ancestor node types

Language/Tracker_HUD semantics remain separate from syntax through concepts such as:

```text
construct
scope
member
value
mutability
```

Mutability is orthogonal to construct identity and can describe binding, internal state, and shape independently.

### Instruction-driven semantic datasets

x86-64 instruction data uses the same Tree-sitter-first principle and is indexed directly by mnemonic:

```lua
["xor"] = {
    {
        syntax = {
            node_type = "instruction",

            fields = {
                kind = {
                    field = "kind",
                    node_type = "word",
                    text = "xor",
                },
            },
        },

        operands = {
            -- semantic operand declarations
        },

        effect = {
            -- register/stack/event/boundary semantics
        },
    },
}
```

Adapter Contract v1 validates this representation and rejects the old flat instruction-rule format for current bundled adapters.

This lets Tracker_HUD derive behavior generically. It does not need separate Inspect code for every `mov`, `xor`, `cmp`, `add`, or future instruction scenario.

### Current built-in adapter support

| Filetype | Status |
|---|---|
| `lua` | Supported: scopes, branches, locals, parameters, assignments, returns, values, and structural table members |
| `asm`, `nasm`, `gas`, `s` | Supported through the ASM adapter and x86-64 variant: labels, registers, Events, Stack, syscall boundaries, Heap routing, warnings, and source inspection |
| `python` | Structural and lexical scopes, members, comprehensions, pattern/exception bindings, annotation scopes and Events; bounded current-view annotation projection is regression-tested | 
| `c` | Structural analysis, declarations, binding/lifetime provenance and source-observed memory call sites; persistent Registers/Stack surfaces without machine-state inference |
| `cpp` | C-family features, class/namespace/member discovery, supported C++ standard-dependent semantics and source-observed new/delete sites; no compiled machine-state inference |
| other filetypes | Panel may appear, but structural adapter support is not yet implemented |

---

## Source directives

Tracker_HUD supports strict source directives for adapter-owned target metadata.

The plugin owns the directive grammar; the adapter owns the directive vocabulary and accepted values.

A directive must begin at the initial column and use this shape:

```text
<comment-prefix><one-space><directive-name><assignment-symbol><value><terminator>
```

For the current ASM adapter, the assignment symbol is `=` and the terminator is `;`.

Valid NASM-style examples:

```asm
; arch=x86-64;
; platform=linux;
; abi=linux_syscall;
; syntax=nasm;
; mode=long64;
```

GAS-style syntax directives can use `#` or `//`:

```asm
# syntax=gas;
# arch=x86-64;
# platform=linux;
```

```asm
// syntax=gas;
// arch=x86-64;
```

Current ASM syntax comment-prefix declarations are:

```text
nasm -> ;
gas  -> #, //
masm -> ;
```

**C and C++ use the same directive grammar and shared scanner**, with
`//` comment markers. For example, in a C11 source file:

```c
// arch=x86-64;
// platform=windows;
// abi=win64;
// syntax=c;
// mode=compiled;
```

In a C++17 source file:

```cpp
// arch=x86-64;
// platform=windows;
// abi=win64;
// syntax=cpp;
// mode=compiled;
// standard=cpp17;
```

C++ defaults to `cpp17` and supports `cpp98`, `cpp03`, `cpp11`, `cpp14`, `cpp17`, `cpp20`, `cpp23` and numeric/`c++` aliases. Source `standard` overrides setup `targets.standard`; C is isolated. This selects supported semantic declarations, not a compiler mode or parser version. See [target dimensions](docs/adapter_target_dimensions.md).

C/C++ directives are checked only in the first 20 source lines. The
`syntax` declaration must match the actual filetype's Tree-sitter
adapter (`c` or `cpp`): a mismatch produces a warning and cannot switch
the parser. `arch`, `platform`, `abi`, and `mode` are user-declared
target metadata, not architecture or compiler settings discovered from
the executable. They do not change compilation, ABI or runtime behaviour.
Missing C/C++ architecture/platform/ABI values remain `unknown`.

Run the no-parser acceptance test:

```bat
nvim --headless -u NONE -c "luafile tests/c_cpp_source_directives_smoke.lua"
```

Malformed directive-looking lines produce targeted diagnostics instead of being silently accepted. Tracker_HUD can report issues such as:

- indentation before the directive
- extra spaces after the comment prefix
- whitespace around `=`
- missing terminator
- invalid/unknown target values (where the adapter defines a set of known values, such as ASM)
- bootstrap comment-prefix conflicts with the resolved ASM syntax

Source directives override setup target defaults. Setup target defaults override adapter/variant defaults.

---

## ASM / x86-64

Add the architecture directive near the top of an ASM file:

```asm
; arch=x86-64;
```

A typical target declaration is:

```asm
; arch=x86-64;
; platform=linux;
; abi=linux_syscall;
; syntax=nasm;
; mode=long64;
```

### Current target metadata

The x86-64 variant currently models target fields including:

```text
architecture
platform
abi
syntax
mode
```

Current platform declarations include Linux support and declared Windows/Darwin variants. The implemented syscall boundary model currently targets Linux `linux_syscall` semantics.

### Register model

The x86-64 adapter describes canonical register families and aliases, for example:

```text
RAX
    RAX  64-bit full write
    EAX  32-bit zero-extend into RAX
    AX   16-bit partial write
    AH    8-bit high partial write
    AL    8-bit low partial write
```

The HUD groups register presentation into categories such as:

```text
General
Pointers
Flags
Vector
```

Register facts are static/effect-based. Unknown or partially known values remain explicit rather than being guessed.

---

## x86-64 register effects

Register effects are fully categorized, Tree-sitter-first, and mnemonic-indexed. The active aggregator does not consume the old flat legacy rule tables.

Current category tree:

```text
register_effects/
    contract.lua
    init.lua
    registry.lua

    integer/
        arithmetic.lua
        multiply_divide.lua
        compare_test.lua
        bitwise.lua
        shifts_rotates.lua
        bit_manipulation.lua
        data_movement.lua
        conditional.lua
        atomic.lua

    string/
        movement.lua
        compare_scan.lua
        io.lua
        repeat_prefix.lua

    control/
        branches.lua
        calls_returns.lua
        loops.lua
        system_calls.lua
        interrupts.lua

    stack/
        push_pop.lua
        frames.lua

    flags/
        direct.lua

    processor/
        io.lua
        identification.lua
        descriptor_segment.lua
        control_state.lua
        protection_state.lua
        timing_random.lua
        profiling.lua
        transactional.lua
        virtualization.lua

    vector/
        movement.lua
        integer_arithmetic.lua
        floating_arithmetic.lua
        logical.lua
        compare.lua
        convert.lua
        shuffle_permute.lua
        broadcast_insert_extract.lua

    mask/
        movement.lua
        arithmetic.lua
        logical.lua
        shifts.lua
        compare.lua

    x87/
        data_movement.lua
        arithmetic.lua
        compare.lua
        control_state.lua

    amx/
        configuration.lua
        movement.lua
        compute.lua

    crypto/
        aes.lua
        sha.lua
        carryless_gfni.lua
        key_locker.lua
        sm3_sm4.lua

    legacy/
        bcd_ascii.lua
        segment.lua
        compatibility.lua
```

Categorization follows instruction meaning rather than whichever register happens to be affected. For example, direct flag-manipulation instructions live under `flags`, while arithmetic instructions that also update `rflags` remain with their arithmetic family.

---

## x86-64 Events

`Events` represents meaningful instruction/runtime/processor actions that should not be modeled as fake register writes simply to make them visible.

The instruction-event dataset is Tree-sitter-first and mnemonic-indexed:

```text
instruction_events/
    memory/
        ordering.lua
        cache_control.lua
        prefetch.lua
        tlb.lua

    processor/
        identification.lua
        serialization.lua
        timing.lua
        entropy.lua
        wait_hint.lua
        descriptor_state.lua
        descriptor_segment.lua
        extended_state.lua
        floating_state.lua
        protection_state.lua
        profiling.lua
        control_state.lua
        segment_state.lua
        io.lua
        timing_random.lua
        transactional.lua
        virtualization.lua

    control/
        branches.lua
        calls_returns.lua
        loops.lua
        interrupts.lua
        exceptions.lua
        system_calls.lua
        transactional.lua

    security/
        sgx.lua
        tdx.lua
        cet.lua
        mpx.lua
        key_locker.lua
        trusted_execution.lua
        platform_security.lua
        user_interrupts.lua
        hardware_crypto.lua

    virtualization/
        vmx.lua
        svm.lua
```

This separation allows operations such as prefetch, profiling, security, virtualization, and processor-state events to appear in the HUD without pretending that they wrote `rip` or another unrelated register.

---

## x86-64 Stack

Stack instruction semantics are also categorized and mnemonic-indexed:

```text
stack_effects/
    data.lua
    allocation.lua
    control.lua
    frames.lua
    init.lua
```

Current modeled examples include:

- `push`
- `pop`
- `sub rsp, immediate`
- `add rsp, immediate`
- `call`
- `ret`
- `leave`

The Stack HUD remains a static semantic model rather than a runtime stack debugger.

---

## Boundaries, Heap, and syscalls

Boundary effects model runtime/system boundaries separately from normal register effects.

The current x86-64 boundary dataset is:

```text
boundary_effects/
    init.lua
    system_calls.lua
```

For Linux `syscall`, Tracker_HUD currently describes:

```text
number register:  rax
return register:  rax
arguments:        rdi, rsi, rdx, r10, r8, r9
```

Known syscall effects currently include:

| Number | Name | Category |
|---:|---|---|
| `0` | `read` | I/O |
| `1` | `write` | I/O |
| `9` | `mmap` | Heap |
| `11` | `munmap` | Heap |
| `12` | `brk` | Heap |
| `60` | `exit` | Process |

Heap-category boundary effects are normalized into the Heap HUD. For example, `mmap` can produce a memory-region fact, while `munmap` can consume pointer/size state.

Boundary metadata also feeds conservative warning checks for missing syscall numbers, unknown syscall effects, and missing required arguments.

---

## Warnings

Warnings are derived from already-collected context facts and Tree-sitter syntax diagnostics. They are intentionally conservative.

Current low-level warnings can report conditions such as:

- a syscall number register with no known value
- an unknown syscall number
- a required syscall argument whose register value is not known
- syntax-level Tree-sitter errors
- other adapter-described state gaps

Warnings are not proof that a program is invalid. Tracker_HUD is a static code-awareness layer, not a full verifier.

---

## Source index

Tracker_HUD includes a generic per-buffer source index:

```text
buffer
    -> section
        -> line
            -> occurrences
            -> presentation targets
```

The source-index core does not know about x86, Registers, Events, Stack, Heap, or any concrete adapter section. Adapter/context-specific discovery supplies semantic occurrences; the generic compiler normalizes and caches them.

Occurrence ranges use 0-based byte columns with an end-exclusive end column.

The source index is currently used for lazy, occurrence-aware Registers inspection. A line remains cached while its source text and active adapter target signature remain current. Moving between operands on an already compiled line therefore does not require rescanning the entire semantic dataset.

---

## Section architecture

Tracker_HUD separates universal section mechanics from reusable category behavior and concrete domain semantics:

```text
generic Section
    -> category template
        -> concrete section
```

Current low-level section implementations follow a consistent model/tree split:

```text
sections/
    templates/
        lookup.lua
        lookup_model.lua
        lookup_tree.lua

    low_level/
        registers.lua
        register_model.lua
        register_tree.lua

        stack.lua
        stack_model.lua
        stack_tree.lua

        heap.lua
        heap_model.lua
        heap_tree.lua
```

Semantic detail rendering is shared through `section_tree.lua` and the lookup-tree template path so Registers, Stack, Heap, and future section families can inherit the same visual-language behavior without duplicating it in each concrete tree file.

Section identity uses stable string IDs. Adapter presentation controls visible order; navigation indexes are not semantic identity.

---

## Configuration

Representative setup (selected options; see `lua/tracker_hud/config.lua` for the complete current defaults):

```lua
require("tracker_hud").setup({
    display = "panel", -- panel is the supported display

    show_line_numbers = true,
    show_branch_context = true,
    separator = " -> ",

    -- User commands are derived from this prefix.
    -- Default examples: :HudSize, :HudPos, :HudVisualMode
    namespace = {
        prefix = "Hud",
    },

    highlights = {
        enabled = true,
    },

    presentation = { mode = "standard" },
    analysis = {
        source_evidence_review = false,
        profile = { enabled = false },
    },

    visual_language = {
        -- Runtime mode, also controlled by:
        --   :<namespace-prefix>VisualMode auto|rich|tagged|markers|plain
        mode = "auto",

        terminal_tier = "auto", -- "auto", "truecolor", "256", "16", "monochrome"

        colors = {
            enabled = "auto", -- true, false, or "auto"; plain mode disables semantic color
        },

        plain = {
            -- Plain mode is for monochrome/colorless/unreliable terminals.
            -- It keeps text bright and avoids depending on semantic color.
            emphasize_active_path = false,
            shadow_active_path = true,
            underline_active_section_title = true,
            dim_inactive = false,
        },

        tags = {
            enabled = "auto", -- true, false, or "auto"
            mode = "auto", -- "auto", "full", "condensed", "marker", "plain"
        },

        markers = {
            enabled = "auto", -- true, false, or "auto"
            ascii_safe = true,
        },

        width = {
            mode = "auto", -- "auto", "full", "condensed", "marker", "plain"
            condensed_columns = 52,
            marker_columns = 40,
        },

        low_color = {
            enforce_collision_fallbacks = true,
            underline_rule_checks = true,
            distinguish_operand_green_from_resolved_green = true,
        },

        flow = {
            enabled = true,
        },
    },

    line_summary = {
        enabled = true,
        show_before_instruction = false,
        show_after_instruction = true,
    },

    panel_position = "right",
    panel_size = "auto",

    panel_auto_width_padding = 2,
    panel_auto_height_padding = 2,

    panel_default_width = 52,
    panel_default_height = 9,

    keymaps = {
        enabled = true,
        increase_size = "<leader>+",
        decrease_size = "<leader>-",
        auto_size = "<leader><CR>",
        cycle_inspect_mode = "<leader><leader>",
        inspect_source = "<leader>t",
        expand_all_members_in_scope = "<leader>.",
        collapse_all_members_in_scope = "<leader>,",
        step = 2,
    },

    adapter_paths = {
        "tracker_hud/adapters",
    },

    targets = {
        architecture = nil,
        platform = nil,
        abi = nil,
        syntax = nil,
        mode = nil,
    },
})
```

### Target precedence

For target metadata such as ASM architecture/platform/syntax:

```text
source directive
    > setup targets
        > adapter/variant defaults
```

---

## Panel positioning

Supported positions:

```lua
panel_position = "left"
panel_position = "right"
panel_position = "top"
panel_position = "bottom"
```

For `left` and `right`, panel size means width in columns.

For `top` and `bottom`, panel size means height in rows.

---

## Panel sizing

### Automatic size

```lua
panel_size = "auto"
```

Auto sizing is calculated when the panel opens. It does not constantly resize itself while the cursor moves.

For left/right panels, automatic size is based on rendered width. For top/bottom panels, it is based on rendered height.

### Fixed size

```lua
panel_size = 52
```

For a bottom/top panel, a smaller value is normally more useful:

```lua
require("tracker_hud").setup({
    panel_position = "bottom",
    panel_size = 9,
})
```

---

## Commands

Tracker_HUD user commands are generated from the configured namespace prefix.

The default prefix is:

```lua
namespace = {
    prefix = "Hud",
}
```

The default command names and arguments are:

| Command | Purpose |
|---|---|
| `:HudSize <size\|auto>` | Resize panel |
| `:HudPos <left\|right\|top\|bottom>` | Reposition panel |
| `:HudVisualMode [auto\|rich\|tagged\|markers\|plain]` | Visual encoding |
| `:HudPresentation [standard\|learning\|diagram\|cycle]` | Text presentation |
| `:HudAdapterStatus` | Adapter readiness |
| `:HudCacheLimit [on\|off\|number]` | Inspect/change cache limit |
| `:HudProfile [show\|on\|off\|reset]` | Opt-in refresh profiling |
| `:HudCapture[!] <filename>` | Single source snapshot |
| `:[range]HudRecord[!] <lines\|w\|W> <filename>` | Bounded range session |
| `:HudRecordCancel` | Request cooperative cancellation |

Recorder examples:

```vim
:HudCapture analysis.json
:10,20HudRecord lines analysis-range.json
:10,20HudRecord! w analysis-with-text.json
:'<,'>HudRecord W selection.json
```

Use an explicit unused local filename in a trusted directory. Bang adds optional section-model text, never overwrite. The default range budget is 128 samples and 16 MiB. Ranges are inclusive lines; w/W are native motions. Output is source-derived, not an execution trace or exact terminal screenshot. Review source evidence before sharing; no automatic recording or upload. See [Recorder v1](docs/analysis_recorder_v1.md) for limits and cancellation semantics.

If the user changes the namespace prefix, the command names change with it. For example:

```lua
namespace = {
    prefix = "MyHud",
}
```

creates commands such as:

```vim
:MyHudSize
:MyHudPos
:MyHudVisualMode
```

The prefix must start with an uppercase letter and contain only letters or digits.

### `:<prefix>Size`

Set the current panel size:

```vim
:HudSize 52
```

Reset to automatic sizing:

```vim
:HudSize auto
```

### `:<prefix>Pos`

Move the current panel:

```vim
:HudPos left
:HudPos right
:HudPos top
:HudPos bottom
```

### `:<prefix>VisualMode`

Switch the current visual-language mode:

```vim
:HudVisualMode auto
:HudVisualMode rich
:HudVisualMode tagged
:HudVisualMode markers
:HudVisualMode plain
```

Calling the command with no argument reports the current visual mode and shows the accepted values.

These commands affect the current session; they do not rewrite your Neovim configuration.

---

## Keymaps

Default normal-mode mappings:

| Mapping | Action |
|---|---|
| `<leader>+` | Increase panel size |
| `<leader>-` | Decrease panel size |
| `<leader><CR>` | Recalculate automatic panel size |
| `<leader><leader>` | Cycle the active Inspect Mode |
| `<leader>t` | Inspect/toggle the source target for the active HUD section |
| `<leader>.` | Expand all entries for the active Inspect Mode where supported |
| `<leader>,` | Collapse all entries for the active Inspect Mode where supported |

`<leader>.` / `<leader>,` are scope-aware for Scope Members and tree-aware for Registers, Events, Stack, Heap, and Warnings.

The resize amount is controlled by:

```lua
keymaps = {
    step = 2,
}
```

### Disable default keymaps

```lua
require("tracker_hud").setup({
    keymaps = {
        enabled = false,
    },
})
```

---

## Example full setup

```lua
vim.g.mapleader = " "
vim.g.maplocalleader = " "

require("lazy").setup({
    -- Configure/install compatible Tree-sitter parsers separately, using the
    -- installation instructions for your chosen nvim-treesitter revision.
    { "nvim-treesitter/nvim-treesitter" },

    {
        "Ebdsaleh/Tracker_HUD",
        dependencies = {
            "nvim-treesitter/nvim-treesitter",
        },
        config = function()
            require("tracker_hud").setup({
                panel_position = "left",
                panel_size = "auto",

                show_line_numbers = true,
                show_branch_context = true,
                separator = " -> ",

                namespace = {
                    prefix = "Hud",
                },

                line_summary = {
                    enabled = true,
                    show_before_instruction = false,
                    show_after_instruction = true,
                },

                visual_language = {
                    mode = "auto",
                    terminal_tier = "auto",

                    colors = {
                        enabled = "auto",
                    },

                    plain = {
                        emphasize_active_path = false,
                        shadow_active_path = true,
                        underline_active_section_title = true,
                        dim_inactive = false,
                    },

                    tags = {
                        enabled = "auto",
                        mode = "auto",
                    },

                    markers = {
                        enabled = "auto",
                        ascii_safe = true,
                    },
                },

                targets = {
                    architecture = nil,
                    platform = nil,
                    abi = nil,
                    syntax = nil,
                    mode = nil,
                },

                keymaps = {
                    enabled = true,
                    increase_size = "<leader>+",
                    decrease_size = "<leader>-",
                    auto_size = "<leader><CR>",
                    cycle_inspect_mode = "<leader><leader>",
                    inspect_source = "<leader>t",
                    expand_all_members_in_scope = "<leader>.",
                    collapse_all_members_in_scope = "<leader>,",
                    step = 2,
                },
            })
        end,
    },
})
```

Install the Tree-sitter parsers appropriate for the files you want to inspect. This is a Tracker_HUD configuration example, not a certified parser-install recipe for every nvim-treesitter revision. The older `nvim-treesitter.configs` setup API is revision-dependent; do not assume it is available. Use `:HudAdapterStatus` in the source buffer to diagnose adapter/parser readiness.

---

## Current limitations

- **Internal-alpha scope only:** THUD-QA-004 physical terminal/input/font/contrast limitations remain deferred; headless assertions are not physical accessibility certification.
- **Trusted serial Desktop reporting only:** no atomic multiwriter filename reservation, hostile-path protection, sudden-interruption recovery or durable storage guarantee. The full-gate success message was observed, not a separately captured numeric outer OS exit.

- Source-derived analysis, not a debugger, compiler, CPU emulator, full interpreter or proof of runtime execution.
- Unknown/partial values are intentional; unsupported effects, control flow, aliasing and full ownership/lifetime analysis remain incomplete.
- C/C++ physical registers and runtime stack frames are not inferred from source alone. Heap/Events source observations do not prove allocation success, release, ownership, liveness or leak status.
- CH328 repaired bounded annotation projection in current Python Scope Members; the native fixture covers ownership, visibility, edits, panel targets and Recorder parity. Arbitrary grammar and annotation combinations are not certified.
- ASM coverage is deepest for x86-64, especially Linux boundary effects. Other declared target combinations are not equivalent capability guarantees.
- Defined native headless fixtures cover navigation, stale-context invalidation after failures, window/buffer lifecycle, tree isolation and live presentation. Exhaustive interactive and physical-screen coverage remains outstanding.
- ASCII register diagrams are implemented; broader graphical/animated rendering and stack/heap diagrams are not. Cross-terminal accessibility and minimum Neovim-version support are not certified.
- Recorder v1 uses local buffer/revision identity, bounded output and cooperative cancellation. It does not capture the exact rendered panel or prove universal cancellation responsiveness.

## Roadmap

The CH327–335 [stabilisation campaign](docs/alpha_stabilisation.md) and [dated audit-remediation notes](AUDIT_NOTES.md) are historical. The audited `2b4dd84` code is accepted for the existing **bounded internal alpha**; `v0.9.2` is a proposed documentation milestone/tag, **not yet created or released**. Recorder v1 remains frozen, and THUD-QA-004 wider physical accessibility verification remains deferred. New adapters, broader unattended/concurrent publication, major architecture work, Recorder expansion and public release require separate scope and approval. Only the maintainer may create the tag or authorise release. See [v0.9.2 scope](docs/v0.9.2_internal_alpha.md).

## Current source structure

The historical v0.8.0 source-tree outline below is retained for orientation, not an exhaustive v0.9.2 documentation inventory. Current source files and adapter contracts are authoritative:

```text
lua/tracker_hud/
├── adapters/
│   ├── asm/
│   │   ├── arch/
│   │   │   └── x86_64/
│   │   │       ├── boundary_effects/
│   │   │       │   ├── init.lua
│   │   │       │   └── system_calls.lua
│   │   │       ├── instruction_events/
│   │   │       │   ├── control/
│   │   │       │   │   ├── branches.lua
│   │   │       │   │   ├── calls_returns.lua
│   │   │       │   │   ├── exceptions.lua
│   │   │       │   │   ├── interrupts.lua
│   │   │       │   │   ├── loops.lua
│   │   │       │   │   ├── system_calls.lua
│   │   │       │   │   └── transactional.lua
│   │   │       │   ├── memory/
│   │   │       │   │   ├── cache_control.lua
│   │   │       │   │   ├── ordering.lua
│   │   │       │   │   ├── prefetch.lua
│   │   │       │   │   └── tlb.lua
│   │   │       │   ├── processor/
│   │   │       │   │   ├── control_state.lua
│   │   │       │   │   ├── descriptor_segment.lua
│   │   │       │   │   ├── descriptor_state.lua
│   │   │       │   │   ├── entropy.lua
│   │   │       │   │   ├── extended_state.lua
│   │   │       │   │   ├── floating_state.lua
│   │   │       │   │   ├── identification.lua
│   │   │       │   │   ├── io.lua
│   │   │       │   │   ├── profiling.lua
│   │   │       │   │   ├── protection_state.lua
│   │   │       │   │   ├── segment_state.lua
│   │   │       │   │   ├── serialization.lua
│   │   │       │   │   ├── timing.lua
│   │   │       │   │   ├── timing_random.lua
│   │   │       │   │   ├── transactional.lua
│   │   │       │   │   ├── virtualization.lua
│   │   │       │   │   └── wait_hint.lua
│   │   │       │   ├── security/
│   │   │       │   │   ├── cet.lua
│   │   │       │   │   ├── hardware_crypto.lua
│   │   │       │   │   ├── key_locker.lua
│   │   │       │   │   ├── mpx.lua
│   │   │       │   │   ├── platform_security.lua
│   │   │       │   │   ├── sgx.lua
│   │   │       │   │   ├── tdx.lua
│   │   │       │   │   ├── trusted_execution.lua
│   │   │       │   │   └── user_interrupts.lua
│   │   │       │   ├── virtualization/
│   │   │       │   │   ├── svm.lua
│   │   │       │   │   └── vmx.lua
│   │   │       │   └── init.lua
│   │   │       ├── register_effects/
│   │   │       │   ├── amx/
│   │   │       │   │   ├── compute.lua
│   │   │       │   │   ├── configuration.lua
│   │   │       │   │   └── movement.lua
│   │   │       │   ├── crypto/
│   │   │       │   │   ├── aes.lua
│   │   │       │   │   ├── carryless_gfni.lua
│   │   │       │   │   ├── key_locker.lua
│   │   │       │   │   ├── sha.lua
│   │   │       │   │   └── sm3_sm4.lua
│   │   │       │   ├── flags/
│   │   │       │   │   └── direct.lua
│   │   │       │   ├── integer/
│   │   │       │   │   ├── arithmetic.lua
│   │   │       │   │   ├── atomic.lua
│   │   │       │   │   ├── bit_manipulation.lua
│   │   │       │   │   ├── bitwise.lua
│   │   │       │   │   ├── compare_test.lua
│   │   │       │   │   ├── conditional.lua
│   │   │       │   │   ├── data_movement.lua
│   │   │       │   │   ├── multiply_divide.lua
│   │   │       │   │   └── shifts_rotates.lua
│   │   │       │   ├── legacy/
│   │   │       │   │   ├── bcd_ascii.lua
│   │   │       │   │   ├── compatibility.lua
│   │   │       │   │   └── segment.lua
│   │   │       │   ├── mask/
│   │   │       │   │   ├── arithmetic.lua
│   │   │       │   │   ├── compare.lua
│   │   │       │   │   ├── logical.lua
│   │   │       │   │   ├── movement.lua
│   │   │       │   │   └── shifts.lua
│   │   │       │   ├── stack/
│   │   │       │   │   ├── frames.lua
│   │   │       │   │   └── push_pop.lua
│   │   │       │   ├── string/
│   │   │       │   │   ├── compare_scan.lua
│   │   │       │   │   ├── io.lua
│   │   │       │   │   ├── movement.lua
│   │   │       │   │   └── repeat_prefix.lua
│   │   │       │   ├── vector/
│   │   │       │   │   ├── broadcast_insert_extract.lua
│   │   │       │   │   ├── compare.lua
│   │   │       │   │   ├── convert.lua
│   │   │       │   │   ├── floating_arithmetic.lua
│   │   │       │   │   ├── integer_arithmetic.lua
│   │   │       │   │   ├── logical.lua
│   │   │       │   │   ├── movement.lua
│   │   │       │   │   └── shuffle_permute.lua
│   │   │       │   ├── x87/
│   │   │       │   │   ├── arithmetic.lua
│   │   │       │   │   ├── compare.lua
│   │   │       │   │   ├── control_state.lua
│   │   │       │   │   └── data_movement.lua
│   │   │       │   ├── contract.lua
│   │   │       │   ├── init.lua
│   │   │       │   └── registry.lua
│   │   │       ├── stack_effects/
│   │   │       │   ├── allocation.lua
│   │   │       │   ├── control.lua
│   │   │       │   ├── data.lua
│   │   │       │   ├── frames.lua
│   │   │       │   └── init.lua
│   │   │       ├── adapter.lua
│   │   │       └── init.lua
│   │   ├── adapter.lua
│   │   ├── init.lua
│   │   └── instruction_utils.lua
│   ├── lua/
│   │   ├── adapter.lua
│   │   └── init.lua
│   ├── contract.lua
│   ├── loader.lua
│   ├── registry.lua
│   └── variant_utils.lua
├── constructs/
│   └── contract.lua
├── sections/
│   ├── low_level/
│   │   ├── heap.lua
│   │   ├── heap_model.lua
│   │   ├── heap_tree.lua
│   │   ├── register_model.lua
│   │   ├── register_tree.lua
│   │   ├── registers.lua
│   │   ├── stack.lua
│   │   ├── stack_model.lua
│   │   └── stack_tree.lua
│   └── templates/
│       ├── lookup.lua
│       ├── lookup_model.lua
│       └── lookup_tree.lua
├── source_index/
│   ├── compiler.lua
│   └── init.lua
├── config.lua
├── construct_utils.lua
├── context.lua
├── context_engine.lua
├── core.lua
├── directive_utils.lua
├── event_model.lua
├── event_tree.lua
├── events.lua
├── highlights.lua
├── hud.lua
├── hud_controls.lua
├── hud_inspect.lua
├── hud_nodes.lua
├── hud_relevance.lua
├── hud_sections.lua
├── hud_text.lua
├── init.lua
├── inspect_mode.lua
├── namespace.lua
├── presentation.lua
├── scope_member_model.lua
├── scope_member_tree.lua
├── scope_members.lua
├── section.lua
├── section_layout.lua
├── section_model.lua
├── section_tree.lua
├── state.lua
├── symbol_state.lua
├── target_diagnostics.lua
├── treesitter_errors.lua
├── treesitter_utils.lua
├── visual_language.lua
├── warning_tree.lua
└── warnings.lua
```

The old flat x86-64 `register_effects` and `instruction_events` compatibility modules have been removed. The active tree now contains categorized datasets consumed by current aggregators.

---

## Documentation

- [Visual language and accessibility](docs/visual_language.md)
- [Normalized semantic facts and presentations](docs/semantic_fact_contract.md)
- [Analysis Recorder v1](docs/analysis_recorder_v1.md)
- [Stabilisation plan and outcome](docs/alpha_stabilisation.md)
- [CH335 evidence and deferred alpha gate](docs/alpha_candidate.md)
- [Adapter authoring](docs/adapter_authoring.md)
- [Adapter target dimensions](docs/adapter_target_dimensions.md)
- [Cache limit](docs/cache_limit.md)
- [Performance baseline](docs/performance_baseline.md)
- [Historical ASM roadmap](docs/asm_roadmap.md)
- [C/C++ historical adapter record and current status](docs/c_cpp_adapter_status.md)
- [Historical architecture migration record](docs/architecture_profile_migration.md)
- Sample guides: [ASM](samples/asm/x86_64/README.md), [C](samples/c/README.md), [C++](samples/cpp/README.md), [Python](samples/python/README.md); [Lua fixtures](samples/lua).

## Development notes

### Adapter declarations are spec-only

The long-term adapter rule is:

```text
Adapters describe.
The context engine interprets.
HUD/renderers present.
```

Adapters should stay declarative wherever possible. Language/architecture-specific data should be written as specs, not as executable parser behavior hidden inside adapters.

### Visual-language implementation direction

The visual-language layer should continue moving toward:

```text
facts/data model
    -> semantic style/category
        -> renderer choice
```

This means semantic meaning should not be duplicated separately in Registers, Stack, Heap, Warnings, and future sections. Shared section-tree helpers should own common detail-row behavior where possible. Plain-mode active shadows should remain row-targeted: concrete affected rows and exact focused descendants can be emphasized, while ordinary category/container rows should not gain emphasis merely because they contain affected children.

---

## Version notes

### `v0.9.1` — pre-alpha stabilisation checkpoint

CH327–335 scheduled automated verification, including failure recovery, Lua/Python/C/C++/ASM semantic corrections, lifecycle and presentation checks, bounded accessibility fixtures and repeated performance observations. The historical milestone's final native run passed 343/343 tests at `c052115` on Windows/Neovim; the later documentation-only reconciliation and independent documentation review leading to this tag do not constitute a new native run. Post-tag remediation results are separate evidence, not part of the frozen milestone. The independent documentation audit queue was cleared at [1e83ff9](https://github.com/Ebdsaleh/Tracker_HUD/commit/1e83ff98a2f6f6da156298df11fe1ab825735bfb). This milestone is not an alpha release or universal accessibility/performance certification. Alpha approval and broader interactive evidence remain deferred; Recorder v1 is unchanged. The Git tag, not this README alone, identifies the published milestone.

### `v0.9.0`

Pre-alpha development baseline: checkpoint 326 runtime acceptance, five adapters, source evidence and bounded local recording, shared exact state semantics and text presentations. Documentation reconciliation only at the version boundary; no production changes from the accepted checkpoint. At this historical tag, CH327–335 had not yet been assessed.

### `v0.8.0`

`v0.8.0` finalizes the current visual-language baseline and makes the HUD much more usable in low-color, colorless, and accessibility-first workflows.

- Added the renderer-agnostic `visual_language.lua` semantic table module
- Added semantic tags, condensed tags, compact markers, display tiers, and width-mode data
- Added runtime visual modes: `auto`, `rich`, `tagged`, `markers`, and `plain`
- Added mutable-prefix `:<prefix>VisualMode` command support; the default command is `:HudVisualMode`
- Added deterministic semantic precedence support for future renderers
- Moved highlight defaults into visual-language data consumed by `highlights.lua`
- Added `hud_text.lua` semantic text composition with spans and annotation support
- Added visual-language rendering support for color, tagged, marker, and plain modes
- Added plain mode as a colorless/monochrome-friendly mode with bright text, no semantic colors, no inactive dimming, active root-section underline, and targeted neutral active/affected row shadows
- Unified plain-mode active/affected row shadow behavior across low-level sections such as Registers, Events, Stack, Heap, and Warnings while avoiding broad category/container-row highlighting
- Added value-flow details such as `value flow: 60 -> rax`
- Added `line_summary` config and cursor-state-first behavior for leading/trailing instruction whitespace
- Normalized operand-role feedback so `mov rax, |60|` reports `role: source`
- Kept `source: instruction` as provenance/origin rather than operand role
- Centralized semantic detail rendering through `section_tree.lua` / `lookup_tree.lua`
- Shared semantic detail helpers across Registers, Stack, and Heap tree implementations
- Added role-value color separation so `role: source` / `role: destination` differ from `source: instruction`
- Restored heap tracking/model files after local file replacement cleanup

### `v0.7.7`

- Made the docked panel the supported display path and aligned configuration/documentation with the panel-only default
- Added strict plugin-wide source directive parsing through `directive_utils.lua`
- Kept directive grammar core-owned while leaving directive names, accepted values, aliases, and meanings adapter-owned
- Added malformed-directive diagnostics for indentation, spacing, assignment formatting, missing terminators, invalid values, and syntax-prefix conflicts
- Added syntax-aware NASM/GAS/MASM directive comment handling
- Added target diagnostics for resolved architecture/platform/ABI/syntax/mode state
- Added Tree-sitter-first **Adapter Contract v1** as the canonical bundled-adapter validation model
- Made `contract_version = 1` mandatory for bundled adapters
- Migrated both Lua and ASM adapters to exact Tree-sitter-first syntax declarations
- Added validation for syntax node types, fields, children, tokens, exclusions, scope members, range scopes, branch alternatives, section descriptors, presentation order, and instruction-rule datasets
- Revalidated the configured ASM adapter after x86-64 variant resolution so variant-provided data must also satisfy Adapter Contract v1
- Converted all x86-64 register-effect data to categorized mnemonic-indexed Tree-sitter-first modules
- Organized register effects into integer, string, control, stack, flags, processor, vector, mask, x87, AMX, crypto, and architectural-legacy instruction families
- Converted all x86-64 instruction-event data to categorized mnemonic-indexed Tree-sitter-first modules
- Added/expanded the `Events` HUD section for memory, processor, control, security, and virtualization events
- Removed fake register-visibility effects where the instruction is more accurately represented as an Event
- Converted x86-64 Stack effects to categorized mnemonic-indexed Tree-sitter-first modules
- Converted syscall boundary effects to a categorized mnemonic-indexed boundary module
- Removed duplicated syscall metadata in favor of the calling-convention/boundary model
- Removed obsolete flat x86-64 register-effect and instruction-event compatibility modules after migration
- Added adapter-driven section descriptors and adapter-controlled section presentation/Inspect order
- Added reusable generic `Section` / `Model` / `Tree` infrastructure
- Added reusable lookup-style section templates used by low-level state sections
- Added generic per-buffer, per-section, per-line source-index infrastructure
- Kept source indexing opt-in through adapter section descriptors rather than making Scope/Scope Members depend on it
- Wired lazy source-index compilation into occurrence-aware Registers inspection
- Added mnemonic-as-operation Inspect semantics so inspecting an instruction mnemonic reveals the register state that operation affects
- Added exact operand-occurrence inspection with destination/source roles
- Made Register occurrence semantics update proactively as the source cursor moves, independently of HUD expansion state
- Preserved the most recently reached operand occurrence while the cursor crosses instruction separators/gaps, so punctuation does not jump ahead semantically
- Made source-side Inspect actions symmetric: if `<leader>t` can expand/reveal a target, the same action can collapse it
- Preserved exact occurrence identity when two source operands refer to the same architectural register
- Kept Scope Members inspection column-aware, tree-aware, and independent from the low-level source-index path
- Preserved Lua Scope Members behavior while the low-level ASM architecture and datasets were reorganized
- Updated the README with the current keymaps, Inspect semantics, Adapter Contract v1, categorized x86-64 data layout, source-index model, and full source tree

### Earlier versions

- `v0.7.6`: moved bundled adapters to directory-backed modules and removed loose adapter compatibility paths
- `v0.7.5`: split the large x86-64 register-effects table and added mnemonic-indexed lookup to reduce ASM HUD lag
- `v0.7.4`: added x86-64 architecture facts, boundary effects, initial Heap HUD section, and syscall heap routing
- `v0.7.3`: added column-aware Scope Members inspect targeting and source-side expand/collapse helpers
- `v0.7.2`: added active Inspect Mode, statusline display, configurable Inspect keymaps, and Scope Members source reveal
- `v0.7.1`: added assignment tracking and structural assignment values for Scope Members
- `v0.7.0`: migrated construct handling to normalized construct/scope/member/value specs
- `v0.6.0`: added interactive HUD sections, Scope Members, controls, and HUD tree expansion
- `v0.5.0`: made the Lua adapter spec-only and moved adapter node matching/parsing into the shared context engine
- `v0.4.x`: introduced/refined the adapter-based context architecture and declarative construct specs
- `v0.3.x`: added runtime panel position/size commands and cleaned public configuration/state handling

---

## Native Windows Perl note

Native Windows Perl LSP support is currently not a Tracker_HUD development target.

Perl may still be usable through Tree-sitter or POSIX-like environments such as WSL, MSYS2, Linux, or OpenBSD, but native Windows Perl LSP behavior has previously been unreliable because of server/runtime/piping compatibility.

---

## Author

Created by [@Ebdsaleh](https://github.com/Ebdsaleh).

---

## License

This project is licensed under the Apache License 2.0.


### Live text presentation presets

Tracker_HUD now supports a reversible, text-only introduction to
future accessibility/teaching displays:

```vim
:HudPresentation standard   " existing detailed text HUD, default
:HudPresentation learning   " brief, source-grounded register explanation
:HudPresentation diagram    " 64-bit register bytes in ASCII, when known
:HudPresentation cycle      " standard -> learning -> diagram -> standard
```

These are independent of the current Inspect section and
`:HudVisualMode` colour/tags/plain options; no new keymap is
bound by default. Unknown values appear as unknown bytes, and
physical machine values are **not** claimed to be observed at runtime.
See `docs/semantic_fact_contract.md` for precision/width limits.

The presentation regression suite passed again at CH335, including live section, technical register and diagram assertions. Comprehensive interactive presentation assessment remains outside the headless evidence; this is not a graphical/GIF renderer.

