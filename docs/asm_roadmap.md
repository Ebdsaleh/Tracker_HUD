# Tracker_HUD ASM Roadmap

> Historical November 2026 roadmap. Pending statements and proposed work below describe the original checkpoints, not the present backlog. CH335 native fixtures cover shared low-level pipeline/facade extraction, exact width arithmetic, alias writes/zero extension, partial masks, structured memory operands, source-symbol and provider-backed address evidence, replay/discovery caches and live technical/diagram presentation. Full ISA/flag/control-flow coverage, additional architectures, runtime state, full syscall/resource modelling, cross-terminal accessibility and large-file performance remain unestablished. See [CH335 stabilisation assessment](alpha_candidate.md) and [semantic facts](semantic_fact_contract.md).

This document records the current ASM-adapter direction and the remaining work after the hex-width visual guide work.

Baseline before this note:

- `05b137c` — `feat: keep oversized hex digits uncolored`
- `1668242` — `docs: add ASM roadmap`
- Branch: `main`
- Adapter focus: `asm` / `x86_64` / `linux_syscall` / `nasm`

## Current working areas

The current ASM work has these major systems in place:

- target directive detection for `arch`, `platform`, `syntax`, and ABI selection
- x86-64 register inventory and register-family display
- source-aware HUD sections for Scope, Registers, Events, Stack, Heap, and Warnings
- low-level inference modules for register, stack, boundary, heap, warning, and control-flow facts
- syscall boundary reads and non-returning syscall reporting
- stack push/pop/call/ret value flow and relative stack-depth tracking
- branch and loop event declarations for common x86-64 control-flow instructions
- plugin-wide hex-width color guides for 8-bit, 16-bit, 32-bit, 64-bit, and optional 128-bit ranges
- manual ASM validation samples under `samples/asm/x86_64/`

## Main remaining work

### 1. Grow the validation suite

The most important near-term work is repeatable validation. The plugin now has a small manual ASM sample, but more fixtures should be added as the adapter grows.

Priority cases:

- directives load `arch=x86-64`, `platform=linux`, `syntax=nasm`, `abi=linux_syscall`
- `mov rax, 60` then `syscall` resolves syscall number before `rax` is overwritten
- `exit` / `exit_group` are shown as non-returning boundaries
- `push` then `pop` transfers known values through the stack
- bare `pop` warns about unknown stack values
- `call` records a synthetic return address
- `ret` reads the return address and warns when unknown
- `cmp` then `je` resolves condition flags
- bare `je` warns about unknown condition flags
- hex width colors preserve the low-byte anchor and leave overflow uncolored
- memory operands explain base/index/scale/displacement roles
- stack-frame patterns explain prologue/epilogue behavior

### 2. Split `context_engine.lua`

`context_engine.lua` is now too large. The architecture is already moving toward separate low-level inferencers, so the next structural improvement is to split the engine into focused modules while keeping the public API stable.

Suggested module boundaries:

- target and adapter resolution
- source/cursor lookup glue
- instruction collection
- operand-role extraction
- register-effect application
- low-level inference coordination
- section payload assembly

This should be done as a refactor-only tranche with no intended HUD behavior changes.

### 3. Improve operand modeling

The ASM adapter should get stronger at explaining what the cursor is touching.

Important cases:

- immediate values vs symbols vs labels
- memory operands as containers
- base/index/scale/displacement roles inside memory operands
- RIP-relative addressing
- stack-relative addressing like `[rsp + 8]` and `[rbp - 16]`
- operand-size prefixes and explicit memory sizes

The user-facing goal is that `mov rax, [rbp + rax*4 - 8]` can explain both the focused token and the containing memory operand.

### 4. Tighten register and flag inference

Registers are mostly present, but state inference can keep improving.

Remaining work:

- partial-register write behavior and dependency notes
- zero-extension behavior for 32-bit writes into 64-bit registers
- better flag-producing instruction summaries
- better flag-consuming instruction summaries
- carry/borrow/overflow wording for branch conditions
- clearer caller-saved / callee-saved / syscall-not-preserved wording

### 5. Expand stack and ABI facts

The stack model now has a good foundation, but it can become more useful for real code.

Remaining work:

- x86-64 Linux calling-convention argument registers
- function prologue and epilogue recognition
- frame-pointer setup and teardown explanations
- red-zone notes for System V AMD64
- stack alignment warnings around calls
- better handling of `enter`, `leave`, `pushfq`, `popfq`, and interrupt-like control transfers

### 6. Expand boundary and syscall coverage

Boundary inference is useful already, but syscall coverage should become more complete over time.

Remaining work:

- broader syscall table coverage
- argument names and value sources for more syscalls
- return-value meaning, including negative errno ranges
- memory/resource effects for allocation, file descriptors, buffers, and process termination
- warnings for missing required syscall arguments when values are unknown

### 7. Improve warning policy and wording

Warnings should stay accessibility-first and should not become noisy.

Remaining work:

- warning severities and categories that match the visual-language spec
- de-duplication of repeated warnings
- clearer subject highlighting for the exact value/register/operand at risk
- wording that explains what is unknown without implying the code is wrong

### 8. Performance and rendering polish

As the plugin grows, the HUD should remain responsive.

Remaining work:

- throttle expensive refreshes
- cache per-buffer source scans where safe
- keep source-buffer hex highlighting bounded by configurable line limits
- avoid duplicated extmarks when buffers refresh often
- keep plain/marker/tag/rich visual modes consistent

## Suggested next tranche

The safest next implementation tranche is:

1. Use the manual validation sample after each adapter change.
2. Add more focused samples for memory operands and stack frames.
3. Split `context_engine.lua` once the validation samples give us a safety net.

This keeps the project moving without risking another hidden loader breakage.


## 2026-11-13 status update

The memory-operand foundation has moved substantially beyond the original
roadmap note.

Accepted on ERIDU:

- structured base/index/scale/displacement modeling;
- explicit A32/A64 address-size semantics;
- source-symbol identity with forward-label handling;
- machine-address provider evidence;
- explicit REL target evaluation;
- RIP-relative next-instruction evaluation;
- A32 RIP-relative truncation after exact arithmetic;
- RIP-relative symbol + addend target composition;
- Registers Inspect presentation of proven target certainty without implying
  runtime execution;
- provider-aware Inspect source-index invalidation.

The remaining roadmap priority is therefore no longer "add RIP-relative
addressing" as a missing operand-model feature. That foundation is accepted.

The next structural priority is the existing item **Split
`context_engine.lua`**. Start with mechanical, behavior-preserving
extractions backed by the parser and low-level regression suite.

First split tranche now on main, pending ERIDU acceptance:

~~~
lua/tracker_hud/low_level/memory_source_evidence.lua
tests/memory_source_evidence_smoke.lua
~~~

It extracts source-symbol / machine-address / flattened certainty metadata
plumbing from `context_engine.lua` without changing public APIs or intended
HUD behavior.

Do not combine this refactor with new instruction semantics. Keep each split
small enough that the already-green memory, register-focus and Inspect gates
can identify the exact ownership move that caused any regression.
