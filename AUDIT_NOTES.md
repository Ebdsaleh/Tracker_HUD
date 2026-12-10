# TrackerHUD — Active Independent Audit Remediation Notes

**Status:** Open — alpha release blocked pending remediation and independent verification  
**Audit charter:** THUD-IA-2026-12-07-001  
**Audit date:** 2026-12-07  
**Repository:** https://github.com/Ebdsaleh/Tracker_HUD  
**Frozen pre-alpha baseline:** annotated tag v0.9.1, commit 2aa7915916ff23e925b23ed2b6e265feeac7dc32  
**Next candidate:** unassigned; corrections belong to new commits on the existing development workflow, not the v0.9.1 tag  
**Scope of this file:** active work only. Preserve the complete historical register in the private audit record.

## Expected state now

- Dot completed a read-only independent architecture/security/QA audit of the exact v0.9.1 revision. Its **recommendation is BLOCK ALPHA**, not an approval to release.
- **Nine new active findings:** 2 High, 5 Medium, 2 Low; 0 Critical established. The two High findings are **reproduced source-truth defects**. Medium and Low entries include a reproduced API isolation defect, a source-confirmed report-delivery defect, a documentation discrepancy, and explicitly bounded risks or evidence gaps.
- Dot reports **342/343 independent Linux Neovim registered scripts exited successfully on the first sweep**; the remaining C++ test exceeded the 35-second audit budget and passed on an isolated longer retry. All 343 eventually passed, **not in one uninterrupted run**. Historical **343/343 Windows** evidence belongs to CH335 at **c05211574ca9582a49af7776d690abf044e8749b**, not a new run of the tagged commit or a future fix.
- Existing automated tests did **not** catch the two new adversarial semantic counterexamples. Regression green alone does not establish alpha readiness.
- Recorder v1 stays **frozen**. Do not expand language adapters, rearchitect unrelated systems, publish alpha, or move/recreate the existing v0.9.1 tag.
- Previous **AN-001 through AN-006** were resolved historically in the pre-tag documentation review. They remain in the historical register; do **not** reopen or erase them merely because this queue is new. THUD-QA-005 is a separate, later post-tag wording discrepancy.
- **Maintainer direction (2026-12-08): authorise one consolidated developer remediation campaign for checkpoints 3–10.** Checkpoints 1–2 have developer-reported native validation at `fad1a4efbb4b2592557f2ec081b48feb73cc60f1` (345/345 reported passing), but this is **not independent verification**; retain both as **Awaiting verification** until Dot performs the later full-candidate audit. Do not treat the reported commit or test outcomes as revalidated by this documentation update.
- **CH03 developer validation (2026-12-08):** `3f64c1ffff7a33d802fc599079af585214cb65a9` passed 346/346 native Windows tests and the automated profile. Off-focus Python context requests fail closed; focused source/revision, split, wipe/reopen and recovery controls passed. CH03 is Awaiting verification, not Resolved. Continue CH04 next; the single consolidated independent audit remains pending.
- **CH04 developer validation (2026-12-08):** `ea995009bdbec6911a84a4e38b038ae856683774` passed 347/347 Windows tests and automated profile. Five source/AST admission limits, ten cold/warm rejections and five recovery cycles passed; 24 wall/RSS observations retained privately. Input envelope is not a hard time or memory quota. Continue CH05; CH04 Awaiting verification, not Resolved.
- **CH05 developer validation (2026-12-08):** `5a5d1cc0c866f1422f75e46db8a9541dcc777ffb` passed 348/348 Windows tests and automated profile. Existing and fresh grammar binaries, origins, revisions, ABI, runtime and dependencies recorded; five fresh installs/discovery/readiness controls passed. ASM/C/Lua hashes match; C++/Python differ with matching markers and ABI. Missing parser real; incompatible ABI diagnostic injected. Original b36dfec RED retained. CH05 Awaiting verification, not Resolved; continue CH06.
- **CH06 developer validation (2026-12-08):** `c8debd7bddcf919d691c07c18de714d29b5b78d6` passed targeted and cumulative 349/349 native Windows validation, followed by fresh standalone Desktop profile publication. Normal overwrite, real absent-parent copy failure and directory rejection passed; both negative controls retained stamped reports, returned 1, blocked command chaining and preserved prior output. Directory sentinel and contents preserved; disposable cleanup passed. Prior RED runs at d076129, 0303b91 and efe3aa5 retained privately. Working/installed SHAs matched and clean status recorded in provenance and profile stamps; separate post-run porcelain was not supplied. No hostile-path/race or crash-atomic guarantee; no forced negative full-gate execution claimed. CH06 Awaiting verification, not Resolved; continue CH07 physical acceptance.
- **CH07 developer validation and maintainer decision (2026-12-08):** native Windows `9f9a8aa1fdb564b5d1f6770f2399063958a2dadf` 349/349 and fresh profile GREEN; 33 Inspect selections, 60 historical accessibility observations, 75 live actionable target/non-text snapshot comparisons and 40 exact 40/52/80/120-column rich/plain cases across five adapters in a controlled 237-column headless grid. Maintainer reported ten ASM interaction checks and four other adapters PASS; screenshots show plain labels, Inspect cues and physical resizing; source widths imply requested HUD widths, not direct physical HUD measurement. Habamax, mouse=a, truecolour enabled. Physical session installed SHA, exact terminal host/font, full physical combinations, quantitative contrast and cross-terminal accessibility not established. Maintainer explicitly approved disclosed residual CH07 accessibility scope and proceeding to CH08; exhaustive cross-terminal and quantitative physical contrast checks deferred, not certified. Headless geometry is not physical readability. Clean preflight and in-run working/installed and profile stamps; separate post-run porcelain absent. Awaiting verification, not Resolved; alpha remains blocked.
- **CH05/CH08 environment-policy correction (2026-12-09 ERIDU local log):** at `eeb6c23`, ordinary Lazy sync moved nvim-treesitter from `5cd21b87` to `a7250f67`; 347 tests passed including both CH08 controls, then the historical manager equality assertion rejected drift before the final test. Upstream comparison shows one Go grammar revision/origin change only; no supported grammar definition or manager API change in that commit. A subsequent temporary local manager pin gave 349/349 and profile GREEN with clean post-run Git status; retained as pinned comparison, not evolving-environment acceptance. Maintainer explicitly removed the pin and requires naturally updating end-user-equivalent testing. Historical results retained. Provenance now records actual manager/grammar identities and preserves current-manager disposable clean installation, ABI, source identity, readiness and negative controls; historical version changes are observations, not automatic failures. No user configuration or dependency downgrade by the fixture. Updated native cumulative and clean-install evidence pending; CH05 remains Awaiting verification (prior evidence preserved; revised gate pending), CH08 Open. Both runs retained privately; separate c.so2 build warning unresolved, not attributed to the Go update. No independent clearance.
- **CH05 revised gate / CH08 developer validation (2026-12-09 ERIDU local):** `7735429ac1391960b3cec2348c8af2f1da110ee3` ordinary unpinned Lazy sync restored current manager `a7250f678e38943f12cd72c6d962ad564626c0aa`, 349/349 unique tests in the same order as the pinned comparison, and fresh standalone profile GREEN. Working/installed SHA agree, both clean; external pre/post porcelain blank. Five native and five fresh parser controls, manager stable across five observations, all five supported grammar definitions unchanged, Python tag target stable before/after; fresh file/load hashes agree. Native hashes match CH05; fresh C++/Python binaries differ from native despite matching markers/ABI. Separate c.so2 manager build warning persists; selected C parser and clean C control passed, no causal diagnosis or claim of a warning-free ecosystem. Both CH08 PASS markers: binary sentinel preserved, directory/missing-parent rejected, malformed/logical/encoded budget rejection before zero sink opens, four public bang/no-bang no-overwrite cases, injected short-write/flush/close cleanup and cleanup warning with 10 partial bytes, successful retry, cancelled one sample and restart two. Frozen Recorder v1 unchanged; trusted local directory only, no hostile-directory/crash-atomicity claim. Earlier RED and pinned comparison retained separately. CH05 revised validation and CH08 Awaiting verification, not Resolved. All 840 diagnostic samples and 30 p95 aggregates checked; ASM warm/covered p95 85.976/313.005 ms, C++ covered/edit/revert 185.481/200.999/205.115 ms exceed provisional targets; standalone ASM 25.378/48.237 ms avg/max. Tail spikes clustered in ASM trial 1 and C++ trial 3; cause unestablished. Retain and repeat on exact CH10 candidate; no performance clearance or environment manipulation. Continue CH09.
- **CH09 developer acceptance / CH10 pending (2026-12-10 ERIDU local):** `e04361bf818f02168d95b02b014c5420149c4cd9` corrects README and alpha assessment historical tag wording and distinguishes CH335 c052115, frozen annotated v0.9.1 object 800292a90added95848084a6a08b6ad911f5e72a (target 2aa7915916ff23e925b23ed2b6e265feeac7dc32), and later native evidence. Both tags unchanged; only documentation differs from CH08 tested 7735429. Console records initial cumulative RED; first failing transcript unavailable in supplied set, so failure location/cause unknown. Subsequent ordinary Lazy sync updates oil.nvim to a4f13bead0adbae0744ed8b9920144c9852e8a0f; successful retry at same source SHA: 349/349 unique tests in same order, clean working/installed SHA and external pre/post porcelain, fresh standalone profile matches console after newline normalisation. Manager a7250f67 stable; five native and five fresh parser controls passed, native hashes unchanged; fresh C++/Python hash differences persist, c.so2 warning not observed in this console (historical warning not diagnosed). All 840 diagnostic samples, ordered work and 30 p95 values verified. Prior CH08 five timing exceedances did not recur in successful retry (ASM warm/covered 11.787/28.465 ms; C++ covered/edit/revert 6.257/32.373/29.228 ms); standalone ASM avg/max 26.235/56.861 ms. No cause or repeatability clearance established; CH10 must preserve both attempts and repeat matched measurements on exact candidate. CH09 Awaiting verification; all nine findings remain awaiting independent review. No source production change, tag movement or release approval.
- The numbered checkpoint acceptance criteria below remain the working requirements; developers may group compatible implementation and test runs without dropping any required evidence. Dot is **not** to be called back after each fix.

## Exact next action — authorised consolidated development campaign (2026-12-08)

1. Developer pulls latest `main` with a clean worktree, records the exact starting SHA and checks that the checkpoint 1–2 fixes and tests are actually present. The developer-reported completion at `fad1a4e` (345/345 native tests) is a **claim requiring artifact/revision reconciliation**, not independent closure.
2. **Authorisation now covers checkpoints 3, 4, 5, 6, 7, 8, 9 and development preparation for 10 as one campaign.** Implement the remaining remediation and bounded tests, preserving the ten-checkpoint requirements below. Work in small, reviewable commits, with an accurate private handoff after every pull/request; do not artificially stop for a Dot review after each checkpoint.
3. Preserve the first two fixes and their complete red/green history. Run cumulative native tests and relevant performance controls as each group lands. Maintain exact commit SHAs, changed-file lists, parser/runtime provenance, original Windows logs, hashes, reproductions and any failures or retries. Record any unresolved or deferred risk explicitly; do not silently claim it fixed.
4. **Checkpoint 10 has two stages:** developers assemble and validate the **complete candidate** (including physical/accessibility evidence and documentation), then freeze an exact SHA for review. **Dot's independent full re-audit happens only once that candidate is ready**, covering all nine findings, regression risks and alpha-readiness gates. The development team does not self-certify Dot's sign-off.
5. Status discipline: developer-validated corrections can be **Awaiting verification**, never **Resolved** without Dot's independent audit. Keep original v0.9.1 tag and Recorder v1 frozen. No automatic alpha release, tag, merge, broad scope expansion or audit conclusion.
6. **Exact next developer action:** reconcile `fad1a4e` against current `main`, then begin **checkpoint 3 / THUD-ARCH-001**, Python Events source ownership, and continue through checkpoints 4–9 before submitting the consolidated candidate and evidence package for checkpoint 10.

### Stable active findings register (authoritative IDs)

| ID | Priority / severity | Evidence classification at v0.9.1 | Status | Proposed alpha disposition |
|---|---|---|---|---|
| THUD-QA-001 | P0 / High | Reproduced at v0.9.1; developer reports correction and native tests at fad1a4e | Awaiting verification | **Blocker** — fix or disable affected unsupported heuristic |
| THUD-QA-002 | P0 / High | Reproduced at v0.9.1; developer reports correction and native tests at fad1a4e | Awaiting verification | **Blocker** — preserve distinct declarations |
| THUD-ARCH-001 | P1 / Medium | Reproduced at off-focus API boundary; developer native 346/346 at 3f64c1f (2026-12-08), including 17 ownership observations and current-buffer alias; original interactive impact unverified | Awaiting verification | Fix/verify source ownership |
| THUD-SEC-001 | P1 / Medium | Credible resource/availability risk; actual hang or exploit **not demonstrated**; developer native 347/347 at ea99500 (2026-12-08), five bounded admission cases and recovery/RSS observations | Awaiting verification | Bound or explicitly restrict supported input envelope |
| THUD-SEC-002 | P1 / Medium | Developer native 348/348 at 5a5d1cc; revised evolving-ecosystem gate 349/349 at 7735429 (2026-12-09 ERIDU), five existing and five fresh parser controls at actual manager a7250f67; no compromise demonstrated | Awaiting verification | Known-good install/ABI/parser provenance and diagnostics |
| THUD-QA-003 | P1 / Medium | Source-confirmed at v0.9.1; developer native 349/349 at c8debd7 (2026-12-08), actual disposable copy failure and directory rejection, fresh report and exit chaining | Awaiting verification | Report publication failures must not appear green |
| THUD-QA-004 | P1 / Medium | Developer native 349/349 at 9f9a8aa; 75 parity and 40 controlled width cases; five-adapter maintainer physical PASS reports and explicit residual scope approval | Awaiting verification | Physical acceptance or explicit disclosed/approved residual scope |
| THUD-SEC-003 | P2 / Low | Developer native 349/349 at 7735429 (2026-12-09 ERIDU), actual trusted-directory no-overwrite, invalid-input sink rejection, cancellation, injected cleanup and retry controls; hostile paths untested | Awaiting verification | Document boundary and validate bounded Windows controls |
| THUD-QA-005 | P2 / Low | Developer documentation reconciliation at e04361b; frozen tag target and historical native baselines verified; native retry 349/349 on 2026-12-10 ERIDU | Awaiting verification | Correct later candidate wording; retain tag unchanged |

Status vocabulary: **Open · Acknowledged · Planned · In remediation · Awaiting verification · Resolved · Deferred**. Only independent review justifies Resolved. Keep changes and dates in the private cumulative register (TrackerHUD_Audit_Register_v0.9.1.md); leave closed items out of this active queue without deleting their history.

## Ten-checkpoint work packet and acceptance criteria

### 1 — P0 / THUD-QA-001 — Python multiline-string phantom Events

**Contract:** Python Events and any Recorder projection must describe supported syntax in the *owning source*, never source-looking text inside string literals. Stable source IDs and location must be truthful.

**Minimal negative:**

    note = """
    class Phantom:
        def __init__(self):
            self.secret = 73
    fake = Phantom()
    """
    sentinel = 1

Expected: no Phantom class event and no fake object event at any cursor location; real class/constructor statements in a separate **positive control** still appear at correct positions. Dot observed fake class at line 2 and object at line 5 (visible by line 7). Its report demonstrated context and Recorder reproduction; the current implementation scans trimmed text rather than syntax nodes.

**Evidence:** lua/tracker_hud/adapters/python/object_models.lua lines 319–373 (class scanning), 494–549 (object scanning), 717–750 (current-buffer read and publishing); lua/tracker_hud/events.lua lines 335–348. [Tagged class scanner](https://github.com/Ebdsaleh/Tracker_HUD/blob/2aa7915916ff23e925b23ed2b6e265feeac7dc32/lua/tracker_hud/adapters/python/object_models.lua#L319-L373).

**Acceptance:** red negative first; fix or fail-closed suppress affected inference, then assert exact absence in Events and Recorder for multiline data, docstring/comment/unsupported cases, changed delimiters, edit/undo and backward movement; assert real declarations survive with correct IDs and lines. Check adjacent Python object/property scanners for the same lexical boundary. No source text execution.

### 2 — P0 / THUD-QA-002 — Lua distinct same-line local bindings

**Minimal negative:**

    local value = 1; local value = 2
    return value

Expected: Show All retains **two distinct declaration identities with source positions**; later binding is selected at the subsequent use and reports value **2** rather than earlier **1**, within documented static source semantics.

Dot observed a single member identity (member:::1:local:value) representing the earlier declaration. The shared model already supports positioned binding identity, but the Lua declaration rule does not opt in; the legacy deduplication key omits the source column.

**Evidence:** lua/tracker_hud/scope_member_model.lua lines 258–305 (identity), 413–463 (dedup); lua/tracker_hud/adapters/lua/adapter.lua lines 641–720 (declaration specification). [Tagged deduplication](https://github.com/Ebdsaleh/Tracker_HUD/blob/2aa7915916ff23e925b23ed2b6e265feeac7dc32/lua/tracker_hud/scope_member_model.lua#L413-L463).

**Acceptance:** red negative first; positioned identities preserve distinct bindings and ordered visibility without changing nonbinding roles; same-row adjacent different-name declarations and whitespace/reformat cases; nested/shadowed and backward-cursor controls; Show All, Current, Inspect and Recorder IDs agree; full cumulative regression green.

### 3 — P1 / THUD-ARCH-001 — Python Events source-owner isolation

**Observed at API boundary:** request context for Python buffer A while buffer B is current, with matching line positions and different class/object names. Events for A incorrectly report B's class and instance. This **does not establish** the same failure in normal focused UI interactions.

**Evidence:** lua/tracker_hud/context.lua lines 1272–1279; lua/tracker_hud/events.lua lines 217–248; lua/tracker_hud/adapters/python/object_models.lua lines 717–750 (nvim_get_current_buf); lua/tracker_hud/analysis_cache.lua lines 194–263 (temporary API substitution).

**Acceptance:** explicitly bind reader/buffer/revision/cursor to requested source, or reject off-focus requests truthfully. Validate A/B on equal positions, current and off-focus switching, split, wipeout/reopen, error recovery, and no source/cursor movement. Do not assume the entire UI is affected without reproduction. May coordinate with checkpoint 1 **only if independently reviewable**.

### 4 — P1 / THUD-SEC-001 — Bounded automatic analysis / graceful degradation

**Classification:** availability risk, **not a demonstrated exploit or freeze**. Automatic parser and recursive node snapshotting lack an end-to-end work budget; Recorder output caps do not bound work done *before* capture.

**Evidence:** lua/tracker_hud/init.lua lines 857–866; lua/tracker_hud/context.lua lines 1371–1408, 1481–1487; lua/tracker_hud/source_node_snapshot.lua lines 46–117; lua/tracker_hud/analysis_cache.lua lines 125–190.

**Acceptance:** define an alpha-supported file/AST/input envelope and bounded admission/degradation behaviour; test synthetic size/depth and repeated edit/revert with wall time, RSS, cold/warm controls and recovery to a small valid file. A degraded/unavailable result must not leave stale **known** values visible as current. Avoid universal performance guarantees or an unrelated full parser redesign.

### 5 — P1 / THUD-SEC-002 — Reproducible trusted parser/adapter installation

**Classification:** assurance/supply-chain gap, **not proof of malicious plugin execution**. The loader executes trusted runtimepath adapter Lua before checking its contract; parser-manager versions may drift.

**Evidence:** lua/tracker_hud/adapters/loader.lua lines 81–107; README install requirements/example near lines 269–306.

**Acceptance:** record one known-good Neovim, LuaJIT, parser-manager and all five grammar revisions/ABIs/origins/hashes where available; verify clean trusted-profile installation and missing/incompatible parser diagnostics; inspect bundled redistribution/licensing obligations if anything is packaged. Do not claim arbitrary project source can inject a runtimepath module.

### 6 — P1 / THUD-QA-003 — Windows profile report publication must gate GREEN

**Classification:** source-confirmed; **failed Desktop copy was not run on Windows in this audit**. tracker_profile.bat captures Neovim's exit code but ignores copy's exit code, removes the temporary file and may print GREEN even if the report failed to publish.

**Evidence:** tracker_profile.bat lines 33–54. [Tagged runner](https://github.com/Ebdsaleh/Tracker_HUD/blob/2aa7915916ff23e925b23ed2b6e265feeac7dc32/tracker_profile.bat#L33-L54).

**Acceptance:** normal trusted Windows run writes a fresh stamped report and exits green. Force destination-copy failure in disposable environment: nonzero/red, recoverable temporary report retained, exact path and stage reported, no previous output masquerades as new evidence. Pair report identity with exact repository SHA/environment where feasible. Preserve developer-command-prompt compatibility.

### 7 — P1 / THUD-QA-004 — Physical Inspect/accessible presentation acceptance

**Classification:** unresolved evidence gate, **not proven UI defect**. Headless assertions do not demonstrate physical display contrast, keyboard/mouse operation or real terminal latency. Prior width samples were not the full requested matrix.

**Evidence:** docs/visual_language.md; docs/alpha_candidate.md; live_section_presentation_smoke.lua and presentation_modes_smoke.lua.

**Acceptance:** on real supported terminal/Windows Neovim, record actual 40/52/80/120 widths where feasible, keyboard navigation and mouse/double-click, focus preservation after edit/switch/close/reopen, plain labels/contrast and representative rich/tagged/markers/auto + standard/learning/diagram combinations. Keep same source facts/IDs across presentation changes. Document skipped combinations and obtain an explicit maintainer decision for acceptable residual gaps.

### 8 — P2 / THUD-SEC-003 — Recorder v1 trusted-directory limits

**Classification:** previously acknowledged boundary; **no arbitrary write, automatic upload or hostile filesystem exploit demonstrated**. Exports are opt-in local files, exclusive-create with limitations concerning chosen directory, Windows ACL, symlinks/reparse races, partial writes and sensitive fact content.

**Evidence:** docs/analysis_recorder_v1.md lines 95–108; lua/tracker_hud/analysis_file.lua lines 7–59.

**Acceptance:** retain frozen Recorder schema/commands; in a disposable trusted Windows path verify no-overwrite sentinel, malformed/overbudget and cancellation paths, cleanup error messaging and non-atomic limitations. Document that exported snapshots may include identifiers and source snippets and should be reviewed before sharing. Do not claim hostile-directory confinement or crash-atomicity.

### 9 — P2 / THUD-QA-005 — Post-tag wording and baseline truth

**Classification:** verified documentation discrepancy. docs/alpha_candidate.md says the v0.9.1 tag has not yet been created, which was historically true before publication but is stale when read as a current statement.

**Evidence:** docs/alpha_candidate.md line 3; README.md version status; annotated tag v0.9.1.

**Acceptance:** on a **later approved working revision**, date the old statement as historical and distinguish the existing frozen pre-alpha tag, the CH335 tested SHA, later documentation-only commits and not-yet-authorised alpha. Do not rewrite history or retarget v0.9.1. Related prior AN-001 remains historically resolved.

### 10 — P1 / Final candidate gate — independent sign-off, not automatic release

**Development's final candidate-preparation gate; independent sign-off is a separate later audit, not a per-checkpoint development action. Only after the remediation work and explicit residual-risk decisions:**

- Exact new candidate SHA, clean source worktree, installed plugin/tree and parser/grammar provenance agree.
- Original **ERIDU Windows** cumulative native outputs and hashes supplied; tests and any failures/retries disclosed, plus fresh negative semantic fixtures and expected/actual controls for each fixed issue.
- Matched repeated diagnostic/profile evidence on the **candidate** with source/environment and p50/p95/p99 sample counts, plus relevant cold/warm/jump/edit/revert and resource observations; keep prior C++/ASM tail variability as a qualified performance investigation, not a made-up regression.
- Physical usability, Recorder trust boundary, documented compatibility and actual features match evidence; all High blockers **independently verified Resolved**, Medium issues explicitly resolved/deferred with maintainer risk decisions.
- The developer submits the **exact candidate SHA and one consolidated evidence package** for Dot's later independent full re-audit. Dot then updates the private register and provides an alpha assessment against that SHA; the maintainer separately decides whether to create a new alpha candidate/release tag. **Do not auto-tag, merge, release or move v0.9.1.**

## Evidence, provenance, and audit separation

- Private report: TrackerHUD_Independent_Audit_v0.9.1_2026-12-07.md — detailed technical findings, source references, reproductions, test/coverage boundaries and evidence manifest.
- Private cumulative register: TrackerHUD_Audit_Register_v0.9.1.md — persistent THUD IDs and prior AN-001–006 history. This file is not the historical ledger.
- Private active/remediation reference: TrackerHUD_Alpha_Remediation_Queue_v0.9.1.md — original ten-checkpoint independent audit recommendation.
- Frozen charter: TrackerHUD_DOT_Comprehensive_Independent_Audit_Brief_v0.9.1.md — preserve commissioning criteria separately from later revisions.
- A developer implementation is not independent verification. When a checkpoint is coded and self-tested, label it **Awaiting verification** until Dot performs the **single end-of-campaign full re-audit** on the precise new candidate SHA and evidence. An outcome that cannot be reproduced is **Not evaluated**, not quietly marked passed.
- **Private handoff after every pull/request:** record **Expected state now**, completed checkpoint/commit(s), exact build/parser/runtime identifiers, original artefact names/hashes, validation and failures, **Exact next action**. Do not place private handoff archives or raw personal logs in the repository.

**Scope boundary:** This file is a documentation-only update to the maintainer-authorised remediation order on 2026-12-08; the original v0.9.1 independent audit findings and evidence remain historical. It is **not** a new test run, an implemented correction, a release gate waiver, or a request for Rust/new adapters/Recorder feature expansion.
