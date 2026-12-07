# Tracker_HUD — Audit Notes and Development-Agent Handoff

**Date:** 2026-12-07 (Australia/Brisbane)  
**Repository:** `Ebdsaleh/Tracker_HUD`  
**Target branch:** `main`  
**Audit basis:** documentation reconciliation commit `a9a6b0f8aa58f20a641ef25f63025e63ed73f0c7`  
**Current native-tested baseline (as documented):** `c05211574ca9582a49af7776d690abf044e8749b`, CH335, 343/343 tests  
**Status:** external read-only documentation review notes; instructions to development agent, **not** a validation certificate or approval to tag/release.

## Purpose and authority

The maintainer requested an accurate documentation reconciliation before considering a **v0.9.1 pre-alpha** tag, followed by a **separately scoped Polish and Improve campaign**. **Alpha release is deferred.** This file communicates review questions and requested evidence to the development agent; it does not authorise runtime changes, a release, a tag, or expanded scope.

The external reviewer inspected the 17 files changed in `a9a6b0f`, particularly the README, CH335 assessment, stabilisation plan, and performance baseline, plus the tag/ref and commit comparison. Review **does not** independently establish every implementation claim or rerun the Windows/Neovim fixtures. Confirm against source, tests and native evidence before closing an item.

## Confirmed reference facts (at review)

- Commit `a9a6b0f` is one commit after `c052115` and changes **documentation and sample README files only**, not runtime or test sources (based on GitHub commit comparison).
- `refs/tags/v0.9.0` points to `8df41c5d3571f2ae6e544573530ace4b1e520fd0`; `refs/tags/v0.9.1` was **not found** when checked.
- The README and `docs/alpha_candidate.md` record CH335 native evidence at `c052115`: **343/343** passing tests, independent reliability/diagnostic checks and a nine-refresh ASM profile. These are *reported past results*, **not a fresh run at `a9a6b0f`**.
- The CH335 assessment explicitly defers the alpha approval gate and some manual/interactive accessibility evidence. No broad physical-screen, cross-platform, minimum-version, all-language, or universal performance certification is supported by the cited fixtures.
- Recorder v1 remains frozen; no schema, command or publication-contract change is part of this documentation checkpoint.

## Action items for the development agent

### AN-001 — Historical status clarity (editorial; no confirmed runtime defect)

**Where:** `docs/alpha_stabilisation.md`, especially its historical CH326 acceptance wording, original CH335 exit-gate table, and D01–D07 defect/limitation paragraph; cross-check `docs/alpha_candidate.md`.

**Observation:** The plan has a clear current outcome notice, but later historical text still says (for example) CH326 is the runtime acceptance point, D02/D03 native impact is pending, and CH335's intended exit gate includes alpha approval. Readers could misread those historical statements as current status despite the top notice.

**Requested work:** Preserve the original dated plan and evidence. Add a concise contextual note or targeted cross-reference near the historical section(s) stating that those were **status statements at the time**; current CH335 native evidence is documented separately; **alpha approval is deferred, not passed**. Verify D01–D07 current dispositions from actual regression evidence before describing any one as resolved, accepted, deferred, or still open. Do **not** retroactively mark a defect resolved just because CH335 has 343 green tests.

**Acceptance:** A reader can distinguish historical checkpoint intent from present acceptance without erasing the audit trail. If the existing top notice is sufficient, explain why and record **no change necessary**, rather than editing for its own sake.

### AN-002 — Evidence-bound release language (verification)

**Where:** `README.md`, `docs/alpha_candidate.md`, `docs/alpha_stabilisation.md`, `docs/performance_baseline.md`, `docs/analysis_recorder_v1.md` and any other public release-facing docs.

**Requested work:** Check all CH334/335 numbers and revision references against actual native evidence. Preserve the distinction between `fc8b75d` (CH334 runtime/fixture work), `c052115` (native-tested documentation successor), and `a9a6b0f` (subsequent documentation reconciliation). A documentation-only commit is **not** itself evidence of a new native run. Do not infer green CI from missing status checks or claim a release has occurred.

**Acceptance:** Every count, revision, acceptance status and performance statement has a traceable source. Unavailable source evidence is explicitly marked **not independently verified**, not silently treated as passed.

### AN-003 — Coverage and performance boundaries (retain qualifications)

**Where:** `docs/alpha_candidate.md`, `docs/performance_baseline.md`, `docs/visual_language.md`, `docs/semantic_fact_contract.md`.

**Requested work:** Preserve the documented CH333 live width/mode limitation (observed 32/52/78 columns, not a complete planned 40/52/80/120 matrix), fixture-specific p95 latency figures, small-sample limitations, and the deferred C++ / ASM performance investigation. Do not call timing variability an established production-code regression or claim a demonstrated root cause. Keep source-derived semantics explicitly distinct from physical runtime state, leak proof, keyboard-to-screen latency or accessibility certification.

**Acceptance:** Public statements do not overstate the fixture coverage, hardware platforms, accessibility testing or performance guarantees.

### AN-004 — Full documentation consistency pass (source-grounded)

**Scope:** All maintained docs/README/sample instructions, not only the 17 changed in `a9a6b0f`. Include paths, examples, command names, target standards, adapter support claims, links, status summaries, and frozen Recorder v1 limits.

**Requested work:** Check claims against the current implementation, tests and authoritative design contracts. Distinguish:
1. current supported/verified behaviour;
2. explicitly limited or source-derived behaviour;
3. proposed or unimplemented features;
4. historical snapshots kept for traceability.

Preserve historical records with context; avoid sweeping replacements of `pending` or `proposed` when they properly describe earlier checkpoints. Report each actual mismatch with file/path, precise text/line or section, counterevidence, and minimal fix. Do not introduce speculative behaviour descriptions.

**Acceptance:** A concise change log and a separate list of *unverified* claims are produced, even if no further edits are needed.

### AN-005 — Pre-tag evidence gate and handoff

**Requested work:** After editorial changes, provide:
- exact head commit SHA, branch and clean/dirty working-tree state;
- list of changed files, confirmation that no runtime/test code changed, and a documentation diff summary;
- source/evidence mapping for the 343/343 CH335 result and any independently rerun checks, clearly naming which commit each run tested;
- current known limitations and deferred performance/accessibility checks;
- status of AN-001 through AN-004: resolved with evidence / no change required / blocked / deferred;
- an explicit recommendation: **ready for maintainer's v0.9.1 tag decision** or **hold**, with reasons.

If validation is performed, preserve complete native Windows/Neovim evidence and do not substitute a headless pass for manual interactive verification.

**Do not** create or move any tag, publish an alpha release, update Recorder v1, change runtime files, or begin the Polish and Improve campaign without a **separate explicit maintainer decision**. Keep `v0.9.0` untouched.

## Handoff response format

Reply to the maintainer with: (1) revision and scope; (2) precise corrections/unchanged items; (3) tests or independent evidence actually reviewed; (4) remaining limitations/unverified claims; (5) whether the documentation is suitable for v0.9.1 *consideration*. Provide a normal repository handoff after any pull/commit as required by the project workflow.

## Source pointers

- [Documentation reconciliation commit `a9a6b0f`](https://github.com/Ebdsaleh/Tracker_HUD/commit/a9a6b0f8aa58f20a641ef25f63025e63ed73f0c7)
- [CH335 native-tested baseline `c052115`](https://github.com/Ebdsaleh/Tracker_HUD/commit/c05211574ca9582a49af7776d690abf044e8749b)
- [Current CH335 assessment](docs/alpha_candidate.md)
- [Historical CH327–335 plan](docs/alpha_stabilisation.md)
- [Performance baseline](docs/performance_baseline.md)
- [Recorder v1 contract](docs/analysis_recorder_v1.md)

**Reviewer note:** These are instructions and findings from the documentation review, not an independent verification of the underlying code or test outputs. The development agent owns corrections and evidence gathering; the maintainer owns tag/release approval.
