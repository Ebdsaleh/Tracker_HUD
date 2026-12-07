# Alpha stabilisation — CH327–335

**Outcome (2026-12-07):** CH327–334 accepted in defined automated scope; CH335 final native evidence GREEN at [c052115](https://github.com/Ebdsaleh/Tracker_HUD/commit/c05211574ca9582a49af7776d690abf044e8749b) (343/343). The original plan below is retained as historical approved scope. The maintainer chose a proposed v0.9.1 pre-alpha checkpoint, not an alpha release; the interactive evidence and alpha approval gate are deferred, not passed or waived. A separate polish and improve campaign will follow after the checkpoint. See [CH335 stabilisation assessment](alpha_candidate.md).

Approved 2026-12-05. v0.9.0 is the pre-alpha development boundary; runtime acceptance is checkpoint 326 (b027c9fd4914858a576846cb8b7749adb1dc6f35). The documentation-only boundary does not certify alpha readiness.

## Scope and evidence

Semantic correctness > stability/regression prevention > presentation > accessibility/usability > measured performance > release preparation. Freeze Recorder v1 and existing regression coverage. Revisit recorder scope only if a demonstrated limitation blocks meaningful diagnosis and the maintainer explicitly approves. No new adapters, major architectural migrations, LSP expansion or unrelated features. Source evidence is not execution proof.

Classify findings as verified defect (source or reproduced, distinguish these), verified limitation, suspected issue, or unimplemented capability. Classify new work as release-blocking or deferred. CH335 is the intended endpoint; do not extend automatically. No release claim without cumulative native and interactive evidence and explicit approval.

## Milestones

| Checkpoint | Focus | Exit gate |
|---|---|---|
| 327 | Native baseline, D02/D03 first | Reproduce or exclude diagnostic reliability failures; assess all 28 exposed adapter-section combinations; evidence packages and repeated persistent-session performance baseline |
| 328 | Lua/Python semantics | Expected scope/member/visibility/value, forward/backward and edit/undo parity |
| 329 | C/C++ semantics | Binding/standard/lineage and uncertainty correctness |
| 330 | ASM semantics | Register/alias/mask/stack/operand/boundary state against independent expected source semantics |
| 331 | Lifecycle | Three successful critical scenario runs; no stale targets, false navigation, focus loss or unrecoverable panel |
| 332 | Presentation | Section/Inspect markers, tree controls and diagrams agree with evidence |
| 333 | Accessibility | Plain and rich/tagged/markers; standard/learning/diagram; representative 40/52/80/120 column widths |
| 334 | Performance | Matched repeated persistent-session metrics, investigate reproducible >20% degradation; provisional p95 <50 ms cursor and <100 ms edit/jump on agreed workloads |
| 335 | Alpha candidate | Zero open release blockers, full regression/native evidence, limitations and release docs, explicit maintainer approval |

D02 (cached context and row targets retained after HUD error clear) and D03 (protected focus/cursor operations report success without checking result) are source-verified defects, native impact pending. Investigate first and repair narrowly with regression coverage before relying on diagnostic results if compromised. D01 Python current-view annotation omissions were observed at CH316. D04 expansion-state ownership and D05 lifecycle races are suspected, not established. D06 ASM boundary/Heap/Events/Warnings live coverage gap; D07 documentation drift addressed at v0.9.0 boundary, further release reconciliation at CH335.

Use existing fixtures, recorder files, actual panel output and manually specified semantic expectations. Lua exposes 3 core sections, Python 4 including Events, C/C++/ASM 7 each. Empty machine-state surfaces in C/C++ are intentional. Compare source positions and identity, not only record counts. Use downloadable launchers, simple keyboard controls and local evidence packages; review before sharing. Retain all existing 326 tests and ordinary ASM profile. Separate initial fresh-buffer analysis from warm repeated cursor movement in a persistent Neovim process, and edit/undo invalidation and jumps; report counts, median/p95 and workload/configuration. No timing guarantee from a single sample.

