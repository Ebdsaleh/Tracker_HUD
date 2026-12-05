# Analysis Recorder: snapshot contract v1

The recorder is an opt-in consumer of existing cursor-time analysis and presentation.
It must not run a second parser pass, claim runtime memory state, or infer missing
facts. This checkpoint introduces only the in-memory snapshot constructor.
No automatic capture, editor command, file output, upload, or range traversal
is installed.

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

## Next stages

A revision-checked capture bridge at the existing context/renderer boundary,
then an explicitly requested local serialization/export path. A later range or
word traversal needs cancellation, output limits, revision checking, and
source window/cursor restoration. None of those behaviors is introduced here.
