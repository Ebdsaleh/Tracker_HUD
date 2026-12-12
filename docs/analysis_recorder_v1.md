# Analysis Recorder: snapshot contract v1

The recorder is an opt-in consumer of existing cursor-time analysis and presentation.
It must not run a second parser pass, claim runtime memory state, or infer missing
facts. The in-memory snapshot constructor and explicit current-cursor capture API are
available, with explicit local JSON export, a manual editor command and
explicit line/word range recording. No automatic capture or upload is installed.

**Pre-alpha status:** accepted at checkpoint 326 as recorded in the historical handoff, frozen during CH327–335 and retained at CH335 (343/343 at [c052115](https://github.com/Ebdsaleh/Tracker_HUD/commit/c05211574ca9582a49af7776d690abf044e8749b)). Proposed v0.9.1 changes no schema, limits, command or publication contract. Any scope expansion requires demonstrated necessity and maintainer approval. The documentation audit checked the current source limits and the original CH335 cumulative log, not a new native execution.

## v0.9.2 bounded-alpha retention (2026-12-12)

Recorder v1 remains **unchanged** in accepted audited code `2b4dd84a6b8cc606e4cfaf769332bcba494b5af1`. Developer native 351/351 and independent 347/347 per-grammar portable checks preserve the scoped source/Recorder parity; these are not newly executed physical Ctrl+C trials, universal cancellation guarantees or execution traces. Explicit trusted local export, exclusive filenames, size/sample bounds and no automatic upload remain. The proposed `v0.9.2` tag has not yet been created. See [milestone notes](v0.9.2_internal_alpha.md).

## Constructor

`require("tracker_hud.analysis_snapshot").new(spec, opts)` returns an independent
data snapshot, or `nil, reason` on rejection. Invocation is explicit.

Required input:

- `source = { buffer_id, changedtick, filetype, adapter }`: positive editor buffer
  ID, nonnegative changedtick, filetype and adapter name. These are local-session
  coordinates, not a persistent file identity or content hash.
- `cursor = { line, byte_column }`: one-based line and zero-based byte column,
  matching Neovim's window cursor API (context columns are one-based).
- `targets`: caller-supplied target descriptor table.
- `sections`: ordered dense list of unique section IDs, each with
  `records` (dense list of plain fact/section records or legacy warning strings).
  The producer may include auxiliary observations using an explicit section ID.
  Optional `rendered_lines` is a dense string list from the same render build.

The result carries schema `tracker_hud.analysis_snapshot`, schema_version 1 and
position_encoding `line_1_based_byte_column_0_based`. Only the enumerated source
and cursor fields are included. The existing records (including provenance,
certainty, exact integer strings, IDs, and metadata) are copied as supplied.
No new source visibility selection is applied: e.g. Show All remains meaningful.
The producer is responsible for supplying a consistent revision and position.

Rendered text is copied only when `opts.include_rendered_text == true`.
This is section-model text, not necessarily the final terminal panel text;
absent text remains absent. Source paths and full raw buffers are not captured
automatically; supplied records or rendered text can still contain source
material, so future export must remain explicitly authorized and local by default.

## Bounds and data shape

Default and hard maximum budgets per snapshot: 100,000 visited value nodes
(including repeated references), 1,048,576 cumulative string bytes (including
map keys), and 32 levels of value nesting (root = 1).
The caller can lower these with max_nodes, max_string_bytes, max_depth.
They are logical bounds, not precise Lua allocation or encoded file sizes.

Plain maps with string keys, dense positive-integer lists, strings, booleans
and finite numbers within the safe-integer magnitude are supported. Empty Lua
tables retain their Lua representation; export applies the schema list policy
below. Unsupported objects, cycles,
mixed/sparse tables and over-budget inputs reject the entire snapshot.
Shared references are copied independently. No partial successful snapshot,
silent field removal, or stringification of unsupported values.

## Explicit capture bridge (313)

`require('tracker_hud.analysis_capture').capture_current(config, opts)` returns
a snapshot or nil, reason. It runs one standard context collection and one
section-model build for the current source window; it does not reuse a stale
last-render context or render an actual panel. The caller supplies the active
configuration (or {}), optional panel_width (default 120, range 1–1000),
optional inspect_mode and the snapshot options above. Initially it captures
Source Memory (if available) and the existing Heap, Events and Warnings
sections in model order. The optional scope projection below extends this
coverage. Optional low-level capture is described below. Exact final
panel/Inspect presentation is not captured. Independent section-model text may use a different annotation (e.g. `[REG]` versus live focused destination `[DST]`), while preserving underlying certainty and value. It is not a screen transcript. The same build is used with or without
text; normal collector caches and section-model state can be updated.

Window, buffer, changedtick, filetype, adapter object/name and byte cursor
are checked before analysis and after context, section build and snapshot
construction. An unavailable or position-mismatched context fails closed.
These guards detect changed state at the boundaries, not arbitrary transient
cursor changes which return to the same position. This API performs no cursor
movement, source edits, recording retention or file writes, and is not called
by ordinary refreshes.

## Explicit local export (314)

`require("tracker_hud.analysis_export").encode(snapshot, opts)` returns one
deterministic compact UTF-8 JSON document with a final LF, or nil, reason.
Map keys are sorted; section and record order is retained. The existing
snapshot constructor revalidates the mutable input with its hard logical
bounds. Unknown schema or unexpected envelope/section fields are rejected.
Known lists (sections, records, rendered_lines) are arrays even when empty;
other empty plain tables are objects, including empty targets. Nested empty
table intent cannot be recovered from Lua v1 snapshots; nonempty dense lists
are arrays. No absent optional text is invented. Numeric safe integers remain
exact, and wide integer strings remain strings. Invalid UTF-8 is rejected.
The encoded byte cap (including final LF) defaults to 8 MiB and can be lowered
with max_output_bytes.

`write(snapshot, path, opts)` exports an existing historical snapshot;
`capture_current(path, config, opts)` invokes the revision-checked bridge once
and exports its result. Both return {bytes = count} or nil, reason. The caller
supplies an explicit ordinary filesystem filename; no directory creation,
path expansion, automatic capture, append or overwrite. Use a trusted local
directory. URI, UNC/device spellings, Windows reserved device names, trailing dot/space
aliases and alternate stream syntax are rejected;
the API cannot determine whether a mounted directory is backed by a network.
Files are created exclusively, using owner-only mode where supported. Encode
fully before creation, write once, flush and close; failures attempt to remove
the new file and report cleanup failure explicitly. Not crash-atomic:
another reader or interrupted process may observe partial bytes. Windows ACLs
are determined by the OS and directory, not the POSIX mode. The caller is
responsible for reviewing source material in exports before sharing.

### Trusted-directory guidance (CH08)

Choose an existing local directory you control, with appropriate access permissions,
and a new unused filename. Prefer a private disposable directory for experiments.
Do not export into a directory writable by untrusted users or processes. Paths
are not confined to a sandbox: relative paths and parent components may resolve
outside the current directory, and symlinks, junctions/reparse points, directory
replacement and filesystem races are not hardened against hostile manipulation.
Exclusive create is a no-overwrite safeguard, not an atomic publication or
crash-durability guarantee. If cleanup fails, the warning means a partial file
may remain; inspect it and remove it yourself only if safe to do so.

Even without bang, records can contain identifiers, literal values, source
snippets, paths or other sensitive source-derived information. Bang adds optional
section-model text; it never permits overwrite. Review/redact a separate copy
before sharing, and keep the original private if needed for evidence. There is
no automatic upload, secret redaction or encryption. A safely cancelled range
may publish a bounded prefix labelled `cancelled`, not `complete`.

## Optional scope projection (315)

Set include_scope = true on capture_current (or export.capture_current) to
include Scope and Scope Members if present in the section-model order. The
default remains the original four-group capture; only a strict boolean true
enables the extension. The existing renderer build returns a second value
only on explicit capture_scope_records = true, containing the exact selected,
symbol-enriched member records passed to the tree builder and the Show All
state sampled for that build. No second enrichment or parser pass.

Scope records are outermost-to-innermost projections of existing context
entries: label, raw_label, kind, node_type, start_line, end_line, construct
name/signature, and existing adapter/range_strategy metadata when present.
Adapter declaration tables are deliberately not serialized as observations.
Global scope has an empty record list (optional rendered text retains its
label). Scope Members preserves the enriched records, including identities,
ownership, source ranges, lexical/structural/annotation paths and value
labels. A separate auxiliary scope_members_selection group follows Scope
Members and contains one record {show_all = boolean}, even for an empty
selection. This is selection provenance, not a visible HUD section.
Neither scope group is inferred from the rendered strings. Record order and
optional section-model lines are preserved. Snapshot v1 and exporter remain
unchanged. Ordinary renderer calls do not construct the extra projection.

## High-level language regression coverage (316)

The same opt-in scope capture and local exporter are exercised on the existing
Lua loop-binding, Python nested structural ownership and Python PEP 695
annotation-scope samples. The gate checks exact selected enriched records,
model order and text, source/target parity, loop lifetimes, independent
structural/lexical ownership, annotation identities, historical file export
and backward/toggle parity. Lua has Scope, Scope Members and Warnings;
Python additionally exposes Events. Capture follows the actual model order,
not a hardcoded C/C++ section count. The live nearest-member-scope range
selection is preserved, not replaced with a standalone depth-only view.
No production semantic or capture changes are introduced by this checkpoint.

## Optional low-level projection (317)

Set include_low_level = true (strict boolean) to capture Registers and Stack
when present in the actual section model. The ordered records are the existing
context lookup records, not a replay of effects or a reading of machine state.
Only a direct metadata.context reference to the source context itself is
excluded from each lookup record. This implementation back-reference is not
a semantic field; including it would introduce cycles and unrelated live
context. Every other field is preserved and subject to the existing strict
snapshot data validation. No generic cycle removal or lossy conversion.

Registers are followed by the auxiliary registers_before_current_line group
from the same context collection. It is source-inferred state before the
current source line (not an arbitrary cursor-byte or runtime checkpoint);
no rendered text is synthesized for it. Static architecture rows remain
distinct from analysis rows. Exact integer strings, alias descriptors, partial
masks, resolved flags, source provenance and stack depth transitions remain
unchanged. Existing ASM source_memory_operands, when available, are captured
as a separate auxiliary group before visible sections, retaining address
certainty and execution_status without conflating them with C/C++ memory
observations. All other groups retain their existing ordering and data.
The original capture behavior remains the default. No renderer, collector,
snapshot constructor or exporter changes are needed. This is source-time
evidence only, not debugger state, and not a complete Inspect/diagram model.

## Manual capture command (318)

After normal setup, run from the source window:

```vim
:HudCapture analysis.json
:HudCapture! analysis with text.json
```

The command name follows namespace.prefix (for example, TutorCapture).
A single literal filename is required; spaces are allowed. Use forward
slashes on Windows, and do not add shell quotes, filename escapes,
environment variables, tilde or editor filename substitutions. Paths are
relative to the current working directory unless absolute. No directory
creation or path expansion is performed. Choose a trusted local directory
and review the source-derived content before sharing. The bang requests
optional section-model text; it NEVER authorizes overwrite.

The command uses the active resolved setup configuration, current Inspect
mode and capture bridge default width (120). It enables both scope and
low-level record projections, following the adapter's actual section order.
No separate parsing, actual HUD redraw or cached source substitution is
requested. A panel/special buffer is rejected rather than redirected to
another window. The exporter keeps its exclusive-create and byte limits;
failure is reported, never treated as success. This command is registered
through the normal namespace lifecycle; no keymap, refresh hook, retention
or automatic file output is added. The capture remains a fresh section-model
snapshot, not an exact final panel or debugger trace.

## Bounded recording session (319)

`require("tracker_hud.analysis_session").new(opts)` creates an explicit,
independent in-memory session (or nil, reason). Use session.append(snapshot)
to accept an already captured snapshot, session.status() to inspect progress,
and session.finish("complete" | "cancelled" | "failed") to seal it and return
the deterministic JSON document plus {status, sample_count, bytes}.
finish() defaults to complete when open, or returns the already sealed
document. An empty session cannot complete. Explicit cancellation/failure
can preserve an empty or partial prefix. No editor traversal or filesystem
publication is introduced by this module.

The envelope is tracker_hud.analysis_session v1 with samples (always an
array), sample_count and terminal status. Each sample contains a one-based
sequence and the unmodified deterministic snapshot-v1 JSON object (excluding
its standalone trailing LF). Sequences express collection order, not runtime
execution or a promise of monotonic cursor positions. Repeated/backward
positions are permitted. The first accepted snapshot establishes buffer ID,
changedtick, filetype, adapter name and target descriptors; all later
snapshots must match those values. These are local source identities, not
file fingerprints or guarantees of unchanged external configuration.
Existing per-snapshot limits and UTF-8 validation remain in force.

Default limits are 128 samples and 16 MiB cumulative encoded bytes; hard
ceilings are 1024 samples and 64 MiB. Lower these with max_samples and
max_output_bytes. The latter includes the envelope, sequence wrappers,
separators, terminal status, count and LF. Reserve space for the longest
terminal status before accepting each sample. This conservatively may stop
before an otherwise shorter complete document would exceed the cap.
Snapshot rejection or source/target mismatch seals the accepted prefix as
failed; cumulative limits seal it as limit_reached. No further append or
promotion to complete is allowed. The session retains encoded strings rather
than mutable snapshots; final assembly can temporarily allocate additional
memory. These are encoded-size limits, not exact Lua heap bounds.

## Internal line-range traversal (320)

`require("tracker_hud.analysis_range").capture_lines(first,last,config,opts)`
is an explicit synchronous internal API for the current normal source buffer.
The inclusive one-based range must be in bounds and ascending. Sample byte
column zero on every line, including empty lines. Both record projections
are enabled; optional include_rendered_text (boolean), panel_width and
inspect_mode are forwarded; max_samples and max_output_bytes are session
limits. The caller supplies the active config. A count-cap preflight on the
session seals limit_reached before an excess capture or cursor movement.
Byte caps still require a bounded candidate capture/encode.

Return session JSON and status info (including first_line, last_line,
restored and a failure reason if applicable), or nil, reason. Complete
requires every requested position accepted and successful restoration.
Source window/buffer, revision, filetype and adapter identity are checked
throughout; the bridge checks each individual position. Nested traversal is
rejected. Restore winsaveview and cursor on complete, count/byte limit or
capture failure if the same unedited source window is still current. If the
source was edited, replaced, closed, or focus changed, do not steal focus or
apply a stale view: return nil with a restoration diagnostic and no document.
No source edits, eventignore changes, actual panel redraw or file output are
requested. Ordinary collector and renderer caches can still change. This
does not guarantee preservation of every UI/option/adapter state or suppress
arbitrary external callbacks. Session JSON retains its existing v1 envelope;
requested range metadata and diagnostic reason are currently returned
separately, not persisted in JSON.

This synchronous API is not wired to a user-facing command. See checkpoint 322
for the opt-in cooperative path and ordinary refresh coordination.

## Internal native word traversal (321)

`require("tracker_hud.analysis_range").capture_words(first,last,config,opts)`
shares the line traversal's session, source/revision guards, capture bridge
and restoration path. It accepts the same options plus motion="w" (default)
or motion="W". The initial sample is byte column zero of the first line,
even if it is whitespace. Subsequent samples follow distinct forward
positions reached by native normal! w or normal! W, not a custom tokenizer
or user mapping. Lowercase w distinguishes keyword and punctuation runs;
uppercase W groups non-whitespace runs. The active buffer's iskeyword is
used and guarded throughout. Positions are editor byte columns, including
UTF-8. Native blank-line stops and EOF clamping are retained; no claim of
one sample per grammar token or per line is made. Native fold/window
behavior applies; use an unfolded source view for coverage of hidden lines.

Stop before collecting any position beyond the inclusive last line, or
when native movement no longer advances (EOF). Backward motion fails.
One native lookahead after an accepted sample distinguishes exact count-cap
completion from a capped prefix; no extra context collection is performed
at the count cap. That lookahead may briefly move beyond the requested
range. Both line and word requests share a reentrancy guard. The same
unchanged-source restoration requirement applies; word mode additionally
rejects changes to iskeyword, without reverting the user's option.
No file output or user command is introduced. Motion is returned in info,
not added to the existing session JSON schema.

## Cooperative recording and cancellation (322)

Both internal range APIs accept cooperate=true (default false). After an
accepted sample, if another position is required and count capacity
remains, restore the original cursor and view, process editor events via
vim.wait (5 ms timeout, 1 ms polling), and then resume only if source and
original view still match. Word traversal restores its saved native
lookahead view before sampling the next position. No yield is performed
after exact completion or an exhausted sample count. The return info adds
yields for cooperative calls; session JSON is unchanged.

analysis_range.cancel() requests cancellation of the active traversal and
returns false if idle. A requested cancellation is observed at a sample
boundary (or during the cooperative wait), retains accepted snapshots and
seals cancelled after safe restoration. A wait interruption also requests
cancellation. No stale cancellation is carried into a later request.
A capture that is already running is not preempted. This remains a
synchronous API with bounded cooperative event processing, not a
background worker or a guarantee of interactive keyboard responsiveness.

Ordinary TrackerHUD autocmd refreshes for the recorder-owned unchanged
source are suppressed before context collection. At a parked original view,
genuine source changes or navigation are not suppressed; an edited source,
changed window/buffer or changed parked view aborts with no document and
no stale restoration. Direct command refreshes, unrelated buffers, external
callbacks and events arriving after cleanup are not globally blocked.
No eventignore change, keymap or cancellation command is installed.
The caller must avoid concurrent configuration, presentation or folding
changes; only the existing source/target/keyword guards and parked view
identity are established. Ordinary refresh is again available immediately
after every exit, including failure.

## Active recorder cost gate (323)

The performance smoke uses a real C parser fixture, matched line, native w
and native W positions, both records-only and text-inclusive options, and
the same unchanged buffer and configuration. It compares four paths:
ordinary context + section-model build (no recording projection), explicit
manual capture + bounded session append, synchronous range, and cooperative
range. The model-only reference is not an end-to-end ordinary HUD refresh:
it excludes panel publication, normal refresh scheduling and hex display.
The manual reference uses independently enumerated native positions.

Warm each path, then take three timed trials with alternating path order.
Require exact session bytes across all three recording paths for each
motion/text combination, exactly one context/model/capture/encode per
recorded position, no panel publication, no duplicate context work, and
restoration of the original source view. The model-only reference has no
capture/encode work. Report encoded snapshot bytes (including their LF),
session bytes, wait counts, median/min/max elapsed time, inclusive capture
and encode phase medians, and elapsed time spent inside vim.wait separately.
Phase medians need not add to the total median; wait time is not CPU time.
No wall-clock threshold or production instrumentation is introduced.
The ordinary ASM workload remains a separate inactive-recorder gate.
This fixture is not evidence of large-file throughput, other adapters,
memory peak, interactive responsiveness or real filesystem performance.

## Explicit local session publication (324)

The snapshot exporter and recording session now share one internal
exclusive local-file sink. Existing snapshot APIs, error strings and
8 MiB snapshot limits remain intact. The internal sink is not a public
arbitrary JSON writer. Ordinary refreshes do not load it.

After sealing a session with finish(), call session.write(path) to publish
its closure-owned deterministic bytes. An open session is rejected, not
implicitly completed. Explicitly sealed complete, cancelled, failed and
limit_reached documents are supported, including empty cancelled/failed
prefixes. Return terminal status, sample_count and bytes, or nil, reason.
A failed write leaves the sealed session available for an explicit retry
to a new destination. Caller-provided JSON is never accepted.

analysis_range.write_lines(first,last,path,config,opts) and
write_words(first,last,path,config,opts) provide explicit local publication
of the existing range traversal. Invalid lexical paths are rejected before
capture; no file is opened until traversal, encoding and safe original
view restoration finish. Complete, cancelled and limit_reached are
published with their actual terminal status; failed traversal or unsafe
restoration returns nil, reason without creating a file. A changed working
directory at the publication boundary also rejects the request (including
absolute destinations); the caller must keep directory state stable.
No second capture or encode. Return the range info on successful
publication, or nil, reason. An existing file is never overwritten, even
by a partial recording; an existing destination is detected at exclusive
creation, not promised to avoid analysis work.

The shared sink retains the snapshot path restrictions, explicit filename,
trusted local directory requirement, exclusive create, owner-only POSIX
mode, exact write, flush, close, and attempted cleanup on failure. The
session hard limit is 64 MiB; no directory creation, append, overwrite,
path expansion, upload, crash atomicity or hostile-directory race
protection is claimed. These APIs remain synchronous and internal; no
user-facing range/cancel command or automatic output is introduced.

## Public range and cancellation commands (325)

After normal setup, from a normal source window:

```vim
:10,20HudRecord lines analysis.json
:10,20HudRecord w words.json
:10,20HudRecord! W analysis with text.json
:'<,'>HudRecord w selected.json
:%HudRecord lines whole buffer.json
:HudRecordCancel
```

The command names follow namespace.prefix (e.g. TutorRecord and
TutorRecordCancel). An explicit native Ex line range is required;
a single explicit line is allowed. Visual selections are interpreted as
inclusive line ranges, not column or block selections. Supply the exact
case-sensitive motion (lines, w or W), then one literal filename with
optional internal spaces. Use the same filename conventions and trusted
local directory as HudCapture; bang requests section-model text, never
overwrite. Existing HudCapture semantics are unchanged.

The command uses the active setup configuration and current Inspect mode,
both record projections, default panel width 120 and cooperative mode.
Default limits are 128 samples and 16 MiB; even a whole-buffer request can
end with limit_reached. No new keymap or automatic capture is installed.
Complete publication reports INFO with status, sample count and bytes;
cancelled or capped publication reports WARN with the actual terminal
status and saved count/bytes. A rejected operation reports WARN without
claiming publication. The filename is not repeated in notifications.

RecordCancel requests cancellation only of an active traversal, and is
a harmless no-op when idle. A request must actually reach the command
callback; the recorder remains synchronous with bounded event processing,
not an asynchronous command loop. Scheduled callbacks can invoke it during
a cooperative wait. Interactive keyboard/command-line delivery requires separate live verification. CH326 confirmed physical Ctrl-C in one configured Windows C fixture (see below), not general interrupt latency. Do not promise another Ex command during traversal works. Do not change configuration,
presentation, selection, folds or directory during capture. Failed or
unsafe traversal produces no file. A safely cancelled prefix can be saved
and is explicitly labelled cancelled, never complete.

## Live verification and integrated acceptance (326)

The following CH325/326 results are historical handoff evidence. The original interactive Ctrl-C capture files and CH326 full logs are not independently available in this documentation audit; do not treat the historical description as fresh interactive verification.

The public command gate at checkpoint 325 passed with isolated startup,
actual C analysis and exact namespace registration checks. A separate
interactive run under configured Neovim 0.12.2 on Windows confirmed
four completed line samples, then physical Ctrl-C during a 128-line
request. The interrupted request saved 39 accepted samples, reported
cancelled, and restored the original view/source. Both exported JSON
documents were independently decoded and checked for source identity,
sequence, positions and text opt-in. This is a single live fixture,
not proof of interrupt latency on every workload or platform. It does
not establish interactive delivery of a second Ex command while busy.

The integrated regression compares actual public Capture and Record
commands under one setup across the built-in Lua, Python, C, C++ and ASM
adapters. For each of lines, native w and native W, with text both off
and on, independently enumerate the requested positions, capture each
position to a new snapshot file, and assemble the documented v1 session
envelope from those bytes. The published range session must match exactly.
Require one context collection, section build, capture and encode per
sample on each recording path, no panel rendering, exact source/view
restoration and an idle cancellation guard. Each fixture uses real
parser-backed source; no mocked semantic output or skipped adapter.
The isolated test can append the standard Lazy nvim-treesitter install
root when present to expose installed parser files, without loading
startup configuration or downloading parsers. Missing required parsers
fail the test. Runtime acceptance of this additional gate passed on Windows on 2026-12-05
at b027c9f: 5 adapters, 30 exact file-parity cases, 174 paired samples
(348 captures across both paths), 3,496,620 bytes of session output.
The independent frontier matched the cumulative test output; all 326
unique tests passed and the ordinary nine-refresh ASM profile passed.
All 14 tracked deterministic scope-member work counters remained unchanged;
the six C/C++ campaign work rows and 24 C recorder work rows also matched
their accepted baselines. These are fixture-specific measurements.

### CH335 cumulative verification

The original CH335 cumulative log at c052115 contains `tests/analysis_record_integration_smoke.lua`, 30 exact-parity cases across five adapters, 174 paired samples and 3,497,556 bytes of session output (sum of the 30 reported byte counts). It reports independent native positions, exact public file parity, one context/model/capture/encode per sample, source/view restoration, idle guard and no panel publication. The snapshot, export, capture, session, line/word range, cooperative cancellation and public-command fixtures also pass in that log. These are native headless regression results, not a second physical Ctrl-C verification. The historical byte total above is from a different revision and is not the CH335 total.

## Remaining limitations

The recorder is source-time analysis, not an execution trace or a proof
of allocation success, ownership, liveness or absence of leaks. A session
does not contain a source file path or stable content hash, nor the full
source buffer, presentation state history, or exact terminal panel.
Recorded data can still contain sensitive source evidence: review before
sharing. Default bounds may cut a long request short. Cooperative waits
are not guaranteed to take exactly their nominal duration. No memory
peak or broad interactive responsiveness claim is made. No automatic
output, network service or new keymap is part of this implementation.

The original infrastructure campaign and public command gate are accepted.
The integrated gate is accepted at b027c9f. Analysis Recorder v1's
initial campaign is closed at that tested baseline, not a claim of
complete adapter semantics or a general release certification.
Future enhancements
may include configurable recording budgets, better cooperative scheduling,
interactive progress and richer export identity, with separate contracts.
