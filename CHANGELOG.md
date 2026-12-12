# Tracker_HUD changelog

This changelog describes source milestones and their documented status. Version names do not by themselves mean a public release or an independently re-executed build. See the [README](README.md) and [v0.9.2 bounded internal-alpha notes](docs/v0.9.2_internal_alpha.md).

## v0.9.2 — bounded internal alpha (documentation prepared; tag not yet created)

- **Status:** intended annotated tag `v0.9.2`, to be created only by the maintainer after reviewing the documentation-only successor. Accepted **audited code** is `2b4dd84a6b8cc606e4cfaf769332bcba494b5af1`; the future tag must point to the documentation successor, not be retroactively applied to the audited code commit. **No public release is implied.**
- The bounded internal-alpha candidate retains five adapters (`lua`, `python`, `c`, `cpp`, ASM/x86-64), the Tree-sitter-first adapter contract, source scopes/members, cursor-grounded Inspect, source-only event/memory observations, semantic visual modes and optional text diagrams. Coverage differs by language; exposure of Registers, Stack or Heap does not imply machine-state analysis.
- Python Data Models/Events correct the statement-position Tree-sitter grammar-shape omission in an audited two-grammar scope. Synthetic real-parser tests reproduce the historical omission, then verify corrected Events, source ownership and live/Recorder parity on both grammar revisions. Broader grammar behavior is not certified.
- Windows cumulative test reporting now uses visibly named per-run results under `%USERPROFILE%\Desktop\TrackerHUD_Test_Results`. It creates/checks the directory before the workload, separately reports computation and publication, verifies copy/readback, retains failure diagnostics, and refuses existing destinations rather than overwriting earlier results. These guarantees are for **trusted, single-writer, serial local paths**, not atomic multiwriter or crash-durable archives.
- The existing, opt-in **Analysis Recorder v1** remains bounded to explicit current-cursor or inclusive line/native-word ranges with trusted local exclusive publication, cooperative cancellation and optional text projection. No automatic collection or upload.
- The accepted candidate passed **351/351 distinct native Windows/Neovim test registrations** with matching clean working/installed source identities and a successfully published visible Desktop transcript. Independent portable checks exercised **347/347** registrations under each of two audited Python grammar revisions (694 executions, not 694 distinct tests). Windows batch fixtures were reviewed against native evidence, not independently run on Linux; a numeric outer process exit was not separately captured.
- **Remaining boundary:** physical keyboard/screen, font/contrast and broader accessibility verification is deferred (THUD-QA-004). Untrusted parser/runtimepath code, arbitrary file-system paths, concurrent publishers, interruption/crash durability, comprehensive language semantics and all interactive environments are outside the supported claim. No universal performance or minimum-Neovim-version guarantee is asserted.

## v0.9.1 — frozen pre-alpha checkpoint (historical tag)

- Existing annotated `v0.9.1` tag targets commit `2aa7915916ff23e925b23ed2b6e265feeac7dc32` and must not be moved.
- CH335 native milestone originally passed 343/343 at `c05211574ca9582a49af7776d690abf044e8749b`; its historical measurements and subsequent post-tag audit/remediation evidence have different source and validation dates.
- Source-based C/C++ sites are observations, not runtime ownership or leak detection. The version was a **pre-alpha checkpoint**, not the later accepted bounded internal trial.

## Earlier milestone references (historical)

- **v0.9.0:** earlier pre-alpha boundary; retained unchanged.
- **v0.8.0:** visual-language and accessibility-mode foundation, building on the panel, Inspect and Lua/ASM work described in the README.
- Detailed earlier checkpoint chronology is preserved in [CH327–335 stabilisation](docs/alpha_stabilisation.md), [CH335 historical assessment](docs/alpha_candidate.md) and the dated [audit notes](AUDIT_NOTES.md). Those documents retain their original evidence scopes rather than being rewritten as current audit findings.

**Release control:** Internal-alpha acceptance is not permission to create a GitHub Release, move an existing tag, publish a general release, or expand Recorder/accessibility guarantees.
