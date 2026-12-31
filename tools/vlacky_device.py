#!/usr/bin/env python3
"""Shared Python Android device tooling (opt-in, standard library only).

Stage D2 ports the device side of the PowerShell Android tooling: the
per-device ADB lock, install of the benchmark package, the performance
probe and the 3D benchmark. The PowerShell scripts stay the default and
unchanged; sources of truth are ``tools/adb-lock-common.ps1``,
``tools/android-common.ps1``, ``tools/performance_android.ps1`` and
``tools/experiment-3d-android.ps1``.

Commands (wired in ``tools/vlacky.py``):

    python tools/vlacky.py device --device ID [--adb-server HOST:PORT]
    python tools/vlacky.py install --device ID --apk APK
        [--adb-server HOST:PORT]
    python tools/vlacky.py benchmark --device ID --kind performance|view3d
        --keep-installed [--apk APK] [--reuse-installed]
        [--timeout-seconds S] [--expected-cases N] [--signing MODE]
        [--profile NAME ...] [--fixture NAME] [hitch options]

Device lock: a wireless device is locked under its address and under its
hardware serial. A live lock on any other adb address of the same device
(``adb devices -l``) refuses the run, because the PowerShell scripts lock
only the address they were given. Windows and WSL Python hold the lock in
``tools/adb-lock-holder.ps1``, a process around the unchanged PowerShell
lock code; native Linux has a local lock with the same record. Only
``adb devices -l`` and ``getprop ro.serialno`` of a wireless device run
before the lock is held, and every later adb call checks it.

ADB rules: only the SDK adb (never one from PATH), never ``kill-server``,
``start-server``, ``uninstall`` or ``pm clear``, and never the game
package ``cz.vlacky.hra``. An ``--adb-server HOST:PORT`` is passed with
``-H/-P``, never inherited from the environment, and its version is
compared before use, because a mismatched client kills the server and
drops other people's wireless connections. ``--adb-server windows``
relays to the server on Windows from WSL without a network port
(``tools/adb-bridge.ps1``). After a wireless reconnect the
hardware serial is read again; another device ends the run.

Exit codes: 0 = success, 1 = failure, 2 = usage error, 130 = interrupted.
A run whose app could not be confirmed stopped, or whose lock was lost or
not released, never exits 0.

Accepted residual risks are listed in ``docs/dev/linux-wsl.md``.
"""
from __future__ import annotations

import errno
import json
import math
import os
import re
import secrets
import shutil
import socket
import subprocess
import sys
import threading
import time
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable, Dict, List, Mapping, Optional, Sequence, Tuple

sys.dont_write_bytecode = True

import vlacky  # noqa: E402
import vlacky_android as android_mod  # noqa: E402
import vlacky_runner as runner  # noqa: E402

EXIT_PASS = 0
EXIT_FAIL = 1
EXIT_USAGE = 2
EXIT_INTERRUPTED = 130

BENCHMARK_PACKAGE = "cz.vlacky.hra.benchmark"
GAME_PACKAGE = "cz.vlacky.hra"
_GAME_RE = re.compile(r"cz\.vlacky\.hra(?!\.benchmark\b)")
LAUNCHER_COMPONENT = "com.godot.game.GodotAppLauncher"
REMOTE_FILES = "/sdcard/Android/data/%s/files" % BENCHMARK_PACKAGE
REQUEST_PATH = REMOTE_FILES + "/vlacky-benchmark-request.json"
# VLACKY_ADB_LOCK_TOKEN is deliberately not a Python-side concept: it is
# stripped from every child environment, the holder included, so there is
# no lock inherited from a parent process.
HOLDER_SCRIPT_NAME = "adb-lock-holder.ps1"
BRIDGE_SCRIPT_NAME = "adb-bridge.ps1"
WINDOWS_SERVER = "windows"  # value of --adb-server

_SERIAL_RE = re.compile(r"^[A-Za-z0-9_.:-]+$")
_DAEMON_LINE_RE = re.compile(
    r"^\* daemon (not running|started successfully)")
_RETRYABLE_RE = re.compile(
    r"daemon not running|failed to start daemon|device offline|"
    r"device .* not found|connection reset")
_DEVICE_L_ROW_RE = re.compile(r"^(\S+)\s+(\S+)(?:\s+(.*))?$")


def _parse_device_rows(lines: Sequence[str]) -> List[dict]:
    """Parse `adb devices -l` rows into serial/state/attrs dicts."""
    rows = []
    for line in lines:
        match = _DEVICE_L_ROW_RE.match(line.strip())
        if not match or line.startswith("List of devices"):
            continue
        attrs = {}
        for token in (match.group(3) or "").split():
            if ":" in token:
                key, value = token.split(":", 1)
                attrs[key] = value
        rows.append({"serial": match.group(1), "state": match.group(2),
                     "attrs": attrs})
    return rows


_SERVER_RE = re.compile(r"^([A-Za-z0-9._-]+):(\d+)$")
_WIRELESS_RE = re.compile(r":\d+$")

SCRIPTS_DIR = Path(__file__).resolve().parent


class DeviceError(android_mod.AndroidError):
    pass


class DeviceUsageError(android_mod.AndroidUsageError):
    pass


class DeviceLockError(DeviceError):
    pass


class DeviceLockLost(DeviceError):
    pass


# --- Device lock ------------------------------------------------------------
# Windows and WSL Python use the PowerShell holder process, so exactly one
# implementation (tools/adb-lock-common.ps1) reads and writes the Windows
# lock files. Native Linux has a local lock with the same record keys
# (serial, pid, start_time, token, created_at) and an fcntl guard.
#
# A lock object is created first and acquired second, so its owner (the
# session) can always release it, whatever interrupts the acquisition.


def safe_serial(serial: str) -> str:
    safe = re.sub(r"[^A-Za-z0-9_.-]", "_", serial)
    if not safe:
        raise DeviceUsageError("device serial %r has no usable filename "
                               "characters" % (serial,))
    return safe


def lock_path_for(temp_root: Path, serial: str) -> Path:
    return Path(temp_root) / ("vlacky-adb-lock-" + safe_serial(serial))


def _iso_now() -> str:
    now = datetime.now(timezone.utc)
    return now.strftime("%Y-%m-%dT%H:%M:%S.") + \
        "%07dZ" % (now.microsecond * 10)


def _read_lock_record(path: Path) -> Optional[dict]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return {
            "serial": str(data.get("serial") or ""),
            "pid": int(data.get("pid") or 0),
            "start_time": str(data.get("start_time") or ""),
            "token": str(data.get("token") or ""),
        }
    except (OSError, ValueError, TypeError, AttributeError):
        return None


@dataclass
class LockRecord:
    serial: str
    path: Path
    pid: int
    start_time: str
    token: str
    reclaimed: Optional[str] = None


class DeviceLock:
    """One all-or-nothing lock set. assert_alive() gates every adb call.

    ``aliases`` are other adb addresses of the same physical device. They
    are not locked, but a live lock on any of them refuses the acquire,
    before taking our own names and once more right after.
    """

    def __init__(self, serials: Sequence[str],
                 aliases: Sequence[str] = ()) -> None:
        self.serials = sorted({s for s in serials if s})
        if not self.serials:
            raise DeviceUsageError("device lock requires at least one serial")
        self.aliases = sorted(set(aliases) - set(self.serials))
        for serial in self.serials + self.aliases:
            if not _SERIAL_RE.match(serial):
                raise DeviceUsageError(
                    "invalid device identifier %r" % (serial,))
        self.records: List[LockRecord] = []
        self._released = False

    def acquire(self) -> None:
        try:
            self._acquire()
        except BaseException:
            self.release()
            raise

    def release(self) -> bool:
        """Release once; True only when the release was confirmed."""
        if self._released:
            return True
        self._released = True
        # A second Ctrl+C must not stop the release halfway.
        with runner._deferred_interruptions():
            return self._release()

    def assert_alive(self) -> None:
        if self._released or not self.records:
            raise DeviceLockLost("the device lock is not held")
        self._assert_owner_alive()
        for record in self.records:
            if not self._is_ours(record):
                raise DeviceLockLost(
                    "ADB lock record for '%s' changed or vanished (%s); "
                    "refusing to continue unlocked"
                    % (record.serial, record.path))

    @staticmethod
    def _is_ours(record: LockRecord) -> bool:
        current = _read_lock_record(record.path)
        return current is not None and current["token"] == record.token

    def _acquire(self) -> None:
        raise NotImplementedError

    def _release(self) -> bool:
        raise NotImplementedError

    def _assert_owner_alive(self) -> None:
        raise NotImplementedError


# Native Linux lock.

def _proc_start_time(pid: int) -> str:
    """Start time in clock ticks since boot ("" when not running).

    Compared exactly. The wall-clock form would need ``btime`` from
    /proc/stat, which moves by a second when the clock is adjusted and
    would make a live lock look stale in the middle of a run.
    """
    try:
        text = Path("/proc/%d/stat" % pid).read_text(
            encoding="utf-8", errors="replace")
        return "ticks:%d" % runner.parse_proc_stat(text).starttime
    except (OSError, ValueError, IndexError):
        return ""


def _record_owner_alive(record: Optional[dict]) -> bool:
    return record is not None and record["pid"] > 0 and \
        bool(record["start_time"]) and \
        _proc_start_time(record["pid"]) == record["start_time"]


class NativeDeviceLock(DeviceLock):
    def __init__(self, serials, aliases, temp_root: Path):
        super().__init__(serials, aliases)
        self.temp_root = Path(temp_root)

    def _guard(self, path: Path, timeout: float = 15.0):
        import fcntl
        handle = open(str(path) + ".guard", "a+")
        deadline = time.monotonic() + timeout
        while True:
            try:
                fcntl.flock(handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                return handle
            except OSError:
                if time.monotonic() >= deadline:
                    handle.close()
                    raise DeviceLockError(
                        "timed out waiting for ADB lock coordination: %s"
                        % path)
                time.sleep(0.025)

    def _assert_aliases_unlocked(self) -> None:
        for alias in self.aliases:
            path = lock_path_for(self.temp_root, alias)
            record = _read_lock_record(path)
            if _record_owner_alive(record):
                raise DeviceLockError(
                    "Device '%s' (another connection of the same device) is "
                    "locked for measurement by another process (PID %d; "
                    "lock %s)." % (alias, record["pid"], path))

    def _acquire(self) -> None:
        self.temp_root.mkdir(parents=True, exist_ok=True)
        self._assert_aliases_unlocked()
        for serial in self.serials:
            self._acquire_one(serial)
        self._assert_aliases_unlocked()

    def _acquire_one(self, serial: str) -> None:
        path = lock_path_for(self.temp_root, serial)
        start_time = _proc_start_time(os.getpid())
        if not start_time:
            raise DeviceLockError(
                "cannot read start time of lock owner PID %d" % os.getpid())
        with self._guard(path), runner._deferred_interruptions():
            reclaimed: Optional[str] = None
            if path.exists():
                existing = _read_lock_record(path)
                if _record_owner_alive(existing):
                    raise DeviceLockError(
                        "Device '%s' is locked for measurement by another "
                        "process (PID %d; lock %s). Wait for it to finish or "
                        "choose another device."
                        % (serial, existing["pid"], path))
                reclaimed = "unreadable lock file" if existing is None \
                    else "stale lock (PID %d is not alive)" % existing["pid"]
                path.unlink()
            record = LockRecord(serial, path, os.getpid(), start_time,
                                secrets.token_hex(16), reclaimed)
            tmp = path.with_name("%s.%s.tmp" % (path.name, record.token))
            tmp.write_text(json.dumps({
                "serial": serial, "pid": record.pid,
                "start_time": start_time, "token": record.token,
                "created_at": _iso_now()}), encoding="utf-8")
            try:
                os.link(tmp, path)  # never clobbers an existing file
            finally:
                tmp.unlink()
            self.records.append(record)
        runner._raise_if_interrupt_pending()

    def _assert_owner_alive(self) -> None:
        pass  # this very process

    def _release(self) -> bool:
        ok = True
        for record in reversed(self.records):
            try:
                with self._guard(record.path, timeout=5.0):
                    if self._is_ours(record):
                        record.path.unlink()
                    else:
                        ok = False  # lost during the run; not ours to remove
            except (OSError, DeviceLockError):
                ok = False
        return ok


# PowerShell holder lock (Windows Python and WSL Python).

def _wslpath(direction: str, path: str, which, environ) -> str:
    """``wslpath -w`` or ``-u``: the mount point of drives is configurable."""
    wslpath = which("wslpath")
    if not wslpath:
        raise DeviceLockError("WSL interop unavailable: wslpath not found")
    try:
        proc = subprocess.run([wslpath, direction, path],
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              timeout=15, env=environ)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise DeviceLockError(
            "WSL interop unavailable: wslpath failed (%s)" % exc)
    converted = proc.stdout.decode("utf-8", errors="replace").strip()
    if proc.returncode != 0 or not converted:
        raise DeviceLockError(
            "WSL interop unavailable: wslpath %s failed" % direction)
    return converted


def _powershell_script_argv(name: str, *, environ, platform_name,
                            which) -> List[str]:
    """A PowerShell script next to this file, on Windows or through WSL."""
    script = str(SCRIPTS_DIR / name)
    if platform_name == "win32":
        exe = which("powershell") or which("pwsh")
        if not exe:
            raise DeviceLockError(
                "PowerShell not found: the device commands need "
                "powershell.exe (or pwsh) for tools/%s" % name)
    else:
        exe = which("powershell.exe") or which("pwsh.exe")
        if not exe:
            raise DeviceLockError(
                "WSL interop unavailable: powershell.exe not found; "
                "refusing device commands")
        script = _wslpath("-w", script, which, environ)
    return [exe, "-NoProfile", "-NonInteractive", "-ExecutionPolicy",
            "Bypass", "-File", script]


def _detached() -> dict:
    """Popen options against Ctrl+C, which reaches every process of the
    console: the app must still be stopped through this child."""
    return {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP} \
        if os.name == "nt" else {"start_new_session": True}


class HolderDeviceLock(DeviceLock):
    def __init__(self, serials, aliases, argv_factory, environ,
                 popen_factory=subprocess.Popen,
                 startup_timeout: float = 30.0,
                 local_path: Callable[[str], str] = str):
        super().__init__(serials, aliases)
        self._argv_factory = argv_factory
        self._environ = environ
        self._popen_factory = popen_factory
        self._startup_timeout = startup_timeout
        self._local_path = local_path  # of the Windows paths it reports
        self._proc = None
        self._stderr_tail: List[str] = []

    def _acquire(self) -> None:
        argv = self._argv_factory() + ["-Serial", ",".join(self.serials)]
        if self.aliases:
            argv += ["-AliasSerial", ",".join(self.aliases)]
        with runner._deferred_interruptions():
            try:
                self._proc = self._popen_factory(
                    argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE, env=self._environ,
                    **_detached())
            except OSError as exc:
                raise DeviceLockError(
                    "cannot start the ADB lock holder (%s)" % exc)
        runner._raise_if_interrupt_pending()
        threading.Thread(target=self._drain_stderr, daemon=True).start()
        self.records = self._parse_answer(self._read_answer())

    def _drain_stderr(self) -> None:
        try:
            for raw in self._proc.stderr:
                self._stderr_tail.append(
                    raw.decode("utf-8", errors="replace").rstrip())
                del self._stderr_tail[:-5]
        except (OSError, ValueError):
            pass

    def _error(self, message: str) -> DeviceLockError:
        tail = " | ".join(self._stderr_tail)
        return DeviceLockError(
            message + ("; stderr tail: %s" % tail if tail else ""))

    def _read_answer(self) -> str:
        answer: List[bytes] = []

        def read() -> None:
            try:
                answer.append(self._proc.stdout.readline())
            except (OSError, ValueError):
                pass

        reader = threading.Thread(target=read, daemon=True)
        reader.start()
        # Short joins: a signal is handled between them, also on Windows.
        deadline = time.monotonic() + self._startup_timeout
        while reader.is_alive() and time.monotonic() < deadline:
            reader.join(0.1)
        if reader.is_alive():
            raise self._error("ADB lock holder did not answer within %g s"
                              % self._startup_timeout)
        return answer[0].decode("utf-8", errors="replace") if answer else ""

    def _parse_answer(self, line: str) -> List[LockRecord]:
        try:
            payload = json.loads(line)
            if not payload["ok"]:
                raise self._error("ADB lock holder refused the lock: %s"
                                  % payload.get("error"))
            records = [LockRecord(
                serial=entry["serial"],
                path=Path(self._local_path(entry["path"])),
                pid=int(entry["pid"]), start_time=entry["start_time"],
                token=entry["token"], reclaimed=entry.get("reclaimed"))
                for entry in payload["locks"]]
            if [r.serial for r in records] != self.serials or \
                    not all(r.token for r in records):
                raise ValueError("wrong lock set")
        except (ValueError, KeyError, TypeError, AttributeError) as exc:
            raise self._error("ADB lock holder gave no valid answer (%s: %r)"
                              % (exc, line[:200]))
        return records

    def _assert_owner_alive(self) -> None:
        if self._proc.poll() is not None:
            raise DeviceLockLost(
                "ADB lock holder process exited during the run; refusing "
                "to continue unlocked")

    def _release(self) -> bool:
        proc = self._proc
        if proc is None:
            return True
        # Not alive or not ours: the lock was lost before now.
        ok = proc.poll() is None and all(map(self._is_ours, self.records))
        try:
            proc.stdin.close()  # the holder releases on end of input
        except OSError:
            pass
        for stop, patience in ((None, 10), (proc.terminate, 5),
                               (proc.kill, 5)):
            if stop is not None:
                ok = False
                stop()
            try:
                proc.wait(timeout=patience)
                break
            except subprocess.TimeoutExpired:
                continue
        if proc.returncode != 0:
            ok = False
        for stream in (proc.stdout, proc.stderr):
            try:
                stream.close()
            except OSError:
                pass
        # A record left behind by the holder is not a release either.
        return ok and not any(map(self._is_ours, self.records))


def is_wsl(environ: Mapping[str, str], platform_name: str) -> bool:
    if not platform_name.startswith("linux"):
        return False
    if environ.get("WSL_DISTRO_NAME") or environ.get("WSL_INTEROP"):
        return True
    try:
        return "microsoft" in Path("/proc/sys/kernel/osrelease").read_text(
            encoding="utf-8", errors="replace").lower()
    except OSError:
        return False


def create_device_lock(serials: Sequence[str], aliases: Sequence[str] = (), *,
                       environ: Mapping[str, str], platform_name: str,
                       which: vlacky.WhichCommand,
                       temp_root: Optional[Path] = None,
                       backend: str = "auto") -> DeviceLock:
    """The lock for this host, not acquired yet.

    "auto" is the holder on Windows and WSL and the native lock on native
    Linux; "holder" and "native" exist for the tests.
    """
    if backend == "holder" or (backend == "auto" and (
            platform_name == "win32" or is_wsl(environ, platform_name))):
        env = runner.scrubbed_environ(environ)
        # A Windows path; without it the holder uses the Windows temp
        # directory, where the PowerShell benchmarks keep their locks.
        root = ["-TempRoot", str(temp_root)] if temp_root else []
        return HolderDeviceLock(
            serials, aliases, lambda: _powershell_script_argv(
                HOLDER_SCRIPT_NAME, environ=env, platform_name=platform_name,
                which=which) + root, env,
            local_path=str if platform_name == "win32" else
            lambda path: _wslpath("-u", path, which, env))
    if not platform_name.startswith("linux"):
        raise DeviceLockError(
            "device lock is supported on Windows, WSL2 and Linux only "
            "(got %r)" % platform_name)
    return NativeDeviceLock(serials, aliases,
                            temp_root or android_mod.temp_root(environ))


# --- ADB client -------------------------------------------------------------


def stripped_adb_env(environ: Mapping[str, str]) -> dict:
    """Child env for adb: the one shared scrubber (server, signing
    and lock-token variables are never inherited)."""
    return runner.scrubbed_environ(environ)


def parse_adb_server(value: str) -> Tuple[str, int]:
    match = _SERVER_RE.match(value or "")
    if not match:
        raise DeviceUsageError(
            "invalid --adb-server %r (expected HOST:PORT, or windows in WSL)"
            % (value,))
    port = int(match.group(2))
    if not 1 <= port <= 65535:
        raise DeviceUsageError(
            "invalid --adb-server port %d (expected 1-65535)" % port)
    return match.group(1), port


def check_server_option(server: Optional[str], environ: Mapping[str, str],
                        platform_name: str) -> None:
    if server == WINDOWS_SERVER:
        if not is_wsl(environ, platform_name):
            raise DeviceUsageError(
                "--adb-server windows is only for WSL; elsewhere the local "
                "adb server is used without this option")
    elif server:
        parse_adb_server(server)


@dataclass
class AdbResult:
    code: Optional[int]
    output: List[str] = field(default_factory=list)
    attempts: int = 1
    reconnect: str = ""


def format_adb_failure(arguments: Sequence[str], result: AdbResult) -> str:
    message = "ADB failed (%s) after %d attempt(s): %s / %s" % (
        result.code, result.attempts, " ".join(arguments),
        " ".join(result.output))
    if result.reconnect:
        message += " / last reconnect: %s" % result.reconnect
    return message


def _assert_allowed(arguments: Sequence[str]) -> None:
    tokens = [str(a) for a in arguments]
    if "kill-server" in tokens or "start-server" in tokens:
        raise DeviceError(
            "refusing adb %s: starting or killing the shared adb server "
            "would drop other people's connections" % " ".join(tokens))
    if "uninstall" in tokens:
        raise DeviceError(
            "refusing adb uninstall: the Python device commands never "
            "uninstall a package (Family Link policy)")
    for first, second in zip(tokens, tokens[1:]):
        if first == "pm" and second == "clear":
            raise DeviceError(
                "refusing adb pm clear: app data is never cleared")
    if any(_GAME_RE.search(token) for token in tokens):
        raise DeviceError(
            "refusing to touch the game package %s in a benchmark "
            "command" % GAME_PACKAGE)


_REMOTE_SAFE_RE = re.compile(r"^[A-Za-z0-9_@%+=:,./~+-]+$")
_REMOTE_APK_RE = re.compile(r"^/data/app/[A-Za-z0-9._~=+\-/]+/base\.apk$")
_HITCH_NAME_RE = re.compile(r"^hitch-[A-Za-z0-9][A-Za-z0-9._-]*\.json$")


def _quote_remote_arg(arg: str) -> str:
    """Quote one argument for the device-side shell. This also disables
    globs, so remote files are always named one by one."""
    if arg and _REMOTE_SAFE_RE.match(arg):
        return arg
    return "'" + arg.replace("'", "'\\''") + "'"


def _validate_remote_apk_path(path: str) -> None:
    if not _REMOTE_APK_RE.match(path or ""):
        raise DeviceError(
            "remote APK path %r does not match the strict "
            "/data/app/.../base.apk shape; refusing to use it" % path)


class AdbClient:
    """SDK adb only; explicit -H/-P for a remote server; retry semantics
    of Invoke-AdbRetry including wireless reconnect by address."""

    def __init__(self, adb_path: str, device: str,
                 server: Optional[str] = None,
                 environ: Optional[Mapping[str, str]] = None,
                 retry_delay: float = 0.7,
                 sleep: Callable[[float], None] = time.sleep,
                 lock: Optional[DeviceLock] = None,
                 server_probe=None) -> None:
        self.adb_path = str(adb_path)
        self.device = device
        self.server = parse_adb_server(server) if server else None
        self.environ = stripped_adb_env(
            os.environ if environ is None else environ)
        self.retry_delay = retry_delay
        self.sleep = sleep
        self.lock = lock
        # Called before every reconnect; raises DeviceError when the adb
        # server is not one we may use, which ends the retry.
        self.server_probe = server_probe
        # ro.serialno of a wireless device, set once it is locked. An
        # address can belong to another device after a reconnect.
        self.hardware_serial = ""

    def _check_lock(self) -> None:
        if self.lock is not None:
            self.lock.assert_alive()

    def build_argv(self, arguments: Sequence[str],
                   with_device: bool = True) -> List[str]:
        argv = [self.adb_path]
        if self.server is not None:
            argv += ["-H", self.server[0], "-P", str(self.server[1])]
        if with_device:
            argv += ["-s", self.device]
        args = [str(a) for a in arguments]
        if args and args[0] == "shell":
            # adb joins shell arguments with spaces on the device side.
            args = [args[0]] + [_quote_remote_arg(a) for a in args[1:]]
        return argv + args

    def run_raw(self, arguments: Sequence[str], *,
                with_device: bool = True,
                timeout: float = 120) -> AdbResult:
        _assert_allowed(arguments)
        self._check_lock()
        argv = self.build_argv(arguments, with_device=with_device)
        try:
            proc = subprocess.run(argv, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, timeout=timeout,
                                  env=self.environ)
        except subprocess.TimeoutExpired:
            return AdbResult(None, ["adb timed out after %gs" % timeout])
        except OSError as exc:
            return AdbResult(None, [str(exc)])
        # Again after the command: the holder may have died during it.
        self._check_lock()
        text = proc.stdout.decode("utf-8", errors="replace") \
            if proc.stdout else ""
        return AdbResult(proc.returncode, text.splitlines())

    def read_hardware_serial(self) -> str:
        """``ro.serialno``, or "" when it cannot be read."""
        result = self.run_raw(["shell", "getprop", "ro.serialno"],
                              timeout=30)
        words = " ".join(filtered_lines(result.output)).split()
        if result.code == 0 and len(words) == 1 and \
                _SERIAL_RE.match(words[0]) and words[0] != "unknown":
            return words[0]
        return ""

    def _refuse_other_device(self, actual: str) -> None:
        if actual != self.hardware_serial:
            raise DeviceError(
                "the address %s now leads to another device (ro.serialno %s, "
                "locked %s); stopping"
                % (self.device, actual, self.hardware_serial))

    def verify_hardware_serial(self) -> None:
        """Raise unless the address still leads to the locked device."""
        if self.hardware_serial:
            self._refuse_other_device(
                " ".join(self.shell("getprop", "ro.serialno", timeout=30))
                .strip())

    def retry(self, arguments: Sequence[str], *,
              attempts: int = 3, timeout: float = 120) -> AdbResult:
        """Port of Invoke-AdbRetry (reconnect by address when wireless).

        After a reconnect the command is repeated only on the device that
        is locked: another serial raises, an unreadable one uses up the
        attempt without running the command.
        """
        result = AdbResult(None, [])
        reconnect = ""
        same_device = True
        for attempt in range(1, attempts + 1):
            if same_device:
                result = self.run_raw(arguments, timeout=timeout)
            result.attempts = attempt
            if result.code == 0 or attempt >= attempts or \
                    not _RETRYABLE_RE.search(" ".join(result.output)):
                break
            self.sleep(self.retry_delay)
            if self.server_probe is not None:
                self.server_probe()
            if _WIRELESS_RE.search(self.device):
                shown = ["connect", self.device]
                answer = self.run_raw(shown, with_device=False, timeout=30)
            else:
                shown = ["-s", self.device, "reconnect"]
                answer = self.run_raw(["reconnect"], timeout=30)
            reconnect = "adb %s (exit %s): %s" % (
                " ".join(shown), answer.code, " ".join(answer.output))
            if self.hardware_serial:
                actual = self.read_hardware_serial()
                if actual:
                    self._refuse_other_device(actual)
                same_device = bool(actual)
        result.reconnect = reconnect
        return result

    def checked(self, arguments: Sequence[str], *,
                timeout: float = 120) -> List[str]:
        result = self.retry(arguments, timeout=timeout)
        if result.code != 0:
            raise DeviceError(format_adb_failure(arguments, result))
        return filtered_lines(result.output)

    def shell(self, *arguments: str, timeout: float = 120) -> List[str]:
        return self.checked(["shell"] + list(arguments), timeout=timeout)


def filtered_lines(lines: Sequence[str]) -> List[str]:
    return [line for line in lines if not _DAEMON_LINE_RE.match(line)]


# --- Remote server version check (smart socket, no client connection) -------

def _read_frame(conn) -> bytes:
    header = b""
    while len(header) < 4:
        chunk = conn.recv(4 - len(header))
        if not chunk:
            raise DeviceError("adb server closed the connection early")
        header += chunk
    length = int(header.decode("ascii"), 16)
    payload = b""
    while len(payload) < length:
        chunk = conn.recv(length - len(payload))
        if not chunk:
            raise DeviceError("adb server closed the connection early")
        payload += chunk
    return payload


def adb_client_version(adb_path: str,
                       environ: Mapping[str, str]) -> Optional[str]:
    try:
        proc = subprocess.run([str(adb_path), "version"],
                              stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=15,
                              env=stripped_adb_env(environ))
    except (OSError, subprocess.TimeoutExpired):
        return None
    text = proc.stdout.decode("utf-8", errors="replace") if proc.stdout \
        else ""
    match = re.search(r"Android Debug Bridge version (\S+)", text)
    return match.group(1) if match else None


def _parse_server_version(payload: bytes) -> Optional[int]:
    """Server version integer from a host:version payload.

    Real adb servers reply with the protocol version as hex
    (``0029`` = 41); some builds print ``1.0.41`` text. Anything
    else is unparseable (None -> refuse).
    """
    text = payload.decode("utf-8", errors="replace").strip()
    match = re.search(r"1\.0\.(\d+)", text)
    if match:
        return int(match.group(1))
    if re.fullmatch(r"[0-9a-fA-F]+", text or ""):
        return int(text, 16)
    return None


def _client_version_int(client_version: Optional[str]) -> Optional[int]:
    if not client_version:
        return None
    match = re.search(r"1\.0\.(\d+)", client_version)
    if match:
        return int(match.group(1))
    match = re.search(r"(\d+)\s*$", client_version.strip())
    return int(match.group(1)) if match else None


def _windows_listening_exe(port: int, environ: Mapping[str, str],
                           which=None) -> Optional[str]:
    """Executable of the one process listening on TCP ``port`` (Windows).

    None when it cannot be told (the caller refuses). Not netstat: its
    state column is translated on a localized Windows.
    """
    which = which or vlacky.make_which(environ)
    powershell = which("powershell") or which("pwsh")
    if not powershell:
        return None
    try:
        proc = subprocess.run(
            [powershell, "-NoProfile", "-NonInteractive", "-Command",
             "$ErrorActionPreference = 'Stop'; "
             "[Console]::OutputEncoding = [Text.Encoding]::UTF8; "
             "Get-NetTCPConnection -State Listen -LocalPort %d | "
             "Select-Object -ExpandProperty OwningProcess -Unique | "
             "ForEach-Object { (Get-Process -Id $_).Path }" % port],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=30,
            env=stripped_adb_env(environ))
    except (OSError, subprocess.TimeoutExpired):
        return None
    paths = proc.stdout.decode("utf-8-sig", errors="replace").splitlines()
    return paths[0].strip() or None \
        if proc.returncode == 0 and len(paths) == 1 else None


def check_adb_server(adb_path: str, server: str,
                     environ: Mapping[str, str],
                     connector=socket.create_connection,
                     platform_name: Optional[str] = None,
                     process_resolver=None,
                     which=None, timeout: float = 2) -> Optional[str]:
    """Compare a running server's version with the client, side-effect free.

    Speaks only the ``host:version`` smart-socket request: the
    reply is a raw ``OKAY`` status, then a 4-hex length frame whose
    payload is the version (hex, e.g. ``0029`` = 41). Returns the
    server version (``1.0.N``), or None when no server is listening
    (the client may then start its own). Raises DeviceError on
    mismatch or when the comparison cannot be made.

    On Windows, for the default local endpoint, the listening
    process must additionally be exactly our SDK adb executable:
    two different adb builds on one PC kill each other's servers.
    """
    platform_name = sys.platform if platform_name is None else platform_name
    host, port = ("::1", 5037) if server == "[::1]:5037" \
        else parse_adb_server(server)
    try:
        conn = connector((host, port), timeout=timeout)
    except ConnectionRefusedError:
        return None
    except OSError as exc:
        if host == "::1" and exc.errno in (errno.EADDRNOTAVAIL,
                                           errno.EAFNOSUPPORT):
            return None  # this system has no IPv6 loopback
        raise DeviceError(
            "cannot verify the adb server at %s:%d (%s); refusing to use "
            "it unverified" % (host, port, exc.strerror or exc))
    try:
        if platform_name == "win32" and port == 5037 and \
                host.lower() in ("127.0.0.1", "localhost"):
            resolver = process_resolver or (
                lambda p: _windows_listening_exe(p, environ, which))
            actual = resolver(port)
            if not actual:
                raise DeviceError(
                    "cannot identify the process listening on the default "
                    "adb endpoint (%s); refusing to use it unverified"
                    % server)
            if str(Path(actual).resolve()).lower() != \
                    str(Path(adb_path).resolve()).lower():
                raise DeviceError(
                    "the adb server on the default local endpoint (%s) "
                    "belongs to a different adb executable (%s != %s); "
                    "refusing: a mismatched client kills the server and "
                    "drops other people's wireless connections"
                    % (server, actual, adb_path))
        request = b"host:version"
        conn.sendall(("%04x" % len(request)).encode("ascii") + request)
        status = b""
        while len(status) < 4:
            chunk = conn.recv(4 - len(status))
            if not chunk:
                raise DeviceError("adb server closed the connection early")
            status += chunk
        if status != b"OKAY":
            raise DeviceError(
                "adb server at %s:%d refused the host:version request; "
                "refusing to use it unverified" % (host, port))
        payload = _read_frame(conn)
    except DeviceError:
        raise
    except (OSError, ValueError) as exc:
        raise DeviceError(
            "adb server version check at %s:%d failed (%s); refusing to "
            "use it unverified" % (host, port, exc))
    finally:
        try:
            conn.close()
        except OSError:
            pass
    server_int = _parse_server_version(payload)
    if server_int is None:
        raise DeviceError(
            "adb server at %s:%d returned an unparseable version "
            "payload (%r); refusing to use it unverified"
            % (host, port, payload[:40]))
    client_version = adb_client_version(adb_path, environ)
    client_int = _client_version_int(client_version)
    if client_int is None:
        raise DeviceError(
            "cannot determine the SDK adb client version; refusing the "
            "server at %s:%d unverified" % (host, port))
    if client_int != server_int:
        raise DeviceError(
            "adb server at %s:%d is version 1.0.%d but the SDK client "
            "is 1.0.%d; refusing: a mismatched client kills the server "
            "and drops other people's wireless connections. Point "
            "--adb-server at a matching server or use the default "
            "local server."
            % (host, port, server_int, client_int))
    return "1.0.%d" % server_int


def probe_adb_server(adb_path: str, server: Optional[str],
                     environ: Mapping[str, str], **kwargs) -> Optional[str]:
    """Probe the effective endpoint before the first client call. Without
    ``--adb-server`` the client tries 127.0.0.1 and on POSIX then ::1."""
    if server:
        return check_adb_server(adb_path, server, environ, **kwargs)
    found = check_adb_server(adb_path, "127.0.0.1:5037", environ, **kwargs)
    if (kwargs.get("platform_name") or sys.platform) != "win32":
        found = check_adb_server(adb_path, "[::1]:5037", environ,
                                 **kwargs) or found
    return found


# --- The Windows adb server from WSL ----------------------------------------

PROC_NET_TCP = "/proc/net/tcp"


def _client_uid(connection: socket.socket) -> Optional[int]:
    """User of the process at the other end of an accepted loopback
    connection; None when it is gone or cannot be determined."""
    def endpoint(address) -> str:
        return "%08X:%04X" % (int.from_bytes(
            socket.inet_aton(address[0]), sys.byteorder), address[1])

    try:
        # Seen from the client: its own address, then ours.
        wanted = [endpoint(connection.getpeername()),
                  endpoint(connection.getsockname())]
        for _attempt in range(3):  # a changing table can skip a row
            for line in Path(PROC_NET_TCP).read_text().splitlines()[1:]:
                fields = line.split()
                if fields[1:3] == wanted:
                    # A closed socket has no inode and an unreliable uid.
                    return int(fields[7]) if fields[9] != "0" else None
            time.sleep(0.05)
    except (OSError, ValueError, IndexError):
        pass
    return None


class WindowsAdbBridge:
    """``--adb-server windows``: a listener on 127.0.0.1 inside WSL whose
    every connection is relayed by tools/adb-bridge.ps1 on Windows.

    The adb client gets ``-H 127.0.0.1``. It starts its own server only for
    "localhost" (AOSP socket_spec.cpp), so it never does that here.

    Only connections of our own user are relayed. Another process of the
    same user is not kept out: it could use the device anyway, by starting
    the Windows adb.exe through WSL interop. The exception is a container
    with host networking and our uid, which has no interop.
    """

    def __init__(self, argv: Sequence[str],
                 environ: Mapping[str, str]) -> None:
        self._argv = list(argv)
        self._environ = environ
        self._lock = threading.Lock()
        self._active: Dict[subprocess.Popen, socket.socket] = {}
        self._closed = False
        self.last_error = ""
        self._listener = socket.create_server(("127.0.0.1", 0))
        self.address = "127.0.0.1:%d" % self._listener.getsockname()[1]
        threading.Thread(target=self._accept, daemon=True).start()

    def _accept(self) -> None:
        while True:
            try:
                connection, _peer = self._listener.accept()
            except OSError:
                return  # closed
            threading.Thread(target=self._serve, args=(connection,),
                             daemon=True).start()

    def _serve(self, connection: socket.socket) -> None:
        with connection:
            if _client_uid(connection) != os.getuid():
                self.last_error = ("refused a connection of another or "
                                   "unknown user")
                return
            with self._lock:
                if self._closed:
                    return
                try:
                    helper = subprocess.Popen(
                        self._argv, stdin=subprocess.PIPE,
                        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                        env=self._environ, bufsize=0, **_detached())
                except OSError as exc:
                    self.last_error = str(exc)
                    return
                self._active[helper] = connection
            up, down = (threading.Thread(target=target, args=(
                connection, helper), daemon=True)
                for target in (self._send, self._receive))
            up.start()
            down.start()
            missing = 0
            while down.is_alive():
                down.join(0.5)
                # An upload blocked by the server does not notice by itself
                # that the client is gone. (A client that only finished
                # sending still has its socket.) One failed lookup proves
                # nothing about a client that was already let in.
                if up.is_alive() and _client_uid(connection) is None:
                    missing += 1
                else:
                    missing = 0
                if missing == 3:
                    helper.kill()
                    break
            self._shutdown(connection)  # ends a waiting _send
            try:
                helper.wait(timeout=2)
            except subprocess.TimeoutExpired:
                helper.kill()
                helper.wait()
            # Only now: without the helper no write to it can block.
            up.join()
            down.join()
            helper.stdout.close()
            helper.stderr.close()
            with self._lock:
                del self._active[helper]

    @staticmethod
    def _shutdown(connection: socket.socket) -> None:
        try:
            connection.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass

    def _receive(self, connection: socket.socket, helper) -> None:
        try:
            while True:
                data = helper.stdout.read(65536)
                if not data:
                    break
                connection.sendall(data)
            error = helper.stderr.read().decode("utf-8", "replace").strip()
            if error:
                self.last_error = error
        except (OSError, ValueError):
            helper.kill()  # the client is gone

    @staticmethod
    def _send(connection: socket.socket, helper) -> None:
        try:
            while True:
                data = connection.recv(65536)
                if not data:
                    break
                view = memoryview(data)
                while view:
                    view = view[helper.stdin.write(view):]
        except (OSError, ValueError):
            pass
        finally:
            try:
                helper.stdin.close()  # half-close: the answer may follow
            except OSError:
                pass

    def close(self) -> None:
        with self._lock:
            self._closed = True
            active = list(self._active.items())
        self._shutdown(self._listener)  # wakes accept()
        self._listener.close()
        for helper, connection in active:
            helper.kill()
            self._shutdown(connection)
        deadline = time.monotonic() + 5
        for helper, _connection in active:
            try:
                helper.wait(timeout=max(0.0, deadline - time.monotonic()))
            except subprocess.TimeoutExpired:
                pass


# --- Local tools (aapt / apksigner) -----------------------------------------

ToolRunner = Callable[[Sequence[str]], Tuple[Optional[int], List[str]]]


def default_tool_runner(argv: Sequence[str]) -> Tuple[Optional[int], List[str]]:
    try:
        proc = subprocess.run(list(argv), stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=120,
                              env=android_mod.sanitized_environ(os.environ))
    except (OSError, subprocess.TimeoutExpired) as exc:
        return None, [str(exc)]
    text = proc.stdout.decode("utf-8", errors="replace") if proc.stdout \
        else ""
    return proc.returncode, text.splitlines()


def aapt_path(build_tools: Path, platform_name: str) -> Path:
    return android_mod._join_exe(Path(build_tools), "aapt", platform_name)


def apksigner_path(build_tools: Path, platform_name: str) -> Path:
    return android_mod._join_exe(Path(build_tools), "apksigner",
                                 platform_name)


def _apksigner_argv(tools: android_mod.AndroidTools,
                    platform_name: str) -> List[str]:
    try:
        return android_mod.apksigner_argv(tools, platform_name)
    except android_mod.AndroidError:
        return [str(apksigner_path(tools.build_tools, platform_name))]


_BADGING_RE = re.compile(
    r"(?m)^package: name='([^']+)' versionCode='([^']*)' versionName='([^']*)'")


def parse_badging(text: str) -> Optional[dict]:
    match = _BADGING_RE.search(text or "")
    if not match:
        return None
    return {"Package": match.group(1), "VersionCode": match.group(2),
            "VersionName": match.group(3)}


def apk_badging(apk: Path, tools: android_mod.AndroidTools,
                platform_name: str,
                tool_runner: Optional[ToolRunner] = None) -> Optional[dict]:
    runner_fn = tool_runner or default_tool_runner
    code, lines = runner_fn([str(aapt_path(tools.build_tools,
                                           platform_name)),
                             "dump", "badging", str(apk)])
    if code != 0:
        return None
    return parse_badging("\n".join(lines))


def apksigner_cert_digests(apk: Path, tools: android_mod.AndroidTools,
                           platform_name: str,
                           tool_runner: Optional[ToolRunner] = None
                           ) -> Optional[List[str]]:
    """SHA-256 certificate digests of an APK, or None when unverifiable."""
    runner_fn = tool_runner or default_tool_runner
    code, lines = runner_fn(_apksigner_argv(tools, platform_name)
                            + ["verify", "--print-certs", str(apk)])
    if code != 0:
        return None
    digests = re.findall(r"certificate SHA-256 digest:\s*([0-9a-fA-F]{64})",
                         "\n".join(lines))
    if not digests:
        return None
    return sorted({d.lower() for d in digests})


# --- Device identity and installed-APK evidence (ports) ---------------------

_GETPROP_RE = re.compile(r"^\[([^\]]+)\]: \[(.*)\]\s*$")
_GLES_RE = re.compile(r"(?m)^GLES:\s*(.+)$")


def parse_getprop(lines: Sequence[str]) -> dict:
    values = {}
    for line in lines:
        match = _GETPROP_RE.match(str(line))
        if match:
            values[match.group(1)] = match.group(2)
    return {
        "Manufacturer": values.get("ro.product.manufacturer") or None,
        "Model": values.get("ro.product.model") or None,
        "Device": values.get("ro.product.device") or None,
        "AndroidRelease": values.get("ro.build.version.release") or None,
        "AndroidSdk": values.get("ro.build.version.sdk") or None,
        "Abi": values.get("ro.product.cpu.abi") or None,
        "Hardware": values.get("ro.hardware") or None,
    }


def parse_gles(lines: Sequence[str]) -> Optional[dict]:
    match = _GLES_RE.search("\n".join(str(l) for l in lines))
    if not match:
        return None
    raw = match.group(1).strip()
    parts = re.split(r",\s*", raw, maxsplit=2)
    return {
        "Raw": raw,
        "Vendor": parts[0] if len(parts) > 1 else "",
        "Gpu": parts[1] if len(parts) > 1 else "",
        "Api": parts[2] if len(parts) > 2 else "",
    }


def get_device_parameters(client: AdbClient) -> dict:
    """Port of Get-AndroidDeviceParameters (ordered PS key set)."""
    device = {
        "Status": "unverified", "Reason": None, "Manufacturer": None,
        "Model": None, "Device": None, "AndroidRelease": None,
        "AndroidSdk": None, "Abi": None, "Hardware": None,
        "GlesVendor": None, "Gpu": None, "GlesApi": None,
    }
    result = client.retry(["shell", "getprop"])
    if result.code != 0:
        device["Reason"] = "getprop failed: %s" % format_adb_failure(
            ["shell", "getprop"], result)
        return device
    parsed = parse_getprop(result.output)
    for key in ("Manufacturer", "Model", "Device", "AndroidRelease",
                "AndroidSdk", "Abi", "Hardware"):
        device[key] = parsed[key]
    missing = []
    if not parsed["Model"]:
        missing.append("model")
    if not parsed["AndroidRelease"]:
        missing.append("Android release")
    if not parsed["AndroidSdk"]:
        missing.append("Android SDK")
    surface = client.retry(["shell", "dumpsys", "SurfaceFlinger"])
    gles = parse_gles(surface.output) if surface.code == 0 else None
    if gles is not None:
        device["GlesVendor"] = gles["Vendor"]
        device["Gpu"] = gles["Gpu"]
        device["GlesApi"] = gles["Api"]
    else:
        missing.append("GPU/renderer (SurfaceFlinger GLES)")
    if missing:
        device["Reason"] = "device parameters incomplete: missing %s" \
            % ", ".join(missing)
        return device
    device["Status"] = "verified"
    device["Reason"] = None
    return device


def parse_pm_paths(lines: Sequence[str]) -> List[str]:
    paths: List[str] = []
    for line in lines:
        match = re.match(r"^package:(.+)$", str(line).strip())
        if match:
            path = match.group(1).strip()
            if path and path not in paths:
                paths.append(path)
    return paths


def parse_sha256sum(lines: Sequence[str]) -> str:
    for line in lines:
        match = re.match(r"^([0-9a-fA-F]{64})\s+\*?(.+)$", str(line).strip())
        if match:
            return match.group(1).lower()
    return ""


def parse_dumpsys_version(lines: Sequence[str]) -> Tuple[str, str]:
    text = "\n".join(str(l) for l in lines)
    code = re.search(r"\bversionCode=(\d+)\b", text)
    name = re.search(r"\bversionName=([^\s]+)", text)
    return (code.group(1) if code else "", name.group(1) if name else "")


@dataclass
class InstalledEvidence:
    """``pm_path_ok`` with empty ``paths`` means confirmed absent; without
    ``pm_path_ok`` nothing is known and nothing may be installed."""
    pm_path_ok: bool = False
    pm_path_error: str = ""
    paths: List[str] = field(default_factory=list)
    installed_version_code: str = ""
    installed_version_name: str = ""
    sha256: str = ""
    hash_source: str = ""
    hash_error: str = ""

    def to_dict(self) -> dict:
        return {
            "PmPathOk": self.pm_path_ok, "PmPathError": self.pm_path_error,
            "Absent": self.pm_path_ok and not self.paths,
            "Paths": list(self.paths),
            "InstalledVersionCode": self.installed_version_code,
            "InstalledVersionName": self.installed_version_name,
            "Sha256": self.sha256 or None, "HashSource": self.hash_source,
            "HashError": self.hash_error}


def get_installed_evidence(client: AdbClient, package: str,
                           temp_root: Path) -> InstalledEvidence:
    """Port of Get-InstalledApkEvidence (shell sha256sum, pull fallback)."""
    evidence = InstalledEvidence()
    pm = client.retry(["shell", "pm", "path", package])
    evidence.paths = parse_pm_paths(pm.output) if pm.code == 0 else []
    if not evidence.paths:
        # `pm path` exits 1 without a word for a package that is not
        # installed, and also when something is wrong. Only a complete
        # package list without our package confirms the absence.
        listing = client.retry(["shell", "pm", "list", "packages"])
        packages = {line.strip() for line in listing.output}
        if listing.code != 0 or "package:android" not in packages or \
                "package:" + package in packages:
            evidence.pm_path_error = format_adb_failure(
                ["shell", "pm", "path", package], pm)
            return evidence
    evidence.pm_path_ok = True
    for path in evidence.paths:
        if not _REMOTE_APK_RE.match(path):
            evidence.hash_error = (
                "remote APK path failed strict validation: %s" % path)
            return evidence
    if evidence.paths:
        dump = client.retry(["shell", "dumpsys", "package", package])
        if dump.code == 0:
            (evidence.installed_version_code,
             evidence.installed_version_name) = parse_dumpsys_version(
                dump.output)
    if len(evidence.paths) != 1:
        return evidence
    path = evidence.paths[0]
    errors: List[str] = []
    shell = client.retry(["shell", "sha256sum", path])
    if shell.code == 0:
        digest = parse_sha256sum(shell.output)
        if re.fullmatch(r"[0-9a-f]{64}", digest or ""):
            evidence.sha256 = digest
            evidence.hash_source = "adb-shell-sha256sum"
            return evidence
        errors.append("adb shell sha256sum returned no SHA-256: %s"
                      % " ".join(shell.output))
    else:
        errors.append(format_adb_failure(["shell", "sha256sum", path], shell))
    local = Path(temp_root) / ("vlacky-installed-apk-%s.apk"
                               % secrets.token_hex(16))
    try:
        pull = client.retry(["pull", path, str(local)], timeout=600)
        if pull.code == 0 and local.is_file() and local.stat().st_size > 0:
            try:
                digest = android_mod.file_digest(local, "sha256")
                if re.fullmatch(r"[0-9a-f]{64}", digest):
                    evidence.sha256 = digest
                    evidence.hash_source = "adb-pull-sha256"
                    return evidence
                errors.append("local SHA-256 of the pulled APK was invalid")
            except OSError as exc:
                errors.append("local SHA-256 failed: %s" % exc)
        elif pull.code != 0:
            errors.append(format_adb_failure(["pull", path, str(local)],
                                             pull))
        else:
            errors.append("adb pull produced no APK file")
    finally:
        try:
            local.unlink()
        except OSError:
            pass
    evidence.hash_error = "; ".join(errors)
    return evidence


def get_apk_reuse_decision(*, supplied_sha256: str,
                           supplied_version_code: str = "",
                           supplied_version_name: str = "",
                           installed_paths: Sequence[str] = (),
                           installed_sha256: str = "",
                           hash_source: str = "",
                           installed_version_code: str = "",
                           installed_version_name: str = "",
                           pm_path_failed: bool = False,
                           pm_path_error: str = "",
                           hash_error: str = "") -> dict:
    """Port of Get-ApkReuseDecision (same table, reasons and messages)."""
    supplied = (supplied_sha256 or "").strip().lower()
    installed = (installed_sha256 or "").strip().lower()
    paths: List[str] = []
    for path in installed_paths:
        text = str(path).strip()
        if text and text not in paths:
            paths.append(text)
    result = {
        "Action": "Fail", "Reason": "", "Message": "",
        "SuppliedSha256": supplied if re.fullmatch(r"[0-9a-f]{64}",
                                                   supplied) else None,
        "InstalledSha256": installed if re.fullmatch(r"[0-9a-f]{64}",
                                                    installed) else None,
        "InstalledPaths": paths,
        "HashSource": hash_source or None,
        "SuppliedVersionCode": supplied_version_code,
        "SuppliedVersionName": supplied_version_name,
        "InstalledVersionCode": installed_version_code,
        "InstalledVersionName": installed_version_name,
    }
    if pm_path_failed:
        detail = pm_path_error or "adb pm path failed without detail"
        result["Reason"] = "pm-path-failed"
        result["Message"] = (
            "Installed APK identity cannot be verified: adb pm path "
            "failed (%s). Refusing to continue." % detail)
        return result
    if not re.fullmatch(r"[0-9a-f]{64}", supplied or ""):
        result["Reason"] = "supplied-hash-unavailable"
        result["Message"] = (
            "Installed APK identity cannot be verified: the supplied APK "
            "SHA-256 is missing or invalid. Refusing to continue.")
        return result
    if not paths:
        result["Action"] = "Install"
        result["Reason"] = "not-installed"
        result["Message"] = (
            "Benchmark package is not installed; safely installing the "
            "supplied APK with adb install --no-incremental -r.")
        return result
    if len(paths) > 1:
        result["Reason"] = "split-apk"
        result["Message"] = (
            "Installed benchmark package is split across %d APKs, so "
            "-ReuseInstalled cannot verify it matches the single supplied "
            "APK. Refusing to reuse or replace the split installation "
            "(no install/uninstall attempted). Installed paths: %s"
            % (len(paths), ", ".join(paths)))
        return result
    if not re.fullmatch(r"[0-9a-f]{64}", installed or ""):
        detail = hash_error or "no SHA-256 source available"
        result["Reason"] = "hash-unavailable"
        result["Message"] = (
            "Installed APK identity is unverifiable: SHA-256 of %s could "
            "not be read (%s). Refusing to continue without identity "
            "verification." % (paths[0], detail))
        return result
    if supplied == installed:
        result["Action"] = "Reuse"
        result["Reason"] = "identical"
        message = ("Installed benchmark APK matches the supplied APK "
                   "(SHA-256 %s); reusing the installed package." % supplied)
        if supplied_version_code and installed_version_code and \
                supplied_version_code != installed_version_code:
            message += (
                " Diagnostic: versionCode differs (supplied %s, installed "
                "%s); SHA-256 is authoritative."
                % (supplied_version_code, installed_version_code))
        result["Message"] = message
        return result
    result["Action"] = "Install"
    result["Reason"] = "hash-mismatch"
    diagnostic = ""
    if supplied_version_code and installed_version_code and \
            supplied_version_code == installed_version_code:
        diagnostic = (
            " VersionCode is equal (%s) but SHA-256 differs; versionCode "
            "is only a diagnostic, never proof of identity."
            % supplied_version_code)
    result["Message"] = (
        "Installed benchmark APK SHA-256 (%s) differs from the supplied "
        "APK (%s); safely installing the supplied APK in place with adb "
        "install --no-incremental -r (user data kept).%s"
        % (installed, supplied, diagnostic))
    return result


# --- APK identity, build sidecar readback and provenance --------------------

def get_apk_build_provenance(apk: Path,
                             apk_sha256: str = "") -> dict:
    """Port of Get-ApkBuildProvenance's validation of the D1 sidecar."""
    result = {
        "Format": android_mod.APK_BUILD_RECORD_FORMAT,
        "Status": "unverified", "Reason": None, "ApkSha256": None,
        "SourceCommit": None, "SourceDirty": None, "SourceDiffHash": None,
        "GodotVersion": None, "BuiltAt": None,
    }
    sha = apk_sha256.lower() if re.fullmatch(r"[0-9a-fA-F]{64}",
                                             apk_sha256 or "") else ""
    if not sha and apk and Path(apk).is_file():
        try:
            sha = android_mod.file_digest(Path(apk), "sha256")
        except OSError:
            sha = ""
    if sha:
        result["ApkSha256"] = sha
    if not apk:
        result["Reason"] = "APK path unavailable for build-record lookup"
        return result
    if not sha:
        result["Reason"] = "APK SHA-256 unavailable for build-record lookup"
        return result
    path = android_mod.apk_build_record_path(Path(apk))
    if not path.is_file():
        result["Reason"] = "APK build record sidecar not found: %s" \
            % path.name
        return result
    try:
        record = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        result["Reason"] = (
            "APK build record sidecar %s could not be read (%s)"
            % (path.name, type(exc).__name__))
        return result
    if not isinstance(record, dict):
        result["Reason"] = "APK build record sidecar is empty"
        return result
    fmt = str(record.get("Format") or "")
    if fmt != android_mod.APK_BUILD_RECORD_FORMAT:
        result["Reason"] = "unsupported APK build record format '%s'" % fmt
        return result
    record_sha = str(record.get("ApkSha256") or "")
    if not re.fullmatch(r"[0-9a-fA-F]{64}", record_sha):
        result["Reason"] = "APK build record has no valid ApkSha256"
        return result
    if record_sha.lower() != sha:
        result["Reason"] = (
            "APK build record SHA-256 %s does not match APK SHA-256 %s"
            % (record_sha.lower(), sha))
        return result
    if record.get("Status") != "verified":
        reason = record.get("Reason")
        result["Reason"] = (
            "APK build record is unverified: %s" % reason if reason
            else "APK build record is unverified without reason")
        return result
    issues = []
    commit = str(record.get("SourceCommit") or "")
    dirty = record.get("SourceDirty")
    diff_hash = str(record.get("SourceDiffHash") or "")
    godot = str(record.get("GodotVersion") or "")
    if not re.fullmatch(r"[0-9a-fA-F]{40}", commit):
        issues.append("missing or invalid SourceCommit")
    if not isinstance(dirty, bool):
        issues.append("missing or invalid SourceDirty")
    elif dirty and not re.fullmatch(r"[0-9a-f]{12}", diff_hash):
        issues.append("dirty build has no valid SourceDiffHash")
    if not godot.strip():
        issues.append("missing GodotVersion")
    if issues:
        result["Reason"] = "APK build record invalid: %s" % "; ".join(issues)
        return result
    result["Status"] = "verified"
    result["Reason"] = None
    result["SourceCommit"] = commit.lower()
    result["SourceDirty"] = bool(dirty)
    result["SourceDiffHash"] = diff_hash or None
    result["GodotVersion"] = godot.strip()
    built_at = record.get("BuiltAt")
    result["BuiltAt"] = str(built_at) if built_at is not None else None
    return result


def new_apk_identity(apk: Path, badging: Optional[dict]) -> dict:
    """Port of New-ApkIdentity (ordered key set incl. Build)."""
    result = {
        "Status": "unverified", "Reason": None, "Sha256": None,
        "Package": None, "VersionCode": None, "VersionName": None,
        "SizeBytes": None, "Build": None,
    }
    apk = Path(apk) if apk else Path("")
    if not str(apk) or not apk.is_file():
        result["Reason"] = "APK file not found: %s" % apk
        result["Build"] = get_apk_build_provenance(apk)
        return result
    try:
        result["SizeBytes"] = apk.stat().st_size
        result["Sha256"] = android_mod.file_digest(apk, "sha256")
    except OSError as exc:
        result["Reason"] = "APK hash failed: %s" % exc
        result["Build"] = get_apk_build_provenance(apk)
        return result
    result["Build"] = get_apk_build_provenance(apk, result["Sha256"])
    package = str((badging or {}).get("Package") or "")
    version_code = str((badging or {}).get("VersionCode") or "")
    version_name = str((badging or {}).get("VersionName") or "")
    if not package or not version_code or not version_name:
        result["Reason"] = ("APK badging identity is incomplete "
                            "(package/versionCode/versionName)")
        return result
    result["Package"] = package
    result["VersionCode"] = version_code
    result["VersionName"] = version_name
    result["Status"] = "verified"
    result["Reason"] = None
    return result


def _format_timestamp(moment: datetime) -> str:
    moment = moment.astimezone(timezone.utc)
    return moment.strftime("%Y-%m-%dT%H:%M:%S.") + \
        ("%03d" % (moment.microsecond // 1000)) + "Z"


def _apk_build_issues(apk_identity: Optional[dict], build: Optional[dict]
                      ) -> List[str]:
    """Port of Get-ProvenanceApkBuildIssues."""
    if build is None:
        return ["apk build provenance unavailable: missing APK build "
                "record sidecar data"]
    if build.get("Status") != "verified":
        reason = build.get("Reason") or \
            "APK build record sidecar unverified without reason"
        return ["apk build: %s" % reason]
    issues = []
    apk_sha = str((apk_identity or {}).get("Sha256") or "")
    build_sha = str(build.get("ApkSha256") or "")
    if not re.fullmatch(r"[0-9a-fA-F]{64}", apk_sha):
        issues.append("apk identity incomplete: missing or invalid sha256")
    if not re.fullmatch(r"[0-9a-fA-F]{64}", build_sha):
        issues.append("apk build identity incomplete: missing or invalid "
                      "SHA-256 digest")
    elif re.fullmatch(r"[0-9a-fA-F]{64}", apk_sha) and \
            build_sha.lower() != apk_sha.lower():
        issues.append("apk build identity mismatch: build record SHA-256 "
                      "differs from APK SHA-256")
    if not re.fullmatch(r"[0-9a-fA-F]{40}",
                        str(build.get("SourceCommit") or "")):
        issues.append("apk build identity incomplete: missing SourceCommit")
    if not str(build.get("GodotVersion") or "").strip():
        issues.append("apk build identity incomplete: missing GodotVersion")
    dirty = build.get("SourceDirty")
    diff_hash = str(build.get("SourceDiffHash") or "")
    if not isinstance(dirty, bool):
        issues.append("apk build identity incomplete: missing SourceDirty")
    elif dirty and not re.fullmatch(r"[0-9a-f]{12}", diff_hash):
        issues.append("apk build identity incomplete: dirty build has no "
                      "DiffHash")
    return issues


def build_benchmark_provenance(*, kind: str, source_start: runner.Provenance,
                               source_effective: runner.Provenance,
                               started_at: datetime, finished_at: datetime,
                               godot_version_text: str,
                               configuration: dict, device: dict,
                               apk_identity: dict) -> dict:
    """Port of New-BenchmarkProvenance via Get-AndroidBenchmarkProvenance."""
    problems: List[str] = []
    if source_effective.status != "verified":
        reason = source_effective.reason or \
            "source provenance unverified without reason"
        problems.append("source: %s" % reason)
    if not godot_version_text:
        problems.append("Godot version unavailable")
    if not configuration:
        problems.append("benchmark configuration unavailable")
    if not device or device.get("Status") != "verified":
        reason = (device or {}).get("Reason") or \
            "device parameters could not be read"
        problems.append("device: %s" % reason)
    if not apk_identity or apk_identity.get("Status") != "verified":
        reason = (apk_identity or {}).get("Reason") or \
            "APK identity could not be read"
        problems.append("apk: %s" % reason)
    missing = []
    if not re.fullmatch(r"[0-9a-fA-F]{64}",
                        str((apk_identity or {}).get("Sha256") or "")):
        missing.append("sha256")
    if not str((apk_identity or {}).get("Package") or ""):
        missing.append("package")
    if not str((apk_identity or {}).get("VersionName") or ""):
        missing.append("versionName")
    if not str((apk_identity or {}).get("VersionCode") or ""):
        missing.append("versionCode")
    if missing:
        problems.append("apk identity incomplete: missing %s"
                        % ", ".join(missing))
    for issue in _apk_build_issues(apk_identity,
                                   (apk_identity or {}).get("Build")):
        problems.append(issue)
    status = "verified" if not problems else "unverified"
    launcher = {
        "Status": source_start.status, "Reason": source_start.reason,
        "Commit": source_start.commit, "Dirty": source_start.dirty,
        "DiffHash": source_start.diff_hash,
        "GodotVersion": godot_version_text or None,
    }
    return {
        "Format": "vlacky-benchmark-provenance/1",
        "Status": status,
        "Reason": None if not problems else "; ".join(problems),
        "Kind": kind or None,
        "Commit": source_effective.commit,
        "Dirty": source_effective.dirty,
        "DiffHash": source_effective.diff_hash,
        "StartedAt": _format_timestamp(started_at),
        "FinishedAt": _format_timestamp(finished_at),
        "GodotVersion": godot_version_text or None,
        "Launcher": launcher,
        "Configuration": configuration,
        "Device": device,
        "Apk": apk_identity,
    }


def add_provenance(entries: List[dict], provenance: dict) -> None:
    for entry in entries:
        if isinstance(entry, dict):
            entry["provenance"] = provenance


# --- Session: devices, aliases, lock, cleanup -------------------------------

def _is_wireless(device: str) -> bool:
    return bool(_WIRELESS_RE.search(device)) or device.startswith("adb-")


def _alias_serials(device: str, rows: Sequence[dict]) -> List[str]:
    """Other addresses of the same device: equal product+model+device in
    ``adb devices -l``, or nothing to compare (an offline or unauthorized
    connection). Two tablets of one model look the same here, which can
    only refuse a run, never allow one."""
    def triple(row):
        return tuple(row["attrs"].get(k) for k in
                     ("product", "model", "device"))

    ours = next(triple(row) for row in rows if row["serial"] == device)
    others = [row for row in rows if row["serial"] != device]
    if others and not all(ours):
        raise DeviceError(
            "adb devices -l does not describe '%s', so other connections of "
            "the same device cannot be recognised; refusing" % device)
    return [row["serial"] for row in others
            if triple(row) == ours or not all(triple(row))]


class DeviceSession:
    """One locked device. Create, then open() inside try, finish() in
    finally: whatever interrupts open(), finish() releases what exists."""

    def __init__(self, *, device: str, tools: android_mod.AndroidTools,
                 server: Optional[str] = None,
                 environ: Mapping[str, str], platform_name: str, which,
                 retry_delay: float = 0.7,
                 sleep: Callable[[float], None] = time.sleep,
                 monotonic: Callable[[], float] = time.monotonic,
                 lock_backend: str = "auto",
                 lock_temp_root: Optional[Path] = None,
                 server_checker=None) -> None:
        if not device or not _SERIAL_RE.match(device):
            raise DeviceUsageError(
                "invalid device identifier %r; pass --device "
                "<serial-or-ip:port>" % (device,))
        self.device = device
        self.tools = tools
        self.environ = environ
        self.platform_name = platform_name
        self._which = which
        self.sleep = sleep
        self.monotonic = monotonic
        self.temp_root = android_mod.temp_root(environ)
        self.lock: Optional[DeviceLock] = None
        self._lock_options = dict(
            environ=environ, platform_name=platform_name, which=which,
            temp_root=lock_temp_root, backend=lock_backend)
        self._server = server
        self._checker = server_checker or probe_adb_server
        self.bridge: Optional[WindowsAdbBridge] = None
        check_server_option(server, environ, platform_name)
        self.client = AdbClient(
            str(tools.adb), device,
            server=None if server == WINDOWS_SERVER else server,
            environ=environ, retry_delay=retry_delay, sleep=sleep,
            server_probe=self._probe)
        # Set just before the step that makes it necessary.
        self.app_started = False
        self.request_path = ""
        self._finished: Optional[bool] = None

    def _probe(self) -> None:
        if self.bridge is None:
            self._checker(str(self.tools.adb), self._server, self.environ)
            return
        try:
            # Every connection starts a PowerShell on Windows.
            self._checker(str(self.tools.adb), self.bridge.address,
                          self.environ, timeout=30)
        except DeviceError as exc:
            raise DeviceError("%s%s" % (
                exc, "; Windows side: " + self.bridge.last_error
                if self.bridge.last_error else ""))

    def _open_bridge(self) -> None:
        argv = _powershell_script_argv(
            BRIDGE_SCRIPT_NAME, environ=self.environ,
            platform_name=self.platform_name, which=self._which)
        with runner._deferred_interruptions():
            self.bridge = WindowsAdbBridge(argv, self.environ)
        runner._raise_if_interrupt_pending()
        self.client.server = parse_adb_server(self.bridge.address)

    def open(self) -> None:
        """Only ``adb devices -l`` and, for a wireless address, one
        ``getprop ro.serialno`` precede the lock."""
        if self._server == WINDOWS_SERVER:
            self._open_bridge()
        self._probe()
        devices = self.client.run_raw(["devices", "-l"], with_device=False,
                                      timeout=30)
        if devices.code != 0:
            raise DeviceError(
                "adb devices failed: %s" % " ".join(devices.output))
        rows = _parse_device_rows(filtered_lines(devices.output))
        if not any(row["serial"] == self.device and row["state"] == "device"
                   for row in rows):
            raise DeviceError(
                "Device '%s' is not an authorized online device. Unlock the "
                "tablet/phone and allow USB/wireless debugging, or pass a "
                "different --device." % self.device)
        serials = [self.device]
        hardware = ""
        if _is_wireless(self.device):
            hardware = self.client.read_hardware_serial()
            if not hardware:
                raise DeviceError(
                    "cannot read ro.serialno for wireless device '%s'; "
                    "refusing: the hardware serial cannot be locked "
                    "alongside the transport address" % self.device)
            serials.append(hardware)
        self.lock = create_device_lock(
            serials, _alias_serials(self.device, rows), **self._lock_options)
        self.lock.acquire()
        self.client.lock = self.lock
        self.client.hardware_serial = hardware
        self.assert_ours()

    def assert_ours(self) -> None:
        """The lock is held and the address still leads to our device."""
        self.lock.assert_alive()
        self.client.verify_hardware_serial()

    def finish(self) -> bool:
        """Stop the app and release the lock; True only when confirmed.

        Runs to its end also after a second Ctrl+C, which is delivered by
        the caller afterwards.
        """
        with runner._deferred_interruptions():
            if self._finished is not None:
                return self._finished
            ok = self._stop_app() if self.app_started else True
            if self.lock is not None and not self.lock.release():
                print("Error: the device lock was lost or its release could "
                      "not be confirmed", file=sys.stderr)
                ok = False
            if self.bridge is not None:
                self.bridge.close()
            self._finished = ok
        return ok

    def _stop_app(self) -> bool:
        ok = True
        try:
            self.assert_ours()  # never stop anything on another device
            if self.request_path:
                # A request left behind would start a measurement by
                # itself when the app is next opened by hand.
                try:
                    self.client.shell("rm", "-f", self.request_path,
                                      timeout=20)
                except DeviceLockLost:
                    raise
                except DeviceError as exc:
                    print("Error: the benchmark request may remain on the "
                          "device: %s" % exc, file=sys.stderr)
                    ok = False
            self.client.shell("am", "force-stop", BENCHMARK_PACKAGE,
                              timeout=20)
            for _attempt in range(20):
                if not app_pids(self.client):
                    print("The benchmark app is stopped.")
                    return ok
                time.sleep(0.25)
            print("Error: the benchmark app still runs after force-stop",
                  file=sys.stderr)
        except DeviceLockLost as exc:
            print("Error: the benchmark app was NOT stopped, another owner "
                  "may have the device now: %s" % exc, file=sys.stderr)
        except DeviceError as exc:
            print("Error: the benchmark app may still run: %s" % exc,
                  file=sys.stderr)
        return False


def _run_command(body: Callable[[], int]) -> int:
    """Signals, error messages and exit codes shared by the commands."""
    try:
        # A character missing in the console code page must not end a run.
        sys.stdout.reconfigure(errors="backslashreplace")
    except (AttributeError, ValueError, OSError):
        pass
    restore_signals = runner._install_signal_handlers()
    try:
        return body()
    except (KeyboardInterrupt, runner._Interrupted):
        print("Interrupted.", file=sys.stderr)
        return EXIT_INTERRUPTED
    except android_mod.AndroidError as exc:
        print("Error: %s" % exc, file=sys.stderr)
        return exc.exit_code
    except OSError as exc:
        print("Error: %s" % exc, file=sys.stderr)
        return EXIT_FAIL
    finally:
        restore_signals()


def _run_locked(session: DeviceSession,
                body: Callable[[DeviceSession], int]) -> int:
    clean = False
    try:
        session.open()
        code = body(session)
    finally:
        try:
            clean = session.finish()
        except (KeyboardInterrupt, runner._Interrupted):
            session.finish()  # it came just before the cleanup deferred it
            raise
    runner._raise_if_interrupt_pending()
    return code if clean else (code or EXIT_FAIL)


def _resolve_tools_for_device(*, godot_override, jdk_override, sdk_override,
                              environ, platform_name, which, user_reader,
                              version_runner, adb_override,
                              timeout_scale: float = 1.0):
    tools = android_mod.resolve_android_tools(
        godot_override, jdk_override, sdk_override, environ=environ,
        platform_name=platform_name, which=which, user_reader=user_reader,
        version_runner=version_runner, timeout_scale=timeout_scale)
    if adb_override:
        # Test-only injection point; the CLI never exposes an adb path.
        tools = android_mod.AndroidTools(
            godot=tools.godot, version=tools.version,
            godot_version_text=tools.godot_version_text, jdk=tools.jdk,
            sdk=tools.sdk, platform=tools.platform,
            build_tools=tools.build_tools, adb=Path(adb_override),
            templates=tools.templates)
    return tools


# --- Supplied APK, certificate guard and install ----------------------------

def load_benchmark_apk(apk: Path, tools: android_mod.AndroidTools,
                       platform_name: str,
                       tool_runner: Optional[ToolRunner] = None) -> dict:
    """Identity (hash, badging, build record) of a benchmark APK."""
    badging = apk_badging(apk, tools, platform_name, tool_runner)
    if badging is None or badging.get("Package") != BENCHMARK_PACKAGE:
        raise DeviceError(
            "the supplied APK is not the isolated benchmark package %s "
            "(badging: %s); refusing" % (BENCHMARK_PACKAGE, badging))
    identity = new_apk_identity(apk, badging)
    if identity["Status"] != "verified":
        raise DeviceError(
            "supplied APK identity is unverified (%s); refusing"
            % identity["Reason"])
    return identity


def snapshot_benchmark_apk(source: str, directory: Path,
                           tools: android_mod.AndroidTools,
                           platform_name: str,
                           tool_runner: Optional[ToolRunner] = None
                           ) -> Tuple[Path, dict]:
    """Copy the supplied APK once into our private directory. Hash,
    badging, certificate, install and the installed hash all use the
    copy, so replacing the original meanwhile changes nothing."""
    original = Path(source).expanduser().resolve()
    if not original.is_file():
        raise DeviceUsageError("APK not found: %s" % original)
    copy = directory / "supplied.apk"
    shutil.copyfile(original, copy)
    record = android_mod.apk_build_record_path(original)
    if record.is_file():
        shutil.copyfile(record, android_mod.apk_build_record_path(copy))
    return copy, load_benchmark_apk(copy, tools, platform_name, tool_runner)


def check_certificate_compatible(session: DeviceSession, apk: Path,
                                 evidence: InstalledEvidence,
                                 tool_runner: Optional[ToolRunner] = None
                                 ) -> None:
    """Refuse (before any install) on cert mismatch or unverifiable cert.

    A package that is confirmed absent needs no comparison. Nothing is
    ever uninstalled to work around a mismatch.
    """
    if not evidence.pm_path_ok:
        raise DeviceError(
            "cannot verify the installed benchmark package before "
            "installing (%s); refusing to install. Nothing was "
            "uninstalled." % evidence.pm_path_error)
    if not evidence.paths:
        return
    if len(evidence.paths) != 1:
        raise DeviceError(
            "installed benchmark package is split across %d APKs; "
            "refusing to install over it (nothing was uninstalled)"
            % len(evidence.paths))
    _validate_remote_apk_path(evidence.paths[0])
    supplied = apksigner_cert_digests(apk, session.tools,
                                      session.platform_name, tool_runner)
    if supplied is None:
        raise DeviceError(
            "cannot read the signing certificate of the supplied APK "
            "with apksigner; refusing to install unverified. Nothing was "
            "uninstalled.")
    pulled = session.temp_root / ("vlacky-installed-apk-%s.apk"
                                  % secrets.token_hex(16))
    try:
        session.client.checked(["pull", evidence.paths[0], str(pulled)],
                               timeout=600)
        installed = apksigner_cert_digests(
            pulled, session.tools, session.platform_name, tool_runner)
    finally:
        pulled.unlink(missing_ok=True)
    if installed is None:
        raise DeviceError(
            "cannot read the signing certificate of the installed "
            "benchmark APK; refusing to install unverified. Nothing was "
            "uninstalled.")
    if supplied != installed:
        raise DeviceError(
            "signing certificate mismatch: the supplied APK is signed "
            "differently from the installed benchmark package, so an "
            "in-place update would be rejected by Android. Refusing to "
            "install; nothing was uninstalled (the tools never uninstall "
            "to work around a signature mismatch - see the Family Link "
            "note in docs/dev/android-perf.md). Rebuild with the correct "
            "signing key or update the installed package with its own "
            "key.")


def install_benchmark_apk(session: DeviceSession, apk: Path, identity: dict,
                          tool_runner: Optional[ToolRunner] = None,
                          evidence: Optional[InstalledEvidence] = None
                          ) -> InstalledEvidence:
    """Certificate guard, in-place install, and proof that the device now
    holds exactly this APK. The only install path of this module."""
    client = session.client
    if evidence is None:
        evidence = get_installed_evidence(client, BENCHMARK_PACKAGE,
                                          session.temp_root)
    check_certificate_compatible(session, apk, evidence, tool_runner)
    arguments = ["install", "--no-incremental", "-r", str(apk)]
    result = client.retry(arguments, timeout=600)
    if result.code != 0:
        raise DeviceError(
            "installing the supplied benchmark APK failed; no removal "
            "or user-data clear was attempted: %s"
            % format_adb_failure(arguments, result))
    after = get_installed_evidence(client, BENCHMARK_PACKAGE,
                                   session.temp_root)
    if not after.sha256 or after.sha256 != identity["Sha256"]:
        raise DeviceError(
            "the installed APK is not the supplied one after install "
            "(installed SHA-256 %s, supplied %s); refusing to continue"
            % (after.sha256 or after.hash_error or after.pm_path_error
               or "unknown", identity["Sha256"]))
    print("Installed APK verified after in-place install (SHA-256 %s)."
          % after.sha256)
    return after


# --- device / install commands ----------------------------------------------

def run_device(*, device: str, server: Optional[str] = None,
               godot_override=None, jdk_override=None, sdk_override=None,
               environ=None, platform_name=None, which=None,
               user_reader=None, version_runner=None, adb_override=None,
               lock_backend: str = "auto",
               lock_temp_root: Optional[Path] = None,
               retry_delay: float = 0.7, server_checker=None) -> int:
    """`device --device ID`: read-only identity + installed evidence."""
    environ = runner.scrubbed_environ(
        os.environ if environ is None else environ)
    platform_name = sys.platform if platform_name is None else platform_name
    which = vlacky.make_which(environ) if which is None else which

    def body() -> int:
        session = DeviceSession(
            device=device, server=server, tools=_resolve_tools_for_device(
                godot_override=godot_override, jdk_override=jdk_override,
                sdk_override=sdk_override, environ=environ,
                platform_name=platform_name, which=which,
                user_reader=user_reader, version_runner=version_runner,
                adb_override=adb_override),
            environ=environ, platform_name=platform_name, which=which,
            retry_delay=retry_delay, lock_backend=lock_backend,
            lock_temp_root=lock_temp_root, server_checker=server_checker)
        return _run_locked(session, report)

    def report(session: DeviceSession) -> int:
        payload = {
            "Device": get_device_parameters(session.client),
            "RequestedDevice": device,
            "LockedSerials": session.lock.serials,
            "AdbServer": server,
            "InstalledBenchmark": get_installed_evidence(
                session.client, BENCHMARK_PACKAGE,
                session.temp_root).to_dict(),
        }
        session.assert_ours()
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return EXIT_PASS

    return _run_command(body)


def run_install(*, device: str, apk: str, server: Optional[str] = None,
                godot_override=None, jdk_override=None, sdk_override=None,
                environ=None, platform_name=None, which=None,
                user_reader=None, version_runner=None, adb_override=None,
                lock_backend: str = "auto",
                lock_temp_root: Optional[Path] = None,
                retry_delay: float = 0.7,
                tool_runner: Optional[ToolRunner] = None,
                server_checker=None) -> int:
    """`install --device ID --apk APK`: benchmark package only."""
    environ = runner.scrubbed_environ(
        os.environ if environ is None else environ)
    platform_name = sys.platform if platform_name is None else platform_name
    which = vlacky.make_which(environ) if which is None else which

    def body() -> int:
        tools = _resolve_tools_for_device(
            godot_override=godot_override, jdk_override=jdk_override,
            sdk_override=sdk_override, environ=environ,
            platform_name=platform_name, which=which,
            user_reader=user_reader, version_runner=version_runner,
            adb_override=adb_override)
        session = DeviceSession(
            device=device, server=server, tools=tools, environ=environ,
            platform_name=platform_name, which=which,
            retry_delay=retry_delay, lock_backend=lock_backend,
            lock_temp_root=lock_temp_root, server_checker=server_checker)
        directory = _new_run_dir(session.temp_root, "vlacky-install-")
        try:
            copy, identity = snapshot_benchmark_apk(
                apk, directory, tools, platform_name, tool_runner)

            def install(opened: DeviceSession) -> int:
                install_benchmark_apk(opened, copy, identity, tool_runner)
                opened.assert_ours()
                print("Installed benchmark APK in place (user data kept): %s"
                      % apk)
                return EXIT_PASS

            return _run_locked(session, install)
        finally:
            shutil.rmtree(directory, ignore_errors=True)

    return _run_command(body)


# --- benchmark: the app and its log -----------------------------------------

def _new_run_dir(temp_root: Path, prefix: str) -> Path:
    directory = temp_root / (prefix + secrets.token_hex(16))
    directory.mkdir(parents=True)
    android_mod._make_owner_only(directory)
    return directory


def _write_json(path: Path, value) -> None:
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n",
                    encoding="utf-8")


def app_pids(client: AdbClient) -> List[str]:
    """PIDs of the benchmark app; raises when adb cannot tell.

    toybox ``pidof`` prints nothing and exits 1 when nothing runs. An adb
    failure also exits 1 but prints its error, and must never be read as
    "the app is stopped".
    """
    arguments = ["shell", "pidof", BENCHMARK_PACKAGE]
    result = client.retry(arguments, timeout=20)
    words = " ".join(filtered_lines(result.output)).split()
    if result.code == 0 and words and all(w.isdigit() for w in words):
        return words
    if result.code == 1 and not words:
        return []
    raise DeviceError(format_adb_failure(arguments, result))


_EPOCH_RE = re.compile(r"^\d{10}\.\d{9}$")
# `-v threadtime -v epoch`: "%19lld.%03ld %5d %5d %c %-8s: message"
# (AOSP liblog/logprint.cpp).
_LOG_LINE_RE = re.compile(r"^\s*(\d{9,})\.(\d{3})\s+\d+\s+\d+\s+[VDIWEF]\s")
_LOG_ENTRY_RE = re.compile(r"(?:^|\s)[VDIWEF][ /]godot\s*[:(]")


class AppLog:
    """The app's log from one launch on, and never anything older.

    ``logcat -T <time>`` alone is not such a boundary: logd starts one
    entry of the same PID too early (LogReader.cpp, ``sequence = last``),
    and Android reuses PIDs. Every line therefore carries its epoch time
    and older ones are dropped here. Lines once seen are kept, because a
    long run outlives the ring buffer on the device.
    """

    def __init__(self, session: DeviceSession, path: Path) -> None:
        self._client = session.client
        self._path = path
        self._known: set = set()
        self.lines: List[str] = []
        self._first = 0  # of the lines that count as results
        answer = self._client.shell("date", "+%s.%N")
        if len(answer) != 1 or not _EPOCH_RE.match(answer[0].strip()):
            raise DeviceError(
                "the device gave no time with a fraction (date +%%s.%%N "
                "printed %r), so old log lines cannot be told from new "
                "ones; refusing to measure" % " ".join(answer))
        self._since = answer[0].strip()
        seconds, fraction = self._since.split(".")
        self._since_ms = int(seconds) * 1000 + int(fraction[:3])

    def poll(self, pid: str) -> List[str]:
        """All lines so far; raises when the app reported an error."""
        for line in self._client.checked(
                ["logcat", "-d", "-T", self._since, "--pid=%s" % pid,
                 "-v", "threadtime", "-v", "epoch", "-s", "godot:I"]):
            match = _LOG_LINE_RE.match(line)
            if match is None and _LOG_ENTRY_RE.search(line):
                raise DeviceError(
                    "logcat did not print epoch times (%r); refusing to "
                    "measure without a log boundary" % line[:120])
            if match is not None and int(match.group(1)) * 1000 + \
                    int(match.group(2)) < self._since_ms:
                continue
            if line not in self._known:
                self._known.add(line)
                self.lines.append(line)
        self._path.write_text("".join(l + "\n" for l in self.lines),
                              encoding="utf-8")
        errors = [l for l in self.lines if "ERROR:" in l]
        if errors:
            raise DeviceError("the app reported an error: %s (log %s)"
                              % (errors[0].strip(), self._path))
        return self.lines[self._first:]

    def start_at_request(self, request_id: str) -> bool:
        """Once the app confirms our request, nothing before counts."""
        for index, line in enumerate(self.lines):
            if "VIEW3D_REQUEST {" in line and '"%s"' % request_id in line:
                self._first = index
                return True
        return False

    def payloads(self, marker: str) -> List[dict]:
        """The JSON objects printed after ``marker``. Android cuts a line
        at about 1 KB; a cut result is an error, never silently less."""
        found = []
        for line in self.lines[self._first:]:
            _, separator, text = line.partition(marker + " {")
            if not separator:
                continue
            try:
                found.append(json.loads("{" + text))
            except ValueError as exc:
                raise DeviceError("unreadable %s line, probably cut by "
                                  "Android (%s): %s"
                                  % (marker, exc, self._path))
        return found


def _launch_app(session: DeviceSession) -> None:
    session.app_started = True
    session.client.shell("am", "start", "-n", "%s/%s"
                         % (BENCHMARK_PACKAGE, LAUNCHER_COMPONENT))


def _stop_old_app(session: DeviceSession) -> None:
    session.app_started = True
    session.client.shell("am", "force-stop", BENCHMARK_PACKAGE)
    for _attempt in range(40):
        if not app_pids(session.client):
            return
        session.sleep(0.25)
    raise DeviceError("the old benchmark process did not stop")


# --- benchmark: expected cases and metrics ----------------------------------
# What a complete run contains, taken from the producers and not from the
# count the app reports about itself. tools/test_vlacky_device.py compares
# every table with the GDScript source, so a new case fails there first.

PERFORMANCE_CASES: Tuple[str, ...] = (
    "meadow", "landscape_idle", "landscape_pan", "wide_idle", "wide_pan",
    "generated_pan", "toys_idle", "toys_without_periodic_redraw",
    "vehicles_pan", "vehicles_save", "fixture_regular_wide",
    "fixture_regular_near", "fixture_stress_wide", "fixture_stress_near",
    "lake_transit")
PERFORMANCE_METRICS = ("samples", "frame_ms_mean", "frame_ms_p95",
                       "frame_ms_max", "draw_calls_mean", "update_ms_mean",
                       "render_ms_mean")

GAMEPLAY_VIEWS: Tuple[str, ...] = (
    "map", "parking", "depot", "near", "cab", "driver", "driver_fog")
PRESET_VIEWS: Tuple[str, ...] = ("map", "overview", "near", "cab", "driver")
PRESET_FIXTURES: Tuple[str, ...] = ("village", "town", "waterside")
LIFT_ORDER: Tuple[str, ...] = (
    "cold_1", "lift_1", "nolift_1", "nolift_2", "lift_2", "lift_3",
    "nolift_3", "nolift_4", "lift_4")
WASH_ORDER: Tuple[str, ...] = (
    "cab_cold_0", "cab_wash_1", "cab_clean_1", "cab_clean_2", "cab_wash_2",
    "behind_wash_1", "behind_clean_1", "behind_clean_2", "behind_wash_2")
SIGNAL_VIEWS: Tuple[str, ...] = ("map", "near", "cab")
SIGNAL_ORDER: Tuple[str, ...] = ("off_1", "on_1", "on_2", "off_2")


def expected_view3d_modes(setting: str, fixture: str,
                          hitch_views: str = "both") -> List[str]:
    if setting == "gameplay":
        return list(PRESET_VIEWS if fixture in PRESET_FIXTURES
                    else GAMEPLAY_VIEWS)
    if setting == "hitch_gameplay":
        return ["near", "cab"] if hitch_views == "both" else [hitch_views]
    if setting == "drive_preset":
        return ["preset_chase_1"]
    if setting == "preset_build":
        return ["%s_%d" % (fixture, seed) for seed in (1, 2, 3)]
    if setting == "train_signals":
        return ["%s_%s" % (view, variant) for view in SIGNAL_VIEWS
                for variant in SIGNAL_ORDER]
    if setting == "drive_lift":
        return ["roads_chase_" + case for case in LIFT_ORDER]
    if setting == "drive_wash":
        return ["road_" + case for case in WASH_ORDER]
    raise DeviceUsageError("no expected cases for profile %r" % setting)


def _is_number(value) -> bool:
    return isinstance(value, (int, float)) and \
        not isinstance(value, bool) and math.isfinite(value) and value >= 0


def _require_cases(actual: Sequence[str], expected: Sequence[str],
                   directory: Path) -> None:
    if sorted(actual) != sorted(expected):
        raise DeviceError(
            "incomplete or mismatched measurement: missing %s, unexpected or "
            "repeated %s: %s"
            % (sorted(set(expected) - set(actual)),
               sorted(c for c in set(actual) if c not in expected
                      or actual.count(c) > 1), directory))


def _require_metrics(result: dict, name: str, keys: Sequence[str],
                     directory: Path) -> None:
    for key in keys:
        if not _is_number(result.get(key)):
            raise DeviceError("metric %s of case %s is missing or not a "
                              "finite number (%r): %s"
                              % (key, name, result.get(key), directory))


# --- benchmark: performance probe -------------------------------------------

def validate_performance_results(results: List[dict],
                                 expected_cases: Optional[int],
                                 directory: Path) -> None:
    """Without ``expected_cases`` the run must be exactly the performance
    scene of this checkout. A number is for an APK with another probe
    scene: its cases and metrics are unknown here, so only the count,
    unique names and finite numbers can be checked."""
    names = [str(result.get("case") or "") for result in results]
    if expected_cases is None:
        _require_cases(names, PERFORMANCE_CASES, directory)
        for name, result in zip(names, results):
            _require_metrics(result, name, PERFORMANCE_METRICS, directory)
            saves = result.get("save_ms")
            if not isinstance(saves, list) or \
                    not all(_is_number(value) for value in saves) or \
                    bool(saves) != (name == "vehicles_save"):
                raise DeviceError("save_ms of case %s is not the expected "
                                  "list of times (%r): %s"
                                  % (name, saves, directory))
        return
    if len(names) != expected_cases or len(set(names)) != len(names) or \
            not all(names):
        raise DeviceError("incomplete measurement: %d of %d cases (%s): %s"
                          % (len(names), expected_cases, ", ".join(names),
                             directory))
    for name, result in zip(names, results):
        numbers = [v for v in result.values() if isinstance(v, (int, float))
                   and not isinstance(v, bool)]
        if not numbers or not all(math.isfinite(v) for v in numbers):
            raise DeviceError("case %s has no finite numbers: %s"
                              % (name, directory))


def _measure_performance(session: DeviceSession, directory: Path,
                         timeout_seconds: int, expected_cases: Optional[int]
                         ) -> Tuple[List[dict], List[dict]]:
    """Port of the measurement loop of tools/performance_android.ps1."""
    _stop_old_app(session)
    log = AppLog(session, directory / "godot.log")
    _launch_app(session)
    pids: List[str] = []
    for _attempt in range(20):
        pids = app_pids(session.client)
        if len(pids) == 1:
            break
        session.sleep(0.25)
    if len(pids) != 1:
        raise DeviceError("measurement app is not running. Logs: %s"
                          % directory)
    deadline = session.monotonic() + timeout_seconds
    seen = 0
    while True:
        bench = [l for l in log.poll(pids[0]) if "BENCH {" in l]
        for line in bench[seen:]:
            print(line)
        seen = len(bench)
        if any("PROBE_DONE" in l for l in log.lines):
            break
        if session.monotonic() >= deadline:
            raise DeviceError(
                "measurement exceeded the time limit. Logs: %s" % directory)
        session.sleep(2)
    results = log.payloads("BENCH")
    validate_performance_results(results, expected_cases, directory)
    return results, log.payloads("PROFILE")


# --- benchmark: 3D experiment ------------------------------------------------

VIEW3D_FIXTURES: Tuple[str, ...] = (
    "demo", "regular", "stress", "village", "town", "waterside")
VIEW3D_PROFILES: Tuple[str, ...] = (
    "gameplay", "drive_preset", "preset_build", "train_signals",
    "drive_lift", "drive_wash", "hitch_gameplay")
VIEW3D_PROFILE_TIMEOUTS: Dict[str, int] = {
    "hitch_gameplay": 600,
    "train_signals": 600,
    "drive_lift": 840,
    "drive_wash": 600,
}
VIEW3D_DEFAULT_TIMEOUT = 300
# Profiles whose recorder saves hitch-*.json files on the device.
HITCH_PROFILES = ("hitch_gameplay", "drive_lift", "drive_wash")

PS_ONLY_VIEW3D_NOTE = (
    "this profile/option stays PowerShell-only for now (world files, "
    "sky options, people variants, play mode, scenarios, screenshots "
    "and the other experiment-3d profiles are not ported; see "
    "docs/dev/linux-wsl.md Stage D2)")


@dataclass
class HitchOptions:
    measure_seconds: float = 0.0
    hitch_threshold: float = 0.0
    hitch_views: str = "both"
    hitch_no_probes: bool = False
    hitch_walk_limit: str = ""
    hitch_shadows: str = ""
    hitch_traffic_off: bool = False
    hitch_viewport_scale: float = 1.0


def validate_view3d(*, profiles: Sequence[str], fixture: str,
                    hitch: HitchOptions, reuse_installed: bool,
                    apk_provided: bool,
                    timeout_seconds: Optional[int]) -> None:
    fixture = (fixture or "").lower()
    if fixture not in VIEW3D_FIXTURES:
        raise DeviceUsageError(
            "unknown fixture %r (known: %s)"
            % (fixture, ", ".join(VIEW3D_FIXTURES)))
    normalized = tuple(str(p).lower() for p in profiles)
    if not normalized:
        raise DeviceUsageError("at least one --profile is required")
    for profile in normalized:
        if profile not in VIEW3D_PROFILES:
            raise DeviceUsageError(
                "profile %r is not supported by the Python benchmark: "
                "%s" % (profile, PS_ONLY_VIEW3D_NOTE))
    if "hitch_gameplay" in normalized:
        if fixture == "demo":
            raise DeviceUsageError(
                "hitch_gameplay requires --fixture regular or stress")
        if len(normalized) != 1:
            raise DeviceUsageError(
                "hitch_gameplay must run alone, not with another profile")
    if hitch.hitch_threshold > 0 and "hitch_gameplay" not in normalized:
        raise DeviceUsageError(
            "--hitch-threshold applies only to hitch_gameplay")
    if hitch.hitch_views != "both" and "hitch_gameplay" not in normalized:
        raise DeviceUsageError("--hitch-views applies only to hitch_gameplay")
    if hitch.hitch_views == "overview" and fixture not in PRESET_FIXTURES:
        raise DeviceUsageError(
            "--hitch-views overview requires a preset fixture "
            "(village, town or waterside)")
    if hitch.hitch_no_probes and "hitch_gameplay" not in normalized:
        raise DeviceUsageError(
            "--hitch-no-probes applies only to hitch_gameplay")
    if hitch.hitch_shadows and "hitch_gameplay" not in normalized:
        raise DeviceUsageError("--hitch-shadows applies only to hitch_gameplay")
    if hitch.hitch_walk_limit and "hitch_gameplay" not in normalized:
        raise DeviceUsageError(
            "--hitch-walk-limit applies only to hitch_gameplay")
    if hitch.hitch_traffic_off and "hitch_gameplay" not in normalized:
        raise DeviceUsageError(
            "--hitch-traffic-off applies only to hitch_gameplay")
    if hitch.hitch_viewport_scale < 1.0 and \
            "hitch_gameplay" not in normalized:
        raise DeviceUsageError(
            "--hitch-viewport-scale applies only to hitch_gameplay")
    if hitch.measure_seconds > 0 and not any(
            p == "hitch_gameplay" or p.startswith("gameplay")
            for p in normalized):
        raise DeviceUsageError(
            "--measure-seconds applies to hitch_gameplay and gameplay")
    if reuse_installed and not apk_provided:
        raise DeviceUsageError(
            "--reuse-installed requires the exact previously installed "
            "--apk")
    if any(p.startswith("gameplay") for p in normalized) and \
            fixture == "demo":
        raise DeviceUsageError(
            "gameplay requires --fixture regular, stress or a preset "
            "(village, town, waterside)")
    if any(p in ("drive_preset", "preset_build") for p in normalized) and \
            fixture not in ("village", "town", "waterside"):
        raise DeviceUsageError(
            "drive_preset and preset_build require a preset fixture "
            "(village, town or waterside)")
    if timeout_seconds is not None and not 30 <= timeout_seconds <= 900:
        raise DeviceUsageError(
            "--timeout-seconds must be between 30 and 900")
    # The same numeric ranges as the PowerShell
    # ValidateRange attributes (0/"" remain the unset sentinels).
    if hitch.measure_seconds != 0 and \
            not 1 <= hitch.measure_seconds <= 600:
        raise DeviceUsageError(
            "--measure-seconds must be between 1 and 600")
    if hitch.hitch_threshold != 0 and \
            not 1 <= hitch.hitch_threshold <= 1000:
        raise DeviceUsageError(
            "--hitch-threshold must be between 1 and 1000")
    if not 0.25 <= hitch.hitch_viewport_scale <= 1.0:
        raise DeviceUsageError(
            "--hitch-viewport-scale must be between 0.25 and 1.0")
    if hitch.hitch_views not in ("near", "cab", "both", "map", "overview"):
        raise DeviceUsageError(
            "--hitch-views must be one of near, cab, both, map, overview")
    if hitch.hitch_shadows not in ("", "on", "off"):
        raise DeviceUsageError("--hitch-shadows must be on or off")
    if hitch.hitch_shadows == "on" and \
            hitch.hitch_views not in ("both", "cab"):
        # Only the cab view has shadows, so this could never be confirmed.
        raise DeviceUsageError(
            "--hitch-shadows on needs --hitch-views cab or both")
    if hitch.hitch_walk_limit not in ("", "0", "8", "16", "32"):
        raise DeviceUsageError(
            "--hitch-walk-limit must be one of 0, 8, 16, 32")


def build_benchmark_request(*, fixture: str, action: str, request_id: str,
                            hitch: HitchOptions) -> dict:
    """Request JSON of Write-BenchmarkRequest for the supported options.

    The always-present keys mirror the PowerShell request with the
    PowerShell-only switches at their defaults (reference/people_only/
    include_crowd/script_diag/switch_diag false, frame_guard on).
    """
    request = {
        "id": request_id,
        "fixture": fixture,
        "action": action,
        "reference": False,
        "people_only": False,
        "include_crowd": False,
        "script_diag": False,
        "switch_diag": False,
        "frame_guard": "on",
    }
    if hitch.measure_seconds > 0:
        request["seconds"] = hitch.measure_seconds
    if hitch.hitch_threshold > 0:
        request["hitch_threshold"] = hitch.hitch_threshold
    if hitch.hitch_views != "both":
        request["hitch_views"] = [hitch.hitch_views]
    if hitch.hitch_no_probes:
        request["hitch_no_probes"] = True
    if hitch.hitch_shadows:
        request["hitch_shadows"] = 0 if hitch.hitch_shadows == "off" else 1
    if hitch.hitch_walk_limit != "":
        request["hitch_walk_limit"] = int(hitch.hitch_walk_limit)
    if hitch.hitch_traffic_off:
        request["hitch_traffic_off"] = True
    if hitch.hitch_viewport_scale < 1.0:
        request["hitch_viewport_scale"] = hitch.hitch_viewport_scale
    return request


def _save_failure_diagnostics(session: DeviceSession, directory: Path) -> None:
    for arguments, name in (
            (["logcat", "-d", "-v", "threadtime"], "failure-logcat.txt"),
            (["shell", "dumpsys", "activity", "activities"],
             "failure-activity.txt"),
            (["shell", "dumpsys", "power"], "failure-power.txt")):
        try:
            lines = session.client.checked(arguments, timeout=60)
        except DeviceError as exc:
            lines = ["(not captured: %s)" % exc]
        (directory / name).write_text("".join(l + "\n" for l in lines),
                                      encoding="utf-8")


def _start_view3d(session: DeviceSession, log: AppLog,
                  request_id: str) -> str:
    """Launch, wait until the app confirms our request; return its PID."""
    _launch_app(session)
    menu_since: Optional[float] = None
    for _attempt in range(240):
        pids = app_pids(session.client)
        if len(pids) == 1:
            lines = log.poll(pids[0])
            failed = [l for l in lines if "VIEW3D_FAILED" in l]
            if failed:
                raise DeviceError("the benchmark rejected the request: %s"
                                  % failed[0].strip())
            if log.start_at_request(request_id):
                return pids[0]
            if menu_since is None and any("VIEW3D_READY {" in l
                                          for l in lines):
                menu_since = session.monotonic()
            if menu_since is not None and \
                    session.monotonic() - menu_since > 20:
                raise DeviceError(
                    "the installed benchmark APK does not support launch "
                    "requests (it stayed in the menu); build and install a "
                    "new one")
        session.sleep(0.3)
    raise DeviceError("3D launcher did not start")


def _write_benchmark_request(session: DeviceSession, directory: Path,
                             request: dict) -> None:
    """Push under a temporary name, verify, then rename atomically."""
    client = session.client
    local = directory / ("request-%s.json" % secrets.token_hex(16))
    local.write_text(json.dumps(request, separators=(",", ":")),
                     encoding="utf-8")
    session.request_path = REQUEST_PATH
    temporary = REQUEST_PATH + ".tmp"
    try:
        client.checked(["push", str(local), temporary], timeout=300)
        remote = parse_sha256sum(client.shell("sha256sum", temporary))
        if remote != android_mod.file_digest(local, "sha256"):
            raise DeviceError("benchmark request transfer digest mismatch")
        client.shell("mv", temporary, REQUEST_PATH)
    finally:
        local.unlink(missing_ok=True)


def _list_hitch_files(client: AdbClient) -> List[str]:
    return [name.strip() for name in client.shell("ls", REMOTE_FILES)
            if _HITCH_NAME_RE.match(name.strip())]


def _clear_hitch_files(client: AdbClient) -> None:
    """Delete each recorder file by its exact name and verify. A glob
    would be quoted for the device shell and delete nothing."""
    for name in _list_hitch_files(client):
        client.shell("rm", "-f", "%s/%s" % (REMOTE_FILES, name))
    left = _list_hitch_files(client)
    if left:
        raise DeviceError("could not delete hitch files on the device: %s"
                          % ", ".join(left))


def _pull_hitch_files(client: AdbClient, directory: Path,
                      setting: str) -> List[str]:
    pulled = []
    for name in _list_hitch_files(client):
        local = directory / ("%s-%s" % (setting, name))
        client.checked(["pull", "%s/%s" % (REMOTE_FILES, name), str(local)],
                       timeout=300)
        pulled.append(str(local))
    try:
        _clear_hitch_files(client)
    except DeviceLockLost:
        raise
    except DeviceError as exc:
        # The measurement is complete, and the next run refuses to start
        # over leftovers, so this must not throw the results away.
        print("Warning: %s" % exc, file=sys.stderr)
    return pulled


def hitch_file_mode(setting: str, name: str, data) -> str:
    """The BENCH_3D mode a recorder file belongs to.

    hitch_gameplay writes ``hitch-<view>.json`` with ``scenario`` = view =
    mode (comparison.gd). drive_lift and drive_wash write
    ``hitch-NN_<case>.json`` with ``case`` and ``order`` as in the name and
    the longer ``mode`` of the result (drive_tracks_bench.gd _save_file).
    """
    if isinstance(data, dict):
        if setting == "hitch_gameplay":
            if name == "hitch-%s.json" % data.get("scenario") and \
                    data.get("profile") == setting:
                return data["scenario"]
        else:
            match = re.match(r"^hitch-(\d+)_(\w+)\.json$", name)
            if match and data.get("case") == match.group(2) and \
                    data.get("order") == int(match.group(1)) and \
                    isinstance(data.get("mode"), str):
                return data["mode"]
    raise DeviceError("hitch file %s does not describe a case of %s"
                      % (name, setting))


def validate_hitch_files(setting: str, paths: Sequence[str],
                         modes: Sequence[str], directory: Path) -> None:
    found = []
    for path in map(Path, paths):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            raise DeviceError("hitch file %s is not readable JSON (%s)"
                              % (path, exc))
        found.append(hitch_file_mode(setting, path.name[len(setting) + 1:],
                                     data))
    if sorted(found) != sorted(modes):
        raise DeviceError("%s saved hitch files for %s, not for its cases "
                          "%s: %s" % (setting, sorted(found), sorted(modes),
                                      directory))


def validate_view3d_results(*, setting: str, fixture: str,
                            results: List[dict], metadata: dict,
                            hitch: HitchOptions, directory: Path) -> None:
    modes = [str(r.get("mode")) for r in results]
    _require_cases(modes, expected_view3d_modes(setting, fixture,
                                                hitch.hitch_views), directory)
    if metadata.get("cases") != len(results) or \
            metadata.get("fixture") != fixture or \
            any(r.get("profile") != setting or r.get("fixture") != fixture
                for r in results):
        raise DeviceError("incomplete or mismatched 3D comparison: %s"
                          % directory)
    metrics = ("build_ms", "frame_max_ms") if setting == "preset_build" \
        else ("frames", "measured_seconds", "mean_ms", "p95_ms", "max_ms")
    for mode, result in zip(modes, results):
        _require_metrics(result, mode, metrics, directory)
    if setting == "hitch_gameplay":
        _validate_hitch_switches(results, metadata, hitch, directory)
    blank = [str(r.get("mode")) for r in results
             if isinstance(r.get("picture_colors"), (int, float))
             and 0 <= r["picture_colors"] < 12]
    if blank:
        raise DeviceError(
            "3D picture looks blank (flat colour) in: %s. Frame times "
            "are meaningless: %s" % (", ".join(blank), directory))


def _validate_hitch_switches(results: List[dict], metadata: dict,
                             hitch: HitchOptions, directory: Path) -> None:
    """The run really used the requested hitch_gameplay switches."""
    meta = metadata.get("hitch")
    if not isinstance(meta, dict) or "traffic_paused" not in meta:
        raise DeviceError(
            "the APK reports no hitch switches; rebuild it: %s" % directory)

    def require(ok: bool, what: str) -> None:
        if not ok:
            raise DeviceError("hitch_gameplay %s: %s" % (what, directory))

    require(metadata.get("frame_guard") == "on", "did not run frame guard on")
    require(bool(meta.get("no_probes")) == hitch.hitch_no_probes,
            "ran the wrong recorder (probe-free or not)")
    require(bool(meta.get("traffic_paused")) == hitch.hitch_traffic_off,
            "traffic pause mismatch")
    require(abs(float(meta.get("viewport_scale") or 0)
                - hitch.hitch_viewport_scale) <= 0.001,
            "did not run viewport scale %s" % hitch.hitch_viewport_scale)
    if hitch.hitch_walk_limit != "":
        require(meta.get("walk_limit") == int(hitch.hitch_walk_limit),
                "did not run walk limit %s" % hitch.hitch_walk_limit)
    if hitch.hitch_threshold > 0:
        require(abs(float(meta.get("threshold_ms") or 0)
                    - hitch.hitch_threshold) <= 0.001,
                "used threshold %s" % meta.get("threshold_ms"))
    if not hitch.hitch_traffic_off:
        require(all((r.get("car_distance_world") or 0) > 0
                    and (r.get("train_distance_world") or 0) > 0
                    for r in results), "did not move the vehicles")
    if hitch.hitch_shadows == "off":
        require(all(r.get("shadows") is False for r in results),
                "shadows were not off")
    if hitch.hitch_shadows == "on":
        require(any(r.get("mode") == "cab" and r.get("shadows") is True
                    for r in results), "shadows were not on in the cab view")


def _wait_for_view3d(session: DeviceSession, log: AppLog, pid: str,
                     fixture: str, setting: str,
                     profile_timeout: int) -> None:
    deadline = session.monotonic() + profile_timeout
    seen = 0
    done = re.compile(r"VIEW3D_DONE %s %s\s*$" % (fixture, setting))
    while True:
        lines = log.poll(pid)
        bench = [l for l in lines if "BENCH_3D {" in l]
        for line in bench[seen:]:
            print(line)
        seen = len(bench)
        if any("VIEW3D_FAILED" in l for l in lines):
            raise DeviceError("3D measurement failed")
        if any(done.search(l) for l in lines):
            return
        if session.monotonic() >= deadline:
            raise DeviceError(
                "3D measurement timed out after %d s (%d cases captured)"
                % (profile_timeout, seen))
        if pid not in app_pids(session.client):
            raise DeviceError("3D application exited during %s" % setting)
        session.sleep(2)


def collect_view3d_entry(log: AppLog) -> dict:
    """The results.json entry of experiment-3d-android.ps1 from the log."""
    results = log.payloads("BENCH_3D")
    memory = log.payloads("BENCH_3D_MEM")
    for marker, target, value in (
            ("BENCH_FIELD", "field", None),
            ("BENCH_3D_WORST", "worst_frame", "frame"),
            ("BENCH_3D_STEADY", "steady", "steady"),
            ("BENCH_3D_MEM", "memory", None)):
        by_mode = {entry.get("mode"): entry for entry in log.payloads(marker)}
        for result in results:
            extra = by_mode.get(result.get("mode"))
            if extra is not None:
                result[target] = extra.get(value) if value else extra
    metadata: dict = {}
    # The long fields (also "hitch") travel on a line of their own.
    for marker in ("VIEW3D_META", "VIEW3D_META_TEXT"):
        found = log.payloads(marker)
        if not found:
            raise DeviceError("incomplete 3D result: no %s line" % marker)
        metadata.update(found[-1])
    activity = log.payloads("BENCH_3D_ACTIVITY")
    counters = {entry.get("mode"): entry.get("counters")
                for entry in log.payloads("BENCH_3D_ACTIVITY_COUNTERS")}
    for entry in activity:
        if entry.get("mode") in counters:
            entry["counters"] = counters[entry["mode"]]
    return {
        "metadata": metadata,
        "results": results,
        "windows": log.payloads("BENCH_3D_WINDOW"),
        "hitches": log.payloads("BENCH_HITCH"),
        "cpu": log.payloads("BENCH_3D_CPU"),
        "people": log.payloads("BENCH_3D_PEOPLE"),
        "prep": log.payloads("BENCH_3D_PREP"),
        "memory": memory,
        "mesh": log.payloads("BENCH_3D_MESH"),
        "draws_2d": log.payloads("BENCH_2D_DRAWS"),
        "queues_2d": log.payloads("BENCH_2D_QUEUES"),
        "switch_diag": log.payloads("BENCH_3D_SWITCH"),
        "activity": activity,
        "character_variant": "D",
    }


def _run_view3d_profile(session: DeviceSession, *, directory: Path,
                        fixture: str, setting: str, hitch: HitchOptions,
                        timeout_seconds: Optional[int]) -> dict:
    client = session.client
    _stop_old_app(session)
    client.shell("mkdir", "-p", REMOTE_FILES)
    if setting in HITCH_PROFILES:
        _clear_hitch_files(client)
    request = build_benchmark_request(
        fixture=fixture, action=setting, request_id=secrets.token_hex(16),
        hitch=hitch)
    _write_benchmark_request(session, directory, request)
    log = AppLog(session, directory / ("%s.log" % setting))
    try:
        pid = _start_view3d(session, log, request["id"])
        _wait_for_view3d(
            session, log, pid, fixture, setting,
            timeout_seconds if timeout_seconds is not None else
            VIEW3D_PROFILE_TIMEOUTS.get(setting, VIEW3D_DEFAULT_TIMEOUT))
    except DeviceLockLost:
        raise
    except DeviceError as exc:
        _save_failure_diagnostics(session, directory)
        raise DeviceError("%s. Logs: %s" % (exc, directory))
    hitch_files = _pull_hitch_files(client, directory, setting) \
        if setting in HITCH_PROFILES else []
    entry = collect_view3d_entry(log)
    entry["request"] = request  # what was really asked for
    entry["hitch_files"] = hitch_files
    validate_view3d_results(
        setting=setting, fixture=fixture, results=entry["results"],
        metadata=entry["metadata"], hitch=hitch, directory=directory)
    if setting in HITCH_PROFILES:
        validate_hitch_files(setting, hitch_files,
                             [r["mode"] for r in entry["results"]], directory)
    if any(item.get("ok") is False for item in entry["activity"]):
        raise DeviceError("scenario activity did not happen in %s: %s"
                          % (setting, directory))
    return entry


def _reuse_decision(identity: dict, evidence: InstalledEvidence) -> dict:
    return get_apk_reuse_decision(
        supplied_sha256=identity.get("Sha256") or "",
        supplied_version_code=identity.get("VersionCode") or "",
        supplied_version_name=identity.get("VersionName") or "",
        installed_paths=evidence.paths,
        installed_sha256=evidence.sha256,
        hash_source=evidence.hash_source,
        installed_version_code=evidence.installed_version_code,
        installed_version_name=evidence.installed_version_name,
        pm_path_failed=not evidence.pm_path_ok,
        pm_path_error=evidence.pm_path_error,
        hash_error=evidence.hash_error)


def _prepare_installed_apk(session: DeviceSession, apk: Path, identity: dict,
                           reuse_installed: bool,
                           tool_runner: Optional[ToolRunner]) -> dict:
    """Install or reuse; returns the ``Reuse`` record of the provenance."""
    before = after = None
    reason, action = "not-requested", "installed"
    if reuse_installed:
        before = get_installed_evidence(session.client, BENCHMARK_PACKAGE,
                                        session.temp_root)
        decision = _reuse_decision(identity, before)
        print(decision["Message"])
        if decision["Action"] == "Fail":
            raise DeviceError(
                "installed APK identity could not be verified for "
                "--reuse-installed: %s" % decision["Message"])
        reason = decision["Reason"]
        action = "reused" if decision["Action"] == "Reuse" \
            else "installed-correct-apk"
    if action != "reused":
        after = install_benchmark_apk(session, apk, identity, tool_runner,
                                      evidence=before)
    if not reuse_installed:
        after = None  # the PowerShell record leaves these fields empty
    return {
        "Requested": reuse_installed,
        "Decision": reason,
        "Action": action,
        "HashSource": ((after or before).hash_source or None)
        if before else None,
        "InstalledSha256Before": (before.sha256 or None) if before else None,
        "InstalledSha256AfterInstall": after.sha256 if after else None,
        "InstalledVersionCodeBefore":
            (before.installed_version_code or None) if before else None,
        "VerifiedAfterInstall": True if reuse_installed else None,
    }


def _assert_project_not_busy(root: Path, platform_name: str, backend,
                             which) -> None:
    """Port of Assert-ProjectNotBusy over the Stage B conflict scan."""
    if backend is None:
        backend = runner.make_default_backend(platform_name, which)
    scan = runner.get_conflict_scan(root, platform_name, backend, None,
                                    os.getpid())
    if not scan.verified:
        print("Warning: Preflight process scan unavailable: %s"
              % scan.reason)
        return
    if scan.conflicts:
        listed = ", ".join(
            "PID %s %s" % (getattr(c, "pid", "?"),
                           getattr(c, "name", "?"))
            for c in scan.conflicts)
        raise DeviceError(
            "Refusing measurement: other Godot/test/tool process(es) "
            "reference this worktree (%s). Wait for them to finish."
            % listed)


# --- benchmark command -------------------------------------------------------

def run_benchmark(*, root, kind: str, device: str,
                  keep_installed: bool = False,
                  apk: Optional[str] = None,
                  reuse_installed: bool = False,
                  timeout_seconds: Optional[int] = None,
                  timeout_scale=None,
                  expected_cases: Optional[int] = None,
                  signing: str = "debug",
                  rendering_method: str = "",
                  picture_factor: float = 0.0,
                  profiles: Sequence[str] = ("gameplay",),
                  fixture: str = "demo",
                  hitch: Optional[HitchOptions] = None,
                  server: Optional[str] = None,
                  godot_override=None, jdk_override=None,
                  sdk_override=None, environ=None, platform_name=None,
                  which=None, user_reader=None, version_runner=None,
                  adb_override=None, lock_backend: str = "auto",
                  lock_temp_root: Optional[Path] = None,
                  retry_delay: float = 0.7,
                  sleep: Callable[[float], None] = time.sleep,
                  monotonic: Callable[[], float] = time.monotonic,
                  backend=None, git_runner=None, fetcher=None,
                  tool_runner: Optional[ToolRunner] = None,
                  server_checker=None) -> int:
    """`benchmark --device ID --kind performance|view3d` (lock held inside).

    ``timeout_scale`` (else VLACKY_TIMEOUT_SCALE, else 1) scales only
    the host-side APK build guard when the APK is built here; every
    limit measured on the phone stays absolute.
    """
    environ = os.environ if environ is None else environ
    # Every device-side child gets the scrubbed environment. The D1 build
    # receives the raw one, because it extracts the signing inputs itself.
    scrubbed = runner.scrubbed_environ(environ)
    platform_name = sys.platform if platform_name is None else platform_name
    which = vlacky.make_which(scrubbed) if which is None else which
    root = Path(root)
    hitch = hitch or HitchOptions()
    fixture = (fixture or "").lower()
    profiles = tuple(str(p).lower() for p in profiles)

    def validate() -> None:
        if not keep_installed:
            raise DeviceUsageError(
                "--keep-installed is required (Family Link policy): the "
                "benchmark package stays installed and is never "
                "uninstalled by this command")
        check_server_option(server, scrubbed, platform_name)
        if kind not in ("performance", "view3d"):
            raise DeviceUsageError(
                "unknown --kind %r (known: performance, view3d)" % (kind,))
        if rendering_method and rendering_method not in \
                android_mod.RENDERING_METHODS:
            raise DeviceUsageError(
                "unknown --rendering-method %r (known: %s)"
                % (rendering_method,
                   ", ".join(android_mod.RENDERING_METHODS)))
        if not 0 <= picture_factor <= 4:
            raise DeviceUsageError("--picture-factor must be between 0 and 4")
        if kind == "view3d":
            if expected_cases is not None:
                raise DeviceUsageError(
                    "--expected-cases applies only to --kind performance")
            validate_view3d(
                profiles=profiles, fixture=fixture, hitch=hitch,
                reuse_installed=reuse_installed, apk_provided=bool(apk),
                timeout_seconds=timeout_seconds)
            return
        if reuse_installed:
            raise DeviceUsageError(
                "--reuse-installed is only supported for --kind view3d")
        if profiles != ("gameplay",):
            raise DeviceUsageError("--profile applies only to --kind view3d")
        if fixture != "demo":
            raise DeviceUsageError("--fixture applies only to --kind view3d")
        if hitch != HitchOptions():
            raise DeviceUsageError(
                "the hitch and measure options apply only to --kind view3d")
        if timeout_seconds is not None and not 30 <= timeout_seconds <= 300:
            raise DeviceUsageError(
                "--timeout-seconds for performance must be between "
                "30 and 300")
        if expected_cases is not None and not 1 <= expected_cases <= 100:
            raise DeviceUsageError(
                "--expected-cases must be between 1 and 100")

    def body() -> int:
        try:
            scale = vlacky.resolve_timeout_scale(timeout_scale, environ)
        except ValueError as exc:
            raise DeviceUsageError(str(exc))
        validate()
        git = git_runner or runner.make_default_git_runner(
            root, which, env=scrubbed)
        started_at = datetime.now(timezone.utc)
        source_start = runner.get_source_provenance(root, git)
        _assert_project_not_busy(root, platform_name, backend, which)
        performance = kind == "performance"
        variant = "performance-probe" if performance else "view3d-probe"
        directory = _new_run_dir(
            android_mod.temp_root(scrubbed),
            "vlacky-tablet-probe-" if performance else "vlacky-tablet-3d-")
        print("Benchmark directory: %s" % directory)
        if not apk:
            built = directory / ("performance.apk" if performance
                                 else "view3d.apk")
            build_code = android_mod.run_android_build(
                root, variant=variant, signing=signing,
                rendering_method=rendering_method,
                picture_factor=picture_factor, output=str(built),
                godot_override=godot_override, jdk_override=jdk_override,
                sdk_override=sdk_override, environ=environ,
                timeout_scale=scale,
                platform_name=platform_name, which=which,
                user_reader=user_reader, version_runner=version_runner,
                backend=backend, git_runner=git, fetcher=fetcher,
                announce=False)
            if build_code != 0:
                return build_code
        tools = _resolve_tools_for_device(
            godot_override=godot_override, jdk_override=jdk_override,
            sdk_override=sdk_override, environ=scrubbed,
            platform_name=platform_name, which=which,
            user_reader=user_reader, version_runner=version_runner,
            adb_override=adb_override, timeout_scale=scale)
        if apk:
            apk_path, identity = snapshot_benchmark_apk(
                apk, directory, tools, platform_name, tool_runner)
            build_type = android_mod.apk_build_type(apk_path)
            if build_type != "release":
                raise DeviceError(
                    "refusing to benchmark an APK without positive "
                    "release-engine evidence (detected build type: "
                    "%s; %s): debug-template timings are not "
                    "comparable. Build the probe variant; it exports "
                    "the release template whatever key signs it."
                    % (build_type, apk_path))
        else:
            apk_path = built
            identity = load_benchmark_apk(apk_path, tools, platform_name,
                                          tool_runner)
            build_type = android_mod.export_build_type(variant, signing)
        configuration = {
            "Script": "tools/vlacky.py benchmark", "Kind": kind,
            "ApkProvided": bool(apk), "Signing": signing,
            "BuildType": build_type,
        }

        def measure(session: DeviceSession) -> int:
            profile_entries: List[dict] = []
            record = dict(identity)
            if performance:
                install_benchmark_apk(session, apk_path, identity,
                                      tool_runner)
                limit = 180 if timeout_seconds is None else timeout_seconds
                entries, profile_entries = _measure_performance(
                    session, directory, limit, expected_cases)
                configuration.update(ExpectedCases=len(entries),
                                     TimeoutSeconds=limit)
            else:
                record["Reuse"] = _prepare_installed_apk(
                    session, apk_path, identity, reuse_installed,
                    tool_runner)
                entries = [_run_view3d_profile(
                    session, directory=directory, fixture=fixture,
                    setting=setting, hitch=hitch,
                    timeout_seconds=timeout_seconds) for setting in profiles]
                configuration.update(
                    Fixture=fixture, Profiles=list(profiles),
                    FrameGuard="on", RenderingMethod=rendering_method,
                    PictureFactor=picture_factor,
                    ReuseInstalled=reuse_installed,
                    TimeoutSeconds=timeout_seconds,
                    MeasureSeconds=hitch.measure_seconds,
                    HitchThreshold=hitch.hitch_threshold,
                    HitchViews=hitch.hitch_views,
                    HitchNoProbes=hitch.hitch_no_probes,
                    HitchShadows=hitch.hitch_shadows,
                    HitchWalkLimit=hitch.hitch_walk_limit,
                    HitchTrafficOff=hitch.hitch_traffic_off,
                    HitchViewportScale=hitch.hitch_viewport_scale)
            device_params = get_device_parameters(session.client)
            if not performance:
                for key, name in (("Gpu", "device"), ("Renderer", "renderer"),
                                  ("GodotOs", "os"), ("GodotModel", "model"),
                                  ("Viewport", "viewport")):
                    if entries[0]["metadata"].get(name) is not None:
                        device_params[key] = entries[0]["metadata"][name]
            provenance = build_benchmark_provenance(
                kind="android-performance-probe" if performance
                else "android-3d",
                source_start=source_start,
                source_effective=runner.get_source_provenance_after_run(
                    source_start, root, git),
                started_at=started_at,
                finished_at=datetime.now(timezone.utc),
                godot_version_text=tools.godot_version_text,
                configuration=configuration, device=device_params,
                apk_identity=record)
            add_provenance(entries, provenance)
            add_provenance(profile_entries, provenance)
            session.assert_ours()  # nothing is published after a lost lock
            _write_json(directory / "results.json", entries)
            if performance:
                _write_json(directory / "profile.json", profile_entries)
            print("Provenance: %s%s" % (
                provenance["Status"], (" (%s)" % provenance["Reason"])
                if provenance["Reason"] else ""))
            print("Results and logs: %s" % directory)
            print("Reusable APK: %s" % apk_path)
            print("The benchmark remains installed; the normal game is "
                  "untouched.")
            return EXIT_PASS

        return _run_locked(DeviceSession(
            device=device, server=server, tools=tools, environ=scrubbed,
            platform_name=platform_name, which=which,
            retry_delay=retry_delay, sleep=sleep, monotonic=monotonic,
            lock_backend=lock_backend, lock_temp_root=lock_temp_root,
            server_checker=server_checker), measure)

    return _run_command(body)
