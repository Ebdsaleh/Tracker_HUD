# Tracker_HUD ERIDU performance baseline

**Historical CH335 measurement baseline:** CH335 [c052115](https://github.com/Ebdsaleh/Tracker_HUD/commit/c05211574ca9582a49af7776d690abf044e8749b), 343/343 native tests. Windows repository-root `tracker_profile.bat` runs the ordinary nine-refresh ASM fixture; `tracker_full.bat` includes the cross-adapter diagnostic. Standalone diagnostic: `nvim --headless -u NONE -c "luafile tests/diagnostic_baseline_smoke.lua" -c "qa!"` with required parsers installed. Measures 840 refreshes, five adapters, three fresh buffers each, one persistent process, plain/standard, requested width 52; initial, warm, first forward, covered jump, edit and revert are separate. Recorder audits occur outside measured refreshes. See [CH335 stabilisation assessment](alpha_candidate.md) for CH334/335 p95s, provenance (original independent CH334 and cumulative CH335 samples versus historical handoff-only figures) and the deferred relative timing investigation. CH335 standalone ASM average/max 26.305/50.498 ms. Internal refresh timings are not keyboard-to-screen latency.

**v0.9.2 scope note:** The current audited runtime pin `2b4dd84a6b8cc606e4cfaf769332bcba494b5af1` passed native 351/351 and independent 347/347 per-grammar portable regression; the later documentation-only revision is not a new standalone profiling run. CH334/CH335 timings below remain historical, fixture-specific comparisons. [v0.9.2 evidence](v0.9.2_internal_alpha.md).

**Cumulative report publication (THUD-QA-006):** `tracker_full.bat` stores each run's transcript visibly under `%USERPROFILE%\Desktop\TrackerHUD_Test_Results`, checks/creates the directory before the workload, verifies full binary readback and returns nonzero with retained diagnostics if publishing fails. Computation and publication have separate verdicts. The standalone `tracker_profile.bat` THUD-QA-003 fixed-profile result below is **a different runner**, unchanged in this milestone. Assurance is limited to a trusted serial local publisher.

**Purpose:** measure refresh costs and preserve observational workloads. The original interactive scenario below is retained for historical comparison. The automated fixture is the authoritative matched workload; manual refresh counts and reasons may differ.

This is an observational baseline. Do not interpret it as a benchmark of Neovim
itself, and do not turn wall-clock values into pass/fail CI thresholds.

## Instrumented phases

Tracker_HUD records:

- `context`: source/context analysis through `context.get_cursor_context`;
- `state`: publication through `state.update_source`;
- `render`: HUD panel rendering;
- `hex`: source hexadecimal-width refresh;
- `total`: complete tracked refresh.

Refresh reasons are classified as:

- `first_refresh`
- `buffer_enter`
- `cursor_step`
- `cursor_move`
- `cursor_large_jump`
- `cursor_same_line`
- `edit`
- `manual`

The default large-jump threshold is 50 source lines.

Profiling is **off by default**.

## Commands

Using the default namespace:

~~~vim
:HudProfile on
:HudProfile off
:HudProfile reset
:HudProfile
:HudProfile show
~~~

The report includes aggregate averages/maxima plus recent individual samples.

## Repeatable ERIDU scenario

Use the committed repeatable fixture:

~~~
samples/asm/x86_64/performance_baseline.asm
~~~

It is intentionally 150+ lines and contains stable profile markers:

- PROFILE MARKER A: line 34
- PROFILE MARKER B: line 67
- PROFILE MARKER C: line 103

The A -> C movement is therefore a >=50-line jump under the default profiler
threshold.

1. Open the fixture normally with Tracker_HUD active.

2. Reset and enable capture:

~~~vim
:HudProfile reset
:HudProfile on
~~~

3. Move to marker A:

~~~vim
:34
~~~

This is the intended first measured cursor position; actual interactive refresh classification depends on editor events after reset.

4. Move down exactly one line:

~~~vim
:+1
~~~

5. Jump to marker C:

~~~vim
:103
~~~

With the default threshold and no intervening captured cursor move, this is a large cursor jump.

6. Jump to line 2, then make one harmless edit and undo it. The automated fixture explicitly measures the backward jump before the edit. For example:

~~~vim
:2
:s/Synthetic/SyntheticX/
u
~~~

7. Move to line 14, change the platform directive and undo it:

~~~vim
:14
:s/platform=linux/platform=windows/
u
~~~

The directive edit intentionally exercises adapter target reconfiguration.

8. Display the report:

~~~vim
:HudProfile
~~~

9. Copy the complete report into the relay acceptance output.

10. Disable capture after copying the report:

~~~vim
:HudProfile off
~~~

## Interpretation

The initial question is not "is Tracker_HUD fast?" It is:

- which phase dominates each interaction;
- how much work repeats for one-line cursor movement;
- whether a large jump scales differently;
- whether edits near the beginning cause disproportionate replay;
- whether target-directive changes are materially more expensive;
- whether render/hex work is significant compared with source/context analysis.

Only after these measurements should an incremental checkpoint design be chosen.

If `context` dominates repeated cursor movement, checkpoint/replay work is
justified. If rendering dominates, caching source-state alone will not solve the
observed cost.

## Safety

Profiling must not change:

- ON/PAST cursor visibility;
- parser selection;
- adapter target configuration;
- register/stack/boundary/event inference;
- source-time address certainty;
- HUD section contents.

Leave profiling off during normal use unless measurements are needed.

## Context subphase measurement refinement

The historical first ERIDU run was reported as context-dominated, with eight recent samples shown and no detailed collector breakdown. That original raw report is not independently verified in this audit. Current nested phases support fixture-specific analysis.

The refined profiler now:

- retains up to 256 samples by default (`analysis.profile.max_samples`); the normal report displays the latest 16 by default;
- records parser/configuration/scope setup separately;
- records visible and all-scope member collection separately;
- records the normal register reduction separately;
- records the pre-current-line register reduction separately;
- records stack, boundary and instruction-event reductions separately;
- records source-memory, events, heap and warnings separately;
- prints the four most expensive nested phases for each recent sample.

For comparisons, use matched workloads and configurations. Keep deterministic work counters separate from timings; later discovery/replay work is recorded in the historical migration document. Avoid speculative optimisation from a single tail sample.

## Windows report publication (THUD-QA-003)

`tracker_profile.bat` retains the normal Developer Command Prompt workflow and Desktop destination. Each newly computed report contains its exact working revision, UTC time, clean-state observation, Neovim/LuaJIT/OS and ASM parser candidate paths (not an attestation of the loaded library). GREEN requires successful Neovim computation, identity/completion markers, a copy to a sibling staging file, binary comparison, successful final publication and binary comparison of the destination. A failed stage returns nonzero, identifies the intended destination and recoverable temporary report path, and does not label an older report as fresh. The report is not an atomic filesystem transaction against concurrent external changes. An optional trusted `TRACKER_HUD_PROFILE_DESTINATION` environment override is used only for disposable tests; leave unset for the ordinary Desktop workflow. The cumulative Windows fixture runs the real profile launcher against disposable success, absent-parent copy failure and directory destination controls, including shell chaining and retention. It never overwrites the normal Desktop profile report. The full launcher captures exit codes immediately; failure labels in the cumulative runner return nonzero. Actual native evidence is required before marking the checkpoint developer-validated.
