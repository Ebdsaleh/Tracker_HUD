# Analysis Recorder: snapshot contract v1

The recorder is an opt-in consumer of existing cursor-time analysis and presentation.
It must not run a second parser pass, claim runtime memory state, or infer missing
facts. The in-memory snapshot constructor and explicit current-cursor capture API are
available. No automatic capture, editor command, file output, upload, or range
traversal is installed.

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
tables retain their Lua representation; a future serialization layer must
explicitly distinguish empty arrays from maps. Unsupported objects, cycles,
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
sections in model order. Other HUD sections and exact final panel/Inspect
presentation are not yet captured. The same build is used with or without
text; normal collector caches and section-model state can be updated.

Window, buffer, changedtick, filetype, adapter object/name and byte cursor
are checked before analysis and after context, section build and snapshot
construction. An unavailable or position-mismatched context fails closed.
These guards detect changed state at the boundaries, not arbitrary transient
cursor changes which return to the same position. This API performs no cursor
movement, source edits, recording retention or file writes, and is not called
by ordinary refreshes.

## Next stages

An explicitly requested local serialization/export path. A later range or
word traversal needs cancellation, output limits, revision checking, and
source window/cursor restoration. None of those behaviors is introduced here.
