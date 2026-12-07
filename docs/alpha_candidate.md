# CH335 — Pre-alpha stabilisation assessment (alpha deferred)

This is an evidence and limitations statement, not a release announcement. The v0.9.0 tag remains the pre-alpha boundary at `8df41c5d3571f2ae6e544573530ace4b1e520fd0`. Final native-tested baseline: [c052115](https://github.com/Ebdsaleh/Tracker_HUD/commit/c05211574ca9582a49af7776d690abf044e8749b), documentation-only successor to CH334 fc8b75d. The maintainer deferred alpha release on 2026-12-07 and requested preparation for a v0.9.1 pre-alpha checkpoint. No tag has yet been created; no release or Recorder schema/command change is authorized.

## Automated acceptance to date

CH327–334 are accepted within defined automated fixture coverage. CH335 final native evidence is complete; its original alpha approval gate is deferred, not passed or waived.

| Gate | Evidence and boundaries |
|---|---|
| CH327 | Reliability corrections and diagnostic coverage of 28 exposed adapter-section combinations; five adapters. |
| CH328 | Lua/Python scope, binding, visibility and source-value evidence, including edit/backward parity. |
| CH329 | C/C++ declaration, target-standard and source-memory lineage fixtures; no runtime ownership or leak proof. |
| CH330 | ASM register, alias, partial-mask, stack, operand and boundary fixtures; source-derived, not runtime execution. |
| CH331 | Source window, buffer, tree-state isolation and availability lifecycle fixtures, each with three successful trials. |
| CH332 | Live section/Inspect heading, technical register and diagram regression evidence. |
| CH333 | 60 cross-adapter and 48 technical accessibility cases, plus existing presentation tests. The observed live mode/width matrix used 32/52/78 columns (requested 32/52/80); this is not exhaustive coverage of the originally planned widths or all presentation-mode combinations. |
| CH334 | Repeated matched diagnostic workloads and standalone ASM profiling; investigation below. |

**Evidence provenance:** CH334's 343-test repeated native acceptance at `fc8b75d` is recorded in the retained CH334 handoff. The original independent `trackerHUD_frontier_334.txt` is available and was checked directly in the documentation audit; the CH334 cumulative test, console and standalone profile originals are not available in that audit, so their results and earlier comparisons are **reported historical evidence, not independently verified from the original logs**. The handoff records two 840-refresh runs, 15 fresh buffers and one persistent process each, plain/standard mode, default review settings and requested width 52; 600 warm steps, 15 initial refreshes, 15 first forward jumps, 150 covered jumps, 30 edits and 30 reverts; 765 hits and 75 misses per run. The independent raw log directly confirms those counts. The historical handoff reports matching ordered workloads and deterministic work. CH335's original logs are separately verified below.

## CH334 performance — fixture-specific, milliseconds

Independent columns were checked against the 840 original samples; cumulative columns and prior-run phase comparisons are retained from the CH334 handoff (not independently verified against the unavailable original cumulative/profile logs).

| Adapter | Warm p95 independent / cumulative | Edit p95 independent / cumulative | Revert p95 independent / cumulative |
|---|---:|---:|---:|
| Lua | 3.356 / 2.820 | 6.787 / 13.311 | 9.120 / 9.787 |
| Python | 3.633 / 4.872 | 13.781 / 21.862 | 20.625 / 14.934 |
| C | 5.429 / 8.925 | 25.645 / 23.487 | 22.198 / 27.086 |
| C++ | 5.239 / 5.513 | 26.915 / 26.970 | 33.118 / 25.079 |
| ASM | 11.954 / 13.155 | 58.738 / 67.758 | 60.833 / 69.530 |

All observed warm p95s are below 50 ms and all edit, revert and jump p95s below 100 ms. These are provisional targets, not universal latency guarantees. Nearest-rank p95 for six edit or revert samples is the maximum; initial and first-forward classes contain only three observations per adapter.

Investigation of relative degradation: compared with the prior same-revision cumulative run, both new C++ edit p95s exceed 20% above 20.831 ms and both ASM revert p95s exceed 20% above 49.740 ms. Compared with the earlier native-green same-production revision 54f5d5a, both new C++ warm p95s exceed 20% above 4.293 ms. The C++ edit maxima divide between context (13.848/15.258 ms) and render (13.011/11.701 ms); the ASM revert maxima are context-dominated (48.666/59.502 ms context, 12.158/10.013 ms render). The standalone ASM profile reports 26.026 ms average and 49.277 ms maximum, with unchanged work counters; its slowest edit includes 28.413 ms of scope-member discovery. The diagnostic fixture deliberately changes the source revision and invalidates discovery for every edit/revert. The same-revision repeat has no code variable, and the earlier same-production revision differs only in tests. These data show timing variability and remaining cost, not a demonstrated production-code regression. Do not infer a specific root cause such as GC or OS scheduling from these logs. Retain as a deferred performance investigation, with no speculative optimisation or timing assertion in this campaign.

## CH335 final native verification (2026-12-07)

At [c052115](https://github.com/Ebdsaleh/Tracker_HUD/commit/c05211574ca9582a49af7776d690abf044e8749b), the original console shows working repository and installed plugin at that revision. The original `trackerHUD_frontier_335.txt` is an exact normalized-text substring of `trackerHUD_test_results.txt`: three intentional collector failure trials, render failure invalidation, exact focus/cursor recovery and no-context/source preservation passed. The cumulative log has 343 distinct test entries and terminal GREEN 343/343. The standalone nine-refresh `trackerHUD_profile_results.txt` matches the console report. The cumulative diagnostic contains 840 unique samples, 765 hits/75 misses, and the same ordered adapter/trial/index/class/line/reason/hit/miss sequence as the retained CH334 independent log. The 55 standalone work counters, 21 panel and 21 section observations (including bytes), 24 Recorder work rows and six campaign context rows match the recorded CH334 handoff rows; panel/section rows also match the original CH334 independent diagnostic. The cumulative log contains 60 cross-adapter accessibility cases, 48 technical cases, 16 register positions and seven certainty observations. The technical and certainty JSON objects match the retained independent CH333 frontier. All 30 CH335 p95s below were recomputed from the raw rounded samples (nearest rank) and agree with the reported aggregates.

| Adapter | Initial p95 | Warm p95 | First forward p95 | Covered jump p95 | Edit p95 | Revert p95 |
|---|---:|---:|---:|---:|---:|---:|
| Lua | 19.462 | 3.205 | 1.299 | 2.557 | 10.826 | 11.587 |
| Python | 23.724 | 3.690 | 3.482 | 4.388 | 14.351 | 14.599 |
| C | 18.283 | 5.439 | 12.852 | 5.613 | 19.298 | 23.024 |
| C++ | 60.635 | 5.317 | 17.484 | 9.057 | 26.117 | 30.154 |
| ASM | 42.257 | 12.005 | 48.884 | 26.689 | 55.049 | 45.088 |

Milliseconds; per adapter counts 3/120/3/30/6/6. All warm and edit/jump/revert provisional p95 targets met again. Standalone ASM average/max 26.305/50.498 ms. Initial refresh is not warm p95. ASM edit/revert tails decreased compared with CH334 cumulative; C++ edit and warm remain elevated compared with earlier same-production observations. No specific causal speedup or root cause is established.

**Revision boundary:** CH334 `fc8b75d` → CH335 `c052115` changes only README and this assessment. The subsequent reconciliation `a9a6b0f` and audit-only documentation revisions do not constitute fresh native runs. The 343/343 evidence here is the Windows/Neovim result at `c052115`, not a GitHub CI assertion. Raw evidence is retained privately; the documentation audit did not rerun native or interactive fixtures.

## Limitations and release decision

- Static, source-derived facts are bounded by supported adapter semantics and parser evidence. Unknown/partial facts stay explicit; C/C++ allocation/release observations do not prove runtime liveness, safety or leaks.
- The five built-in adapters have different evidence coverage; exposed empty sections do not imply full machine-state support.
- Automated panel text, highlight/extmark and window-state assertions are not physical-screen colour, contrast, keyboard-to-screen latency or exhaustive interactive accessibility measurements. The previously planned 40/120-column and complete presentation-mode combinations are not certified by the new live matrix.
- Native evidence is Windows/Neovim fixture-specific. A cross-platform/minimum-version guarantee, arbitrary colourschemes, large-file latency and all interactive paths are not established.
- Recorder v1 remains bounded, explicitly invoked, local and frozen. Its optional section-model text is not a capture of the live Inspect occurrence overlay or terminal screen.
- No open reproduced release-blocking failure is identified in the accepted automated fixtures. Broader interactive evidence and the maintainer's release judgement are not replaced by a passing test suite.

The maintainer chose preparation for a v0.9.1 pre-alpha checkpoint and a subsequent separately scoped polish and improve campaign. Alpha approval and outstanding interactive evidence are deferred. Documentation-only reconciliation does not imply a fresh native execution at its new commit. No automatic release, movement of v0.9.0, or Recorder expansion.
