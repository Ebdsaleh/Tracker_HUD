#!/usr/bin/env python3
"""tracker_full.bat evidence: local, auto-pinned, isolated Lua M1 validation.

No fetch/pull, checkout of the operator's source, Lazy sync or personal profile
access. Detached *disposable local clones* stage the selected clean source.
The declared bounded profile is NOT a full cumulative/Windows acceptance run.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import platform
import re
import shutil
import sys
import tempfile
import uuid
import zipfile

# The Windows entry uses Python -I. Import only these adjacent owned helpers.
sys.path.insert(0, str(Path(__file__).resolve().parent))
from evidence_plan import PROFILES, validate_profile
from evidence_support import (Blocked, EvidenceError, capture, clean_environment,
                              desktop_known_folder, file_digest, git_output,
                              package_evidence, publish_pair, same_source, source_identity, utc)


def encoded(path: Path, content: object) -> None:
    with path.open("x", encoding="utf-8", newline="\n") as stream:
        stream.write(json.dumps(content, ensure_ascii=True, indent=2) + "\n")


def forbidden_profile(path: Path) -> bool:
    parts = [part.lower() for part in path.parts]
    return "lazy" in parts or "nvim-data" in parts or any(
        parts[i:i+2] in ([".config", "nvim"], ["roaming", "nvim"], ["local", "nvim"])
        for i in range(len(parts)-1))


def copy_parsers(origin: Path, target: Path) -> list[dict]:
    original = origin.resolve(strict=True)
    if forbidden_profile(original):
        raise Blocked("Parser input may not be the owner's installed Neovim/Lazy profile")
    records, total = [], 0
    for item in sorted(original.rglob("*")):
        if item.is_symlink():
            raise Blocked("Standalone parser input contains a symlink")
        if item.is_dir():
            continue
        relative = item.relative_to(original)
        # Only parser binaries and provenance; no arbitrary plugin/config code.
        if relative.parts[0] not in ("parser", "parser-info", "licenses") and relative.name != "compiler.txt":
            continue
        if relative.parts[0] == "parser" and item.suffix not in (".so", ".dll", ".dylib"):
            raise Blocked("Unsupported parser input file: " + str(relative))
        before = file_digest(item)
        total += before["size_bytes"]
        if total > 64 * 1024 * 1024:
            raise Blocked("Standalone parser inputs exceed cap")
        destination = target / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        with item.open("rb") as src, destination.open("xb") as dst:
            shutil.copyfileobj(src, dst, 65536)
        if file_digest(item) != before or file_digest(destination) != before:
            raise Blocked("Parser input changed during staging")
        records.append({"path": relative.as_posix(), **before})
    return records


def runtime_command(nvim: Path, isolated: bool = True) -> list[str]:
    command = [str(nvim), "--headless", "-u", "NONE", "-i", "NONE", "--noplugin"]
    if isolated:
        # Neovim release packages keep bundled parsers under lib/nvim,
        # separately from share/nvim/runtime. Admit that declared package
        # directory explicitly, never restore the personal runtimepath.
        bundled = json.dumps(str(nvim.parent.parent / "lib" / "nvim"))
        command += ["--cmd", "lua local rt=assert(vim.env.VIMRUNTIME); "
                    "local paths={vim.fn.getcwd(),vim.fn.stdpath('data')..'/site',rt}; "
                    "local bundled=" + bundled + "; "
                    "if vim.fn.isdirectory(bundled)==1 then paths[#paths+1]=bundled end; "
                    "vim.opt.runtimepath=paths; vim.opt.packpath=paths"]
    return command


def lua_command(nvim: Path, test: str) -> list[str]:
    if Path(test).name != test or not test.endswith(".lua"):
        raise EvidenceError("Invalid planned test basename")
    return runtime_command(nvim) + ["-c", "lua local ok,e=pcall(dofile," + json.dumps("tests/"+test) +
        "); if not ok then io.stderr:write(tostring(e)..string.char(10)); vim.cmd('cquit 1') end", "-c", "qa!"]


def staged_inputs(stage: Path, tests: list[str]) -> list[dict]:
    paths = set(stage.glob("lua/**/*.lua")) | set(stage.glob("plugin/**/*.lua"))
    paths.update(stage / "tests" / name for name in tests + ["report_identity.lua", "test_runtime.lua",
        "evidence_preflight.lua", "run_evidence.py", "evidence_support.py", "evidence_plan.py", "test_evidence_workflow.py"])
    paths.add(stage / "tracker_full.bat")
    return [{"path": path.relative_to(stage).as_posix(), **file_digest(path)} for path in sorted(paths)]


def run(args: argparse.Namespace, source: Path | None = None) -> int:
    root = (source or Path(__file__).resolve().parents[1]).resolve()
    plan = PROFILES[args.profile]
    validate_profile(plan)
    tests = list(plan["tests"])
    if len(tests) != len(set(tests)):
        raise EvidenceError("Duplicate required case ID")
    run_id = uuid.uuid4().hex
    scratch_parent = args.scratch_dir.resolve() if args.scratch_dir else Path(tempfile.gettempdir()).resolve()
    if root == scratch_parent or root in scratch_parent.parents:
        raise EvidenceError("Scratch must be outside the source worktree")
    scratch_parent.mkdir(parents=True, exist_ok=True)
    scratch = Path(tempfile.mkdtemp(prefix="trackerhud-evidence-"+run_id[:8]+"-", dir=scratch_parent))
    payload = scratch / "payload"; payload.mkdir()
    logs = payload / "logs"; logs.mkdir()
    sandbox = scratch / "isolated"; sandbox.mkdir()
    env = clean_environment(sandbox)
    before, after, toolchain, source_files, parser_inputs = None, None, None, None, []
    stages, git_trace = [], []
    cases = [{"case_id": test, "required": True, "status": "NOT_RUN", "reason": "prerequisites pending"}
             for test in tests]
    automation, failure = "BLOCKED", None
    stage = scratch / "source"
    mirror = None
    manifest = {"schema": "trackerhud.evidence.v1", "run_id": run_id, "started_utc": utc(),
        "profile": args.profile, "expected_cases": tests, "cases": cases,
        "platform": {"system": platform.system(), "machine": platform.machine(), "python": sys.version},
        "scope": "bounded isolated Lua M1 developer automation",
        "cumulative_windows_batch": "NOT_RUN", "native_helper_build": "NOT_APPLICABLE (Lua source profile)",
        "independent_acceptance": "NOT_RUN", "release_acceptance": "HOLD",
        "custody": "fresh local source and installed-under-test clones; trusted toolchain; endpoint checks do not prove absence of transient hostile writes",
        "remote_freshness": "NOT_CHECKED (no network update or remote query)",
        "stages": stages, "source_checks": git_trace, "source_preflight": None, "source_postflight": None}

    def execute(name, command, cwd=root, timeout=None):
        result = capture(name, command, cwd, env, logs, timeout or args.stage_timeout, args.log_limit)
        stages.append(result)
        print(name + ": " + result["status"] + " exit=" + str(result["exit_code"]), flush=True)
        return result

    def require(result, reason, prerequisite=False):
        if result["status"] != "PASS":
            error = Blocked if prerequisite or result["status"] == "BLOCKED" else EvidenceError
            raise error(reason + ": " + str(result.get("reason") or result["exit_code"]))

    try:
        before = source_identity(root, env, logs=logs, trace=git_trace, prefix="preflight")
        manifest["source_preflight"] = before
        nvim_hint = args.nvim or os.environ.get("TRACKER_HUD_EVIDENCE_NVIM") or shutil.which("nvim")
        if not nvim_hint:
            raise Blocked("Neovim unavailable; no automatic installation permitted")
        try:
            nvim = Path(nvim_hint).resolve(strict=True)
            binary_before = file_digest(nvim)
        except (OSError, EvidenceError) as error:
            raise Blocked("Neovim prerequisite unavailable: " + str(error)) from error
        version = execute("nvim-version", [str(nvim), "--version"], timeout=30)
        require(version, "Neovim could not execute", prerequisite=True)
        data_probe = execute("isolated-paths", runtime_command(nvim, False) + ["-c",
            "lua io.stdout:write(vim.json.encode({data=vim.fn.stdpath('data'),config=vim.fn.stdpath('config'),"
            "state=vim.fn.stdpath('state'),cache=vim.fn.stdpath('cache')})..string.char(10))", "-c", "qa!"], timeout=30)
        require(data_probe, "Isolated paths probe failed")
        paths = json.loads((logs / data_probe["logs"]["stdout"]).read_text(encoding="utf-8"))
        if not all(Path(value).resolve().is_relative_to(sandbox) for value in paths.values()):
            raise Blocked("Neovim stdpath escaped the disposable environment")
        data_root = Path(paths["data"])
        parser_hint = args.parser_root or os.environ.get("TRACKER_HUD_EVIDENCE_PARSER_ROOT")
        if parser_hint:
            try:
                parser_inputs = copy_parsers(Path(parser_hint), data_root / "site")
            except (OSError, EvidenceError) as error:
                raise Blocked("Standalone parser prerequisite unavailable: " + str(error)) from error
        # No remote URL, no pull/fetch, and no checkout of the selected source.
        hooks = sandbox / "empty-hooks"; hooks.mkdir()
        for label, destination in (("source", stage), ("installed", data_root / "lazy" / "Tracker_HUD")):
            destination.parent.mkdir(parents=True, exist_ok=True)
            clone = execute("stage-"+label, ["git", "-c", "core.hooksPath="+str(hooks), "clone",
                "--quiet", "--no-hardlinks", "--no-checkout", "--config", "core.longpaths=true", "--", str(root), str(destination)], timeout=60)
            require(clone, "Local staging failed")
            checkout = execute("pin-"+label, ["git", "-c", "core.hooksPath="+str(hooks), "-c",
                "core.autocrlf=false", "-c", "core.longpaths=true", "-C", str(destination), "checkout", "--quiet", "--detach", before["commit"]], timeout=60)
            require(checkout, "Staged source pin failed")
            if git_output(destination,["rev-parse","HEAD"],env) != before["commit"] or git_output(
                    destination,["status","--porcelain=v1","--untracked-files=all"],env):
                raise Blocked("Disposable source/installed clone is not clean at the selected commit")
            manifest.setdefault("staged_sources", {})[label] = {
                "root": str(destination), "commit": before["commit"],
                "tree": git_output(destination,["rev-parse","HEAD^{tree}"],env), "clean": True}
            if manifest["staged_sources"][label]["tree"] != before["tree"]:
                raise EvidenceError("Staged tree differs from source pin")
            if label == "installed":
                mirror = destination
        source_files = staged_inputs(stage, tests)
        encoded(payload / "source-inputs.json", source_files)
        registration_text = (stage / "tests" / "run_tests.bat").read_text(encoding="utf-8")
        manifest["cumulative_registrations"] = len(re.findall(r'^call :run_(?:none|config) "', registration_text, re.M))
        # Repeat the original identity after staging, before dependent execution.
        if not same_source(before, source_identity(root,env,logs=logs,trace=git_trace,prefix="after-staging")):
            raise EvidenceError("Original source identity changed during staging")
        env["TRACKER_HUD_EVIDENCE_LANGUAGES"] = ",".join(plan["parsers"])
        preflight = execute("parser-preflight", lua_command(nvim,"evidence_preflight.lua"),stage,30)
        require(preflight, "Required Neovim/parser profile unavailable", prerequisite=preflight.get("exit_code") == 2)
        toolchain = json.loads((logs / preflight["logs"]["stdout"]).read_text(encoding="utf-8"))
        toolchain["executable"] = {"path": str(nvim), **binary_before}
        toolchain["standalone_parser_inputs"] = parser_inputs
        runtime = Path(toolchain["runtime"]).resolve(strict=True)
        trusted_roots = [runtime, runtime.parent, (data_root / "site").resolve()]
        for parser in toolchain["parsers"]:
            path = Path(parser["path"]).resolve(strict=True)
            # Bundled parsers may be adjacent to share/nvim/runtime under lib/.
            package_root = nvim.parent.parent
            if not any(path.is_relative_to(allowed) for allowed in trusted_roots + [package_root]):
                raise Blocked("Parser was selected outside the declared isolated/toolchain roots")
            parser.update(file_digest(path))
        encoded(payload / "toolchain.json", toolchain)
        identity = execute("identity-before",lua_command(nvim,"report_identity.lua"),stage)
        require(identity,"Real source/installed identity guard failed")
        require(execute("evidence-contract",[sys.executable,"-I","tests/test_evidence_workflow.py"],stage),
                "Evidence workflow contract failed")
        automation = "PASS"
        for case in cases:
            result = execute(case["case_id"].removesuffix(".lua"),lua_command(nvim,case["case_id"]),stage)
            case.update(status=result["status"], reason=result.get("reason"), exit_code=result["exit_code"])
            if result["status"] != "PASS":
                automation = "RED" if result["status"] == "RED" else "BLOCKED"
                failure = "Required test failed: " + case["case_id"]
                break
        for case in cases:
            if case["status"] == "NOT_RUN":
                case["reason"] = "earlier required stage failed"
        identity = execute("identity-after",lua_command(nvim,"report_identity.lua"),stage)
        if identity["status"] != "PASS":
            automation, failure = "RED", "Staged source/installed identity changed after execution"
        if file_digest(nvim) != binary_before:
            raise EvidenceError("Neovim executable changed during execution")
        for parser in toolchain["parsers"]:
            if file_digest(Path(parser["path"])) != {k: parser[k] for k in ("size_bytes","sha256")}:
                raise EvidenceError("Loaded parser changed during execution")
        if staged_inputs(stage, tests) != source_files:
            raise EvidenceError("Staged required inputs changed during execution")
    except Blocked as error:
        automation, failure = "BLOCKED", str(error)
        if before is None and error.identity is not None:
            manifest["source_preflight"] = error.identity
    except (EvidenceError, OSError, ValueError, KeyError) as error:
        automation, failure = "RED" if before else "BLOCKED", str(error)
    finally:
        try:
            after = source_identity(root, env, logs=logs, trace=git_trace, prefix="postflight")
            if before and not same_source(before, after):
                automation, failure = "RED", "Original source postflight identity differs"
        except (EvidenceError, OSError, ValueError) as error:
            after = getattr(error, "identity", None)
            if before:
                automation, failure = "RED", "Original source postflight failed: " + str(error)
            else:
                failure = failure or str(error)
        manifest.update(source_postflight=after, automation_status=automation,
            failure_reason=failure, ended_utc=utc(), observed_cases=[c["case_id"] for c in cases if c["status"] != "NOT_RUN"],
            windows_native_execution=("EXECUTED_BOUNDED_PROFILE" if any(c["status"] != "NOT_RUN" for c in cases) else "NOT_RUN")
                if os.name == "nt" else "NOT_RUN (non-Windows developer execution only)")
        for case in cases:
            if case["status"] == "NOT_RUN" and case["reason"] == "prerequisites pending":
                case["reason"] = "required prerequisite unavailable"
        observed_source = before or manifest["source_preflight"] or {}
        summary = ["TrackerHUD evidence: " + automation, "Profile: " + args.profile,
                   "Source: " + observed_source.get("commit", "UNKNOWN"),
                   "Tree: " + observed_source.get("tree", "UNKNOWN"),
                   "Cases: " + str(sum(c["status"]=="PASS" for c in cases)) + "/" + str(len(cases)) + " PASS",
                   "Failure: " + str(failure), "Cumulative Windows suite: NOT_RUN",
                   "Independent/release acceptance: NOT_RUN / HOLD"]
        (payload / "summary.txt").write_text("\n".join(summary)+"\n",encoding="utf-8",newline="\n")

    delivery = {"status": "FAILED", "retained_directory": str(scratch)}
    effective_exit = 0 if automation == "PASS" else 1 if automation == "RED" else 2
    try:
        archive = scratch / "evidence.zip"
        expected = package_evidence(payload, manifest, archive)
        destination = args.output_dir.resolve(strict=True) if args.output_dir else desktop_known_folder()
        if destination == root or root in destination.parents:
            raise EvidenceError("Evidence delivery must be outside the source tree")
        stem = "TrackerHUD_"+manifest["started_utc"].replace(":","").replace("-","").replace("+", "_")+"_"+(
            before["commit"][:7] if before else "unknown")+"_"+run_id
        delivery = {**publish_pair(archive,expected,destination,stem), "retained_directory": str(scratch)}
    except (EvidenceError, OSError, ValueError, zipfile.BadZipFile) as error:
        delivery["reason"] = str(error)
        effective_exit = 2
    encoded(scratch / "delivery.json", {"automation_status": automation, "delivery": delivery,
                                        "effective_exit": effective_exit})
    print(json.dumps({"automation_status": automation, "delivery": delivery,
                      "effective_exit": effective_exit},indent=2),flush=True)
    return effective_exit


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("entry", nargs="?", choices=["evidence"], help="Batch dispatcher marker")
    parser.add_argument("--nvim", type=Path, help="Explicit standalone executable; default env or PATH")
    parser.add_argument("--parser-root", type=Path, help="Standalone parser binaries/provenance; never a Lazy profile")
    parser.add_argument("--profile", choices=PROFILES, default="lua-m1")
    parser.add_argument("--output-dir", type=Path, help="Explicit developer delivery directory; default Windows Desktop Known Folder")
    parser.add_argument("--scratch-dir", type=Path, help="Per-run parent outside source; default OS temporary directory")
    parser.add_argument("--stage-timeout", type=float, default=120)
    parser.add_argument("--log-limit", type=int, default=4*1024*1024)
    args=parser.parse_args()
    if args.stage_timeout <= 0 or args.stage_timeout > 600 or not 1024 <= args.log_limit <= 8*1024*1024:
        parser.error("Stage/output bounds are invalid")
    return run(args)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (EvidenceError, OSError, ValueError) as error:
        print("BLOCKED before evidence initialization: " + str(error),file=sys.stderr)
        raise SystemExit(2)
