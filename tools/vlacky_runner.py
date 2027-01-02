#!/usr/bin/env python3
"""Shared test runner (opt-in, standard library only; Stage B).

This module is the cross-platform counterpart of ``tests/run.ps1``. The
PowerShell runner stays the default and is untouched; this runner is
available behind ``python tools/vlacky.py test ...`` and must preserve its
observable contract: fixed preflight order, one-shot import with the same
acceptance gate, profiles/timeouts, parallel queue, ``results.json``
schema, check-manifest environment variables, process-tree cleanup and
the ``user://world.json`` save guards.

Platform process trees:

- POSIX: every Godot process gets its own session
  (``start_new_session=True``). Descendants are tracked by PID + start
  time (``/proc/<pid>/stat`` field 22) while the root runs. Cleanup sends
  SIGTERM to the process group, waits, then SIGKILL, and verifies the
  group and tracked set are empty. An unverifiable cleanup is a failure,
  never a success.
- Windows: a narrow PowerShell supervisor
  (``tools/win32-test-supervisor.ps1``) owns the existing Win32 job
  object + CIM tracking helpers from ``tests/godot-import.ps1``. Python
  only launches it and, on timeout/interruption, creates a control file
  it polls. The supervisor performs the verified tree stop itself.

Exit codes: 0 = all suites passed, 1 = a suite/preflight/import or
environment failure, 2 = usage error (including the check-manifest
single-suite file rule), 130 = interrupted (process trees cleaned up,
no ``results.json``). See ``docs/dev/linux-wsl.md`` and
``docs/dev/testing.md`` for usage and limitations.

Stage C reuses the same backend and preflight for opt-in one-shot
Godot jobs behind ``simulate-building``, ``simulate-play``,
``performance-probe`` and ``capture`` (see the Stage C section below).
"""
from __future__ import annotations

import bisect
import hashlib
import html
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from collections import deque
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable, Dict, List, Mapping, Optional, Sequence, Tuple

sys.dont_write_bytecode = True

import vlacky  # noqa: E402  (sibling tool module: doctor + Godot resolution)

# --- Runner tables: keep in sync with tests/run.ps1 -----------------------
# tests/run.ps1 is the single source of truth until parity is proven; the
# parity test in tools/test_vlacky_runner.py parses it and compares.
# Profile lists are static LPT orders (see tests/run.ps1 comments).

PROFILES: Dict[str, List[str]] = {
    "Quick": ["world_store", "advanced_play", "continuous_erasing", "building", "world_input"],
    "Full": ["play_traffic", "play_roads", "play_free_drive", "play_world", "view_models", "building",
             "world_store", "advanced_play", "world_input", "view_core", "astronomy",
             "view_ui", "view_cache", "zoom", "erasing", "track_connections",
             "continuous_erasing", "loading", "station_placement"],
    "Navigation": ["world_input", "zoom"],
    "Railway": ["erasing", "track_connections", "continuous_erasing"],
    "Cargo": ["loading", "station_placement"],
    "Saving": ["world_store"],
    "UI": ["view_models", "building", "world_input", "view_core", "astronomy",
           "view_ui", "view_cache"],
    "Play": ["play_traffic", "play_roads", "play_free_drive", "play_world", "advanced_play"],
    "Astronomy": ["astronomy"],
    "Performance": ["perf_timing"],
    "Simulation": ["building_simulation"],
    "Story": ["story_simulation"],
}

KNOWN_SUITES: Tuple[str, ...] = (
    "world_input", "building", "loading", "station_placement", "track_connections",
    "erasing", "zoom", "continuous_erasing", "world_store", "advanced_play",
    "play_world", "play_roads", "play_free_drive", "play_traffic", "building_simulation",
    "story_simulation", "view_core", "view_ui", "astronomy", "view_models",
    "view_cache", "perf_timing",
)

DEFAULT_SUITE_TIMEOUT = 30
SUITE_TIMEOUTS: Dict[str, int] = {
    "play_traffic": 600,
    "play_roads": 600,
    "play_free_drive": 600,
    "advanced_play": 150,
    "play_world": 450,
    "advanced_play:smoke": 30,
    "world_store": 210,
    "view_core": 180,
    "view_ui": 150,
    "astronomy": 150,
    "view_models": 300,
    "view_cache": 90,
    "perf_timing": 60,
    "building": 150,
    "world_input": 180,
    "building_simulation": 180,
    "story_simulation": 180,
}

IMPORT_TIMEOUT_SECONDS = 90
POLL_SECONDS = 0.02
TRACK_INTERVAL_SECONDS = 0.1
TERMINATE_GRACE_SECONDS = 2.0
CLEANUP_VERIFY_SECONDS = 5.0
MAX_TREE_KILL_ATTEMPTS = 3
IMPORT_STABILITY_DELAY_SECONDS = 0.25
GIT_TIMEOUT_SECONDS = 180

EXIT_PASS = 0
EXIT_FAIL = 1
EXIT_USAGE = 2
EXIT_INTERRUPTED = 130


class RunnerError(Exception):
    """Environment/configuration failure reported like a PowerShell throw."""

    def __init__(self, message: str, exit_code: int = EXIT_FAIL) -> None:
        super().__init__(message)
        self.exit_code = exit_code


class _Interrupted(Exception):
    pass


def _resolve_timeout_scale(scale, environ: Mapping[str, str]) -> float:
    """Validated timeout scale for this run (CLI wins over env, else 1)."""
    try:
        return vlacky.resolve_timeout_scale(scale, environ)
    except ValueError as exc:
        raise RunnerError(str(exc), exit_code=EXIT_USAGE)


def scaled_import_timeout(scale: float) -> int:
    """The --import limit multiplied by the timeout scale."""
    return vlacky.scaled_timeout_seconds(IMPORT_TIMEOUT_SECONDS, scale)


def get_suite_timeout(name: str, smoke: bool, override: int = 0,
                      scale: float = 1.0) -> int:
    """Per-suite limit: an explicit override stays absolute; otherwise
    the table default (kept in sync with tests/run.ps1) is multiplied
    by the timeout scale."""
    if override > 0:
        return override
    key = "%s:smoke" % name if smoke else name
    base = SUITE_TIMEOUTS.get(key, DEFAULT_SUITE_TIMEOUT)
    return vlacky.scaled_timeout_seconds(
        base, vlacky.parse_timeout_scale(scale, "--timeout-scale"))


def format_profile_list() -> str:
    lines = []
    for name, suites in PROFILES.items():
        suffix = " (advanced_play: smoke)" if name == "Quick" else ""
        lines.append("%s: %s%s" % (name, ", ".join(suites), suffix))
    return "\n".join(lines) + "\n"


# --- Source provenance (port of tools/provenance-common.ps1) --------------


@dataclass
class GitResult:
    ok: bool
    output: bytes = b""
    detail: str = ""
    code: Optional[int] = None
    kind: str = ""


GitRunner = Callable[[Sequence[str]], GitResult]

# Variables that must never leak into any child process (fix round 2,
# item 3): Android signing secrets, the device-lock inheritance
# token, and adb-server inheritance variables (a server is always
# passed explicitly with -H/-P instead).
SCRUBBED_ENV_NAMES = frozenset({
    "VLACKY_ANDROID_KEYSTORE_PATH", "VLACKY_ANDROID_KEYSTORE_ALIAS",
    "VLACKY_ANDROID_KEYSTORE_PASSWORD",
    "VLACKY_ANDROID_KEYSTORE_PASSWORD_FILE",
    "GODOT_ANDROID_KEYSTORE_RELEASE_PATH",
    "GODOT_ANDROID_KEYSTORE_RELEASE_USER",
    "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD",
    "VLACKY_SIGNER_KS_PASS", "VLACKY_SIGNER_KEY_PASS",
    "VLACKY_ADB_LOCK_TOKEN", "ADB_SERVER_SOCKET",
})
SCRUBBED_ENV_PREFIXES = ("VLACKY_ANDROID_KEYSTORE_", "VLACKY_SIGNER_",
                         "ANDROID_ADB_SERVER_")


def scrubbed_environ(environ: Mapping[str, str]) -> dict:
    """Copy of ``environ`` without variables that must never reach a
    child process. Created once at each command's entry and used for
    every child (git, process scans, wslpath, tools, holder)."""
    return {
        name: value for name, value in environ.items()
        if name not in SCRUBBED_ENV_NAMES
        and not name.startswith(SCRUBBED_ENV_PREFIXES)
    }


def make_default_git_runner(root: Path, which: vlacky.WhichCommand,
                            env: Optional[Mapping[str, str]] = None
                            ) -> GitRunner:
    git_path = which("git")

    def run(args: Sequence[str]) -> GitResult:
        if not git_path:
            return GitResult(False, b"", "git executable not found on PATH", None,
                             "git-unavailable")
        try:
            proc = subprocess.run(
                [git_path, "-C", str(root)] + list(args),
                stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                timeout=GIT_TIMEOUT_SECONDS, env=env,
            )
        except (OSError, subprocess.TimeoutExpired) as exc:
            return GitResult(False, b"", str(exc), None, "git-failed")
        if proc.returncode != 0:
            combined = (proc.stdout + proc.stderr).decode("utf-8", errors="replace")
            detail = " ".join(line.strip() for line in combined.splitlines()
                              if line.strip())
            return GitResult(False, proc.stdout, detail, proc.returncode, "git-failed")
        return GitResult(True, proc.stdout, "", 0)

    return run


def _code_text(code: Optional[int]) -> str:
    return "" if code is None else str(code)


@dataclass
class Provenance:
    commit: Optional[str] = None
    dirty: Optional[bool] = None
    diff_hash: Optional[str] = None
    status: str = "unverified"
    reason: Optional[str] = None

    def to_fields(self) -> Dict[str, object]:
        return {"Commit": self.commit, "Dirty": self.dirty,
                "DiffHash": self.diff_hash, "Status": self.status,
                "Reason": self.reason}


def get_source_provenance(root: Path, git_runner: GitRunner) -> Provenance:
    """Port of Get-SourceProvenance with identical reasons and DiffHash."""
    commit_result = git_runner(["rev-parse", "HEAD"])
    if not commit_result.ok:
        detail = ": %s" % commit_result.detail if commit_result.detail else ""
        if commit_result.kind == "git-unavailable":
            reason = "git unavailable%s" % detail
        else:
            reason = ("commit unavailable (git rev-parse HEAD failed, exit %s)%s"
                      % (_code_text(commit_result.code), detail))
        return Provenance(status="unverified", reason=reason)
    commit = commit_result.output.decode("utf-8", errors="replace").strip()
    if not re.fullmatch(r"[0-9a-fA-F]{40}", commit):
        return Provenance(status="unverified", reason=(
            "commit unavailable (git rev-parse HEAD returned no full SHA)"))

    status_result = git_runner(["-c", "core.quotepath=false", "status",
                                 "--porcelain", "-uall"])
    if not status_result.ok:
        detail = ": %s" % status_result.detail if status_result.detail else ""
        return Provenance(commit=commit, status="unverified", reason=(
            "worktree status unavailable (git status failed, exit %s)%s"
            % (_code_text(status_result.code), detail)))
    status_text = "\n".join(
        status_result.output.decode("utf-8", errors="replace").splitlines())
    dirty = bool(status_text.strip())
    if not dirty:
        return Provenance(commit=commit, dirty=False, diff_hash=None,
                          status="verified", reason=None)

    diff_result = git_runner(["-c", "core.quotepath=false", "diff", "--binary",
                              "--no-color", "--no-ext-diff", "HEAD"])
    if not diff_result.ok:
        detail = ": %s" % diff_result.detail if diff_result.detail else ""
        return Provenance(commit=commit, dirty=True, status="unverified", reason=(
            "diff hash unavailable (git diff --binary HEAD failed, exit %s)%s"
            % (_code_text(diff_result.code), detail)))

    digest = hashlib.sha256()
    failure: Optional[str] = None
    try:
        digest.update((status_text + "\n--- diff --binary HEAD ---\n").encode("utf-8"))
        digest.update(diff_result.output)
        digest.update(b"\n--- untracked ---\n")
        for line in status_text.split("\n"):
            if not line.startswith("?? "):
                continue
            relative = line[3:].strip('"')
            full = root / relative
            if not full.is_file():
                failure = ("diff hash unavailable: untracked file '%s' is missing "
                           "or not a regular file" % relative)
                break
            try:
                data = full.read_bytes()
            except OSError as exc:
                failure = ("diff hash unavailable: untracked file '%s' cannot be "
                           "read (locked or unreadable): %s" % (relative, exc))
                break
            digest.update(relative.encode("utf-8") + b"\x00")
            digest.update(data)
            digest.update(b"\x00")
    except OSError as exc:  # pragma: no cover - defensive
        failure = "diff hash unavailable: %s" % exc
    if failure:
        return Provenance(commit=commit, dirty=True, status="unverified",
                          reason=failure)
    return Provenance(commit=commit, dirty=True,
                      diff_hash=digest.hexdigest()[:12], status="verified",
                      reason=None)


def _bool_text(value: Optional[bool]) -> str:
    return str(bool(value)) if value is not None else ""


def compare_source_provenance(start: Optional[Provenance],
                              end: Optional[Provenance]):
    """Port of Compare-SourceProvenance. Returns (same, reason)."""
    if start is None:
        return False, "source provenance unavailable at start"
    if end is None:
        return False, "source provenance unavailable after run"
    if start.status != "verified":
        detail = start.reason or ("status " + start.status)
        return False, "start provenance unverified: %s" % detail
    if end.status != "verified":
        detail = end.reason or ("status " + end.status)
        return False, "end provenance unverified: %s" % detail
    start_hash = start.diff_hash or "none"
    end_hash = end.diff_hash or "none"
    if (start.commit != end.commit or bool(start.dirty) != bool(end.dirty)
            or start_hash != end_hash):
        reason = ("tree changed during run: HEAD %s dirty %s diffhash %s -> "
                  "HEAD %s dirty %s diffhash %s"
                  % (start.commit, _bool_text(start.dirty), start_hash,
                     end.commit, _bool_text(end.dirty), end_hash))
        return False, reason
    return True, None


def get_source_provenance_after_run(start: Optional[Provenance], root: Path,
                                    git_runner: GitRunner) -> Provenance:
    end = get_source_provenance(root, git_runner)
    same, reason = compare_source_provenance(start, end)
    if same:
        return end
    if start is not None and start.commit:
        commit, dirty, diff_hash = start.commit, start.dirty, start.diff_hash
    else:
        commit, dirty, diff_hash = end.commit, end.dirty, end.diff_hash
    return Provenance(commit=commit, dirty=dirty, diff_hash=diff_hash,
                      status="unverified", reason=reason)


def git_status_entry_paths(git_runner: GitRunner) -> Optional[set]:
    """Porcelain path set, or None when git status is unavailable.

    Uses ``-z`` (NUL-delimited records, no quoting): a rename/copy
    record is ``XY new\\0old\\0`` — both paths are added, and a
    filename containing `` -> `` is never mistaken for a rename.
    """
    result = git_runner(["-c", "core.quotepath=false", "status",
                         "--porcelain", "-z", "-uall"])
    if not result.ok:
        return None
    text = result.output.decode("utf-8", errors="replace")
    tokens = text.split("\x00")
    paths = set()
    index = 0
    while index < len(tokens):
        token = tokens[index]
        index += 1
        if len(token) <= 3:
            continue
        paths.add(token[3:])
        if "R" in token[:2] or "C" in token[:2]:
            if index < len(tokens):
                if tokens[index]:
                    paths.add(tokens[index])
                index += 1
    return paths


# --- user://world.json save guards ----------------------------------------
# Paths follow Get-ProjectUserWorldPath / Get-ProjectDevUserWorldPath.
# Linux paths were confirmed with an isolated Godot probe using the
# project settings (editor override for the development dir, base
# settings for the release dir): dev is directly
# $XDG_DATA_HOME/<custom_user_dir_name.editor>/world.json and the
# release dir is $XDG_DATA_HOME/godot/app_userdata/<config/name>/.


@dataclass
class WorldState:
    path: str = ""
    exists: bool = False
    sha256: Optional[str] = None
    length: Optional[int] = None
    error: Optional[str] = None


def _project_godot_text(root: Path) -> str:
    try:
        return (root / "project.godot").read_text(encoding="utf-8",
                                                   errors="replace")
    except OSError:
        return ""


def xdg_data_home(environ: Mapping[str, str]) -> Path:
    value = environ.get("XDG_DATA_HOME") or ""
    if value and Path(value).is_absolute():
        return Path(value)
    home = environ.get("HOME") or str(Path.home())
    return Path(home) / ".local" / "share"


def _project_name(text: str) -> str:
    match = re.search(r"(?m)^config/name=\"([^\"]+)\"", text)
    return match.group(1) if match else ""


def _dev_user_dir_name(text: str) -> Optional[str]:
    enabled = re.search(r"(?m)^config/use_custom_user_dir\.editor=(\w+)", text)
    named = re.search(r"(?m)^config/custom_user_dir_name\.editor=\"([^\"]+)\"", text)
    if not enabled or enabled.group(1) != "true" or not named:
        return None
    name = named.group(1)
    if not name or re.search(r"[\\/:]", name):
        return None
    return name


def real_user_world_path(root: Path, environ: Mapping[str, str],
                         platform_name: str) -> Optional[Path]:
    name = _project_name(_project_godot_text(root))
    if not name:
        return None
    if platform_name == "win32":
        appdata = environ.get("APPDATA") or ""
        if not appdata:
            return None
        return Path(appdata) / "Godot" / "app_userdata" / name / "world.json"
    if platform_name.startswith("linux"):
        return xdg_data_home(environ) / "godot" / "app_userdata" / name / "world.json"
    return None


def dev_user_world_path(root: Path, environ: Mapping[str, str],
                        platform_name: str) -> Optional[Path]:
    dev_name = _dev_user_dir_name(_project_godot_text(root))
    if not dev_name:
        return None
    if platform_name == "win32":
        appdata = environ.get("APPDATA") or ""
        if not appdata:
            return None
        return Path(appdata) / dev_name / "world.json"
    if platform_name.startswith("linux"):
        return xdg_data_home(environ) / dev_name / "world.json"
    return None


def get_world_state(path: Optional[Path]) -> WorldState:
    if not path:
        return WorldState(path="", exists=False, error="user world path unavailable")
    if not path.is_file():
        return WorldState(path=str(path), exists=False)
    try:
        data = path.read_bytes()
        return WorldState(path=str(path), exists=True,
                          sha256=hashlib.sha256(data).hexdigest(),
                          length=len(data))
    except OSError as exc:
        return WorldState(path=str(path), exists=True, error=str(exc))


def compare_world_state(before: Optional[WorldState],
                        after: Optional[WorldState]):
    """Port of Compare-UserWorldState. Returns (changed, detail)."""
    if before is None or after is None:
        return True, "user world snapshot unavailable"
    if before.error or after.error:
        return True, ("user world snapshot failed: before '%s', after '%s'"
                      % (before.error or "", after.error or ""))
    if not before.exists and not after.exists:
        return False, "user world absent before and after"
    if before.exists != after.exists:
        return True, ("user world existence changed: before %s, after %s"
                      % (before.exists, after.exists))
    if before.sha256 != after.sha256 or before.length != after.length:
        return True, ("user world content changed: sha256 %s -> %s, length %s -> %s"
                      % (before.sha256, after.sha256, before.length, after.length))
    return False, "user world unchanged"


def check_world_guards(real_world: Optional[Path], real_start: WorldState,
                       dev_world: Optional[Path], dev_start: WorldState,
                       platform_name: str) -> List[dict]:
    """Snapshot comparison for both guards (shared by the final report
    and by early failure paths, so a rejected import cannot hide a
    save change). Each entry carries a ready-made warning message."""
    hint = ("APPDATA or config/name missing" if platform_name == "win32"
            else "XDG_DATA_HOME or config/name missing")
    entries: List[dict] = []
    for label, path, before in (("real", real_world, real_start),
                                ("development", dev_world, dev_start)):
        if path is None:
            entries.append({
                "label": label, "path": None, "unavailable": True,
                "changed": False, "detail": "",
                "message": "%s user://world.json guard unavailable (%s)"
                           % (label, hint)})
            continue
        changed, detail = compare_world_state(before, get_world_state(path))
        entries.append({
            "label": label, "path": path, "unavailable": False,
            "changed": changed, "detail": detail,
            "message": "%s user://world.json guard: %s" % (label, detail)})
    return entries


def print_changed_world_guards(guards: Sequence[dict]) -> None:
    for entry in guards:
        if entry["changed"]:
            print("Warning: " + entry["message"])


# --- Worktree process conflicts (port of Find-ProjectProcessConflicts) ----
# The PowerShell matcher accepts Godot processes and tests/tools *.ps1
# scripts. The Python runner adds *.py scripts so a second Python runner
# (or its Windows supervisor) on the same worktree is also a conflict.


@dataclass
class ProcInfo:
    pid: int
    parent_id: int = 0
    name: str = ""
    command_line: str = ""
    cwd: Optional[str] = None


@dataclass
class Conflict:
    pid: int
    name: str
    command_line: str


_SCRIPT_RE = re.compile(r"(?i)(?:tests|tools)[\\/][^\\/\s\"']+\.(?:ps1|py)\b")
_GODOT_NAME_RE = re.compile(r"(?i)^godot")


def _ancestor_ids(parent_by_pid: Mapping[int, int], pid: int) -> List[int]:
    result: List[int] = []
    seen = set()
    cursor = pid
    for _ in range(64):
        parent = parent_by_pid.get(cursor)
        if parent is None or parent <= 0 or parent in seen or parent == pid:
            break
        seen.add(parent)
        result.append(parent)
        cursor = parent
    return result


def find_project_process_conflicts(root: Path, processes: Sequence[ProcInfo],
                                   current_pid: int = 0,
                                   exclude_ids: Sequence[int] = ()) -> List[Conflict]:
    if not processes:
        return []
    full = str(root).rstrip("/\\")
    variants = {full.lower(), full.replace("\\", "/").lower()}
    excluded = {int(pid) for pid in exclude_ids if pid}
    if current_pid > 0:
        excluded.add(current_pid)
        parent_by_pid = {p.pid: p.parent_id for p in processes}
        excluded.update(_ancestor_ids(parent_by_pid, current_pid))
    conflicts: List[Conflict] = []
    root_slash = full.replace("\\", "/").lower()
    for proc in processes:
        if proc.pid in excluded or not proc.command_line.strip():
            continue
        is_godot = bool(_GODOT_NAME_RE.match(proc.name or ""))
        is_script = bool(_SCRIPT_RE.search(proc.command_line))
        if not (is_godot or is_script):
            continue
        lowered = proc.command_line.lower()
        same_root = any(variant in lowered for variant in variants if variant)
        if not same_root and proc.cwd:
            same_root = _relative_invocation_in_root(
                root_slash, proc.cwd, proc.command_line)
        if not same_root:
            continue
        conflicts.append(Conflict(proc.pid, proc.name, proc.command_line))
    return conflicts


def _relative_invocation_in_root(root_slash: str, cwd: str,
                                 command_line: str) -> bool:
    """Match relative invocations (e.g. `python3 tools/vlacky.py test`
    run from the checkout) by resolving tokens against the process
    working directory. Only where a cwd is available (POSIX /proc)."""
    import posixpath

    cwd_slash = cwd.replace("\\", "/").rstrip("/").lower()
    for raw_token in re.split(r"[\s\"']+", command_line):
        token = raw_token.strip("(),;").replace("\\", "/")
        if not token or "://" in token:
            continue
        if token.startswith("/") or re.match(r"^[a-z]:/", token.lower()):
            continue  # absolute tokens were already checked as substrings
        resolved = posixpath.normpath(posixpath.join(cwd_slash, token))
        if resolved == root_slash or resolved.startswith(root_slash + "/"):
            if (_SCRIPT_RE.search(resolved)
                    or resolved.endswith((".ps1", ".py"))
                    or token in (".", "./", "..", "../")):
                return True
    return False


@dataclass
class ConflictScan:
    verified: bool
    reason: str = ""
    conflicts: List[Conflict] = field(default_factory=list)


ProcessScanner = Callable[[], Tuple[bool, str, List[ProcInfo]]]


# --- Project scan (port of Get-GodotProjectScan) ---------------------------


@dataclass
class ProjectScan:
    missing_metadata: List[str]
    bom_files: List[str]
    import_files: List[Path]


_ASSET_EXTS = {".svg", ".png", ".jpg", ".ogg", ".wav", ".ttf", ".otf", ".glb", ".gltf"}
_BOM_EXTS = {".gd", ".md", ".json"}
_UTF8_BOM = b"\xef\xbb\xbf"


def _has_bom(path: Path) -> bool:
    with open(path, "rb") as handle:
        return handle.read(3) == _UTF8_BOM


def scan_project(root: Path) -> ProjectScan:
    """One walk: missing .uid/.import, UTF-8 BOMs, and .import files.

    Mirrors Get-GodotProjectScan: dot-directories are skipped (except the
    root) and a directory containing ``.gdignore`` is not descended into
    (except the root). Unreadable files/directories are a hard error.
    """
    missing: List[str] = []
    bom: List[str] = []
    import_files: List[Path] = []
    visited_dirs = set()
    queue: deque = deque([root])
    while queue:
        directory = queue.popleft()
        try:
            identity = directory.stat()
            key = (identity.st_dev, identity.st_ino)
        except OSError as exc:
            raise RunnerError("cannot read directory %s: %s" % (directory, exc))
        if key in visited_dirs:
            continue
        visited_dirs.add(key)
        if directory != root and (directory / ".gdignore").is_file():
            continue
        try:
            entries = sorted(os.scandir(directory), key=lambda e: e.name)
        except OSError as exc:
            raise RunnerError("cannot read directory %s: %s" % (directory, exc))
        for entry in entries:
            path = Path(entry.path)
            try:
                is_dir = entry.is_dir(follow_symlinks=True)
            except OSError:
                is_dir = False
            if is_dir:
                if not entry.name.startswith("."):
                    queue.append(path)
                continue
            try:
                if not entry.is_file(follow_symlinks=True):
                    continue
            except OSError:
                continue
            relative = path.relative_to(root).as_posix()
            ext = path.suffix.lower()
            meta: Optional[str] = None
            if ext == ".gd":
                meta = relative + ".uid"
            elif ext in _ASSET_EXTS:
                meta = relative + ".import"
            if meta is not None and not (root / meta).is_file():
                missing.append(meta)
            if ext in _BOM_EXTS:
                try:
                    if _has_bom(path):
                        bom.append(relative)
                except OSError as exc:
                    raise RunnerError("cannot read %s: %s" % (relative, exc))
            if ext == ".import":
                import_files.append(path)
    missing.sort()
    bom.sort()
    import_files.sort(key=lambda p: str(p))
    return ProjectScan(missing, bom, import_files)


# --- Import cache (port of the godot-import.ps1 cache helpers) ------------

_KEEP_IMPORTER_RE = re.compile(r"(?m)^importer=\"keep\"\r?$")
_DEST_FILES_RE = re.compile(r"(?ms)^dest_files=\[(.*?)\]")
_DEST_ENTRY_RE = re.compile(r'"res://([^"]+)"')


def _relative_import(import_path: Path, root: Path) -> str:
    return import_path.relative_to(root).as_posix()


def get_missing_import_cache(import_paths: Sequence[Path], root: Path) -> List[str]:
    missing: List[str] = []
    for import_path in import_paths:
        relative_import = _relative_import(import_path, root)
        try:
            text = import_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            missing.append(relative_import + " (no readable dest_files)")
            continue
        if _KEEP_IMPORTER_RE.search(text):
            source = Path(str(import_path)[: -len(".import")])
            if not source.is_file():
                missing.append(relative_import + " (missing kept source)")
            continue
        dest_list = _DEST_FILES_RE.search(text)
        if not dest_list:
            missing.append(relative_import + " (no readable dest_files)")
            continue
        for dest in _DEST_ENTRY_RE.finditer(dest_list.group(1)):
            relative = dest.group(1)
            if not (root / relative).is_file():
                missing.append(relative)
    return missing


def get_import_cache_fingerprint(import_paths: Sequence[Path], root: Path) -> str:
    parts: List[str] = []
    for import_path in import_paths:
        relative_import = _relative_import(import_path, root)
        try:
            text = import_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            parts.append(relative_import + "|unreadable")
            continue
        if _KEEP_IMPORTER_RE.search(text):
            continue
        dest_list = _DEST_FILES_RE.search(text)
        if not dest_list:
            parts.append(relative_import + "|unreadable")
            continue
        for dest in _DEST_ENTRY_RE.finditer(dest_list.group(1)):
            relative = dest.group(1)
            full = root / relative
            if full.is_file():
                info = full.stat()
                parts.append("%s|%s|%s" % (relative, info.st_size, info.st_mtime_ns))
            else:
                parts.append(relative + "|missing")
    parts.sort()
    return "\n".join(parts)


def import_required(root: Path, import_paths: Sequence[Path]) -> bool:
    if not (root / ".godot" / "imported").is_dir():
        return True
    return bool(get_missing_import_cache(import_paths, root))


# --- Engine output handling (ports of the godot-import.ps1 helpers) -------

_ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
_ENGINE_ERROR_RE = re.compile(
    r"^[ \t]*(?:SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))"
    r".*$", re.MULTILINE)
_ROOT_CERT_TEXT = "Failed to read the root certificate store."


def remove_ansi_codes(text: str) -> str:
    return _ANSI_RE.sub("", text or "")


def get_engine_error_lines(text: str) -> List[str]:
    clean = remove_ansi_codes(text)
    return [line.rstrip() for line in clean.splitlines()
            if _ENGINE_ERROR_RE.match(line)]


@dataclass
class ImportPhase:
    complete: bool = False
    layout_done: bool = False
    reimport_done: bool = False
    first_scan_done: bool = False
    unfinished: List[str] = field(default_factory=list)
    completed: List[str] = field(default_factory=list)

    def to_fields(self) -> Dict[str, object]:
        return {"Complete": self.complete, "LayoutDone": self.layout_done,
                "ReimportDone": self.reimport_done,
                "FirstScanDone": self.first_scan_done,
                "Unfinished": list(self.unfinished),
                "Completed": list(self.completed)}


_DONE_RE = re.compile(r"^\[\s*DONE\s*\]\s+([A-Za-z0-9_]+)\s*$")
_PROGRESS_RE = re.compile(r"^\[\s*\d+%\s*\]\s+([A-Za-z0-9_]+)\s*\|(.*)$")


def get_import_phase_state(text: str) -> ImportPhase:
    clean = remove_ansi_codes(text)
    open_phases = set()
    completed = set()
    for line in clean.splitlines():
        done = _DONE_RE.match(line)
        if done:
            open_phases.discard(done.group(1))
            completed.add(done.group(1))
            continue
        progress = _PROGRESS_RE.match(line)
        if progress and progress.group(2).strip().startswith("Started"):
            open_phases.add(progress.group(1))
    unfinished = sorted(open_phases)
    return ImportPhase(
        complete=("loading_editor_layout" in completed and not unfinished),
        layout_done="loading_editor_layout" in completed,
        reimport_done="reimport" in completed,
        first_scan_done="first_scan_filesystem" in completed,
        unfinished=unfinished,
        completed=sorted(completed),
    )


@dataclass
class ImportResult:
    accepted: bool = False
    reason: str = "completed"
    timed_out: bool = False
    exit_code: Optional[int] = None
    error_lines: List[str] = field(default_factory=list)
    missing_cache: List[str] = field(default_factory=list)
    cache_stable: bool = False
    process_tree_stopped: bool = False
    phase: ImportPhase = field(default_factory=ImportPhase)
    output: str = ""


def decide_import(exit_code: Optional[int], timed_out: bool, output: str,
                  missing_cache: Sequence[str], cache_stable: bool,
                  process_tree_stopped: bool) -> ImportResult:
    """Port of Get-GodotImportDecision (same precedence)."""
    errors = get_engine_error_lines(output)
    missing = list(missing_cache or [])
    phase = get_import_phase_state(output)
    if errors:
        reason = "import-errors"
    elif missing:
        reason = "missing-cache"
    elif not process_tree_stopped:
        reason = "process-tree-alive"
    elif not cache_stable:
        reason = "unstable-cache"
    elif not phase.complete:
        reason = "incomplete-output"
    elif not timed_out and exit_code != 0:
        reason = "exit-code"
    elif timed_out:
        reason = "recovered-shutdown-hang"
    else:
        reason = "completed"
    return ImportResult(
        accepted=reason in ("completed", "recovered-shutdown-hang"),
        reason=reason, timed_out=timed_out, exit_code=exit_code,
        error_lines=errors, missing_cache=missing, cache_stable=cache_stable,
        process_tree_stopped=process_tree_stopped, phase=phase, output=output)


def read_log_text_strict(path: Path, attempts: int = 20, delay: float = 0.05):
    """Read a just-closed engine log, retrying briefly.

    Returns (text, ok). An exhaustively unreadable log is (\"\", False)
    and must fail the suite/import — never silently become an empty
    stream that hides errors. A readable empty stream is (\"\", True).
    """
    for attempt in range(attempts):
        try:
            return path.read_text(encoding="utf-8", errors="replace"), True
        except (OSError, IOError):
            if attempt + 1 >= attempts:
                return "", False
            time.sleep(delay)
    return "", False


def read_log_text(path: Path, attempts: int = 20, delay: float = 0.05) -> str:
    """Read-GodotLogText-compatible wrapper (empty on failure)."""
    text, _ok = read_log_text_strict(path, attempts, delay)
    return text


def write_failure_summary(name: str, text: str) -> None:
    """Port of Write-FailureSummary: up to 40 unique errors + last 25 lines."""
    clean = remove_ansi_codes(text)
    lines = re.split(r"\r?\n", clean)
    shown: List[str] = []
    seen = set()
    for index, line in enumerate(lines):
        if len(seen) >= 40:
            break
        if (not re.match(r"^[ \t]*(SCRIPT ERROR:|ERROR:)", line)
                and not re.search(r"\bFAIL\b", line)):
            continue
        if _ROOT_CERT_TEXT in line:
            continue
        location = ""
        if index + 1 < len(lines) and re.match(r"^\s+at:", lines[index + 1]):
            location = lines[index + 1].rstrip()
        key = line.rstrip() + "\n" + location
        if key in seen:
            continue
        seen.add(key)
        shown.append(line.rstrip())
        if location:
            shown.append(location)
    print("--- %s: error lines (%d unique, at most 40 shown) ---" % (name, len(seen)))
    if not shown:
        print("  (no ERROR or FAIL lines captured; see the log tail below)")
    for line in shown:
        print("  " + line)
    print("--- %s: last 25 lines ---" % name)
    for line in lines[-25:]:
        print("  " + line)


# --- Owned process execution ----------------------------------------------
# Backend protocol used by the shared orchestration:
#   launch_suite(...)/launch_import(...) -> ExecHandle
#   poll(handle) -> root exited, wait_exit(handle, timeout) -> exited
#   exit_code(handle), update_tracking(handle, final=False) -> bool
#   terminate(handle) -> verified stopped, cleanup_after_exit(handle) -> bool
#   kill_hard(handle), close_files(handle), import_result(handle) -> Optional


@dataclass
class TrackedEntry:
    pid: int
    parent_id: int
    starttime: int


@dataclass
class ExecHandle:
    kind: str
    popen: object = None
    pid: int = 0
    pgid: int = 0
    godot_pid: Optional[int] = None
    root_start: Optional[int] = None
    root_exit_tick: Optional[int] = None
    tracked: Dict[int, TrackedEntry] = field(default_factory=dict)
    out_path: Optional[Path] = None
    err_path: Optional[Path] = None
    control_path: Optional[Path] = None
    result_path: Optional[Path] = None
    files: List[object] = field(default_factory=list)
    supervisor_result: Optional[dict] = None
    supervisor_result_loaded: bool = False
    saw_group_members: bool = False
    import_mode: bool = False
    # POSIX identity anchoring (see PosixBackend): the root stays
    # unreaped (waitid WNOWAIT) until cleanup is decided, so its PID and
    # PGID cannot be recycled underneath the final sweep. pidfds bind
    # individual tracked PIDs to the processes seen at tracking time.
    root_pidfd: Optional[int] = None
    tracked_pidfds: Dict[int, int] = field(default_factory=dict)
    reaped: bool = False
    exit_status: Optional[int] = None
    tracking_gap: bool = False
    identity_lost: bool = False


# POSIX signal numbers (the signal module lacks SIGKILL on Windows,
# where PosixBackend is only exercised with synthetic handles in tests).
_SIGTERM = getattr(signal, "SIGTERM", 15)
_SIGKILL = getattr(signal, "SIGKILL", 9)


@dataclass
class ProcStat:
    pid: int
    parent_id: int
    pgrp: int
    starttime: int
    state: str
    comm: str


def parse_proc_stat(text: str) -> ProcStat:
    """Parse /proc/<pid>/stat; comm may contain spaces and parentheses."""
    open_paren = text.index("(")
    close_paren = text.rindex(")")
    pid = int(text[:open_paren].strip())
    comm = text[open_paren + 1:close_paren]
    fields = text[close_paren + 2:].split()
    # fields[0] is field 3 (state); field 22 (starttime) is index 19.
    return ProcStat(pid=pid, parent_id=int(fields[1]), pgrp=int(fields[2]),
                    starttime=int(fields[19]), state=fields[0], comm=comm)


def _read_proc_stat(pid: int) -> Optional[ProcStat]:
    try:
        text = Path("/proc/%d/stat" % pid).read_text(encoding="utf-8",
                                                     errors="replace")
    except FileNotFoundError:
        return None
    return parse_proc_stat(text)


def proc_snapshot() -> Tuple[Dict[int, ProcStat], frozenset]:
    """All processes from /proc, plus the set of unreadable PIDs.

    A PID that vanishes between listdir and read (ENOENT: the process
    exited, possibly an unrelated one) is skipped silently — that is a
    normal race, not missing evidence. Other read errors are reported
    per PID so callers can tell whether they affect processes they own
    (root/descendants are same-user and readable; unrelated hidepid
    entries must not fail tracking). A listdir failure reports the
    sentinel PID -1.
    """
    entries: Dict[int, ProcStat] = {}
    error_pids = set()
    try:
        names = os.listdir("/proc")
    except OSError:
        return entries, frozenset({-1})
    for name in names:
        if not name.isdigit():
            continue
        pid = int(name)
        try:
            stat_entry = _read_proc_stat(pid)
        except FileNotFoundError:
            continue
        except (PermissionError, OSError):
            error_pids.add(pid)
            continue
        if stat_entry is not None:
            entries[pid] = stat_entry
    return entries, frozenset(error_pids)


def proc_cmdline(pid: int) -> str:
    data = Path("/proc/%d/cmdline" % pid).read_bytes()
    return data.replace(b"\x00", b" ").decode("utf-8", errors="replace").strip()


def _proc_btime() -> int:
    try:
        for line in Path("/proc/stat").read_text(encoding="utf-8",
                                                  errors="replace").splitlines():
            if line.startswith("btime "):
                return int(line.split()[1])
    except (OSError, ValueError, IndexError):
        pass
    return 0


class PosixBackend:
    """Session/group based process trees (see module docstring).

    Identity anchoring: where available the root is probed with
    ``waitid(WEXITED|WNOHANG|WNOWAIT)`` and stays unreaped until the
    cleanup verdict is taken, so neither its PID nor its PGID can be
    recycled in between (a zombie keeps both allocated). Group
    signals are refused once the root is reaped (`identity_lost`).
    Individual tracked descendants are signalled through pidfds
    opened when they were tracked and re-verified against the
    recorded start time after opening. Signalling uses
    ``signal.pidfd_send_signal`` only: a Python without
    ``os.pidfd_open`` + ``signal.pidfd_send_signal`` cannot safely
    signal escaped descendants, so cleanup fails verification
    instead of falling back to a numeric ``os.kill``. Without
    waitid support the backend falls back to ``Popen.poll`` reaping
    and reports cleanup unverified whenever the root was reaped
    before the sweep.
    """

    def __init__(self, snapshotter=None,
                 ticks_per_second: Optional[int] = None) -> None:
        self._snapshotter = snapshotter or proc_snapshot
        try:
            self.hz = ticks_per_second or os.sysconf("SC_CLK_TCK")
        except (ValueError, OSError, AttributeError):
            self.hz = ticks_per_second or 100
        self._btime: Optional[int] = None
        self._can_waitid = (hasattr(os, "waitid") and hasattr(os, "WNOHANG")
                            and hasattr(os, "WNOWAIT")
                            and hasattr(os, "WEXITED"))
        self._pidfd_opener = getattr(os, "pidfd_open", None)
        self._pidfd_send = getattr(signal, "pidfd_send_signal", None)
        self._stat_reader = _read_proc_stat

    def _open_pidfd(self, pid: int) -> Optional[int]:
        if self._pidfd_opener is None:
            return None
        try:
            return self._pidfd_opener(pid)
        except (OSError, AttributeError):
            return None

    def _open_verified_pidfd(self, pid: int,
                             expected_start: int) -> Optional[int]:
        """Open a pidfd and prove it still refers to the recorded
        process (start time re-read after opening). A PID recycled
        between the tracking snapshot and the open fails here."""
        fd = self._open_pidfd(pid)
        if fd is None:
            return None
        try:
            stat_entry = self._stat_reader(pid)
        except Exception:
            stat_entry = None
        if stat_entry is None or stat_entry.starttime != expected_start:
            try:
                os.close(fd)
            except OSError:
                pass
            return None
        return fd

    @staticmethod
    def _fd_exited(fd: int) -> bool:
        """A pidfd becomes readable when its process exits."""
        import select
        try:
            ready, _w, _x = select.select([fd], [], [], 0)
        except (OSError, ValueError):
            return True  # closed/invalid: treat as not alive, never signal
        return bool(ready)

    def _tick_now(self) -> int:
        if self._btime is None:
            self._btime = _proc_btime()
        return int((time.time() - self._btime) * self.hz)

    # -- launch --
    def _launch(self, argv: Sequence[str], cwd: Path, env: Mapping[str, str],
                out_path: Path, err_path: Path, import_mode: bool) -> ExecHandle:
        out_file = open(out_path, "wb")
        err_file = open(err_path, "wb")
        try:
            proc = subprocess.Popen(list(argv), cwd=str(cwd), env=dict(env),
                                    stdout=out_file, stderr=err_file,
                                    start_new_session=True)
        except OSError:
            out_file.close()
            err_file.close()
            raise
        handle = ExecHandle(kind="posix", popen=proc, pid=proc.pid,
                            pgid=proc.pid, out_path=out_path, err_path=err_path,
                            files=[out_file, err_file], import_mode=import_mode)
        handle.root_pidfd = self._open_pidfd(proc.pid)
        # Capture the root start time while it is alive (identity anchor).
        # In waitid mode an already-exited root stays a readable zombie,
        # so the stat capture still works after a very fast exit.
        deadline = time.monotonic() + 0.2
        while time.monotonic() < deadline:
            try:
                stat_entry = _read_proc_stat(proc.pid)
            except (PermissionError, OSError):
                stat_entry = None
            if stat_entry is not None:
                handle.root_start = stat_entry.starttime
                break
            if self._poll_no_reap(handle) is not None:
                break
            time.sleep(0.002)
        if handle.root_start is None:
            handle.tracking_gap = True
        return handle

    def launch_suite(self, godot: str, root: Path, log_dir: Path, name: str,
                     smoke: bool, env: Mapping[str, str],
                     timeout_seconds: int) -> ExecHandle:
        argv = [godot, "--headless", "--path", str(root), "--log-file",
                str(log_dir / (name + ".log")), "--script",
                "res://tests/%s_test.gd" % name]
        if smoke:
            argv += ["--", "--smoke"]
        return self._launch(argv, root, env, log_dir / (name + ".out"),
                            log_dir / (name + ".err"), import_mode=False)

    def launch_import(self, godot: str, root: Path, log_dir: Path,
                      env: Mapping[str, str], timeout_seconds: int) -> ExecHandle:
        argv = [godot, "--headless", "--path", str(root), "--import", "--quit"]
        return self._launch(argv, root, env, log_dir / "import.out",
                            log_dir / "import.err", import_mode=True)

    def launch_command(self, argv: Sequence[str], cwd: Path,
                       env: Mapping[str, str], out_path: Path,
                       err_path: Path, timeout_seconds: int = 0,
                       spec_dir: Optional[Path] = None,
                       base_name: str = "run") -> ExecHandle:
        # Generic one-shot Godot command (Stage C): the deadline and
        # early engine-error stop live in the shared job loop.
        return self._launch(list(argv), cwd, env, out_path, err_path,
                            import_mode=False)

    def import_result(self, handle: ExecHandle) -> Optional[ImportResult]:
        return None  # POSIX decision is computed by the shared orchestration.

    # -- status (no-reap probing; reaping happens only in close_files) --
    @staticmethod
    def _decode_wait_status(info) -> int:
        if info.si_code == getattr(os, "CLD_EXITED", 1):
            return int(info.si_status)
        return -int(info.si_status)

    def _poll_no_reap(self, handle: ExecHandle) -> Optional[int]:
        """Exit status once known, else None. Never reaps in waitid mode."""
        if handle.exit_status is not None:
            return handle.exit_status
        if handle.popen is None:
            return handle.exit_status
        if self._can_waitid and not handle.reaped:
            try:
                info = os.waitid(os.P_PID, handle.pid,
                                 os.WEXITED | os.WNOHANG | os.WNOWAIT)
            except ChildProcessError:
                info = None
                if handle.popen.returncode is not None:
                    handle.exit_status = handle.popen.returncode
                    handle.reaped = True
                    return handle.exit_status
            if info is not None:
                handle.exit_status = self._decode_wait_status(info)
        else:
            code = handle.popen.poll()
            if code is not None:
                handle.exit_status = code
                handle.reaped = True
        if handle.exit_status is not None and handle.root_exit_tick is None:
            handle.root_exit_tick = self._tick_now()
        return handle.exit_status

    def _reap(self, handle: ExecHandle) -> None:
        if handle.reaped or handle.popen is None:
            self._close_pidfds(handle)
            return
        if self._can_waitid:
            # Bounded: never hang in close_files on a still-running root
            # (kill_hard already ran on the failure paths that end here).
            if self.wait_exit(handle, CLEANUP_VERIFY_SECONDS):
                try:
                    info = os.waitid(os.P_PID, handle.pid, os.WEXITED)
                    handle.exit_status = self._decode_wait_status(info)
                except ChildProcessError:
                    if handle.exit_status is None:
                        handle.exit_status = handle.popen.returncode
                handle.reaped = True
                if handle.exit_status is not None:
                    try:
                        handle.popen.returncode = handle.exit_status
                    except Exception:
                        pass
            else:
                self._close_pidfds(handle)
                return
        else:
            try:
                handle.popen.wait(timeout=5)
            except Exception:
                pass
            handle.reaped = True
            if handle.exit_status is None:
                handle.exit_status = handle.popen.returncode
        self._close_pidfds(handle)

    def _close_pidfds(self, handle: ExecHandle) -> None:
        fds = list(handle.tracked_pidfds.values())
        handle.tracked_pidfds = {}
        if handle.root_pidfd is not None:
            fds.append(handle.root_pidfd)
            handle.root_pidfd = None
        for fd in fds:
            try:
                os.close(fd)
            except OSError:
                pass

    def poll(self, handle: ExecHandle) -> bool:
        return self._poll_no_reap(handle) is not None

    def wait_exit(self, handle: ExecHandle, timeout: float) -> bool:
        deadline = time.monotonic() + max(timeout, 0.0)
        while True:
            if self._poll_no_reap(handle) is not None:
                return True
            if time.monotonic() >= deadline:
                return False
            time.sleep(0.01)

    def exit_code(self, handle: ExecHandle) -> Optional[int]:
        return self._poll_no_reap(handle)

    def was_forced(self, handle: ExecHandle) -> bool:
        return False

    def kill_hard(self, handle: ExecHandle) -> None:
        self._signal_group(handle, _SIGKILL)
        if handle.popen is not None and self._poll_no_reap(handle) is None:
            try:
                handle.popen.kill()
            except OSError:
                pass

    def close_files(self, handle: ExecHandle) -> None:
        for stream in handle.files:
            try:
                stream.close()
            except OSError:
                pass
        handle.files = []
        self._reap(handle)

    # -- descendant tracking (port of Update-GodotProcessTreeTracking) --
    def _root_exited(self, handle: ExecHandle, snapshot: Mapping[int, ProcStat]) -> bool:
        if handle.popen is None:  # synthetic handle (unit tests)
            return handle.exit_status is not None or (
                handle.root_exit_tick is not None and handle.pid not in snapshot)
        return self._poll_no_reap(handle) is not None

    def update_tracking(self, handle: ExecHandle, final: bool = False) -> bool:
        """Extend the tracked descendant set. Failures stick as a gap.

        A False return sets ``handle.tracking_gap`` so the cleanup
        verdict later fails instead of silently succeeding on partial
        evidence. Unrelated /proc entries vanishing (ENOENT) or being
        unreadable (other users under hidepid) do not set a gap — only
        root/tracked entries do.
        """
        if handle.root_start is None:
            handle.tracking_gap = True
            return False
        snapshot, error_pids = self._snapshotter()
        if -1 in error_pids:  # /proc itself unreadable
            handle.tracking_gap = True
            return False
        if handle.pid in error_pids or any(
                pid in error_pids for pid in handle.tracked):
            handle.tracking_gap = True
            return False
        root_exited = self._root_exited(handle, snapshot)
        root_entry = snapshot.get(handle.pid)
        if root_exited:
            if final and handle.root_exit_tick is None:
                handle.root_exit_tick = self._tick_now()
            if handle.root_exit_tick is None:
                handle.tracking_gap = True
                return False
            if root_entry is not None and root_entry.starttime != handle.root_start:
                handle.tracking_gap = True
                return False
            frontier = {handle.pid: handle.root_start}
        else:
            if root_entry is None:
                # Alive per waitid but absent from /proc: evidence gap.
                # (An unrelated process vanishing is not this case.)
                handle.tracking_gap = True
                return False
            if root_entry.starttime != handle.root_start:
                handle.tracking_gap = True
                return False
            frontier = {handle.pid: handle.root_start}
        for pid, entry in list(handle.tracked.items()):
            live = snapshot.get(pid)
            if live is None or live.starttime != entry.starttime:
                continue  # gone, or PID reused: never link through it again
            frontier[pid] = entry.starttime
        tolerance = max(1, int(self.hz * 0.05))
        added = True
        while added:
            added = False
            for pid, entry in snapshot.items():
                if pid == handle.pid or pid in handle.tracked:
                    continue
                if entry.parent_id not in frontier:
                    continue
                if entry.starttime < frontier[entry.parent_id]:
                    continue  # started before its recorded parent (PID reuse)
                if (root_exited and entry.parent_id == handle.pid
                        and entry.starttime > handle.root_exit_tick + tolerance):
                    continue  # created after the root exited: foreign root
                handle.tracked[pid] = TrackedEntry(pid, entry.parent_id,
                                                   entry.starttime)
                if pid not in handle.tracked_pidfds:
                    fd = self._open_verified_pidfd(pid, entry.starttime)
                    if fd is not None:
                        handle.tracked_pidfds[pid] = fd
                frontier[pid] = entry.starttime
                added = True
        return True

    # -- signalling / verification --
    def _group_anchored(self, handle: ExecHandle) -> bool:
        """True while the PGID provably still belongs to our root.

        With waitid anchoring the root (alive or zombie) is unreaped
        until close_files, so its PID/PGID cannot have been recycled.
        In the Popen.poll fallback the root must still be running.
        """
        if handle.reaped or handle.identity_lost:
            return False
        if self._can_waitid or handle.popen is None:
            return True
        return handle.exit_status is None

    def _signal_group(self, handle: ExecHandle, sig: int) -> None:
        if not self._group_anchored(handle) or not hasattr(os, "killpg"):
            handle.identity_lost = True
            return
        try:
            os.killpg(handle.pgid, sig)
        except (ProcessLookupError, PermissionError, OSError):
            pass

    def _alive_entries(self, snapshot: Mapping[int, ProcStat],
                       handle: ExecHandle) -> List[ProcStat]:
        alive: List[ProcStat] = []
        for entry in snapshot.values():
            if entry.state == "Z":
                continue
            if entry.pgrp == handle.pgid:
                if handle.root_start is None or entry.starttime >= handle.root_start:
                    alive.append(entry)
                    handle.saw_group_members = True
            elif entry.pid in handle.tracked:
                tracked = handle.tracked[entry.pid]
                if entry.starttime == tracked.starttime:
                    alive.append(entry)
        return alive

    def _signal_tracked(self, handle: ExecHandle, sig: int,
                        snapshot: Mapping[int, ProcStat]) -> None:
        """Signal tracked descendants that left the group, by pidfd only.

        No numeric-kill fallback: when identity cannot be bound to a
        pidfd (open/verify failed) or this Python has no
        ``signal.pidfd_send_signal``, the cleanup evidence is gapped
        and the verdict will fail rather than risk a recycled PID.
        """
        for entry in self._alive_entries(snapshot, handle):
            if entry.pgrp == handle.pgid:
                continue  # covered by the group signal
            tracked = handle.tracked.get(entry.pid)
            if tracked is None or entry.starttime != tracked.starttime:
                continue
            fd = handle.tracked_pidfds.get(entry.pid)
            if fd is None:
                fd = self._open_verified_pidfd(entry.pid, tracked.starttime)
                if fd is not None:
                    handle.tracked_pidfds[entry.pid] = fd
            if fd is None:
                handle.tracking_gap = True
                continue
            if self._fd_exited(fd):
                continue
            if self._pidfd_send is None:
                handle.tracking_gap = True
                continue
            try:
                self._pidfd_send(fd, sig)
            except ProcessLookupError:
                pass
            except OSError:
                handle.tracking_gap = True

    def _verified_empty(self, handle: ExecHandle) -> bool:
        snapshot, error_pids = self._snapshotter()
        if -1 in error_pids:
            return False
        if handle.pid in error_pids or any(
                pid in error_pids for pid in handle.tracked):
            return False
        return not self._alive_entries(snapshot, handle)

    def _verdict_ok(self, handle: ExecHandle, empty: bool) -> bool:
        """Cleanup verdict: empty tree AND unbroken ownership evidence."""
        return bool(empty and handle.root_start is not None
                    and not handle.identity_lost
                    and not handle.tracking_gap)

    # Backwards-compatible name for the verdict helper.
    def _identity_ok(self, handle: ExecHandle) -> bool:
        return self._verdict_ok(handle, True)

    def terminate(self, handle: ExecHandle,
                  grace: float = TERMINATE_GRACE_SECONDS,
                  verify: float = CLEANUP_VERIFY_SECONDS) -> bool:
        self.update_tracking(handle)
        snapshot, _errors = self._snapshotter()
        if not self.poll(handle) or self._alive_entries(snapshot, handle):
            self._signal_group(handle, _SIGTERM)
            self._signal_tracked(handle, _SIGTERM, snapshot)
            deadline = time.monotonic() + grace
            while time.monotonic() < deadline:
                if self.poll(handle) and self._verified_empty(handle):
                    break
                self.update_tracking(handle, final=self.poll(handle))
                time.sleep(0.05)
        snapshot, _errors = self._snapshotter()
        if not self.poll(handle) or self._alive_entries(snapshot, handle):
            self._signal_group(handle, _SIGKILL)
            self._signal_tracked(handle, _SIGKILL, snapshot)
        self.wait_exit(handle, verify)
        deadline = time.monotonic() + verify
        while True:
            self.update_tracking(handle, final=self.poll(handle))
            snapshot, _errors = self._snapshotter()
            alive = self._alive_entries(snapshot, handle)
            if self.poll(handle) and not alive:
                return self._verdict_ok(handle, self._verified_empty(handle))
            if time.monotonic() >= deadline:
                return False
            if alive:
                self._signal_group(handle, _SIGKILL)
                self._signal_tracked(handle, _SIGKILL, snapshot)
            time.sleep(0.1)

    def cleanup_after_exit(self, handle: ExecHandle) -> bool:
        self.update_tracking(handle, final=self.poll(handle))
        if self.poll(handle) and self._verified_empty(handle):
            return self._verdict_ok(handle, True)
        return self.terminate(handle)


# --- Windows backend: narrow adapter over the PowerShell helpers ----------
# One supervisor process per suite/import owns the Win32 job object and
# the CIM descendant tracking from tests/godot-import.ps1. Python talks
# to it through files in the run directory: a control file requests
# termination, a result JSON reports the verified outcome. If the
# supervisor is hard-killed, its job handle closes and the OS terminates
# the tree (KILL_ON_JOB_CLOSE), but the cleanup then stays unverified.


def default_supervisor_path() -> Path:
    return Path(__file__).resolve().with_name("win32-test-supervisor.ps1")


class WindowsBackend:
    # Python imposes no engine deadline of its own: the supervisor's
    # Invoke-GodotImportCache owns the timeout clock. This allowance
    # only bounds the watchdog for a hung supervisor (startup, project
    # scan and verified stop attempts happen before/around it).
    import_startup_allowance = 120

    def __init__(self, powershell_cmd: Optional[Sequence[str]] = None,
                 which: Optional[vlacky.WhichCommand] = None,
                 supervisor_path: Optional[Path] = None) -> None:
        self.supervisor_path = supervisor_path or default_supervisor_path()
        if powershell_cmd is not None:
            self.command_prefix: Optional[List[str]] = list(powershell_cmd)
        else:
            find = which or vlacky.make_which(os.environ)
            exe = find("powershell") or find("pwsh")
            self.command_prefix = (
                [exe, "-NoProfile", "-NonInteractive", "-ExecutionPolicy",
                 "Bypass", "-File", str(self.supervisor_path)] if exe else None)

    @property
    def available(self) -> bool:
        return self.command_prefix is not None and self.supervisor_path.is_file()

    def _launch_supervisor(self, args: Sequence[str], cwd: Path,
                           env: Mapping[str, str], out_path: Path,
                           err_path: Path, result_path: Path,
                           control_path: Optional[Path],
                           godot_out: Path, godot_err: Path,
                           import_mode: bool) -> ExecHandle:
        if self.command_prefix is None:
            raise RunnerError(
                "PowerShell not found: the Windows Python runner needs "
                "powershell.exe (or pwsh) for the Win32 process-tree "
                "supervisor (tools/win32-test-supervisor.ps1).")
        out_file = open(out_path, "wb")
        err_file = open(err_path, "wb")
        try:
            proc = subprocess.Popen(
                list(self.command_prefix) + list(args), cwd=str(cwd),
                env=dict(env), stdout=out_file, stderr=err_file)
        except OSError:
            out_file.close()
            err_file.close()
            raise
        return ExecHandle(kind="windows", popen=proc, pid=proc.pid,
                          out_path=godot_out, err_path=godot_err,
                          control_path=control_path, result_path=result_path,
                          files=[out_file, err_file], import_mode=import_mode)

    def launch_suite(self, godot: str, root: Path, log_dir: Path, name: str,
                     smoke: bool, env: Mapping[str, str],
                     timeout_seconds: int) -> ExecHandle:
        args = ["-Mode", "Suite", "-Godot", godot, "-ProjectRoot", str(root),
                "-LogDirectory", str(log_dir), "-SuiteName", name,
                "-ControlPath", str(log_dir / (name + ".ctl")),
                "-ResultPath", str(log_dir / (name + ".supervisor.json")),
                "-TimeoutSeconds", str(timeout_seconds)]
        if smoke:
            args.append("-Smoke")
        return self._launch_supervisor(
            args, root, env, log_dir / (name + ".supervisor.out"),
            log_dir / (name + ".supervisor.err"),
            log_dir / (name + ".supervisor.json"),
            log_dir / (name + ".ctl"),
            log_dir / (name + ".out"), log_dir / (name + ".err"),
            import_mode=False)

    def launch_import(self, godot: str, root: Path, log_dir: Path,
                      env: Mapping[str, str], timeout_seconds: int) -> ExecHandle:
        args = ["-Mode", "Import", "-Godot", godot, "-ProjectRoot", str(root),
                "-LogDirectory", str(log_dir),
                "-ControlPath", str(log_dir / "import.ctl"),
                "-ResultPath", str(log_dir / "import.supervisor.json"),
                "-TimeoutSeconds", str(timeout_seconds)]
        return self._launch_supervisor(
            args, root, env, log_dir / "import.supervisor.out",
            log_dir / "import.supervisor.err",
            log_dir / "import.supervisor.json",
            log_dir / "import.ctl",
            log_dir / "import.out", log_dir / "import.err", import_mode=True)

    def launch_command(self, argv: Sequence[str], cwd: Path,
                       env: Mapping[str, str], out_path: Path,
                       err_path: Path, timeout_seconds: int = 0,
                       spec_dir: Optional[Path] = None,
                       base_name: str = "run") -> ExecHandle:
        # Generic one-shot Godot command (Stage C). The full argv goes
        # to the supervisor through a JSON spec in the run directory,
        # so paths with spaces never pass through shell quoting on the
        # Python side; the supervisor quotes each argument for
        # Start-Process itself.
        spec_dir = spec_dir or out_path.parent
        spec_path = spec_dir / (base_name + ".spec.json")
        spec = {
            "FilePath": argv[0],
            "ArgumentList": list(argv[1:]),
            "WorkingDirectory": str(cwd),
            "RedirectStandardOutput": str(out_path),
            "RedirectStandardError": str(err_path),
            "TimeoutSeconds": int(timeout_seconds or 0),
        }
        spec_path.write_text(
            json.dumps(spec, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8")
        args = ["-Mode", "Script", "-ProjectRoot", str(cwd),
                "-SpecPath", str(spec_path),
                "-ControlPath", str(spec_dir / (base_name + ".ctl")),
                "-ResultPath",
                str(spec_dir / (base_name + ".supervisor.json"))]
        return self._launch_supervisor(
            args, cwd, env, spec_dir / (base_name + ".supervisor.out"),
            spec_dir / (base_name + ".supervisor.err"),
            spec_dir / (base_name + ".supervisor.json"),
            spec_dir / (base_name + ".ctl"),
            out_path, err_path, import_mode=False)

    def _load_result(self, handle: ExecHandle) -> Optional[dict]:
        if handle.supervisor_result_loaded:
            return handle.supervisor_result
        handle.supervisor_result_loaded = True
        handle.supervisor_result = None
        if handle.result_path is not None:
            try:
                data = json.loads(handle.result_path.read_text(
                    encoding="utf-8", errors="replace"))
                if isinstance(data, dict):
                    handle.supervisor_result = data
            except (OSError, ValueError):
                handle.supervisor_result = None
        return handle.supervisor_result

    def poll(self, handle: ExecHandle) -> bool:
        return handle.popen.poll() is not None

    def wait_exit(self, handle: ExecHandle, timeout: float) -> bool:
        try:
            handle.popen.wait(timeout=max(timeout, 0.0))
        except subprocess.TimeoutExpired:
            return False
        return True

    def exit_code(self, handle: ExecHandle) -> Optional[int]:
        result = self._load_result(handle)
        if result is not None and result.get("exit_code") is not None:
            return int(result["exit_code"])
        return None

    def update_tracking(self, handle: ExecHandle, final: bool = False) -> bool:
        return True  # tracking lives inside the supervisor

    def was_forced(self, handle: ExecHandle) -> bool:
        """True when the supervisor's own timeout/control disposition
        stopped the suite (authoritative even if Godot exited 0)."""
        if not self.poll(handle):
            return False
        result = self._load_result(handle)
        return bool(result and result.get("forced"))

    def terminate(self, handle: ExecHandle,
                  grace: float = TERMINATE_GRACE_SECONDS,
                  verify: float = CLEANUP_VERIFY_SECONDS) -> bool:
        if self.poll(handle):
            return self.cleanup_after_exit(handle)
        if handle.control_path is not None:
            try:
                handle.control_path.touch()
            except OSError:
                pass
        # The supervisor stops the tree itself (up to 5 s inside; the
        # import path may need several verified attempts).
        budget = grace + verify + (25.0 if handle.import_mode else 5.0)
        if self.wait_exit(handle, budget):
            return self._result_tree_stopped(self._load_result(handle))
        self.kill_hard(handle)
        self.wait_exit(handle, verify)
        return False

    @staticmethod
    def _result_tree_stopped(result: Optional[dict]) -> bool:
        # Suite payloads use tree_stopped; the import payload supplies
        # ProcessTreeStopped. Consume both spellings in both paths.
        if not result:
            return False
        value = result.get("tree_stopped", result.get("ProcessTreeStopped"))
        return bool(value)

    def cleanup_after_exit(self, handle: ExecHandle) -> bool:
        if not self.poll(handle):
            return self.terminate(handle)
        return self._result_tree_stopped(self._load_result(handle))

    def kill_hard(self, handle: ExecHandle) -> None:
        try:
            handle.popen.kill()
        except OSError:
            pass

    def close_files(self, handle: ExecHandle) -> None:
        for stream in handle.files:
            try:
                stream.close()
            except OSError:
                pass
        handle.files = []

    def import_result(self, handle: ExecHandle) -> Optional[ImportResult]:
        result = self._load_result(handle)
        if result is None:
            return ImportResult(
                accepted=False, reason="supervisor-error", timed_out=False,
                exit_code=None,
                output="Windows import supervisor produced no result file.")
        phase_data = result.get("Phase") or {}
        phase = ImportPhase(
            complete=bool(phase_data.get("Complete")),
            layout_done=bool(phase_data.get("LayoutDone")),
            reimport_done=bool(phase_data.get("ReimportDone")),
            first_scan_done=bool(phase_data.get("FirstScanDone")),
            unfinished=list(phase_data.get("Unfinished") or []),
            completed=list(phase_data.get("Completed") or []))
        tail = result.get("OutputTail") or []
        output = result.get("Output") or "\n".join(
            str(line) for line in tail)
        if result.get("Error") and not output:
            output = str(result["Error"])
        cancelled = bool(result.get("Cancelled")) or \
            str(result.get("Reason") or "") == "cancelled"
        imported = ImportResult(
            accepted=bool(result.get("Accepted")) and not cancelled,
            reason=str(result.get("Reason") or "supervisor-error"),
            timed_out=bool(result.get("TimedOut")),
            exit_code=result.get("ExitCode"),
            error_lines=list(result.get("ErrorLines") or []),
            missing_cache=list(result.get("MissingCache") or []),
            cache_stable=bool(result.get("CacheStable")),
            process_tree_stopped=self._result_tree_stopped(result),
            phase=phase, output=str(output))
        # Strict log reads also on the delegated path: an unreadable
        # import stream must not be accepted as empty (the PowerShell
        # gate enforces the same; this closes the payload-only bypass).
        if handle.out_path is not None and handle.err_path is not None:
            _out, out_ok = read_log_text_strict(handle.out_path)
            _err, err_ok = read_log_text_strict(handle.err_path)
            if not (out_ok and err_ok):
                imported.accepted = False
                imported.reason = "log-unreadable"
        return imported

    def scan_processes(self, root: Path, current_pid: int):
        """Raw CIM/WMI process list via the supervisor (ProcessScan mode)."""
        if self.command_prefix is None:
            return False, "process scan unavailable: PowerShell not found", []
        tmp_dir = Path(tempfile.mkdtemp(prefix="vlacky-scan-"))
        result_path = tmp_dir / "processes.json"
        try:
            args = list(self.command_prefix) + [
                "-Mode", "ProcessScan", "-ProjectRoot", str(root),
                "-ResultPath", str(result_path)]
            try:
                scanner = subprocess.Popen(
                    args, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                    env=scrubbed_environ(os.environ))
            except OSError as exc:
                return False, "process scan unavailable: %s" % exc, []
            try:
                scanner.communicate(timeout=60)
            except subprocess.TimeoutExpired as exc:
                return False, "process scan unavailable: %s" % exc, []
            finally:
                if scanner.poll() is None:
                    scanner.kill()
                    scanner.communicate()
            try:
                data = json.loads(result_path.read_text(
                    encoding="utf-8", errors="replace"))
            except (OSError, ValueError) as exc:
                return False, "process scan unavailable: %s" % exc, []
            if not data.get("Verified"):
                return False, str(data.get("Reason") or
                                  "process scan unavailable"), []
            processes = []
            for entry in data.get("Processes") or []:
                try:
                    processes.append(ProcInfo(
                        pid=int(entry.get("ProcessId") or 0),
                        parent_id=int(entry.get("ParentProcessId") or 0),
                        name=str(entry.get("Name") or ""),
                        command_line=str(entry.get("CommandLine") or "")))
                except (TypeError, ValueError):
                    continue
            fn = find_project_process_conflicts
            # The scanner lists itself, and its script lies in this checkout.
            return True, "", fn(root, processes, current_pid,
                                exclude_ids=(scanner.pid,))
        finally:
            try:
                result_path.unlink()
                tmp_dir.rmdir()
            except OSError:
                pass


def posix_scan_processes(root: Path, current_pid: int):
    """Process conflicts from /proc (unreadable entries stay unverified)."""
    snapshot, error_pids = proc_snapshot()
    processes: List[ProcInfo] = []
    unreadable = len(error_pids)
    for pid, entry in snapshot.items():
        if entry.state == "Z":
            continue
        try:
            command_line = proc_cmdline(pid)
        except FileNotFoundError:
            continue
        except (PermissionError, OSError):
            unreadable += 1
            continue
        cwd: Optional[str] = None
        try:
            cwd = os.readlink("/proc/%d/cwd" % pid)
        except FileNotFoundError:
            pass
        except (PermissionError, OSError):
            # A Godot/script process whose cwd cannot be read might be
            # a relative invocation on this worktree: stay unverified.
            if _GODOT_NAME_RE.match(entry.comm or "") or \
                    _SCRIPT_RE.search(command_line):
                unreadable += 1
        processes.append(ProcInfo(pid=pid, parent_id=entry.parent_id,
                                  name=entry.comm,
                                  command_line=command_line, cwd=cwd))
    if unreadable:
        return False, ("process scan unavailable: %d process entries could "
                       "not be read" % unreadable), []
    return True, "", find_project_process_conflicts(root, processes, current_pid)


# --- Shared orchestration ---------------------------------------------------


def _utc_now_iso() -> str:
    now = datetime.now(timezone.utc)
    return now.strftime("%Y-%m-%dT%H:%M:%S.") + ("%03dZ" % (now.microsecond // 1000))


def resolve_runner_godot(override: Optional[str], environ: Mapping[str, str],
                         platform_name: str, which: vlacky.WhichCommand,
                         user_reader: Callable[[], str]) -> str:
    raw, source = vlacky.resolve_godot(override, environ, platform_name,
                                       which, user_reader)
    if not raw:
        raise RunnerError(
            "Godot console not found. Set GODOT_CONSOLE, pass --godot, or "
            "put godot/godot4 in PATH (see README / docs/dev/linux-wsl.md).")
    candidate = raw
    if "/" not in raw and "\\" not in raw:
        found = which(raw)
        if found:
            candidate = found
    try:
        resolved = Path(candidate).expanduser().resolve()
    except (OSError, RuntimeError) as exc:
        raise RunnerError("cannot resolve Godot path %r: %s" % (raw, exc))
    if not resolved.is_file():
        raise RunnerError(
            "Godot executable not found: %s (via %s); pass --godot <path> "
            "or set GODOT_CONSOLE" % (resolved, source))
    return str(resolved)


def default_godot_version(godot: str, timeout: float = 15) -> Optional[str]:
    try:
        proc = subprocess.run([godot, "--version"], stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None
    for line in proc.stdout.decode("utf-8", errors="replace").splitlines():
        stripped = line.strip()
        if stripped:
            return stripped
    return None


def make_default_backend(platform_name: str, which: vlacky.WhichCommand):
    if platform_name == "win32":
        return WindowsBackend(which=which)
    if platform_name.startswith("linux"):
        return PosixBackend()
    raise RunnerError(
        "the Python test runner supports Windows and Linux only (got %r)"
        % platform_name, exit_code=EXIT_USAGE)


def get_conflict_scan(root: Path, platform_name: str, backend,
                      scanner: Optional[Callable[[Path, int], ConflictScan]],
                      current_pid: int) -> ConflictScan:
    if scanner is not None:
        return scanner(root, current_pid)
    if hasattr(backend, "scan_processes"):
        verified, reason, conflicts = backend.scan_processes(root, current_pid)
        return ConflictScan(verified, reason, list(conflicts))
    if platform_name.startswith("linux"):
        verified, reason, conflicts = posix_scan_processes(root, current_pid)
        return ConflictScan(verified, reason, list(conflicts))
    return ConflictScan(False, "process scan unavailable: unsupported platform", [])


def run_import(backend, godot: str, root: Path, log_dir: Path,
               import_paths: Sequence[Path], env: Mapping[str, str],
               timeout_seconds: int = IMPORT_TIMEOUT_SECONDS) -> ImportResult:
    """One --import attempt with the acceptance gate; never retried."""
    handle = None
    timed_out = False
    tree_stopped = True
    try:
        with _deferred_interruptions():
            handle = backend.launch_import(godot, root, log_dir, env,
                                           timeout_seconds)
        _raise_if_interrupt_pending()
        started = time.monotonic()
        last_track = 0.0
        # The engine deadline belongs to the backend (POSIX: this loop;
        # Windows: the supervisor's Invoke-GodotImportCache clock, which
        # starts only after PowerShell startup and its project scan).
        # Python's clock here is a watchdog -- timeout plus the
        # backend's startup allowance -- so a control request can never
        # pre-empt the supervisor's own timeout recovery.
        watchdog = timeout_seconds + getattr(
            backend, "import_startup_allowance", 0)
        while True:
            if backend.poll(handle):
                break
            remaining = watchdog - (time.monotonic() - started)
            if remaining <= 0:
                timed_out = True
                break
            if backend.wait_exit(handle, min(0.25, remaining)):
                break
            now = time.monotonic()
            if now - last_track >= 0.15:
                backend.update_tracking(handle)
                last_track = now
        if timed_out:
            tree_stopped = False
            for attempt in range(1, MAX_TREE_KILL_ATTEMPTS + 1):
                if backend.terminate(handle):
                    tree_stopped = True
                    break
                if attempt < MAX_TREE_KILL_ATTEMPTS and backend.poll(handle):
                    break
            backend.wait_exit(handle, CLEANUP_VERIFY_SECONDS)
        else:
            tree_stopped = backend.cleanup_after_exit(handle)
    finally:
        if handle is not None:
            # Defer further signals during the bounded sweep: a second
            # interruption must not abort cleanup halfway.
            with _deferred_interruptions():
                try:
                    if not backend.poll(handle):
                        stopped = backend.terminate(handle)
                    else:
                        stopped = backend.cleanup_after_exit(handle)
                    if not stopped:
                        print("Warning: failed to stop or verify the Godot "
                              "import process tree during cleanup.")
                except Exception:
                    print("Warning: failed to stop or verify the Godot "
                          "import process tree during cleanup.")
                try:
                    backend.close_files(handle)
                except Exception:
                    pass
    delegated = backend.import_result(handle)
    if delegated is not None:
        return delegated
    out_text, out_ok = read_log_text_strict(handle.out_path)
    err_text, err_ok = read_log_text_strict(handle.err_path)
    output = out_text + "\n" + err_text
    if not (out_ok and err_ok):
        return ImportResult(
            accepted=False, reason="log-unreadable", timed_out=timed_out,
            exit_code=backend.exit_code(handle),
            process_tree_stopped=tree_stopped,
            phase=get_import_phase_state(output), output=output)
    missing = get_missing_import_cache(import_paths, root)
    cache_stable = False
    if tree_stopped and not missing:
        before = get_import_cache_fingerprint(import_paths, root)
        time.sleep(IMPORT_STABILITY_DELAY_SECONDS)
        after = get_import_cache_fingerprint(import_paths, root)
        missing_after = get_missing_import_cache(import_paths, root)
        cache_stable = before == after and not missing_after
        if missing_after:
            missing = missing_after
    return decide_import(backend.exit_code(handle), timed_out, output, missing,
                         cache_stable, tree_stopped)


def print_import_rejection(result: ImportResult, log_dir: Path,
                           timeout_seconds: int) -> None:
    if result.reason == "import-errors":
        if result.timed_out:
            print("Godot --import did not exit within %d seconds; its own "
                  "process tree was stopped." % timeout_seconds)
        label = "none" if result.exit_code is None else str(result.exit_code)
        print("Godot --import failed (%d error lines, exit code %s)."
              % (len(result.error_lines), label))
        for line in result.error_lines[:40]:
            print("  " + line)
    elif result.reason == "missing-cache":
        if result.timed_out:
            print("Godot --import did not finish within %d seconds; its own "
                  "process tree was stopped." % timeout_seconds)
            print("The import is incomplete: %d cache files are still "
                  "missing, for example:" % len(result.missing_cache))
        else:
            print("Godot --import finished, but %d import cache files are "
                  "still missing, for example:" % len(result.missing_cache))
        for line in result.missing_cache[:10]:
            print("  " + line)
    elif result.reason == "process-tree-alive":
        print("Godot --import did not exit and its own process tree could "
              "not be stopped; refusing to use a cache that may still be "
              "changing.")
    elif result.reason == "unstable-cache":
        print("Godot --import cache changed after the import process "
              "ended; refusing to use an unstable cache.")
    elif result.reason == "incomplete-output":
        if result.timed_out:
            print("Godot --import did not finish within %d seconds; its own "
                  "process tree was stopped." % timeout_seconds)
        print("Godot --import did not confirm completion of the import and "
              "editor-layout phases.")
        if result.phase.unfinished:
            print("  unfinished phases: " + ", ".join(result.phase.unfinished))
        if not result.phase.layout_done:
            print("  loading_editor_layout was not completed.")
    elif result.reason == "exit-code":
        print("Godot --import exited with code %s after a complete-looking "
              "import; refusing to treat a crash or failed shutdown as "
              "success." % result.exit_code)
    elif result.reason == "log-unreadable":
        print("Godot --import was rejected (log-unreadable): the import "
              "output could not be read completely, so errors may be "
              "hidden.")
    elif result.reason == "cancelled":
        print("Godot --import was cancelled before completion.")
    else:
        print("Godot --import was rejected (%s)." % result.reason)
    print("Last 25 lines of the import output:")
    for line in re.split(r"\r?\n", result.output)[-25:]:
        print("  " + line)
    print("Logs: " + str(log_dir))


@dataclass
class _SuiteTask:
    name: str
    smoke: bool
    timeout: int
    handle: object
    worker: int
    order: int
    start_offset: float
    started: float
    last_track: float = 0.0
    timed_out: bool = False
    forced: bool = False
    forced_reason: str = ""
    kill_attempts: int = 0
    tree_stopped: bool = False
    stop_failed: bool = False


_SUMMARY_RE = re.compile(r"^.+: (\d+) checks, (\d+) failures\s*$", re.MULTILINE)


_INTERRUPT_STATE = {"depth": 0, "pending": False}


def _signal_handler(signum, frame):  # noqa: ARG001
    if _INTERRUPT_STATE["depth"] > 0:
        # Inside a launch window: defer until the handle is registered
        # with a cleanup owner, then raise (see _deferred_interruptions).
        _INTERRUPT_STATE["pending"] = True
        return
    raise _Interrupted()


class _deferred_interruptions:
    """Defer SIGINT/SIGTERM delivery while a process is being launched.

    The handler only records the interruption; the caller registers the
    new handle with its cleanup loop first and then calls
    _raise_if_interrupt_pending(), so a signal in the launch window
    cannot orphan the just-started child.
    """

    def __enter__(self):
        _INTERRUPT_STATE["depth"] += 1
        return self

    def __exit__(self, exc_type, exc, tb):
        _INTERRUPT_STATE["depth"] = max(0, _INTERRUPT_STATE["depth"] - 1)
        return False


def _raise_if_interrupt_pending() -> None:
    if _INTERRUPT_STATE["pending"]:
        _INTERRUPT_STATE["pending"] = False
        raise _Interrupted()


def _install_signal_handlers():
    """Install _signal_handler for SIGINT/SIGTERM; returns a restore callable."""
    try:
        import threading
        if threading.current_thread() is not threading.main_thread():
            return lambda: None
    except Exception:
        return lambda: None

    previous = {}
    for sig in (signal.SIGINT, signal.SIGTERM):
        try:
            previous[sig] = signal.getsignal(sig)
            signal.signal(sig, _signal_handler)
        except (OSError, ValueError):
            pass

    def restore() -> None:
        for sig, old in previous.items():
            try:
                signal.signal(sig, old)
            except (OSError, ValueError):
                pass
        _INTERRUPT_STATE["depth"] = 0
        _INTERRUPT_STATE["pending"] = False

    return restore


def _isolated_base_env(environ: Mapping[str, str], platform_name: str,
                       log_dir: Path, *,
                       isolate_temp: bool = False) -> Dict[str, str]:
    """Child env: original env, plus Linux XDG/temp isolation.

    Suites and Stage C jobs run with persistence off; on Linux the
    children additionally get XDG_DATA_HOME/CONFIG/CACHE and
    TEMP/TMP/TMPDIR inside the (already resolved) run directory, so a
    development run cannot write the real user dir or fall back to
    relative fixture paths in the checkout. Save-guard snapshots read
    the real user paths from the original environ. Windows keeps the
    tests/run.ps1 behaviour (real development user dir + snapshot
    guard), for parity, unless isolate_temp is set: Stage C jobs
    then also get an absolute per-run TEMP/TMP/TMPDIR on Windows, so
    child fixtures that write to TEMP (the extended probe's
    disposable save) cannot fall back to the inherited -- possibly
    empty or relative -- value and land in the checkout.
    """
    base_env = dict(environ)
    if platform_name.startswith("linux"):
        for var, sub in (("XDG_DATA_HOME", "data"),
                         ("XDG_CONFIG_HOME", "config"),
                         ("XDG_CACHE_HOME", "cache")):
            isolated = log_dir / "xdg" / sub
            isolated.mkdir(parents=True, exist_ok=True)
            base_env[var] = str(isolated)
        # Fixtures historically read TEMP/TMP, which Linux shells often
        # leave unset (resolving to relative paths in the checkout).
        # Give children an absolute temp dir inside the run directory
        # for all three spellings; OS.get_temp_dir() in fixtures uses
        # TMPDIR on Linux, so direct invocation works there too.
        run_tmp = log_dir / "tmp"
        run_tmp.mkdir(parents=True, exist_ok=True)
        for var in ("TEMP", "TMP", "TMPDIR"):
            base_env[var] = str(run_tmp)
    elif isolate_temp:
        run_tmp = log_dir / "tmp"
        run_tmp.mkdir(parents=True, exist_ok=True)
        for var in ("TEMP", "TMP", "TMPDIR"):
            base_env[var] = str(run_tmp)
    return base_env


def run_tests(root: Path, *, profile: str = "Quick",
              suites: Optional[Sequence[str]] = None, jobs: int = 3,
              timeout_seconds: int = 0, timeout_scale=None,
              godot_override: Optional[str] = None,
              environ: Optional[Mapping[str, str]] = None,
              platform_name: Optional[str] = None,
              which: Optional[vlacky.WhichCommand] = None,
              user_reader: Optional[Callable[[], str]] = None,
              backend=None, git_runner: Optional[GitRunner] = None,
              conflict_scanner: Optional[Callable[[Path, int], ConflictScan]] = None,
              godot_version_func: Optional[Callable[[str], Optional[str]]] = None,
              log_dir_parent: Optional[Path] = None) -> int:
    """Run suites with the tests/run.ps1 contract. Returns an exit code."""
    environ_map: Mapping[str, str] = os.environ if environ is None else environ
    platform = sys.platform if platform_name is None else platform_name
    which_cmd = vlacky.make_which(environ_map) if which is None else which
    if user_reader is None:
        user_reader = (vlacky._registry_user_godot_console
                       if platform == "win32" else (lambda: ""))
    restore = _install_signal_handlers()
    try:
        return _run_tests_inner(
            root, profile=profile, suites=suites, jobs=jobs,
            timeout_seconds=timeout_seconds, timeout_scale=timeout_scale,
            godot_override=godot_override,
            environ=environ_map, platform_name=platform, which=which_cmd,
            user_reader=user_reader, backend=backend, git_runner=git_runner,
            conflict_scanner=conflict_scanner,
            godot_version_func=godot_version_func,
            log_dir_parent=log_dir_parent)
    except (_Interrupted, KeyboardInterrupt):
        print("Interrupted; cleanup of running process trees was "
              "attempted (see any warnings above).", file=sys.stderr)
        return EXIT_INTERRUPTED
    except RunnerError as exc:
        print(str(exc), file=sys.stderr)
        return exc.exit_code
    except OSError as exc:
        print(str(exc), file=sys.stderr)
        return EXIT_FAIL
    finally:
        restore()


def _run_tests_inner(root: Path, *, profile: str,
                     suites: Optional[Sequence[str]], jobs: int,
                     timeout_seconds: int, timeout_scale, godot_override: Optional[str],
                     environ: Mapping[str, str], platform_name: str,
                     which: vlacky.WhichCommand,
                     user_reader: Callable[[], str], backend,
                     git_runner: Optional[GitRunner],
                     conflict_scanner, godot_version_func,
                     log_dir_parent: Optional[Path]) -> int:
    root = Path(root)
    scale = _resolve_timeout_scale(timeout_scale, environ)
    import_timeout = scaled_import_timeout(scale)
    if backend is None:
        backend = make_default_backend(platform_name, which)
    if isinstance(backend, WindowsBackend) and not backend.available:
        raise RunnerError(
            "Windows Python runner unavailable: PowerShell (powershell.exe "
            "or pwsh) and tools/win32-test-supervisor.ps1 are required for "
            "the Win32 process-tree supervisor.")
    if git_runner is None:
        git_runner = make_default_git_runner(root, which)
    godot = resolve_runner_godot(godot_override, environ, platform_name,
                                 which, user_reader)

    provenance_start = get_source_provenance(root, git_runner)
    real_world = real_user_world_path(root, environ, platform_name)
    real_world_start = get_world_state(real_world)
    dev_world = dev_user_world_path(root, environ, platform_name)
    dev_world_start = get_world_state(dev_world)

    scan_result = get_conflict_scan(root, platform_name, backend,
                                    conflict_scanner, os.getpid())
    if not scan_result.verified:
        print("Preflight warning: " + scan_result.reason)
    elif scan_result.conflicts:
        listed = ", ".join("PID %d %s" % (c.pid, c.name)
                           for c in scan_result.conflicts)
        print("Preflight warning: other Godot/test/tool process(es) "
              "reference this worktree: " + listed)

    scan = scan_project(root)
    if scan.missing_metadata:
        print("Missing Godot import metadata (%d):" % len(scan.missing_metadata))
        for entry in scan.missing_metadata:
            print("  " + entry)
        print("Run Godot headless import and commit the generated files: "
              "--headless --path . --import")
        return EXIT_FAIL
    if scan.bom_files:
        print("UTF-8 BOM found in Godot text sources (%d); save them as "
              "UTF-8 without BOM:" % len(scan.bom_files))
        for entry in scan.bom_files:
            print("  " + entry)
        return EXIT_FAIL

    parent = str(log_dir_parent) if log_dir_parent else environ.get("TMPDIR") or None
    # Resolve now, before the child environment is built from log_dir:
    # on Python 3.9-11 mkdtemp returns a relative path when TMPDIR (or
    # the parent) is relative, and children run with cwd=root, so a
    # relative log_dir would silently point into the checkout.
    log_dir = Path(tempfile.mkdtemp(prefix="vlacky-tests-", dir=parent)).resolve()

    # Child environment: original env, plus Linux XDG isolation (see
    # _isolated_base_env). Suites run with persistence off (as under
    # run.ps1); save-guard snapshots above still read the real paths.
    base_env = _isolated_base_env(environ, platform_name, log_dir)

    import_gate_reason: Optional[str] = None
    if import_required(root, scan.import_files):
        missing_cache = get_missing_import_cache(scan.import_files, root)
        print("Godot import cache is incomplete (%d missing); running "
              "--import once." % len(missing_cache))
        status_before = git_status_entry_paths(git_runner)
        import_result = run_import(backend, godot, root, log_dir,
                                   scan.import_files, base_env,
                                   import_timeout)
        if not import_result.accepted:
            print_import_rejection(import_result, log_dir,
                                   import_timeout)
            # The engine ran: a save change must not hide behind the
            # rejection (the PowerShell flow skips this comparison).
            print_changed_world_guards(check_world_guards(
                real_world, real_world_start, dev_world, dev_world_start,
                platform_name))
            return EXIT_FAIL
        if import_result.timed_out:
            print("Godot --import completed the cache but did not exit "
                  "within %d seconds; its own process tree was stopped "
                  "and the completed import was accepted."
                  % import_timeout)
        status_after = git_status_entry_paths(git_runner)
        if status_before is not None and status_after is not None:
            new_metadata = sorted(
                path for path in status_after - status_before
                if path.endswith(".uid") or path.endswith(".import"))
            if new_metadata:
                print("Godot --import created new metadata files that are "
                      "not committed yet:")
                for entry in new_metadata:
                    print("  " + entry)
                print("Commit them (or fix the .gdignore/import setup) "
                      "and re-run.")
                print("Logs: " + str(log_dir))
                print_changed_world_guards(check_world_guards(
                    real_world, real_world_start, dev_world, dev_world_start,
                    platform_name))
                return EXIT_FAIL
        else:
            # The advertised gate needs both snapshots; a failed read
            # downgrades provenance instead of silently skipping.
            import_gate_reason = (
                "post-import metadata check unavailable (git status failed)")
            print("Warning: " + import_gate_reason + "; the import "
                  "metadata gate is unverified.")

    if suites:
        selected: List[str] = []
        for name in suites:
            if name not in selected:
                selected.append(name)
        profile_label = "selected"
    else:
        selected = list(PROFILES[profile])
        profile_label = profile

    if godot_version_func is not None:
        version_func = godot_version_func
    else:
        _probe_timeout = vlacky.scaled_timeout_seconds(
            15, scale)
        version_func = lambda path: default_godot_version(  # noqa: E731
            path, timeout=_probe_timeout)
    try:
        godot_version = version_func(godot)
    except Exception:
        godot_version = None
    started_at = _utc_now_iso()
    provenance_status = provenance_start.status
    provenance_reason = provenance_start.reason
    if godot_version is None:
        provenance_status = "unverified"
        provenance_reason = ("%s; Godot version unavailable" % provenance_reason
                             if provenance_reason else "Godot version unavailable")
    if not scan_result.verified:
        # Documented policy: an unavailable conflict scan is a warning
        # AND unverified provenance, never a silent pass.
        provenance_status = "unverified"
        provenance_reason = ("%s; %s" % (provenance_reason, scan_result.reason)
                             if provenance_reason else scan_result.reason)
    if import_gate_reason:
        provenance_status = "unverified"
        provenance_reason = ("%s; %s" % (provenance_reason, import_gate_reason)
                             if provenance_reason else import_gate_reason)

    child_env = dict(base_env)
    child_env["VLACKY_CHECK_PROFILES"] = json.dumps(
        PROFILES, separators=(",", ":"), ensure_ascii=False)
    child_env["VLACKY_CHECK_COMMIT"] = provenance_start.commit or ""
    manifest_target = environ.get("VLACKY_CHECK_MANIFEST") or ""
    if (manifest_target.lower().endswith(".json") and len(selected) > 1):
        print("VLACKY_CHECK_MANIFEST file path '%s' is allowed for a single "
              "suite only; selected %d suites. Use a directory instead."
              % (manifest_target, len(selected)))
        print_changed_world_guards(check_world_guards(
            real_world, real_world_start, dev_world, dev_world_start,
            platform_name))
        return EXIT_USAGE

    return _run_suite_loop(
        root=root, godot=godot, backend=backend, git_runner=git_runner,
        log_dir=log_dir, selected=selected, profile_label=profile_label,
        jobs=jobs, timeout_seconds=timeout_seconds, timeout_scale=scale,
        child_env=child_env,
        provenance_start=provenance_start,
        provenance_status=provenance_status,
        provenance_reason=provenance_reason, started_at=started_at,
        godot_version=godot_version,
        real_world=real_world, real_world_start=real_world_start,
        dev_world=dev_world, dev_world_start=dev_world_start,
        platform_name=platform_name)


def _run_suite_loop(*, root: Path, godot: str, backend, git_runner: GitRunner,
                    log_dir: Path, selected: List[str], profile_label: str,
                    jobs: int, timeout_seconds: int, timeout_scale: float,
                    child_env: Mapping[str, str],
                    provenance_start: Provenance, provenance_status: str,
                    provenance_reason: Optional[str], started_at: str,
                    godot_version: Optional[str],
                    real_world: Optional[Path], real_world_start: WorldState,
                    dev_world: Optional[Path], dev_world_start: WorldState,
                    platform_name: str) -> int:
    pending: deque = deque(selected)
    running: List[_SuiteTask] = []
    results: List[dict] = []
    free_workers: List[int] = list(range(1, jobs + 1))
    launch_order = 0
    total_started = time.monotonic()
    interrupted = False
    print("Running %d suites (%s, %d workers)"
          % (len(selected), profile_label, jobs))
    try:
        while pending or running:
            while pending and len(running) < jobs:
                name = pending.popleft()
                smoke = (profile_label == "Quick" and name == "advanced_play")
                timeout = get_suite_timeout(name, smoke, timeout_seconds,
                                            timeout_scale)
                env = dict(child_env)
                env["VLACKY_CHECK_SUITE"] = name
                env["VLACKY_CHECK_MODE"] = "smoke" if smoke else "full"
                start_offset = round(time.monotonic() - total_started, 3)
                worker = free_workers.pop(0)
                launch_order += 1
                with _deferred_interruptions():
                    handle = backend.launch_suite(godot, root, log_dir, name,
                                                  smoke, env, timeout)
                    backend.update_tracking(handle)
                    running.append(_SuiteTask(
                        name=name, smoke=smoke, timeout=timeout, handle=handle,
                        worker=worker, order=launch_order,
                        start_offset=start_offset, started=time.monotonic(),
                        last_track=time.monotonic()))
                _raise_if_interrupt_pending()
            for task in list(running):
                now = time.monotonic()
                if now - task.last_track >= TRACK_INTERVAL_SECONDS:
                    backend.update_tracking(task.handle)
                    task.last_track = now
                exited = backend.poll(task.handle)
                if (not task.timed_out and not exited
                        and now - task.started > task.timeout):
                    task.timed_out = True
                if (task.timed_out and not exited and not task.tree_stopped
                        and not task.stop_failed):
                    task.kill_attempts += 1
                    backend.update_tracking(task.handle)
                    if backend.terminate(task.handle):
                        task.tree_stopped = True
                    elif task.kill_attempts >= MAX_TREE_KILL_ATTEMPTS:
                        task.stop_failed = True
                        print("Warning: failed to stop process tree of "
                              "suite '%s' after timeout (%d attempts); "
                              "marking suite failed."
                              % (task.name, task.kill_attempts))
                    exited = backend.poll(task.handle)
                if not exited and not task.stop_failed:
                    continue
                # Completion: always verify/sweep the tree once more.
                exited = backend.poll(task.handle)
                if exited:
                    backend.wait_exit(task.handle, 0)
                exit_code = backend.exit_code(task.handle) if exited else None
                cleanup_ok = (backend.cleanup_after_exit(task.handle)
                              if exited else False)
                if not cleanup_ok:
                    print("Warning: failed to stop or verify process tree "
                          "of suite '%s' during cleanup." % task.name)
                if exited and not task.timed_out:
                    was_forced = getattr(backend, "was_forced", None)
                    if was_forced is not None and was_forced(task.handle):
                        # A forced stop is an unconditional veto, even
                        # when Godot exited 0 with a passing summary:
                        # the reason only classifies the stop (timeout
                        # and control stops also read as timeouts).
                        task.forced = True
                        task.forced_reason = _supervisor_forced_reason(
                            backend, task.handle)
                        if task.forced_reason in ("", "timeout",
                                                  "control"):
                            task.timed_out = True
                if not exited:
                    # Last resort after verified attempts failed: hard
                    # kill only this runner-owned handle. Still a FAIL.
                    backend.kill_hard(task.handle)
                backend.close_files(task.handle)
                text = ""
                log_read_ok = True
                log_read_failed = None
                if not task.timed_out and exited:
                    out_text, out_ok = read_log_text_strict(
                        log_dir / (task.name + ".out"))
                    err_text, err_ok = read_log_text_strict(
                        log_dir / (task.name + ".err"))
                    text = out_text + "\n" + err_text
                    log_read_ok = out_ok and err_ok
                    if not out_ok:
                        log_read_failed = log_dir / (task.name + ".out")
                    elif not err_ok:
                        log_read_failed = log_dir / (task.name + ".err")
                summary = _SUMMARY_RE.search(text)
                script_error = bool(get_engine_error_lines(text)) if text else False
                elapsed = time.monotonic() - task.started
                end_offset = round(time.monotonic() - total_started, 3)
                checks = int(summary.group(1)) if summary else 0
                failures = int(summary.group(2)) if summary else -1
                passed = (not task.timed_out and not task.forced and exited
                          and not task.stop_failed and cleanup_ok
                          and log_read_ok
                          and exit_code == 0 and summary is not None
                          and failures == 0 and not script_error)
                results.append({
                    "Name": task.name,
                    "Mode": "smoke" if task.smoke else "full",
                    "Passed": passed,
                    "Checks": checks,
                    "Seconds": elapsed,
                    "TimedOut": task.timed_out,
                    "ExitCode": exit_code,
                    "ScriptErrors": script_error,
                    "Timeout": task.timeout,
                    "StartOffsetSeconds": task.start_offset,
                    "EndOffsetSeconds": end_offset,
                    "Worker": task.worker,
                    "Order": task.order,
                })
                label = task.name + (" (smoke)" if task.smoke else "")
                status_text = "PASS" if passed else "FAIL"
                print("[%s] %-22s %3d checks %5.2fs"
                      % (status_text, label, checks, elapsed))
                if not passed:
                    if task.timed_out:
                        print("Timed out after %d seconds. If the suite "
                              "only grew slower, raise its limit in "
                              "$suiteTimeouts or pass --timeout-seconds."
                              % task.timeout)
                    if task.forced and not task.timed_out:
                        print("Supervisor forced the stop (%s); suite "
                              "remains FAIL."
                              % (task.forced_reason or "forced"))
                    if task.stop_failed:
                        print("Process tree termination failed after "
                              "timeout; suite remains FAIL (timeout).")
                    print("Exit code: %s; script errors: %s; log: %s"
                          % (exit_code, script_error,
                             log_dir / (task.name + ".log")))
                    if not log_read_ok:
                        print("Warning: could not read suite log (%s); "
                              "suite marked failed." % log_read_failed)
                    if not task.timed_out and exited:
                        write_failure_summary(label, text)
                running.remove(task)
                free_workers.append(task.worker)
            if running:
                time.sleep(POLL_SECONDS)
    except (_Interrupted, KeyboardInterrupt):
        interrupted = True
    finally:
        # Defer further signals during the bounded sweep so a second
        # interruption cannot leave later workers unstopped.
        with _deferred_interruptions():
            for task in list(running):
                try:
                    if backend.poll(task.handle):
                        stopped = backend.cleanup_after_exit(task.handle)
                    else:
                        stopped = backend.terminate(task.handle)
                    if not stopped:
                        print("Warning: failed to stop or verify process tree "
                              "of suite '%s' during cleanup." % task.name)
                    if not backend.poll(task.handle):
                        backend.kill_hard(task.handle)
                except Exception:
                    pass
                try:
                    backend.close_files(task.handle)
                except Exception:
                    pass
    if interrupted:
        raise _Interrupted()

    failed = sum(1 for entry in results if not entry["Passed"])
    check_count = sum(int(entry["Checks"]) for entry in results)
    provenance_end = get_source_provenance_after_run(provenance_start, root,
                                                    git_runner)
    tree_changed = bool(provenance_end.status != "verified"
                        and provenance_end.reason
                        and "tree changed during run" in provenance_end.reason)
    if tree_changed:
        print("Warning: " + str(provenance_end.reason))
        provenance_status = "unverified"
        provenance_reason = ("%s; %s" % (provenance_reason, provenance_end.reason)
                             if provenance_reason else provenance_end.reason)
    elif (provenance_end.status != "verified"
          and provenance_status == "verified"):
        provenance_status = "unverified"
        provenance_reason = ("%s; %s" % (provenance_reason, provenance_end.reason)
                             if provenance_reason else provenance_end.reason)

    for guard in check_world_guards(real_world, real_world_start,
                                    dev_world, dev_world_start,
                                    platform_name):
        if guard["unavailable"]:
            print("Warning: " + guard["message"])
            provenance_status = "unverified"
            guard_reason = ("%s user://world.json guard unavailable"
                            % guard["label"])
            provenance_reason = ("%s; %s" % (provenance_reason, guard_reason)
                                 if provenance_reason else guard_reason)
        elif guard["changed"]:
            print("Warning: " + guard["message"])
            provenance_status = "unverified"
            guard_reason = ("%s user://world.json changed during run (%s)"
                            % (guard["label"], guard["detail"]))
            provenance_reason = ("%s; %s" % (provenance_reason, guard_reason)
                                 if provenance_reason else guard_reason)

    total_seconds = time.monotonic() - total_started
    report = {
        "Profile": profile_label,
        "Jobs": jobs,
        "Seconds": total_seconds,
        "Checks": check_count,
        "FailedSuites": failed,
        "Commit": provenance_start.commit,
        "Dirty": provenance_start.dirty,
        "DiffHash": provenance_start.diff_hash,
        "TreeChangedDuringRun": tree_changed,
        "ProvenanceStatus": provenance_status,
        "ProvenanceReason": provenance_reason,
        "StartedAt": started_at,
        "GodotVersion": godot_version,
        "TimeoutSeconds": timeout_seconds,
        "TimeoutScale": timeout_scale,
        "Suites": results,
    }
    report_path = log_dir / "results.json"
    report_path.write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8")
    print("Result: %d checks, %d failed suites, %.2fs total"
          % (check_count, failed, total_seconds))
    print("Report: " + str(report_path))
    if failed:
        print("Logs: " + str(log_dir))
        return EXIT_FAIL
    return EXIT_PASS


# --- Stage C: simulations, performance probe and captures ------------------
# Opt-in one-shot Godot jobs behind `simulate-building`,
# `simulate-play`, `performance-probe` and `capture`. They reuse the
# Stage B backend (verified process trees), preflight (metadata/BOM
# scan, one-shot import gate, worktree conflict scan), save guards,
# child-env isolation and provenance. The PowerShell entry points
# (tools/simulate_building.ps1, simulate_play.ps1,
# performance_probe.ps1) stay untouched and remain the default on
# Windows; `Story` keeps running through the test runner profiles.
# Findings are failures: a nonzero Godot exit, engine error lines, a
# timeout, an unverified process tree, an unreadable log, failed
# checks or a missing expected output all exit 1. Usage errors exit 2;
# interruption exits 130 with cleanup attempted and no result file.

BUILDING_SCRIPT = "res://tests/building_simulation_test.gd"
PROFILED_BUILDING_SCRIPT = "res://tests/simulation/profiled_building.gd"
PLAY_SCRIPT = "res://tests/play_simulation_test.gd"
PERFORMANCE_PROBE_SCRIPT = "res://tools/performance_probe.gd"
WORLD_PRESETS_CAPTURE_SCRIPT = "res://tools/world_presets_capture.gd"

_BUILDING_SUMMARY_RE = re.compile(
    r"Building simulation: (\d+) checks, (\d+) failures")
_PLAY_SUMMARY_RE = re.compile(
    r"Play simulation: (\d+) checks, (\d+) failures")
# world_presets_capture.gd prints one build line per world (its `failed`
# list names refused required parts; discarded/refused are notes) and,
# with --live, one watch line whose `issues` dict prints as "{  }" when
# clean (GDScript dictionary spelling, spaces included).
_CAPTURE_BUILD_RE = re.compile(
    r"(?m)^(\S+) (-?\d+): .*?failed (\[[^\]]*\]), discarded ")
_CAPTURE_LIVE_RE = re.compile(
    r"(?m)^\s*live [\d.]+ s: .*?issues (\{.*\}), walks ")

PLAY_PROFILES: Tuple[str, ...] = (
    "town", "roads_stress", "generated", "village", "presets")
PRESET_KINDS: Tuple[str, ...] = ("village", "town", "waterside")
CAPTURE_KINDS: Tuple[str, ...] = ("village", "town", "waterside")
CAPTURE_SHOTS: Tuple[str, ...] = ("map", "open", "street", "over")
CAPTURE_SEASONS: Tuple[str, ...] = ("winter", "spring", "summer", "autumn")
CAPTURE_PHASES: Tuple[str, ...] = ("day", "evening", "night")

DEFAULT_BUILDING_SEEDS: Tuple[int, ...] = (731, 2026, 42)
DEFAULT_PLAY_SEEDS: Tuple[int, ...] = (101, 2026, 731)
DEFAULT_CAPTURE_SEEDS: Tuple[int, ...] = (1,)
DEFAULT_CAPTURE_SHOTS: Tuple[str, ...] = ("map", "over")

# Default wall-clock limits of the Stage C jobs. An explicit
# --timeout-seconds stays absolute; without one the default is
# multiplied by the timeout scale.
DEFAULT_BUILDING_TIMEOUT_SECONDS = 120
DEFAULT_PLAY_TIMEOUT_SECONDS = 180
DEFAULT_PROBE_TIMEOUT_SECONDS = 180
DEFAULT_CAPTURE_TIMEOUT_SECONDS = 300

_BASELINE_REF_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._/-]*\Z")
_TAG_RE = re.compile(r"[A-Za-z0-9._-]+\Z")


@dataclass
class JobOutcome:
    exit_code: Optional[int] = None
    timed_out: bool = False
    forced: bool = False
    forced_reason: str = ""
    engine_errors: List[str] = field(default_factory=list)
    out_text: str = ""
    err_text: str = ""
    log_read_ok: bool = True
    tree_stopped: bool = False
    stop_failed: bool = False
    seconds: float = 0.0


def _stream_engine_errors(out_path: Path, err_path: Path) -> bool:
    """Best-effort early engine-error check while Godot still runs."""
    parts: List[str] = []
    for path in (out_path, err_path):
        try:
            parts.append(path.read_text(encoding="utf-8", errors="replace"))
        except (OSError, IOError):
            continue
    return bool(get_engine_error_lines("\n".join(parts)))


def _supervisor_forced_reason(backend, handle) -> str:
    """The supervisor's own stop reason ('' for legacy/other backends).

    Reasons are timeout/control/engine-error/supervisor-error: only
    timeout (and a Python-requested control stop, which the Python
    side requested because its own deadline fired) may be reported
    as a timeout; the others keep their actual reason.
    """
    loader = getattr(backend, "_load_result", None)
    result = loader(handle) if loader is not None else getattr(
        handle, "supervisor_result", None)
    if isinstance(result, dict) and result.get("forced_reason"):
        return str(result["forced_reason"])
    return ""


def _run_godot_job(backend, argv: Sequence[str], cwd: Path,
                   env: Mapping[str, str], log_dir: Path,
                   timeout_seconds: int) -> JobOutcome:
    """Run one Godot command under backend supervision to completion.

    A timeout, an engine-error line in either stream, or the
    supervisor's own forced disposition stops the verified process
    tree (at most MAX_TREE_KILL_ATTEMPTS terminate tries). Streams are
    read strictly at the end: an unreadable stream fails the job
    instead of counting as empty.
    """
    out_path = log_dir / "stdout.log"
    err_path = log_dir / "stderr.log"
    outcome = JobOutcome()
    handle = None
    started = time.monotonic()
    interrupted = False
    try:
        with _deferred_interruptions():
            handle = backend.launch_command(
                argv, cwd, env, out_path, err_path,
                timeout_seconds=timeout_seconds, spec_dir=log_dir,
                base_name="run")
            backend.update_tracking(handle)
        _raise_if_interrupt_pending()
        last_track = time.monotonic()
        last_engine_check = 0.0
        kill_attempts = 0
        while not backend.poll(handle):
            now = time.monotonic()
            if now - last_track >= TRACK_INTERVAL_SECONDS:
                backend.update_tracking(handle)
                last_track = now
            if (timeout_seconds > 0 and not outcome.timed_out
                    and now - started > timeout_seconds):
                outcome.timed_out = True
            if now - last_engine_check >= 0.25:
                last_engine_check = now
                if _stream_engine_errors(out_path, err_path):
                    outcome.forced = True
                    outcome.forced_reason = "engine-error"
            if (outcome.timed_out or outcome.forced) \
                    and kill_attempts < MAX_TREE_KILL_ATTEMPTS:
                kill_attempts += 1
                backend.update_tracking(handle)
                if backend.terminate(handle):
                    break
                if kill_attempts >= MAX_TREE_KILL_ATTEMPTS \
                        and not backend.poll(handle):
                    # Bounded failure path, as in the suite loop: stop
                    # polling forever, hard-kill in the finally sweep
                    # and let the unverified tree fail the job below.
                    outcome.stop_failed = True
                    print("Warning: failed to stop process tree after "
                          "timeout (%d attempts); marking job failed."
                          % kill_attempts)
                    break
            if backend.poll(handle):
                break
            time.sleep(POLL_SECONDS)
    except (_Interrupted, KeyboardInterrupt):
        interrupted = True
    finally:
        if handle is not None:
            with _deferred_interruptions():
                try:
                    if backend.poll(handle):
                        stopped = backend.cleanup_after_exit(handle)
                    elif outcome.stop_failed:
                        # Last resort after the verified attempts (see
                        # the loop): hard-kill only this owned handle.
                        # Still a FAIL: the tree stays unverified.
                        backend.kill_hard(handle)
                        backend.wait_exit(handle,
                                          CLEANUP_VERIFY_SECONDS)
                        stopped = False
                    else:
                        stopped = backend.terminate(handle)
                        backend.wait_exit(handle, CLEANUP_VERIFY_SECONDS)
                    outcome.tree_stopped = bool(stopped)
                    if not stopped:
                        print("Warning: failed to stop or verify the "
                              "Godot process tree during cleanup.")
                except Exception:
                    print("Warning: failed to stop or verify the Godot "
                          "process tree during cleanup.")
                try:
                    backend.close_files(handle)
                except Exception:
                    pass
    if interrupted:
        raise _Interrupted()
    if handle is not None and backend.poll(handle):
        outcome.exit_code = backend.exit_code(handle)
        was_forced = getattr(backend, "was_forced", None)
        if was_forced is not None and was_forced(handle):
            outcome.forced = True
            reason = _supervisor_forced_reason(backend, handle)
            # Only the supervisor's own timeout is a timeout; an
            # engine-error or supervisor-error stop keeps its reason
            # (a Python-side deadline already set timed_out above).
            if reason == "timeout":
                outcome.timed_out = True
            if reason and not outcome.forced_reason:
                outcome.forced_reason = reason
    out_text, out_ok = read_log_text_strict(out_path)
    err_text, err_ok = read_log_text_strict(err_path)
    outcome.out_text = out_text
    outcome.err_text = err_text
    outcome.log_read_ok = out_ok and err_ok
    if outcome.log_read_ok:
        outcome.engine_errors = get_engine_error_lines(
            out_text + "\n" + err_text)
    outcome.seconds = time.monotonic() - started
    return outcome


@dataclass
class _StageCContext:
    root: Path
    godot: str
    backend: object
    git_runner: GitRunner
    log_dir: Path
    base_env: Dict[str, str]
    environ: Mapping[str, str]
    platform_name: str
    which: vlacky.WhichCommand
    provenance_start: Provenance
    real_world: Optional[Path]
    real_world_start: WorldState
    dev_world: Optional[Path]
    dev_world_start: WorldState
    godot_version: Optional[str] = None
    conflict_scan_verified: bool = True
    conflict_scan_reason: str = ""
    import_gate_reason: str = ""
    timeout_scale: float = 1.0


def _prepare_stage_c_run(
        root: Path, *, log_prefix: str, godot_override: Optional[str],
        environ: Mapping[str, str], platform_name: str,
        which: vlacky.WhichCommand,
        user_reader: Callable[[], str], backend,
        git_runner: Optional[GitRunner],
        conflict_scanner: Optional[Callable[[Path, int], ConflictScan]],
        godot_version_func: Optional[Callable[[str], Optional[str]]],
        log_dir_parent: Optional[Path],
        timeout_scale: float = 1.0
) -> Tuple[Optional[_StageCContext], Optional[int]]:
    """Stage B preflight for one Stage C job (see _run_tests_inner).

    Returns (context, None) on success or (None, exit_code) after
    printing the rejection, mirroring the test runner's order:
    Godot/provenance/guards, conflict scan, metadata+BOM scan, run
    directory, isolated child env, one-shot import gate.
    """
    root = Path(root)
    import_timeout = scaled_import_timeout(timeout_scale)
    if backend is None:
        backend = make_default_backend(platform_name, which)
    if isinstance(backend, WindowsBackend) and not backend.available:
        raise RunnerError(
            "Windows Python runner unavailable: PowerShell "
            "(powershell.exe or pwsh) and "
            "tools/win32-test-supervisor.ps1 are required for the "
            "Win32 process-tree supervisor.")
    if git_runner is None:
        git_runner = make_default_git_runner(root, which)
    godot = resolve_runner_godot(godot_override, environ, platform_name,
                                 which, user_reader)
    provenance_start = get_source_provenance(root, git_runner)
    real_world = real_user_world_path(root, environ, platform_name)
    real_world_start = get_world_state(real_world)
    dev_world = dev_user_world_path(root, environ, platform_name)
    dev_world_start = get_world_state(dev_world)
    scan_result = get_conflict_scan(root, platform_name, backend,
                                    conflict_scanner, os.getpid())
    if not scan_result.verified:
        print("Preflight warning: " + scan_result.reason)
    elif scan_result.conflicts:
        listed = ", ".join("PID %d %s" % (c.pid, c.name)
                           for c in scan_result.conflicts)
        print("Preflight warning: other Godot/test/tool process(es) "
              "reference this worktree: " + listed)
    scan = scan_project(root)
    if scan.missing_metadata:
        print("Missing Godot import metadata (%d):"
              % len(scan.missing_metadata))
        for entry in scan.missing_metadata:
            print("  " + entry)
        print("Run Godot headless import and commit the generated "
              "files: --headless --path . --import")
        return None, EXIT_FAIL
    if scan.bom_files:
        print("UTF-8 BOM found in Godot text sources (%d); save them "
              "as UTF-8 without BOM:" % len(scan.bom_files))
        for entry in scan.bom_files:
            print("  " + entry)
        return None, EXIT_FAIL
    parent = str(log_dir_parent) if log_dir_parent \
        else environ.get("TMPDIR") or None
    # Absolute before the child env is built from it (P3): mkdtemp can
    # return a relative path for a relative TMPDIR on Python 3.9-11.
    log_dir = Path(tempfile.mkdtemp(prefix=log_prefix,
                                    dir=parent)).resolve()
    base_env = _isolated_base_env(environ, platform_name, log_dir,
                                  isolate_temp=True)
    import_gate_reason = ""
    if import_required(root, scan.import_files):
        missing_cache = get_missing_import_cache(scan.import_files, root)
        print("Godot import cache is incomplete (%d missing); running "
              "--import once." % len(missing_cache))
        status_before = git_status_entry_paths(git_runner)
        import_result = run_import(backend, godot, root, log_dir,
                                   scan.import_files, base_env,
                                   import_timeout)
        if not import_result.accepted:
            print_import_rejection(import_result, log_dir,
                                   import_timeout)
            print_changed_world_guards(check_world_guards(
                real_world, real_world_start, dev_world, dev_world_start,
                platform_name))
            return None, EXIT_FAIL
        if import_result.timed_out:
            print("Godot --import completed the cache but did not exit "
                  "within %d seconds; its own process tree was stopped "
                  "and the completed import was accepted."
                  % import_timeout)
        status_after = git_status_entry_paths(git_runner)
        if status_before is not None and status_after is not None:
            new_metadata = sorted(
                path for path in status_after - status_before
                if path.endswith(".uid") or path.endswith(".import"))
            if new_metadata:
                print("Godot --import created new metadata files that "
                      "are not committed yet:")
                for entry in new_metadata:
                    print("  " + entry)
                print("Commit them (or fix the .gdignore/import setup) "
                      "and re-run.")
                print("Logs: " + str(log_dir))
                print_changed_world_guards(check_world_guards(
                    real_world, real_world_start, dev_world,
                    dev_world_start, platform_name))
                return None, EXIT_FAIL
        else:
            import_gate_reason = (
                "post-import metadata check unavailable "
                "(git status failed)")
            print("Warning: " + import_gate_reason + "; the import "
                  "metadata gate is unverified.")
    if godot_version_func is not None:
        version_func = godot_version_func
    else:
        _probe_timeout = vlacky.scaled_timeout_seconds(
            15, vlacky.parse_timeout_scale(timeout_scale, "--timeout-scale"))
        version_func = lambda path: default_godot_version(  # noqa: E731
            path, timeout=_probe_timeout)
    try:
        godot_version = version_func(godot)
    except Exception:
        godot_version = None
    context = _StageCContext(
        root=root, godot=godot, backend=backend, git_runner=git_runner,
        log_dir=log_dir, base_env=base_env, environ=environ,
        platform_name=platform_name, which=which,
        provenance_start=provenance_start, real_world=real_world,
        real_world_start=real_world_start, dev_world=dev_world,
        dev_world_start=dev_world_start, godot_version=godot_version,
        conflict_scan_verified=scan_result.verified,
        conflict_scan_reason=scan_result.reason,
        import_gate_reason=import_gate_reason,
        timeout_scale=timeout_scale)
    return context, None


def _build_godot_argv(ctx: _StageCContext, script_res: str, *,
                      headless: bool, user_args: Sequence[str],
                      windowed: bool, xvfb: str) -> List[str]:
    """Godot argv for one Stage C job, with the windowed-display rule.

    Headless jobs pass --headless. Windowed jobs run directly when a
    display session exists (WSLg or a desktop); otherwise, with
    xvfb=auto/always, the external xvfb-run provides the virtual
    display. xvfb=never refuses a windowed run without a display.
    """
    argv = [ctx.godot]
    if headless:
        argv.append("--headless")
    argv += ["--path", str(ctx.root),
             "--log-file", str(ctx.log_dir / "engine.log"),
             "--audio-driver", "Dummy", "--script", script_res]
    if user_args:
        argv += ["--"] + list(user_args)
    if not windowed or not ctx.platform_name.startswith("linux"):
        return argv
    has_display = bool(ctx.environ.get("DISPLAY")
                       or ctx.environ.get("WAYLAND_DISPLAY"))
    if xvfb == "never" and not has_display:
        raise RunnerError(
            "windowed run requested but no DISPLAY or WAYLAND_DISPLAY "
            "is set (WSLg or desktop session) and --xvfb never "
            "forbids the virtual display (xvfb-run).")
    if xvfb == "always" or (xvfb == "auto" and not has_display):
        xvfb_run = ctx.which("xvfb-run")
        if not xvfb_run:
            raise RunnerError(
                "windowed run needs a display (WSLg/desktop) or "
                "xvfb-run in PATH; install xvfb and xauth (see "
                "docs/dev/linux-wsl.md).")
        return [xvfb_run, "-a"] + argv
    return argv


def _provenance_user_args(ctx: _StageCContext) -> List[str]:
    args: List[str] = []
    if ctx.provenance_start.commit:
        args.append("--revision=" + ctx.provenance_start.commit)
    if ctx.provenance_start.dirty:
        args.append("--dirty")
    return args


def _job_failure_reasons(outcome: JobOutcome,
                         timeout_seconds: int) -> List[str]:
    reasons: List[str] = []
    if outcome.timed_out and not outcome.forced:
        reasons.append("timed out after %d seconds" % timeout_seconds)
    if outcome.forced:
        detail = outcome.forced_reason or "forced"
        reasons.append("stopped early (%s)" % detail)
    if outcome.exit_code is None:
        reasons.append("Godot produced no exit code")
    elif outcome.exit_code != 0:
        reasons.append("Godot exited with code %d" % outcome.exit_code)
    if outcome.engine_errors:
        reasons.append("%d engine error line(s)"
                       % len(outcome.engine_errors))
    if not outcome.log_read_ok:
        reasons.append("engine log unreadable")
    if outcome.stop_failed:
        reasons.append("process tree termination failed after %d attempts"
                       % MAX_TREE_KILL_ATTEMPTS)
    if not outcome.tree_stopped:
        reasons.append("process tree cleanup unverified")
    return reasons


def _finish_stage_c_run(ctx: _StageCContext, *, tool: str,
                        params: Mapping[str, object],
                        outcome: JobOutcome, passed: bool,
                        reasons: List[str],
                        outputs: Mapping[str, object],
                        summary: Optional[Mapping[str, object]] = None
                        ) -> int:
    """Print job streams, provenance/guards, write result.json, exit."""
    provenance_end = get_source_provenance_after_run(
        ctx.provenance_start, ctx.root, ctx.git_runner)
    tree_changed = bool(
        provenance_end.status != "verified" and provenance_end.reason
        and "tree changed during run" in provenance_end.reason)
    provenance_status = provenance_end.status
    provenance_reason = provenance_end.reason
    notes: List[str] = []
    if tree_changed:
        print("Warning: " + str(provenance_end.reason))
    if not ctx.conflict_scan_verified and ctx.conflict_scan_reason:
        notes.append(ctx.conflict_scan_reason)
    if ctx.import_gate_reason:
        notes.append(ctx.import_gate_reason)
    if ctx.godot_version is None:
        notes.append("Godot version unavailable")
    guards = check_world_guards(ctx.real_world, ctx.real_world_start,
                                ctx.dev_world, ctx.dev_world_start,
                                ctx.platform_name)
    guard_entries: List[dict] = []
    for guard in guards:
        guard_entries.append({
            "label": guard["label"],
            "path": str(guard["path"]) if guard["path"] else None,
            "unavailable": bool(guard["unavailable"]),
            "changed": bool(guard["changed"]),
            "detail": guard["detail"],
        })
        if guard["unavailable"]:
            print("Warning: " + guard["message"])
            notes.append("%s user://world.json guard unavailable"
                         % guard["label"])
        elif guard["changed"]:
            print("Warning: " + guard["message"])
            notes.append("%s user://world.json changed during run (%s)"
                         % (guard["label"], guard["detail"]))
            passed = False
            reasons.append("user://world.json changed during run")
    if notes or provenance_status != "verified":
        provenance_status = "unverified"
        parts = [part for part in [provenance_reason] + notes if part]
        provenance_reason = "; ".join(parts) if parts else provenance_reason
    for text in (outcome.out_text, outcome.err_text):
        if text:
            sys.stdout.write(text if text.endswith("\n") else text + "\n")
    report = {
        "tool": tool,
        "passed": bool(passed),
        "reasons": list(reasons),
        "seconds": outcome.seconds,
        "exit_code": outcome.exit_code,
        "timed_out": bool(outcome.timed_out),
        "forced": bool(outcome.forced),
        "forced_reason": outcome.forced_reason or None,
        "engine_errors": list(outcome.engine_errors),
        "log_read_ok": bool(outcome.log_read_ok),
        "tree_stopped": bool(outcome.tree_stopped),
        "stop_failed": bool(outcome.stop_failed),
        "summary": dict(summary) if summary else None,
        "params": dict(params),
        "outputs": dict(outputs),
        "log_dir": str(ctx.log_dir),
        "godot_version": ctx.godot_version,
        "provenance": {
            "Commit": ctx.provenance_start.commit,
            "Dirty": ctx.provenance_start.dirty,
            "DiffHash": ctx.provenance_start.diff_hash,
            "Status": provenance_status,
            "Reason": provenance_reason,
            "TreeChangedDuringRun": tree_changed,
        },
        "world_guards": guard_entries,
    }
    report_path = ctx.log_dir / "result.json"
    report_path.write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8")
    if passed:
        print("Result: PASS (%.2fs)" % outcome.seconds)
    else:
        print("Result: FAIL (%s)" % "; ".join(reasons))
    print("Output: " + str(ctx.log_dir))
    if outputs.get("gallery"):
        print("Gallery: " + str(outputs["gallery"]))
    print("Report: " + str(report_path))
    return EXIT_PASS if passed else EXIT_FAIL


def _guarded_stage_c(func: Callable[[], int]) -> int:
    restore = _install_signal_handlers()
    try:
        return func()
    except (_Interrupted, KeyboardInterrupt):
        print("Interrupted; cleanup of the running process tree was "
              "attempted (see any warnings above).", file=sys.stderr)
        return EXIT_INTERRUPTED
    except RunnerError as exc:
        print(str(exc), file=sys.stderr)
        return exc.exit_code
    except OSError as exc:
        print(str(exc), file=sys.stderr)
        return EXIT_FAIL
    finally:
        restore()


def _usage_error(message: str) -> RunnerError:
    return RunnerError(message, exit_code=EXIT_USAGE)


def _validate_seeds(seeds: Optional[Sequence[int]],
                    default: Tuple[int, ...]) -> Tuple[int, ...]:
    values = tuple(default if seeds is None else seeds)
    if not values:
        raise _usage_error("at least one seed is required")
    for value in values:
        if not isinstance(value, int) or isinstance(value, bool):
            raise _usage_error("seed must be an integer: %r" % (value,))
    return values


def _validate_range(name: str, value: int, low: int, high: int) -> int:
    if not low <= int(value) <= high:
        raise _usage_error("%s must be between %d and %d (got %s)"
                           % (name, low, high, value))
    return int(value)


def _stage_c_timeout(timeout_seconds, default_base: int, scale: float) -> int:
    """Effective Stage C job limit: an explicit value stays absolute;
    without one the job default is multiplied by the timeout scale."""
    if timeout_seconds is None:
        return vlacky.scaled_timeout_seconds(default_base, scale)
    return _validate_range("timeout-seconds", timeout_seconds, 1, 1800)


def _validate_subset(name: str, values: Sequence[str],
                     allowed: Tuple[str, ...]) -> Tuple[str, ...]:
    result: List[str] = []
    for value in values:
        if value not in allowed:
            raise _usage_error("unknown %s %r (known: %s)"
                               % (name, value, ", ".join(allowed)))
        if value not in result:
            result.append(value)
    return tuple(result)


def _resolve_replay_path(replay: Optional[str]) -> Optional[Path]:
    if not replay:
        return None
    path = Path(replay).expanduser().resolve()
    if not path.is_file():
        raise _usage_error("replay file not found: %s" % path)
    return path


def _stage_c_common(environ, platform_name, which, user_reader):
    environ_map: Mapping[str, str] = os.environ if environ is None else environ
    platform = sys.platform if platform_name is None else platform_name
    which_cmd = vlacky.make_which(environ_map) if which is None else which
    if user_reader is None:
        user_reader = (vlacky._registry_user_godot_console
                       if platform == "win32" else (lambda: ""))
    return environ_map, platform, which_cmd, user_reader


def run_simulate_building(
        root: Path, *, seeds: Optional[Sequence[int]] = None, steps: int = 60,
        replay: Optional[str] = None, render: bool = False,
        self_test: bool = False, profile_roads: bool = False,
        timeout_seconds=None, timeout_scale=None, xvfb: str = "auto",
        godot_override: Optional[str] = None, environ=None,
        platform_name: Optional[str] = None, which=None, user_reader=None,
        backend=None, git_runner=None, conflict_scanner=None,
        godot_version_func=None, log_dir_parent: Optional[Path] = None
) -> int:
    """Exploratory building simulation (tools/simulate_building.ps1).

    Headless by default; render runs in a real window (WSLg/desktop
    directly, otherwise through xvfb-run). A finding, an engine error,
    a timeout or a missing report.json exits 1, never as success.
    """
    def inner() -> int:
        environ_map, platform, which_cmd, reader = _stage_c_common(
            environ, platform_name, which, user_reader)
        seed_values = _validate_seeds(seeds, DEFAULT_BUILDING_SEEDS)
        _validate_range("steps", steps, 2, 1000)
        scale = _resolve_timeout_scale(timeout_scale, environ_map)
        effective_timeout = _stage_c_timeout(
            timeout_seconds, DEFAULT_BUILDING_TIMEOUT_SECONDS, scale)
        replay_path = _resolve_replay_path(replay)
        ctx, failure = _prepare_stage_c_run(
            root, log_prefix="vlacky-building-",
            godot_override=godot_override, environ=environ_map,
            platform_name=platform, which=which_cmd, user_reader=reader,
            backend=backend, git_runner=git_runner,
            conflict_scanner=conflict_scanner,
            godot_version_func=godot_version_func,
            log_dir_parent=log_dir_parent, timeout_scale=scale)
        if failure is not None:
            return failure
        assert ctx is not None
        script = PROFILED_BUILDING_SCRIPT if profile_roads \
            else BUILDING_SCRIPT
        user_args = ["--seeds=" + ",".join(str(s) for s in seed_values),
                     "--steps=%d" % steps,
                     "--output=" + str(ctx.log_dir)]
        if replay_path is not None:
            user_args.append("--replay=" + str(replay_path))
        if self_test:
            user_args.append("--self-test")
        user_args += _provenance_user_args(ctx)
        argv = _build_godot_argv(ctx, script, headless=not render,
                                 user_args=user_args, windowed=render,
                                 xvfb=xvfb)
        outcome = _run_godot_job(ctx.backend, argv, ctx.root, ctx.base_env,
                                 ctx.log_dir, effective_timeout)
        reasons = _job_failure_reasons(outcome, effective_timeout)
        summary_match = _BUILDING_SUMMARY_RE.search(
            outcome.out_text + "\n" + outcome.err_text)
        summary = None
        if summary_match is None:
            reasons.append(
                "missing 'Building simulation: N checks, M failures' "
                "summary")
        else:
            checks = int(summary_match.group(1))
            failures = int(summary_match.group(2))
            summary = {"checks": checks, "failures": failures}
            if failures:
                reasons.append("%d building simulation failure(s)"
                               % failures)
        report_path = ctx.log_dir / "report.json"
        outputs: Dict[str, object] = {
            "output_dir": str(ctx.log_dir),
            "report_json": str(report_path) if report_path.is_file()
            else None,
        }
        if not report_path.is_file():
            reasons.append("missing report.json in output directory")
        return _finish_stage_c_run(
            ctx, tool="simulate-building",
            params={"seeds": list(seed_values), "steps": steps,
                    "replay": str(replay_path) if replay_path else None,
                    "render": bool(render), "self_test": bool(self_test),
                    "profile_roads": bool(profile_roads), "script": script,
                    "timeout_scale": scale},
            outcome=outcome, passed=not reasons, reasons=reasons,
            outputs=outputs, summary=summary)

    return _guarded_stage_c(inner)


def run_simulate_play(
        root: Path, *, seeds: Optional[Sequence[int]] = None, steps: int = 30,
        profile: Optional[str] = None, watch_seconds: int = 0,
        preset_kinds: Sequence[str] = (), replay: Optional[str] = None,
        self_test: bool = False, windowed: bool = False, xvfb: str = "auto",
        timeout_seconds=None, timeout_scale=None,
        godot_override: Optional[str] = None,
        environ=None, platform_name: Optional[str] = None, which=None,
        user_reader=None, backend=None, git_runner=None,
        conflict_scanner=None, godot_version_func=None,
        log_dir_parent: Optional[Path] = None) -> int:
    """Exploratory live-play simulation (tools/simulate_play.ps1).

    Headless by default (as the PowerShell script); windowed runs in
    a real window. A replay names its own profile: without an explicit
    profile the recorded one is used, a mismatch is a usage error.
    Watch seconds and preset kinds belong to the presets profile.
    """
    def inner() -> int:
        environ_map, platform, which_cmd, reader = _stage_c_common(
            environ, platform_name, which, user_reader)
        seed_values = _validate_seeds(seeds, DEFAULT_PLAY_SEEDS)
        _validate_range("steps", steps, 2, 500)
        _validate_range("watch-seconds", watch_seconds, 0, 3600)
        scale = _resolve_timeout_scale(timeout_scale, environ_map)
        effective_timeout = _stage_c_timeout(
            timeout_seconds, DEFAULT_PLAY_TIMEOUT_SECONDS, scale)
        kinds = _validate_subset("preset kind", tuple(preset_kinds),
                                 PRESET_KINDS)
        replay_path = _resolve_replay_path(replay)
        recorded_profile: Optional[str] = None
        if replay_path is not None:
            try:
                recorded = json.loads(replay_path.read_text(
                    encoding="utf-8", errors="replace"))
            except (OSError, ValueError) as exc:
                raise _usage_error("cannot read replay %s: %s"
                                   % (replay_path, exc))
            if not isinstance(recorded, dict):
                raise _usage_error("replay %s is not a JSON object"
                                   % replay_path)
            recorded_profile = str(recorded.get("profile") or "town")
            if recorded_profile not in PLAY_PROFILES:
                raise _usage_error(
                    "replay %s names unknown profile %r"
                    % (replay_path, recorded_profile))
            if profile is not None and profile != recorded_profile:
                raise _usage_error(
                    "replay was recorded with profile %s, not %s"
                    % (recorded_profile, profile))
        effective_profile = recorded_profile \
            if recorded_profile is not None else (profile or "town")
        if effective_profile not in PLAY_PROFILES:
            raise _usage_error(
                "unknown play profile %r (known: %s)"
                % (effective_profile, ", ".join(PLAY_PROFILES)))
        if watch_seconds > 0 and effective_profile != "presets":
            raise _usage_error(
                "--watch-seconds belongs to the presets profile "
                "(a replay may carry its own watch time)")
        if kinds and effective_profile != "presets":
            raise _usage_error(
                "--preset-kinds belongs to the presets profile")
        ctx, failure = _prepare_stage_c_run(
            root, log_prefix="vlacky-play-",
            godot_override=godot_override, environ=environ_map,
            platform_name=platform, which=which_cmd, user_reader=reader,
            backend=backend, git_runner=git_runner,
            conflict_scanner=conflict_scanner,
            godot_version_func=godot_version_func,
            log_dir_parent=log_dir_parent, timeout_scale=scale)
        if failure is not None:
            return failure
        assert ctx is not None
        user_args = ["--seeds=" + ",".join(str(s) for s in seed_values),
                     "--steps=%d" % steps,
                     "--profile=" + effective_profile,
                     "--output=" + str(ctx.log_dir)]
        if replay_path is not None:
            user_args.append("--replay=" + str(replay_path))
        if self_test:
            user_args.append("--self-test")
        if watch_seconds > 0:
            user_args.append("--watch-seconds=%d" % watch_seconds)
        if kinds:
            user_args.append("--preset-kinds=" + ",".join(kinds))
        user_args += _provenance_user_args(ctx)
        argv = _build_godot_argv(ctx, PLAY_SCRIPT, headless=not windowed,
                                 user_args=user_args, windowed=windowed,
                                 xvfb=xvfb)
        outcome = _run_godot_job(ctx.backend, argv, ctx.root, ctx.base_env,
                                 ctx.log_dir, effective_timeout)
        reasons = _job_failure_reasons(outcome, effective_timeout)
        summary_match = _PLAY_SUMMARY_RE.search(
            outcome.out_text + "\n" + outcome.err_text)
        summary = None
        if summary_match is None:
            reasons.append(
                "missing 'Play simulation: N checks, M failures' summary")
        else:
            checks = int(summary_match.group(1))
            failures = int(summary_match.group(2))
            summary = {"checks": checks, "failures": failures}
            if failures:
                reasons.append("%d play simulation failure(s)" % failures)
        report_path = ctx.log_dir / "report.json"
        outputs: Dict[str, object] = {
            "output_dir": str(ctx.log_dir),
            "report_json": str(report_path) if report_path.is_file()
            else None,
        }
        if not report_path.is_file():
            reasons.append("missing report.json in output directory")
        return _finish_stage_c_run(
            ctx, tool="simulate-play",
            params={"seeds": list(seed_values), "steps": steps,
                    "profile": effective_profile,
                    "watch_seconds": watch_seconds,
                    "preset_kinds": list(kinds),
                    "replay": str(replay_path) if replay_path else None,
                    "self_test": bool(self_test),
                    "windowed": bool(windowed), "script": PLAY_SCRIPT,
                    "timeout_scale": scale},
            outcome=outcome, passed=not reasons, reasons=reasons,
            outputs=outputs, summary=summary)

    return _guarded_stage_c(inner)


def run_performance_probe(
        root: Path, *, baseline_ref: Optional[str] = None,
        extended: bool = False, headless: bool = False,
        timeout_seconds=None, timeout_scale=None, xvfb: str = "auto",
        godot_override: Optional[str] = None, environ=None,
        platform_name: Optional[str] = None, which=None, user_reader=None,
        backend=None, git_runner=None, conflict_scanner=None,
        godot_version_func=None, log_dir_parent: Optional[Path] = None
) -> int:
    """Real-PC CPU/performance probe (tools/performance_probe.ps1).

    Windowed by default, as the PowerShell script: it measures real
    frames, so a headless pass is diagnostic only and says so. With
    --baseline-ref the landscape script is read from that git ref
    (plus the invalidate_clearance shim, as in performance_probe.ps1)
    and graded against the current tree in one run directory.
    """
    def inner() -> int:
        environ_map, platform, which_cmd, reader = _stage_c_common(
            environ, platform_name, which, user_reader)
        scale = _resolve_timeout_scale(timeout_scale, environ_map)
        effective_timeout = _stage_c_timeout(
            timeout_seconds, DEFAULT_PROBE_TIMEOUT_SECONDS, scale)
        if baseline_ref is not None \
                and not _BASELINE_REF_RE.match(baseline_ref):
            raise _usage_error("invalid baseline ref %r" % baseline_ref)
        ctx, failure = _prepare_stage_c_run(
            root, log_prefix="vlacky-probe-", timeout_scale=scale,
            godot_override=godot_override, environ=environ_map,
            platform_name=platform, which=which_cmd, user_reader=reader,
            backend=backend, git_runner=git_runner,
            conflict_scanner=conflict_scanner,
            godot_version_func=godot_version_func,
            log_dir_parent=log_dir_parent)
        if failure is not None:
            return failure
        assert ctx is not None
        user_args: List[str] = []
        if baseline_ref is not None:
            shown = ctx.git_runner(
                ["show", "%s:scripts/landscape.gd" % baseline_ref])
            if not shown.ok:
                raise RunnerError(
                    "cannot read baseline landscape.gd from %s: %s"
                    % (baseline_ref, shown.detail or "git show failed"))
            source = shown.output.decode("utf-8", errors="replace")
            # Older sources predate invalidate_clearance(); the probe
            # grades through it, so shim it only where it is missing
            # (a current ref already defines it -- appending again
            # would write a script with two definitions).
            if "func invalidate_clearance" not in source:
                source += ("\n\nfunc invalidate_clearance() -> void:\n"
                           "\tqueue_redraw()\n")
            baseline_file = ctx.log_dir / "baseline_landscape.gd"
            baseline_file.write_text(source, encoding="utf-8")
            user_args.append("--landscape-script=" + str(baseline_file))
        if extended:
            user_args.append("--extended")
        if headless:
            print("Warning: headless probe timings are not real frame "
                  "times; run windowed for a meaningful measurement.")
        argv = _build_godot_argv(ctx, PERFORMANCE_PROBE_SCRIPT,
                                 headless=headless, user_args=user_args,
                                 windowed=not headless, xvfb=xvfb)
        outcome = _run_godot_job(ctx.backend, argv, ctx.root, ctx.base_env,
                                 ctx.log_dir, effective_timeout)
        reasons = _job_failure_reasons(outcome, effective_timeout)
        if "PROBE_DONE" not in (outcome.out_text + "\n"
                                + outcome.err_text):
            reasons.append("missing PROBE_DONE marker in probe output")
        outputs: Dict[str, object] = {
            "output_dir": str(ctx.log_dir),
            "engine_log": str(ctx.log_dir / "engine.log"),
        }
        if baseline_ref is not None:
            outputs["baseline_landscape"] = str(
                ctx.log_dir / "baseline_landscape.gd")
        return _finish_stage_c_run(
            ctx, tool="performance-probe",
            params={"baseline_ref": baseline_ref,
                    "extended": bool(extended),
                    "headless": bool(headless),
                    "script": PERFORMANCE_PROBE_SCRIPT,
                    "timeout_scale": scale},
            outcome=outcome, passed=not reasons, reasons=reasons,
            outputs=outputs)

    return _guarded_stage_c(inner)


def _expected_capture_names(kinds: Sequence[str], seeds: Sequence[int],
                            shots: Sequence[str], tag: str) -> List[str]:
    names: List[str] = []
    suffix = ("-" + tag) if tag else ""
    for kind in kinds:
        for seed in seeds:
            base = "%s-%d%s" % (kind, seed, suffix)
            for shot in shots:
                names.append("%s-%s.png" % (base, shot))
    return names


def _write_capture_gallery(log_dir: Path, present: Sequence[str],
                           missing: Sequence[str],
                           ctx: _StageCContext) -> Optional[Path]:
    """Local, offline gallery page over the capture PNGs (no server)."""
    if not present:
        return None
    commit = ctx.provenance_start.commit or "unknown"
    dirty = " (dirty tree)" if ctx.provenance_start.dirty else ""
    version = ctx.godot_version or "unknown"
    lines = [
        "<!DOCTYPE html>",
        '<html lang="en">',
        "<head>",
        '<meta charset="utf-8">',
        "<title>Vlacky captures</title>",
        "</head>",
        "<body>",
        "<h1>Vlacky captures</h1>",
        "<p>Commit %s%s · Godot %s · %s</p>"
        % (html.escape(commit), html.escape(dirty), html.escape(version),
           html.escape(_utc_now_iso())),
    ]
    for name in present:
        lines.append("<figure>")
        lines.append('<img src="%s" alt="%s">'
                     % (html.escape("shots/" + name, quote=True),
                        html.escape(name, quote=True)))
        lines.append("<figcaption>%s</figcaption>" % html.escape(name))
        lines.append("</figure>")
    if missing:
        lines.append("<h2>Missing captures</h2>")
        lines.append("<ul>")
        for name in missing:
            lines.append("<li>%s</li>" % html.escape(name))
        lines.append("</ul>")
    lines.append("</body>")
    lines.append("</html>")
    gallery_path = log_dir / "gallery.html"
    gallery_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return gallery_path


def run_capture(
        root: Path, *, kinds: Optional[Sequence[str]] = None,
        seeds: Optional[Sequence[int]] = None,
        shots: Optional[Sequence[str]] = None, season: str = "",
        phase: str = "", tag: str = "", live: float = 0.0,
        timeout_seconds=None, timeout_scale=None, xvfb: str = "auto",
        godot_override: Optional[str] = None, environ=None,
        platform_name: Optional[str] = None, which=None, user_reader=None,
        backend=None, git_runner=None, conflict_scanner=None,
        godot_version_func=None, log_dir_parent: Optional[Path] = None
) -> int:
    """PNG captures of the real game plus a local HTML gallery.

    Drives tools/world_presets_capture.gd in a real window (2D map and
    LOD 3D shots of the finished worlds; persistence off, no saved
    world is read). PNGs land in <run>/shots/, the gallery at
    <run>/gallery.html. A missing PNG, a refused preset build or a
    live-watch finding is a failure, not a partial pass.
    """
    def inner() -> int:
        environ_map, platform, which_cmd, reader = _stage_c_common(
            environ, platform_name, which, user_reader)
        kind_values = _validate_subset(
            "capture kind",
            tuple(CAPTURE_KINDS if kinds is None else kinds),
            CAPTURE_KINDS)
        if not kind_values:
            raise _usage_error("at least one capture kind is required")
        seed_values = _validate_seeds(seeds, DEFAULT_CAPTURE_SEEDS)
        shot_values = _validate_subset(
            "capture shot",
            tuple(DEFAULT_CAPTURE_SHOTS if shots is None else shots),
            CAPTURE_SHOTS)
        if not shot_values:
            raise _usage_error("at least one capture shot is required")
        if season and season not in CAPTURE_SEASONS:
            raise _usage_error("unknown season %r (known: %s)"
                               % (season, ", ".join(CAPTURE_SEASONS)))
        if phase and phase not in CAPTURE_PHASES:
            raise _usage_error("unknown day phase %r (known: %s)"
                               % (phase, ", ".join(CAPTURE_PHASES)))
        if tag and not _TAG_RE.match(tag):
            raise _usage_error(
                "capture tag %r may only contain letters, digits, "
                "'.', '_' and '-'" % tag)
        if not 0.0 <= float(live) <= 3600.0:
            raise _usage_error("live seconds must be between 0 and 3600 "
                               "(got %s)" % live)
        if 0.0 < float(live) < 1.0 / 30.0:
            # The capture script steps at 1/30 s; below one tick it
            # runs zero steps and its travel report is meaningless.
            raise _usage_error(
                "live seconds " + repr(float(live)) + " is below one "
                "simulation tick (1/30 s); use 0 or at least 0.034")
        scale = _resolve_timeout_scale(timeout_scale, environ_map)
        effective_timeout = _stage_c_timeout(
            timeout_seconds, DEFAULT_CAPTURE_TIMEOUT_SECONDS, scale)
        ctx, failure = _prepare_stage_c_run(
            root, log_prefix="vlacky-capture-", timeout_scale=scale,
            godot_override=godot_override, environ=environ_map,
            platform_name=platform, which=which_cmd, user_reader=reader,
            backend=backend, git_runner=git_runner,
            conflict_scanner=conflict_scanner,
            godot_version_func=godot_version_func,
            log_dir_parent=log_dir_parent)
        if failure is not None:
            return failure
        assert ctx is not None
        shots_dir = ctx.log_dir / "shots"
        shots_dir.mkdir(parents=True, exist_ok=True)
        user_args = ["--kinds=" + ",".join(kind_values),
                     "--seeds=" + ",".join(str(s) for s in seed_values),
                     "--shots=" + ",".join(shot_values),
                     "--out=" + str(shots_dir)]
        if season:
            user_args.append("--season=" + season)
        if phase:
            user_args.append("--phase=" + phase)
        if tag:
            user_args.append("--tag=" + tag)
        if float(live) > 0:
            # Full round-trip precision: %.6g would shorten a value
            # just above one tick (0.03333334) to 0.0333333, below
            # the tick the capture script steps at.
            user_args.append("--live=" + repr(float(live)))
        argv = _build_godot_argv(ctx, WORLD_PRESETS_CAPTURE_SCRIPT,
                                 headless=False, user_args=user_args,
                                 windowed=True, xvfb=xvfb)
        outcome = _run_godot_job(ctx.backend, argv, ctx.root, ctx.base_env,
                                 ctx.log_dir, effective_timeout)
        reasons = _job_failure_reasons(outcome, effective_timeout)
        expected = _expected_capture_names(kind_values, seed_values,
                                           shot_values, tag)
        present = [name for name in expected
                   if (shots_dir / name).is_file()]
        missing = [name for name in expected if name not in present]
        if missing:
            shown = ", ".join(missing[:10])
            extra = "" if len(missing) <= 10 \
                else " (+%d more)" % (len(missing) - 10)
            reasons.append("missing capture(s): %s%s" % (shown, extra))
        # The capture script exits 0 even when a preset build was
        # refused in part or the live watch found something; those
        # printed findings are failures here (images are retained).
        # Every requested world must also have printed its build
        # result (and, with --live, its live result): a missing or
        # malformed line for any kind/seed is never a pass.
        combined = outcome.out_text + "\n" + outcome.err_text
        build_matches = list(_CAPTURE_BUILD_RE.finditer(combined))
        # The capture script prints one build line per requested
        # world in request order (kinds outer, seeds inner); live
        # rows carry no identity, so each is associated with the
        # nearest preceding build line (its section). The build
        # sequence must match the request exactly -- no missing,
        # duplicate, unexpected or reordered rows -- and with
        # --live every section must hold exactly one live row.
        found_sequence = [(match.group(1), int(match.group(2)))
                          for match in build_matches]
        expected_sequence = [(kind, seed) for kind in kind_values
                             for seed in seed_values]

        def _label(world) -> str:
            return "%s %d" % (world[0], world[1])

        found_counts: Dict[Tuple[str, int], int] = {}
        for world in found_sequence:
            found_counts[world] = found_counts.get(world, 0) + 1
        expected_counts: Dict[Tuple[str, int], int] = {}
        for world in expected_sequence:
            expected_counts[world] = expected_counts.get(world, 0) + 1
        # Count-aware lists: one entry per shortfall/overflow row.
        missing_builds = []
        for world in expected_sequence:
            if found_counts.get(world, 0) < expected_counts[world]:
                missing_builds.append(_label(world))
                found_counts[world] = found_counts.get(world, 0) + 1
        duplicate_builds = []
        seen_counts: Dict[Tuple[str, int], int] = {}
        for world in found_sequence:
            seen_counts[world] = seen_counts.get(world, 0) + 1
            if seen_counts[world] > expected_counts.get(world, 0):
                duplicate_builds.append(_label(world))
        unexpected_builds = [_label(world) for world in found_sequence
                             if world not in expected_counts]
        if missing_builds:
            reasons.append("missing capture build result(s): %s"
                           % ", ".join(missing_builds[:10]))
        if duplicate_builds and not unexpected_builds:
            reasons.append("duplicate capture build result(s): %s"
                           % ", ".join(duplicate_builds[:10]))
        if unexpected_builds:
            reasons.append("unexpected capture build result(s): %s"
                           % ", ".join(unexpected_builds[:10]))
        if (not missing_builds and not duplicate_builds
                and not unexpected_builds
                and found_sequence != expected_sequence):
            reasons.append(
                "capture build results out of order (expected %s; got "
                "%s)" % (", ".join(_label(w) for w in expected_sequence),
                         ", ".join(_label(w) for w in found_sequence)))
        for build_match in build_matches:
            if build_match.group(3).strip() != "[]":
                reasons.append(
                    "preset build failed for %s seed %s: %s"
                    % (build_match.group(1), build_match.group(2),
                       build_match.group(3)))
        live_matches = list(_CAPTURE_LIVE_RE.finditer(combined))
        if float(live) > 0:
            starts = [match.start() for match in build_matches]
            per_section = [0] * len(build_matches)
            orphans = 0
            for live_match in live_matches:
                section = bisect.bisect_right(starts, live_match.start()) - 1
                if section < 0:
                    orphans += 1
                else:
                    per_section[section] += 1
            if orphans:
                reasons.append(
                    "live-watch output before any build result "
                    "(%d rows)" % orphans)
            for index, count in enumerate(per_section):
                world = found_sequence[index]
                if count == 0:
                    reasons.append("missing live-watch output for %s"
                                   % _label(world))
                elif count > 1:
                    reasons.append(
                        "duplicate live-watch output for %s (%d rows)"
                        % (_label(world), count))
            if not build_matches and not live_matches:
                reasons.append(
                    "missing live-watch output for %d requested worlds"
                    % len(expected_sequence))
        for live_match in live_matches:
            # GDScript prints an empty dictionary as "{  }".
            if "".join(live_match.group(1).split()) != "{}":
                reasons.append("live capture findings: %s"
                               % live_match.group(1))
        gallery_path = _write_capture_gallery(ctx.log_dir, present,
                                              missing, ctx)
        outputs: Dict[str, object] = {
            "output_dir": str(ctx.log_dir),
            "shots_dir": str(shots_dir),
            "gallery": str(gallery_path) if gallery_path else None,
            "png_count": len(present),
            "missing": missing,
        }
        return _finish_stage_c_run(
            ctx, tool="capture",
            params={"kinds": list(kind_values),
                    "seeds": list(seed_values),
                    "shots": list(shot_values), "season": season,
                    "phase": phase, "tag": tag, "live": float(live),
                    "script": WORLD_PRESETS_CAPTURE_SCRIPT,
                    "timeout_scale": scale},
            outcome=outcome, passed=not reasons, reasons=reasons,
            outputs=outputs)

    return _guarded_stage_c(inner)
