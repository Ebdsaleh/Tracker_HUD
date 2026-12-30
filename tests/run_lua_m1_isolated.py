#!/usr/bin/env python3
"""Developer-owned Lua M1 validation. Never uses the owner's Neovim profile.

Run from a clean candidate checkout. Results go outside the source tree.
A separate real Git clone satisfies the unchanged source/installed identity
check; this is not a substitute for the cumulative Windows batch.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import shutil
import tempfile
import time

EXISTING = [
    "lua_m1_symbol_state_assignment_order_unit.lua",
    "lua_m1_same_line_assignment_order_smoke.lua",
    "lua_m1_live_table_assignment_parity_smoke.lua",
    "lua_same_line_binding_smoke.lua",
    "lua_loop_binding_smoke.lua",
    "lua_control_construct_maturity_smoke.lua",
    "lua_binding_oracle_maturity_smoke.lua",
    "adapter_contract_smoke.lua",
    "normalized_fact_contract_smoke.lua",
    "context_engine_construct_validation_smoke.lua",
    "analysis_snapshot_contract_smoke.lua",
    "scope_member_lifetime_shadow_provenance_smoke.lua",
    "scope_member_filtered_shadow_provenance_smoke.lua",
    "scope_member_structural_value_regression.lua",
    "source_order_history_smoke.lua",
    "python_scope_member_same_scope_rebinding_smoke.lua",
    "python_scope_member_shadowing_smoke.lua",
    "python_source_owner_isolation_smoke.lua",
    "c_cpp_pointer_scope_member_identity_smoke.lua",
    "c_cpp_pointer_same_line_binding_identity_smoke.lua",
]
NEW = ["lua_m1_functional_flood_unit.lua", "lua_m1_functional_flood_parser.lua",
       "lua_m1_functional_flood_consumers.lua", "lua_m1_b02_parser.lua", "lua_m1_b02_consumers.lua"]

def main() -> int:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--nvim", required=True, type=Path)
    p.add_argument("--output", required=True, type=Path)
    p.add_argument("--parser-root", type=Path, help="Explicit disposable build containing parser/ and provenance")
    p.add_argument("--test", action="append", help="Focused test basename; defaults to the bounded tranche")
    p.add_argument("--bootstrap", action="store_true", help="Existing controls only; no B01 acceptance")
    args = p.parse_args()
    source = Path.cwd().resolve()
    output = args.output.resolve()
    if source == output or source in output.parents:
        p.error("Evidence output must be outside the source checkout")
    nvim = args.nvim.resolve(strict=True)
    def git(*cmd: str, cwd: Path = source) -> str:
        return subprocess.check_output(["git", *cmd], cwd=cwd, text=True).strip()
    if git("status", "--porcelain=v1"):
        raise RuntimeError("Candidate is dirty; source identity cannot be certified")
    sha, tree = git("rev-parse", "HEAD"), git("rev-parse", "HEAD^{tree}")
    output.mkdir(parents=True, exist_ok=False)
    isolated = Path(tempfile.mkdtemp(prefix="trackerhud-m1-", dir=output.parent))
    env = os.environ.copy()
    env.pop("NVIM_APPNAME", None)
    env.pop("VIMINIT", None)
    env.pop("EXINIT", None)
    env.pop("LUA_INIT", None)
    for name, suffix in [("HOME", "home"), ("XDG_CONFIG_HOME", "config"),
                         ("XDG_DATA_HOME", "data"), ("XDG_STATE_HOME", "state"),
                         ("XDG_CACHE_HOME", "cache")]:
        dest = isolated / suffix; dest.mkdir()
        env[name] = str(dest)
    if args.parser_root:
        parser_root = args.parser_root.resolve(strict=True)
        if any(path.is_symlink() for path in parser_root.rglob("*")):
            raise RuntimeError("Parser input must not contain symlinks")
        shutil.copytree(parser_root, isolated / "data" / "nvim" / "site")
    mirror = isolated / "data" / "nvim" / "lazy" / "Tracker_HUD"
    mirror.parent.mkdir(parents=True)
    subprocess.run(["git", "clone", "--quiet", "--no-hardlinks", "--no-checkout", str(source), str(mirror)], check=True)
    subprocess.run(["git", "checkout", "--quiet", "--detach", sha], cwd=mirror, check=True)
    if git("rev-parse", "HEAD", cwd=mirror) != sha or git("status", "--porcelain=v1", cwd=mirror):
        raise RuntimeError("Isolated installed checkout identity failed")
    common = [str(nvim), "--headless", "-u", "NONE", "-i", "NONE", "--noplugin",
              "--cmd", "lua vim.opt.runtimepath:prepend(vim.fn.getcwd())"]
    provenance_cmd = common + ["-c", "lua print(vim.json.encode({version=vim.version(), "
        "data=vim.fn.stdpath('data'), parsers=vim.api.nvim_get_runtime_file('parser/lua.*', true), "
        "all_parser_files=vim.api.nvim_get_runtime_file('parser/*', true), "
        "abi=vim.treesitter.language_version, minimum_abi=vim.treesitter.minimum_language_version}))", "-c", "qa!"]
    provenance = subprocess.run(provenance_cmd, cwd=source, env=env, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=30)
    (output / "provenance.log").write_bytes(provenance.stdout)
    if provenance.returncode:
        raise RuntimeError("Neovim provenance command failed")
    results: list[dict] = []
    tests = args.test or (EXISTING if args.bootstrap else EXISTING + NEW)
    for name in tests:
        if Path(name).name != name or not name.endswith(".lua"):
            raise ValueError("Test must be a repository test basename")
    # Gate before and after the workload. Both clones are real and clean.
    workload = [("identity-before", "report_identity.lua"), *[(n, n) for n in tests],
                ("identity-after", "report_identity.lua")]
    for label, name in workload:
        path = source / "tests" / name
        start = time.monotonic()
        if not path.is_file():
            rc, data = 2, ("MISSING required test: " + name + "\n").encode()
        else:
            quoted = json.dumps("tests/" + name)
            command = common + ["-c", "lua local ok,e=pcall(dofile," + quoted + "); "
                "if not ok then io.stderr:write(tostring(e)..string.char(10)); vim.cmd('cquit 1') end", "-c", "qa!"]
            try:
                run = subprocess.run(command, cwd=source, env=env, stdout=subprocess.PIPE,
                                     stderr=subprocess.STDOUT, timeout=120)
                rc, data = run.returncode, run.stdout
            except subprocess.TimeoutExpired as exc:
                rc, data = 124, (exc.stdout or b"") + b"\nTIMEOUT\n"
        filename = label.replace(".lua", "") + ".log"
        (output / filename).write_bytes(data)
        result = {"test": name, "label": label, "exit": rc, "elapsed_seconds": round(time.monotonic()-start, 6),
                  "log": filename, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
        results.append(result)
        print(json.dumps(result), flush=True)
        if label == "identity-before" and rc:
            break
    summary = {"source_sha": sha, "source_tree": tree, "platform": os.name,
               "scope": "BOOTSTRAP_CONTROLS" if args.bootstrap else "LUA_M1_ISOLATED_TRANCHE",
               "nvim": str(nvim), "installed_sha": git("rev-parse", "HEAD", cwd=mirror),
               "results": results, "passed": sum(r["exit"] == 0 for r in results),
               "failed": sum(r["exit"] != 0 for r in results),
               "cumulative_windows_batch": "NOT_RUN"}
    (output / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    return int(summary["failed"] != 0)

if __name__ == "__main__":
    raise SystemExit(main())
