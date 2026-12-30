"""Bounded local evidence primitives. No network, profile update or source cleanup.

The final ZIP/sidecar pair is deliberately NOT advertised as an atomic pair.
Each destination is created exclusively and re-read. Partial delivery is a
failure with retained recovery bytes, never a reason to overwrite a file.
"""
from __future__ import annotations

import ctypes
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import stat
import subprocess
import threading
import tempfile
import time
import uuid
import zipfile

MAX_MEMBER = 8 * 1024 * 1024
MAX_PACKAGE = 64 * 1024 * 1024


class EvidenceError(RuntimeError):
    pass


class Blocked(EvidenceError):
    def __init__(self, message: str, identity: dict | None = None):
        super().__init__(message)
        self.identity = identity


def utc() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="milliseconds")


def regular(path: Path) -> os.stat_result:
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode) or path.is_symlink():
        raise EvidenceError(f"Not a regular evidence input: {path}")
    return info


def file_digest(path: Path, limit: int = MAX_PACKAGE) -> dict:
    before = regular(path)
    if before.st_size > limit:
        raise EvidenceError(f"Input exceeds byte cap ({limit}): {path}")
    digest = hashlib.sha256()
    size = 0
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(65536), b""):
            size += len(block)
            if size > limit:
                raise EvidenceError(f"Input grew beyond byte cap: {path}")
            digest.update(block)
    after = regular(path)
    if (before.st_dev, before.st_ino, before.st_size, before.st_mtime_ns) != (
            after.st_dev, after.st_ino, after.st_size, after.st_mtime_ns):
        raise EvidenceError(f"Input changed while hashing: {path}")
    return {"size_bytes": size, "sha256": digest.hexdigest()}


def clean_environment(root: Path) -> dict[str, str]:
    """Build a disposable environment without reading/changing the real profile."""
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith(
        ("GIT_", "NVIM_", "LUA_", "VIM", "PYTHON")) and k.upper() != "EXINIT"}
    for variable, suffix in {
        "HOME": "home", "USERPROFILE": "home", "APPDATA": "roaming",
        "LOCALAPPDATA": "local", "XDG_CONFIG_HOME": "config", "XDG_DATA_HOME": "data",
        "XDG_STATE_HOME": "state", "XDG_CACHE_HOME": "cache", "TMP": "temp", "TEMP": "temp",
    }.items():
        directory = root / suffix
        directory.mkdir(parents=True, exist_ok=True)
        env[variable] = str(directory)
    env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
               GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0")
    return env


def kill_tree(process: subprocess.Popen) -> None:
    if os.name == "nt":
        taskkill = Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32" / "taskkill.exe"
        try:
            subprocess.run([str(taskkill), "/PID", str(process.pid), "/T", "/F"],
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=10, check=False)
        except (OSError, subprocess.TimeoutExpired):
            process.kill()
    else:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass


def capture(name: str, command: list[str], cwd: Path, env: dict[str, str],
            logs: Path, timeout: float = 120, cap: int = 4 * 1024 * 1024) -> dict:
    if not re.fullmatch(r"[A-Za-z0-9_.-]+", name) or timeout <= 0 or cap <= 0:
        raise ValueError("Invalid stage name or process bound")
    logs.mkdir(parents=True, exist_ok=True)
    started, clock = utc(), time.monotonic()
    paths = {channel: logs / f"{name}.{channel}.log" for channel in ("stdout", "stderr")}
    # Reserve both logs before executing a stage. Failed logging cannot leave
    # an unrecorded process running or overwrite prior evidence.
    outputs = {}
    try:
        for channel, path in paths.items():
            outputs[channel] = path.open("xb")
    except OSError:
        for stream in outputs.values():
            stream.close()
        raise
    overflow, io_errors = threading.Event(), []
    status, reason, code = "RED", None, None
    options = {"start_new_session": True} if os.name != "nt" else {
        "creationflags": subprocess.CREATE_NEW_PROCESS_GROUP}
    try:
        # Windows CreateProcess does not reliably use the child PATH for
        # executable search. Resolve the selected tool before launch so a
        # missing isolated prerequisite cannot silently use the parent PATH.
        if not Path(command[0]).is_absolute():
            executable = shutil.which(command[0], path=env.get("PATH", ""))
            if not executable:
                raise FileNotFoundError("Executable unavailable in selected PATH: " + command[0])
            command = [str(Path(executable).resolve(strict=True)), *command[1:]]
        process = subprocess.Popen(command, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, **options)
    except OSError as error:
        outputs["stderr"].write((str(error) + "\n").encode("utf-8"))
        for stream in outputs.values():
            stream.close()
        return {"name": name, "command": command, "status": "BLOCKED", "reason": str(error),
                "exit_code": None, "started_utc": started, "ended_utc": utc(),
                "elapsed_seconds": time.monotonic() - clock,
                "logs": {k: str(v.name) for k, v in paths.items()}}

    def drain(stream, output):
        used = 0
        try:
            with output:
                while True:
                    chunk = stream.read(8192)
                    if not chunk:
                        break
                    available = max(0, cap - used)
                    output.write(chunk[:available])
                    used += len(chunk)
                    if used > cap:
                        overflow.set()
        except (OSError, ValueError) as error:
            io_errors.append(str(error)); overflow.set()
        finally:
            stream.close()

    readers = [threading.Thread(target=drain, args=(stream, outputs[channel]), daemon=True)
               for channel, stream in (("stdout", process.stdout), ("stderr", process.stderr))]
    for thread in readers:
        thread.start()
    while process.poll() is None:
        if overflow.is_set():
            reason = "output byte cap exceeded"; kill_tree(process); break
        if time.monotonic() - clock > timeout:
            reason = "stage timeout"; kill_tree(process); break
        time.sleep(0.02)
    try:
        code = process.wait(timeout=10)
    except subprocess.TimeoutExpired:
        reason = "process termination incomplete"; process.kill()
    for thread in readers:
        thread.join(timeout=2)
    if any(thread.is_alive() for thread in readers):
        reason = "unfinished descendant output"; kill_tree(process)
        for thread in readers:
            thread.join(timeout=2)
    if io_errors:
        reason = "log write failure: " + "; ".join(io_errors)
    if overflow.is_set() and not reason:
        reason = "output byte cap exceeded"
    if code == 0 and reason is None:
        status = "PASS"
    return {"name": name, "command": command, "status": status, "reason": reason,
            "exit_code": code, "started_utc": started, "ended_utc": utc(),
            "elapsed_seconds": round(time.monotonic() - clock, 6),
            "output_limited": overflow.is_set(), "cwd": str(cwd),
            "timeout_seconds": timeout, "output_cap_per_channel": cap,
            "logs": {k: str(v.name) for k, v in paths.items()}}


def git_output(root: Path, args: list[str], env: dict[str, str],
               logs: Path | None = None, trace: list | None = None, prefix: str = "git") -> str:
    command = ["git", "--no-optional-locks", "-c", "core.fsmonitor=false",
               "-c", "core.longpaths=true", "-C", str(root), *args]
    with tempfile.TemporaryDirectory(prefix="trackerhud-git-") as temporary:
        output = logs or Path(temporary)
        name = prefix + "-" + str(len(trace) if trace is not None else 0)
        record = capture(name, command, root, env, output, timeout=30, cap=4 * 1024 * 1024)
        if trace is not None:
            trace.append(record)
        stdout = (output / record["logs"]["stdout"]).read_bytes()
        stderr = (output / record["logs"]["stderr"]).read_bytes()
        if record["status"] != "PASS":
            raise Blocked("Git failed: " + " ".join(args) + ": " + str(record.get("reason") or "")
                          + " " + stderr[:4096].decode("utf-8", "replace"))
        return stdout.decode("utf-8", "strict").rstrip("\r\n")


def source_identity(root: Path, env: dict[str, str], allowed_branch: str = "dev",
                    logs: Path | None = None, trace: list | None = None, prefix: str = "git") -> dict:
    def git(args):
        return git_output(root, args, env, logs, trace, prefix)
    root = root.resolve(strict=True)
    actual = Path(git(["rev-parse", "--show-toplevel"])).resolve(strict=True)
    if actual != root:
        raise Blocked("Wrong worktree root; refusing fallback to another checkout")
    sha = git(["rev-parse", "--verify", "HEAD^{commit}"])
    tree = git(["rev-parse", "--verify", sha + "^{tree}"])
    branch = git(["symbolic-ref", "--quiet", "--short", "HEAD"])
    status = git(["status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none"])
    if not re.fullmatch("[0-9a-f]{40}", sha) or not re.fullmatch("[0-9a-f]{40}", tree):
        raise Blocked("Incomplete Git commit/tree identity")
    observed = {"repository": "Ebdsaleh/Tracker_HUD", "root": str(root), "branch": branch,
                "commit": sha, "tree": tree, "clean": not bool(status),
                "porcelain": status, "observed_utc": utc(), "admitted": False}
    if branch != allowed_branch:
        raise Blocked("Unauthorised evidence branch: " + branch, observed)
    if status:
        raise Blocked("Source worktree is dirty; no test stages started\n" + status[:8192], observed)
    files = git(["ls-files", "--stage"])
    if any(line.startswith("160000 ") for line in files.splitlines()):
        raise Blocked("Submodule materialization is not qualified by this Lua evidence profile", observed)
    if any(line.startswith("120000 ") for line in files.splitlines()):
        raise Blocked("Tracked symbolic links are not qualified staged source inputs", observed)
    flags = git(["ls-files", "-v"])
    if any(line and (line[0].islower() or line.startswith("S ")) for line in flags.splitlines()):
        raise Blocked("Skip-worktree/assume-unchanged source flags prevent clean-source admission", observed)
    observed["admitted"] = True
    return observed


def same_source(before: dict, after: dict) -> bool:
    return all(before.get(k) == after.get(k) for k in ("root", "branch", "commit", "tree", "clean", "admitted"))


def desktop_known_folder() -> Path:
    if os.name != "nt":
        raise Blocked("Windows Desktop Known Folder is unavailable; developer runs require --output-dir")
    from ctypes import wintypes

    class GUID(ctypes.Structure):
        _fields_ = [("Data1", wintypes.DWORD), ("Data2", wintypes.WORD),
                    ("Data3", wintypes.WORD), ("Data4", ctypes.c_ubyte * 8)]

    folder = GUID.from_buffer_copy(uuid.UUID("B4BFCC3A-DB2C-424C-B029-7FE99A87C641").bytes_le)
    result = ctypes.c_wchar_p()
    shell = ctypes.WinDLL("shell32", use_last_error=True)
    shell.SHGetKnownFolderPath.argtypes = [ctypes.POINTER(GUID), wintypes.DWORD,
                                          wintypes.HANDLE, ctypes.POINTER(ctypes.c_wchar_p)]
    shell.SHGetKnownFolderPath.restype = ctypes.c_long
    code = shell.SHGetKnownFolderPath(ctypes.byref(folder), 0, None, ctypes.byref(result))
    if code != 0:
        raise Blocked(f"Desktop Known Folder lookup failed: HRESULT {code:#x}")
    try:
        path = Path(result.value).resolve(strict=True)
        if not path.is_dir():
            raise Blocked("Desktop Known Folder is not a directory")
        return path
    finally:
        ole = ctypes.WinDLL("ole32")
        ole.CoTaskMemFree.argtypes = [ctypes.c_void_p]
        ole.CoTaskMemFree(ctypes.cast(result, ctypes.c_void_p))


def safe_relative(name: str) -> bool:
    path = Path(name)
    return (not path.is_absolute() and "\\" not in name and ":" not in name
            and all(part not in ("", ".", "..") for part in name.split("/")))


def member_inventory(directory: Path) -> list[dict]:
    records, total = [], 0
    for path in sorted(directory.rglob("*")):
        if path.is_symlink():
            raise EvidenceError("Symlink in evidence directory")
        if path.is_dir():
            continue
        name = path.relative_to(directory).as_posix()
        if not safe_relative(name) or name == "manifest.json":
            raise EvidenceError("Invalid or recursive evidence member: " + name)
        item = {"path": name, **file_digest(path, MAX_MEMBER)}
        total += item["size_bytes"]
        if total > MAX_PACKAGE:
            raise EvidenceError("Aggregate evidence cap exceeded")
        records.append(item)
    return records


def verify_zip(archive: Path, expected: list[dict]) -> None:
    file_digest(archive)
    wanted = {r["path"]: r for r in expected}
    if len(wanted) != len(expected):
        raise EvidenceError("Duplicate expected ZIP members")
    with zipfile.ZipFile(archive) as package:
        if len(package.infolist()) != len(wanted) or set(package.namelist()) != set(wanted):
            raise EvidenceError("ZIP inventory mismatch")
        for info in package.infolist():
            record = wanted[info.filename]
            if not safe_relative(info.filename) or info.file_size != record["size_bytes"]:
                raise EvidenceError("Unsafe or wrong-size ZIP member")
            digest, size = hashlib.sha256(), 0
            with package.open(info) as stream:
                for block in iter(lambda: stream.read(65536), b""):
                    size += len(block)
                    if size > MAX_MEMBER:
                        raise EvidenceError("ZIP member exceeds bound")
                    digest.update(block)
            if size != record["size_bytes"] or digest.hexdigest() != record["sha256"]:
                raise EvidenceError("ZIP member checksum mismatch: " + info.filename)


def package_evidence(directory: Path, manifest: dict, archive: Path) -> list[dict]:
    members = member_inventory(directory)
    manifest["members"] = members
    encoded = (json.dumps(manifest, ensure_ascii=True, indent=2) + "\n").encode("utf-8")
    if len(encoded) > MAX_MEMBER:
        raise EvidenceError("Manifest exceeds cap")
    with (directory / "manifest.json").open("xb") as stream:
        stream.write(encoded)
    expected = [*members, {"path": "manifest.json", **file_digest(directory / "manifest.json", MAX_MEMBER)}]
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as package:
        for entry in expected:
            package.write(directory / entry["path"], entry["path"])
    verify_zip(archive, expected)
    return expected


def copy_exclusive(source: Path, destination: Path) -> None:
    regular(source)
    with source.open("rb") as src, destination.open("xb") as dst:
        shutil.copyfileobj(src, dst, 65536)
        dst.flush()
        os.fsync(dst.fileno())


def publish_pair(archive: Path, expected: list[dict], destination: Path,
                 stem: str, recover: bool = False) -> dict:
    if not re.fullmatch(r"[A-Za-z0-9_.-]+", stem):
        raise EvidenceError("Unsafe package stem")
    destination = destination.resolve(strict=True)
    if not destination.is_dir():
        raise EvidenceError("Delivery directory unavailable")
    verify_zip(archive, expected)
    original = file_digest(archive)
    final = destination / (stem + ".zip")
    side = destination / (stem + ".zip.sha256")
    side_bytes = (original["sha256"] + "  " + final.name + "\n").encode("ascii")
    if recover and final.exists():
        if file_digest(final) != original:
            raise EvidenceError("Recovery ZIP differs; existing destination preserved")
    else:
        copy_exclusive(archive, final)
    if recover and side.exists():
        if regular(side).st_size != len(side_bytes):
            raise EvidenceError("Recovery checksum size differs")
        if side.read_bytes() != side_bytes:
            raise EvidenceError("Recovery checksum differs; existing destination preserved")
    else:
        with side.open("xb") as stream:
            stream.write(side_bytes); stream.flush(); os.fsync(stream.fileno())
    if file_digest(final) != original:
        raise EvidenceError("Published ZIP readback mismatch")
    verify_zip(final, expected)
    if regular(side).st_size != len(side_bytes):
        raise EvidenceError("Published checksum size differs")
    if side.read_bytes() != side_bytes:
        raise EvidenceError("Published checksum readback mismatch")
    return {"status": "VERIFIED", "zip": str(final), "sidecar": str(side),
            **original, "pair_is_atomic": False}
