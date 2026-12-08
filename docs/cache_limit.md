# Tracker_HUD Cache Limit

Tracker_HUD exposes a cache-limit setting and helper for an intended initial bounded window. This is not a universal bound on actual parser traversal, memory or refresh cost.

This setting is intended for all adapters over time, including ASM, Python, Lua, C, and C++.

## Commands

With the default command prefix, use:

```vim
:HudCacheLimit
:HudCacheLimit on
:HudCacheLimit off
:HudCacheLimit 200
```

If `namespace.prefix` is changed in setup, the command name changes with it. For example, a prefix of `TrackerHUD` gives `:TrackerHUDCacheLimit`.

## Meaning

`cache_line_limit` controls the intended bounded pre-read/cache window for large files.

- `on` sets the default cache limit of 200 lines.
- `off` disables the line limit.
- A positive number sets a custom line limit.
- No argument reports the current setting.

## Important distinction

The cache limit does **not** mean the HUD may reveal facts from those cached lines immediately.

Tracker_HUD keeps these two ideas separate:

```text
cache window   = how much source may be pre-read/analyzed early
HUD visibility = what facts are allowed to be displayed at the cursor
```

A fact from source line 80 may be cached while the cursor is on line 1, but it must not be displayed until the cursor reaches line 80 or later.

## Default

The default configuration is:

```lua
analysis = {
    cache_line_limit = 200,
}
```

This is the intended general performance direction for chunky files, especially large ASM listings.

## Current status

The command and shared configuration/helper are implemented. Separate discovery/replay caches are regression-tested; do not assume they enforce `cache_line_limit` throughout every adapter or guarantee bounded large-file latency. Cursor visibility remains a separate contract. CH335 covers agreed small fixtures, not arbitrary large files. See [performance baseline](performance_baseline.md).

## Alpha analysis admission (THUD-SEC-001)

The automatic context pipeline and Recorder's context capture share a conservative hard input envelope, independent of `cache_line_limit` (including `off`). All limits are inclusive:

| Input | Maximum |
|---|---:|
| Buffer lines | 4,096 |
| Indexed buffer bytes (including newline accounting) | 262,144 (256 KiB) |
| Bytes in any one source line | 8,192 |
| Full syntax tree nodes (named and anonymous, including root) | 20,000 |
| Full syntax tree depth (root = 1) | 96 |

Source size is checked before TrackerHUD requests a parse or copies source text. The bounded syntax snapshot admits the complete tree before semantic collection. A single scalar revision/root certificate avoids repeated admission work for unchanged input; no persistent syntax nodes are introduced. Any rejected input yields an explicit unavailable reason, not a partial or stale known-value context. The HUD's existing unavailable state retires actionable targets; Recorder rejects unavailable context. Source decoration is also source-size gated. Editing back within the envelope triggers fresh admission. No setting disables these ceilings.

This is a supported-input restriction, not a hard wall-clock deadline, process-memory quota, parser sandbox, or guarantee that every admitted source is fast. Neovim's own parser/highlighter and other plugins may do work outside TrackerHUD; trusted grammar parsing is synchronous and occurs before AST admission. Lower-level standalone collector APIs are not an untrusted-input sandbox. Large generated sources and pathological inputs are outside the alpha-supported envelope. Actual timings and RSS require native measurements; see the cumulative `analysis_envelope_smoke.lua` regression for bounded controls and recovery.
