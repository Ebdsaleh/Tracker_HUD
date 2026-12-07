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
