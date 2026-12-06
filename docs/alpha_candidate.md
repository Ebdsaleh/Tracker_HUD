# CH335 — Alpha candidate assessment (pending approval)

This is an evidence and limitations statement, not a release announcement. The v0.9.0 tag remains the pre-alpha boundary at `8df41c5d3571f2ae6e544573530ace4b1e520fd0`. The proposed candidate is based on the native-tested revision [fc8b75d](https://github.com/Ebdsaleh/Tracker_HUD/commit/fc8b75d031f666a7fb56ca246118c8591f368011). No version bump, tag, release, Recorder schema or command change is authorized by this document.

## Automated acceptance to date

CH327–334 have been assessed within the defined automated fixture coverage. CH335 remains open for final evidence reconciliation and explicit maintainer approval.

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

The 343-test cumulative suite passed on the same revision in consecutive native runs. The latest independent diagnostic and cumulative diagnostic runs each exercised 840 refreshes, 15 fresh buffers, one persistent process per run, plain/standard mode, default review settings and requested panel width 52. Each covered 600 warm steps, 15 initial refreshes, 15 first forward jumps, 150 covered jumps, 30 edits and 30 reverts. Each recorded 765 scope discovery hits and 75 misses. The ordered workload identities and hit/miss sequences match. All 55 standalone work counters, 21 panel observations, 21 section records (including encoded size), 24 Recorder workload rows and six campaign context rows match the preceding accepted evidence.

## Performance — fixture-specific, milliseconds

| Adapter | Warm p95 independent / cumulative | Edit p95 independent / cumulative | Revert p95 independent / cumulative |
|---|---:|---:|---:|
| Lua | 3.356 / 2.820 | 6.787 / 13.311 | 9.120 / 9.787 |
| Python | 3.633 / 4.872 | 13.781 / 21.862 | 20.625 / 14.934 |
| C | 5.429 / 8.925 | 25.645 / 23.487 | 22.198 / 27.086 |
| C++ | 5.239 / 5.513 | 26.915 / 26.970 | 33.118 / 25.079 |
| ASM | 11.954 / 13.155 | 58.738 / 67.758 | 60.833 / 69.530 |

All observed warm p95s are below 50 ms and all edit, revert and jump p95s below 100 ms. These are provisional targets, not universal latency guarantees. Nearest-rank p95 for six edit or revert samples is the maximum; initial and first-forward classes contain only three observations per adapter.

Investigation of relative degradation: compared with the prior same-revision cumulative run, both new C++ edit p95s exceed 20% above 20.831 ms and both ASM revert p95s exceed 20% above 49.740 ms. Compared with the earlier native-green same-production revision 54f5d5a, both new C++ warm p95s exceed 20% above 4.293 ms. The C++ edit maxima divide between context (13.848/15.258 ms) and render (13.011/11.701 ms); the ASM revert maxima are context-dominated (48.666/59.502 ms context, 12.158/10.013 ms render). The standalone ASM profile reports 26.026 ms average and 49.277 ms maximum, with unchanged work counters; its slowest edit includes 28.413 ms of scope-member discovery. The diagnostic fixture deliberately changes the source revision and invalidates discovery for every edit/revert. The same-revision repeat has no code variable, and the earlier same-production revision differs only in tests. These data show timing variability and remaining cost, not a demonstrated production-code regression. Do not infer a specific root cause such as GC or OS scheduling from these logs. Retain as a deferred performance investigation, with no speculative optimisation or timing assertion in this campaign.

## Limitations and release decision

- Static, source-derived facts are bounded by supported adapter semantics and parser evidence. Unknown/partial facts stay explicit; C/C++ allocation/release observations do not prove runtime liveness, safety or leaks.
- The five built-in adapters have different evidence coverage; exposed empty sections do not imply full machine-state support.
- Automated panel text, highlight/extmark and window-state assertions are not physical-screen colour, contrast, keyboard-to-screen latency or exhaustive interactive accessibility measurements. The previously planned 40/120-column and complete presentation-mode combinations are not certified by the new live matrix.
- Native evidence is Windows/Neovim fixture-specific. A cross-platform/minimum-version guarantee, arbitrary colourschemes, large-file latency and all interactive paths are not established.
- Recorder v1 remains bounded, explicitly invoked, local and frozen. Its optional section-model text is not a capture of the live Inspect occurrence overlay or terminal screen.
- No open reproduced release-blocking failure is identified in the accepted automated fixtures. Broader interactive evidence and the maintainer's release judgement are not replaced by a passing test suite.

CH335 final review must reconcile the public documentation with the tested revision, verify the final candidate tree and native regression evidence, retain known limitations, and obtain explicit maintainer approval. No automatic release, no movement of the existing tag, and no expansion of the agreed campaign.
