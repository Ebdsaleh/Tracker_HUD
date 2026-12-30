# Source-pinned developer evidence

From the selected clean `dev` checkout, the existing Windows entry is:

```cmd
tracker_full.bat evidence
```

This route dispatches **before** legacy pull or Lazy synchronization. It never
updates repositories, changes the selected source branch, installs tooling,
loads a personal Neovim configuration, or changes an installed plugin. Running
`tracker_full.bat` **without** `evidence` retains the legacy maintenance route;
it is not the isolated command documented here.

## Prerequisites and profiles

Python 3.10+, Git and a standalone Neovim 0.12.2 distribution with its bundled
Lua parser must already be available. `TRACKER_HUD_EVIDENCE_NVIM` may point to the
standalone executable; otherwise the existing PATH is used. Missing tools
produce BLOCKED rather than an implicit installation. No source SHA needs to be
entered. Only the actual clean `dev` worktree is admitted.

The default `lua-m1` plan runs 17 explicit developer regression files, including
parser-backed source histories and HUD/Inspect/Recorder consistency. It is **not**
the full cumulative Windows suite or a release acceptance gate. The declared
`--profile lua-m1-cross` adds eight C/C++/Python control files and needs an explicit
standalone parser bundle (`--parser-root`, or `TRACKER_HUD_EVIDENCE_PARSER_ROOT`).
The evidence command will not borrow parsers from a personal Lazy checkout.
The C/C++ snapshot and lexical-shadow controls are declared cross-adapter
prerequisites, not Lua-only cases; all 25 files remain mandatory in that profile.

Portable developer invocation (not Windows-native proof):

```sh
python3 -I tests/run_evidence.py evidence --profile lua-m1-cross \
  --nvim /standalone/nvim/bin/nvim --parser-root /standalone/parsers \
  --output-dir /outside-checkout/results
```

## What is recorded

The command reads full branch/HEAD/tree/cleanliness, stages two local disposable
Git clones at the selected commit, verifies source and installed-under-test
identity before and after tests, and rechecks the original worktree. It records
tool/parser paths, versions, ABI and binary hashes, selected case IDs, all stage
invocations/exits, bounded raw stdout/stderr, required input hashes and skips.
The manifest explicitly says remote freshness was not checked and full
cumulative, independent and release acceptance are not established.

The Windows destination is the actual Desktop Known Folder. A unique ZIP and
adjacent SHA-256 sidecar are created without replacing any prior file. Both are
reopened and verified. The two-file pair is **not atomic**; incomplete delivery
is a failure, with the existing scratch path printed for recovery. Linux runs
must choose an explicit output directory. Source and evidence directories must
be separate.

Exits: `0` means the required selected automation and verified delivery passed;
`1` means required automation RED; `2` means BLOCKED, incomplete or failed
delivery. Read automation and delivery statuses separately. Dirty/wrong source,
missing prerequisite, source movement, corrupt ZIP, timeout, excessive output
and pre-existing destination never become PASS. Logs are capped; truncation is
reported as failure, not silently omitted.

## Developer qualification

`python3 -I tests/test_evidence_workflow.py` exercises source identity, injected
process failures, timeout/descendant termination, output bounds, collision,
partial-pair recovery, corruption and isolation. POSIX tests do not certify
Windows CMD, NTFS or Known Folder behavior. The isolated CI workflow contains a
separate Windows job that runs the actual batch entry and preserves its evidence.
CI downloads pinned standalone tooling only in its explicit setup step; the
`evidence` command itself never performs acquisition or network updates.
