#!/usr/bin/env python3
"""Shared Python Android device tooling (opt-in, standard library only).

Stage D2 ports the device side of the PowerShell Android tooling:
the per-device ADB lock, SDK-adb-only device commands, benchmark
install with a signing-certificate guard, and the performance-probe
and 3D benchmark runs. The PowerShell scripts stay the default and
stay byte-identical; sources of truth are ``tools/adb-lock-common.ps1``,
``tools/android-common.ps1`` (Invoke-AdbRetry, Get-AdbTarget,
Get-InstalledApkEvidence, Get-AndroidDeviceParameters,
Get-ApkReuseDecision), ``tools/performance_android.ps1``,
``tools/experiment-3d-android.ps1`` and ``tools/install-android.ps1``.

Commands (wired in ``tools/vlacky.py``):

    python tools/vlacky.py device --device ID [--adb-server HOST:PORT]
    python tools/vlacky.py install --device ID --apk APK
        [--adb-server HOST:PORT]
    python tools/vlacky.py benchmark --device ID --kind performance|view3d
        --keep-installed [--apk APK] [--reuse-installed]
        [--timeout-seconds S] [--expected-cases N] [--signing MODE]
        [--profile NAME ...] [--fixture NAME] [hitch options]

Device lock: one physical device can appear as a USB serial and as
``ip:port``; both names are locked (address and hardware serial, in
deterministic sorted order, all-or-nothing). The PowerShell scripts
lock only the address — that gap is documented, not mirrored. Windows
Python and WSL Python (through ``powershell.exe`` interop) both use
``tools/adb-lock-holder.ps1``, which dot-sources the unchanged
PowerShell lock code and is the recorded owner process; if the holder
dies mid-run the run fails instead of continuing unlocked. Native
Linux uses a local lock with the same record semantics (`fcntl` guard,
PID + start time). The lock is acquired before any other device
command; only ``adb devices`` and the single ``getprop ro.serialno``
read for an ``ip:port`` address may precede full ownership.

ADB rules: only the SDK adb from D1 tool resolution is used (never a
PATH adb), never ``kill-server``/``start-server``, never ``uninstall``,
never ``pm clear``, and benchmark commands never touch the game
package ``cz.vlacky.hra``. ``--device`` is required for every device
command. An optional ``--adb-server HOST:PORT`` is passed explicitly
with ``-H/-P`` and never inherited from ``ADB_SERVER_SOCKET`` or
``ANDROID_ADB_SERVER_*``; before it is used, its version is compared
with the client over the smart-socket ``host:version`` request without
starting or killing anything, because a mismatched client kills the
server and drops other people's wireless connections.

Exit codes: 0 = success, 1 = failure, 2 = usage error, 130 =
interrupted (the app is force-stopped first, while the lock is held).
A failed run never exits 0.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import secrets
import shutil
import socket
import subprocess
import sys
import threading
import time
import zipfile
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
LAUNCHER_COMPONENT = "com.godot.game.GodotAppLauncher"
# VLACKY_ADB_LOCK_TOKEN is deliberately not a Python-side concept
# (fix C): the Python lock code ignores it entirely and it is
# stripped from every child environment, holder included. There is
# no reentrant/token-inherited acquire.
HOLDER_SCRIPT_NAME = "adb-lock-holder.ps1"

_SERIAL_RE = re.compile(r"^[A-Za-z0-9_.:-]+$")
_DAEMON_LINE_RE = re.compile(
    r"^\* daemon (not running|started successfully)")
_RETRYABLE_RE = re.compile(
    r"daemon not running|failed to start daemon|device offline|"
    r"device .* not found|connection reset")
_DEVICE_ROW_RE = re.compile(r"^(\S+)\s+device$")
_DEVICE_L_ROW_RE = re.compile(r"^(\S+)\s+(\S+)(?:\s+(.*))?$")


def _parse_device_rows(lines: Sequence[str]) -> List[dict]:
    """Parse `adb devices -l` rows into serial/state/attrs dicts."""
    rows = []
    for line in lines:
        match = _DEVICE_L_ROW_RE.match(line.strip())
        if not match:
            continue
        attrs = {}
        for token in (match.group(3) or "").split():
            if ":" in token:
                key, value = token.split(":", 1)
                attrs[key] = value
        rows.append({"serial": match.group(1), "state": match.group(2),
                     "attrs": attrs})
    return rows


def _pid_alive_any(pid: int, platform_name: str) -> bool:
    if pid <= 0:
        return False
    if platform_name == "win32":
        try:
            proc = subprocess.run(
                ["tasklist", "/FI", "PID eq %d" % pid],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=15, env=runner.scrubbed_environ(os.environ))
            return str(pid).encode() in (proc.stdout or b"")
        except (OSError, subprocess.TimeoutExpired):
            return False
    return android_mod._pid_alive(pid)


def _lock_held_by_live_process(temp_root: Path, serial: str,
                               platform_name: str) -> bool:
    """True when a lock record for ``serial`` belongs to a live PID."""
    path = lock_path_for(temp_root, serial)
    record = _read_lock_record(path) if path.exists() else None
    if record is None:
        return False
    pid = record["pid"]
    if pid == os.getpid():
        return True
    if platform_name == "win32":
        return _pid_alive_any(pid, platform_name)
    return _owner_alive(pid, record["start_time"])


def _refuse_locked_alias(device: str, rows: Sequence[dict],
                         environ: Mapping[str, str], platform_name: str,
                         lock_temp_root: Optional[Path]) -> None:
    """Fix D2-9: refuse when another transport of the same physical
    device (same product+model+device in `devices -l`) is locked."""
    ours = next((r for r in rows if r["serial"] == device), None)
    if ours is None:
        return
    triple = tuple(ours["attrs"].get(k) for k in
                   ("product", "model", "device"))
    if not all(triple):
        return
    root = Path(lock_temp_root) if lock_temp_root else \
        android_mod.temp_root(environ)
    for row in rows:
        if row["serial"] == device or row["state"] != "device":
            continue
        other = tuple(row["attrs"].get(k) for k in
                      ("product", "model", "device"))
        if other != triple:
            continue
        if _lock_held_by_live_process(root, row["serial"], platform_name):
            raise DeviceError(
                "device '%s' also appears as '%s' (same "
                "product/model/device) and that transport is locked "
                "for measurement by another process; refusing to "
                "lock only one name of the same physical device"
                % (device, row["serial"]))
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
# One lock protocol, three hosts: the PowerShell holder process (Windows
# Python and WSL Python through interop) and a native local lock with the
# same record semantics on native Linux. Record keys match
# tools/adb-lock-common.ps1 exactly: serial, pid, start_time, token,
# created_at. Start times are ISO-8601 UTC with 7 fractional digits ('o').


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
    return now.strftime("%Y-%m-%dT%H:%M:%S.") + ("%07d" % (now.microsecond * 10)) + "Z"


def _parse_iso(text: str) -> Optional[datetime]:
    # PowerShell writes 7 fractional digits (.NET ticks); strptime
    # %f accepts at most 6, so normalize the fraction first. (This
    # was the root cause of the native-lock Linux failure: the
    # owner's own start time never parsed, so every live lock
    # looked stale.)
    match = re.match(r"^(.*T\d\d:\d\d:\d\d)\.(\d+)Z$", text or "")
    if match:
        fraction = (match.group(2) + "000000")[:6]
        text = "%s.%sZ" % (match.group(1), fraction)
    try:
        return datetime.strptime(text, "%Y-%m-%dT%H:%M:%S.%fZ").replace(
            tzinfo=timezone.utc)
    except (ValueError, TypeError):
        return None


def _read_lock_record(path: Path) -> Optional[dict]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict):
        return None
    try:
        return {
            "serial": str(data.get("serial") or ""),
            "pid": int(data.get("pid") or 0),
            "start_time": str(data.get("start_time") or ""),
            "token": str(data.get("token") or ""),
            "created_at": str(data.get("created_at") or ""),
        }
    except (TypeError, ValueError):
        return None


def _proc_start_ticks(pid: int) -> Optional[int]:
    try:
        text = Path("/proc/%d/stat" % pid).read_text(
            encoding="utf-8", errors="replace")
        return runner.parse_proc_stat(text).starttime
    except (OSError, ValueError, IndexError):
        return None


def _proc_btime() -> int:
    try:
        for line in Path("/proc/stat").read_text(
                encoding="utf-8", errors="replace").splitlines():
            if line.startswith("btime "):
                return int(line.split()[1])
    except (OSError, ValueError, IndexError):
        pass
    return 0


def _ticks_to_iso(ticks: int) -> str:
    try:
        hz = os.sysconf("SC_CLK_TCK")
    except (ValueError, OSError, AttributeError):
        hz = 100
    moment = datetime.fromtimestamp(
        _proc_btime() + ticks / float(hz), tz=timezone.utc)
    return moment.strftime("%Y-%m-%dT%H:%M:%S.") + \
        ("%07d" % (moment.microsecond * 10)) + "Z"


def _owner_alive(pid: int, start_time: str) -> bool:
    """PID + start-time liveness (the PowerShell rule, ±0.05 s)."""
    if pid <= 0 or not start_time:
        return False
    expected = _parse_iso(start_time)
    if expected is None:
        return False
    ticks = _proc_start_ticks(pid)
    if ticks is None:
        return False
    actual = _parse_iso(_ticks_to_iso(ticks))
    if actual is None:
        return False
    return abs((actual - expected).total_seconds()) <= 0.05


@dataclass
class LockRecord:
    serial: str
    path: Path
    pid: int
    start_time: str
    token: str
    reclaimed: Optional[str] = None


class DeviceLock:
    """Base: one held lock set. assert_alive() gates every adb call."""

    def __init__(self, serials: Sequence[str], temp_root: Path) -> None:
        self.serials = list(serials)
        self.temp_root = Path(temp_root)
        self.records: List[LockRecord] = []
        self._released = False
        # False when release could not be confirmed (fix D2-10):
        # the command must then exit non-zero.
        self.release_ok = True

    def assert_alive(self) -> None:
        raise NotImplementedError

    def release(self) -> None:
        raise NotImplementedError

    def __enter__(self) -> "DeviceLock":
        return self

    def __exit__(self, exc_type, exc, tb) -> bool:
        try:
            self.release()
        except Exception:
            pass
        return False


# Native Linux lock (same record semantics, fcntl guard).

class NativeDeviceLock(DeviceLock):
    def __init__(self, serials, temp_root, environ):
        super().__init__(serials, temp_root)
        self._environ = environ

    def _guard(self, path: Path, timeout: float = 15.0):
        import fcntl
        guard_path = Path(str(path) + ".guard")
        guard_path.parent.mkdir(parents=True, exist_ok=True)
        handle = open(guard_path, "a+")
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

    def _acquire_one(self, serial: str) -> LockRecord:
        path = lock_path_for(self.temp_root, serial)
        path.parent.mkdir(parents=True, exist_ok=True)
        pid = os.getpid()
        ticks = _proc_start_ticks(pid)
        if ticks is None:
            raise DeviceLockError(
                "cannot read start time of lock owner PID %d" % pid)
        start_time = _ticks_to_iso(ticks)
        token = secrets.token_hex(16)
        guard = self._guard(path)
        try:
            reclaimed: Optional[str] = None
            if path.exists():
                existing = _read_lock_record(path)
                # No reentrancy (fix C): a live owner, including this
                # very process, always refuses a second acquire.
                if existing is not None and existing["pid"] > 0 and \
                        (existing["pid"] == pid or
                         _owner_alive(existing["pid"],
                                      existing["start_time"])):
                    raise DeviceLockError(
                        "Device '%s' is locked for measurement by "
                        "another process (PID %d started %s; lock %s). "
                        "Wait for it to finish or choose another device."
                        % (serial, existing["pid"],
                           existing["start_time"], path))
                reclaimed = "unreadable lock file" if existing is None \
                    else ("stale lock (PID %d started %s is not alive "
                          "with that start time)"
                          % (existing["pid"], existing["start_time"]))
                try:
                    path.unlink()
                except OSError as exc:
                    raise DeviceLockError(
                        "cannot reclaim stale ADB lock %s: %s" % (path, exc))
            record = {
                "serial": serial, "pid": pid, "start_time": start_time,
                "token": token, "created_at": _iso_now()}
            tmp = path.with_name("%s.%s.tmp" % (path.name, token))
            tmp.write_text(json.dumps(record, separators=(",", ":")),
                           encoding="utf-8")
            try:
                os.link(tmp, path)  # CreateNew semantics, never clobber
            except FileExistsError:
                raise DeviceLockError(
                    "cannot publish ADB lock %s: it appeared concurrently"
                    % path)
            finally:
                try:
                    tmp.unlink()
                except OSError:
                    pass
            return LockRecord(serial=serial, path=path, pid=pid,
                              start_time=start_time, token=token,
                              reclaimed=reclaimed)
        finally:
            try:
                guard.close()
            except OSError:
                pass

    def assert_alive(self) -> None:
        if self._released:
            raise DeviceLockLost("device lock already released")
        for record in self.records:
            current = _read_lock_record(record.path)
            if current is None or current["token"] != record.token or \
                    not _owner_alive(current["pid"],
                                     current["start_time"]):
                raise DeviceLockLost(
                    "ADB lock for '%s' is no longer held (record changed "
                    "or owner died); refusing to continue unlocked"
                    % record.serial)

    def release(self) -> None:
        if self._released:
            return
        self._released = True
        for record in reversed(self.records):
            try:
                guard = self._guard(record.path, timeout=5.0)
            except Exception:
                self.release_ok = False
                continue
            try:
                current = _read_lock_record(record.path)
                if current is not None and \
                        current["token"] != record.token:
                    # The record is no longer ours: the lock was
                    # lost during the run (fix D2-10).
                    self.release_ok = False
                elif current is None or current["token"] == record.token:
                    try:
                        record.path.unlink()
                    except OSError:
                        self.release_ok = False
            finally:
                try:
                    guard.close()
                except OSError:
                    pass


# PowerShell holder lock (Windows Python and WSL Python).

def _local_lock_path(path) -> Optional[Path]:
    """Local filesystem view of a lock record path.

    Holder records carry Windows paths; from WSL a drive-letter
    path maps to /mnt/<drive>/... UNC paths cannot be checked
    locally (None: process liveness still applies).
    """
    text = str(path)
    if os.name == "posix":
        match = re.match(r"^([A-Za-z]):[\\/]+(.*)$", text)
        if match:
            rest = match.group(2).replace("\\", "/")
            return Path("/mnt/%s/%s" % (match.group(1).lower(), rest))
        if text.startswith("\\\\"):
            return None
    return Path(text)


class HolderDeviceLock(DeviceLock):
    def __init__(self, serials, temp_root, proc, records):
        super().__init__(serials, temp_root)
        self._proc = proc
        self.records = records

    @property
    def holder_pid(self) -> int:
        return int(getattr(self._proc, "pid", 0) or 0)

    def assert_alive(self) -> None:
        if self._released:
            raise DeviceLockLost("device lock already released")
        if self._proc.poll() is not None:
            raise DeviceLockLost(
                "ADB lock holder process (PID %d) exited during the run; "
                "refusing to continue unlocked" % self.holder_pid)
        # Fix D2-10: the on-disk record must still carry our token.
        for record in self.records:
            path = _local_lock_path(record.path)
            if path is None:
                continue
            current = _read_lock_record(path) if path.exists() else None
            if current is None or current["token"] != record.token:
                raise DeviceLockLost(
                    "ADB lock record for '%s' changed or vanished "
                    "(%s); refusing to continue unlocked"
                    % (record.serial, path))

    def release(self) -> None:
        if self._released:
            return
        self._released = True
        try:
            if self._proc.stdin is not None:
                try:
                    self._proc.stdin.close()
                except (BrokenPipeError, OSError):
                    pass
            try:
                self._proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                self._proc.terminate()
                try:
                    self._proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    self._proc.kill()
                    try:
                        self._proc.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        self.release_ok = False
            if self._proc.poll() is None:
                self.release_ok = False
        except Exception:
            self.release_ok = False
        for stream in (self._proc.stdout, self._proc.stderr):
            try:
                if stream is not None:
                    stream.close()
            except Exception:
                pass


def is_wsl(environ: Mapping[str, str], platform_name: str) -> bool:
    if not platform_name.startswith("linux"):
        return False
    if environ.get("WSL_DISTRO_NAME") or environ.get("WSL_INTEROP"):
        return True
    for path in ("/proc/sys/kernel/osrelease", "/proc/version"):
        try:
            text = Path(path).read_text(encoding="utf-8",
                                        errors="replace").lower()
        except OSError:
            continue
        if "microsoft" in text:
            return True
    return False


def _default_wslpath_runner(script: Path, which, environ) -> str:
    wslpath = which("wslpath") or which("wslpath.exe")
    if not wslpath:
        raise DeviceLockError(
            "WSL interop unavailable: 'wslpath' not found, so the "
            "PowerShell lock holder cannot be addressed from WSL2; "
            "refusing device commands")
    try:
        proc = subprocess.run([wslpath, "-w", str(script)],
                              stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, timeout=15,
                              env=dict(environ))
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise DeviceLockError(
            "WSL interop unavailable: wslpath failed (%s); refusing "
            "device commands" % exc)
    win_path = proc.stdout.decode("utf-8", errors="replace").strip()
    if proc.returncode != 0 or not win_path:
        raise DeviceLockError(
            "WSL interop unavailable: wslpath -w %s failed; refusing "
            "device commands" % script)
    return win_path


def _launch_holder(serials, *, temp_root, platform_name, environ, which,
                   holder_script, powershell_cmd, wslpath_runner,
                   popen_factory, startup_timeout: float = 30.0) -> HolderDeviceLock:
    script = Path(holder_script)
    if powershell_cmd:
        prefix = list(powershell_cmd)
    elif platform_name == "win32":
        exe = which("powershell") or which("pwsh")
        if not exe:
            raise DeviceLockError(
                "PowerShell not found: the Windows Python device "
                "commands need powershell.exe (or pwsh) for the ADB "
                "lock holder (tools/adb-lock-holder.ps1)")
        prefix = [exe]
    else:  # WSL interop
        exe = which("powershell.exe") or which("powershell") \
            or which("pwsh.exe")
        if not exe:
            raise DeviceLockError(
                "WSL interop unavailable: powershell.exe not found; "
                "refusing device commands")
        prefix = [exe]
        script = Path(wslpath_runner(script, which, environ))
    argv = prefix + ["-NoProfile", "-NonInteractive",
                     "-ExecutionPolicy", "Bypass", "-File", str(script),
                     "-Serial", ",".join(serials)]
    if temp_root:
        argv += ["-TempRoot", str(temp_root)]
    try:
        proc = popen_factory(argv, stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE,
                             env=android_mod.sanitized_environ(environ))
    except OSError as exc:
        raise DeviceLockError(
            "cannot start the ADB lock holder (%s)" % exc)
    # Fix D2-15: bounded startup (30 s) with stderr drained into a
    # tail buffer, and teardown guaranteed from spawn on - including
    # a signal arriving between spawn and session creation, which
    # surfaces here as an exception and still tears the holder down.
    stderr_tail: List[str] = []

    def _drain_stderr() -> None:
        try:
            if proc.stderr is None:
                return
            for raw_line in proc.stderr:
                text = raw_line.decode("utf-8", errors="replace") \
                    if isinstance(raw_line, bytes) else str(raw_line)
                stderr_tail.append(text.rstrip())
                del stderr_tail[:-200]
        except (OSError, ValueError):
            pass

    def _teardown() -> None:
        try:
            if proc.stdin is not None:
                proc.stdin.close()
        except Exception:
            pass
        try:
            proc.wait(timeout=2)
        except Exception:
            try:
                proc.terminate()
            except Exception:
                pass
            try:
                proc.wait(timeout=2)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass
                try:
                    proc.wait(timeout=2)
                except Exception:
                    pass
        for stream in (proc.stdout, proc.stderr):
            try:
                if stream is not None:
                    stream.close()
            except Exception:
                pass

    drain = threading.Thread(target=_drain_stderr, daemon=True)
    drain.start()
    read_result: List[object] = []

    def _read_first_line() -> None:
        try:
            raw = proc.stdout.readline() if proc.stdout is not None else b""
            read_result.append(raw)
        except (OSError, ValueError) as exc:
            read_result.append(exc)

    try:
        reader = threading.Thread(target=_read_first_line, daemon=True)
        reader.start()
        reader.join(startup_timeout)
        if reader.is_alive():
            _teardown()
            raise DeviceLockError(
                "ADB lock holder did not answer within %g s; killed it"
                " (stderr tail: %s)"
                % (startup_timeout,
                   " | ".join(stderr_tail[-5:]) or "(empty)"))
        raw = read_result[0] if read_result else b""
        if isinstance(raw, BaseException):
            raw = b""
        line = raw.decode("utf-8", errors="replace").strip() \
            if isinstance(raw, bytes) else str(raw or "").strip()
        payload = None
        try:
            payload = json.loads(line) if line else None
        except ValueError:
            payload = None
        if not isinstance(payload, dict) or not payload.get("ok"):
            error = ""
            if isinstance(payload, dict):
                error = str(payload.get("error") or "")
            _teardown()
            raise DeviceLockError(
                "ADB lock holder refused the lock%s%s"
                % ((": " + error) if error else " (no JSON response)",
                   ("; stderr tail: " + " | ".join(stderr_tail[-5:]))
                   if stderr_tail else ""))
    except BaseException:
        # Teardown was already attempted on the refusal paths; this
        # covers signals/interruption between spawn and session.
        _teardown()
        raise
    records = []
    for entry in payload.get("locks") or []:
        records.append(LockRecord(
            serial=str(entry.get("serial") or ""),
            path=Path(str(entry.get("path") or "")),
            pid=int(entry.get("pid") or 0),
            start_time=str(entry.get("start_time") or ""),
            token=str(entry.get("token") or ""),
            reclaimed=entry.get("reclaimed")))
    return HolderDeviceLock(serials, temp_root or Path("."), proc, records)


def acquire_device_lock(serials: Sequence[str], *,
                        environ: Optional[Mapping[str, str]] = None,
                        platform_name: Optional[str] = None,
                        which: Optional[vlacky.WhichCommand] = None,
                        temp_root: Optional[Path] = None,
                        backend: str = "auto",
                        holder_script: Optional[Path] = None,
                        powershell_cmd: Optional[Sequence[str]] = None,
                        wslpath_runner=None,
                        popen_factory=subprocess.Popen,
                        holder_startup_timeout: float = 30.0) -> DeviceLock:
    """Lock every serial (deterministic sorted order, all-or-nothing).

    backend "auto": holder on Windows and on WSL (interop), native lock
    on native Linux. Explicit "holder"/"native" exists for tests.
    """
    environ = os.environ if environ is None else environ
    platform_name = sys.platform if platform_name is None else platform_name
    which = vlacky.make_which(environ) if which is None else which
    ordered = sorted({s for s in serials if s})
    if not ordered:
        raise DeviceUsageError("device lock requires at least one serial")
    for serial in ordered:
        if not _SERIAL_RE.match(serial):
            raise DeviceUsageError("invalid device identifier %r" % (serial,))
    use_holder = backend == "holder" or (
        backend == "auto" and (platform_name == "win32"
                               or is_wsl(environ, platform_name)))
    if use_holder:
        return _launch_holder(
            ordered, temp_root=temp_root, platform_name=platform_name,
            environ=environ, which=which,
            holder_script=holder_script or (SCRIPTS_DIR / HOLDER_SCRIPT_NAME),
            powershell_cmd=powershell_cmd,
            wslpath_runner=wslpath_runner or _default_wslpath_runner,
            popen_factory=popen_factory,
            startup_timeout=holder_startup_timeout)
    if backend == "holder":
        raise DeviceLockError("holder backend requested off Windows/WSL")
    if not platform_name.startswith("linux"):
        raise DeviceLockError(
            "device lock is supported on Windows, WSL2 and Linux only "
            "(got %r)" % platform_name)
    root = Path(temp_root) if temp_root else android_mod.temp_root(environ)
    lock = NativeDeviceLock(ordered, root, environ)
    try:
        for serial in ordered:
            lock.records.append(lock._acquire_one(serial))
        return lock
    except Exception:
        try:
            lock.release()
        except Exception:
            pass
        raise


# --- ADB client -------------------------------------------------------------

_STRIP_ENV_PREFIXES = ("ANDROID_ADB_SERVER",)


def stripped_adb_env(environ: Mapping[str, str]) -> dict:
    """Child env for adb: the one shared scrubber (server, signing
    and lock-token variables are never inherited)."""
    return runner.scrubbed_environ(environ)


def parse_adb_server(value: str) -> Tuple[str, int]:
    match = _SERVER_RE.match(value or "")
    if not match:
        raise DeviceUsageError(
            "invalid --adb-server %r (expected HOST:PORT)" % (value,))
    port = int(match.group(2))
    if not 1 <= port <= 65535:
        raise DeviceUsageError(
            "invalid --adb-server port %d (expected 1-65535)" % port)
    return match.group(1), port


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
    if GAME_PACKAGE in tokens and BENCHMARK_PACKAGE not in tokens:
        raise DeviceError(
            "refusing to touch the game package %s in a benchmark "
            "command" % GAME_PACKAGE)


_REMOTE_SAFE_RE = re.compile(r"^[A-Za-z0-9_@%+=:,./~+-]+$")
_REMOTE_APK_RE = re.compile(r"^/data/app/[A-Za-z0-9._~=+\-/]+/base\.apk$")
_HITCH_NAME_RE = re.compile(r"^hitch-[A-Za-z0-9][A-Za-z0-9._-]*\.json$")


def _quote_remote_arg(arg: str) -> str:
    """Quote one shell argument for the device-side shell (D2-14)."""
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
        # Re-probed before every reconnect retry (fix D2-7); raises
        # DeviceError on mismatch/unreadable, aborting the retry.
        self.server_probe = server_probe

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
            # Fix D2-14: adb joins shell arguments with spaces on
            # the device side; quote anything outside a safe
            # charset so one argument stays one argument.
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
        # Fix D2-10: verify the lock is still ours right after the
        # command (catches holder death during the command itself).
        self._check_lock()
        text = proc.stdout.decode("utf-8", errors="replace") \
            if proc.stdout else ""
        lines = [line for line in text.splitlines()]
        return AdbResult(proc.returncode, lines)

    def retry(self, arguments: Sequence[str], *,
              attempts: int = 3, timeout: float = 120) -> AdbResult:
        """Port of Invoke-AdbRetry (reconnect by address when wireless)."""
        _assert_allowed(arguments)
        result = AdbResult(None, [])
        reconnect = ""
        attempt = 1
        for attempt in range(1, attempts + 1):
            result = self.run_raw(arguments, timeout=timeout)
            result.attempts = attempt
            joined = " ".join(result.output)
            if result.code == 0 or attempt >= attempts or \
                    not _RETRYABLE_RE.search(joined):
                break
            self.sleep(self.retry_delay)
            if self.server_probe is not None:
                self.server_probe()
            if _WIRELESS_RE.search(self.device):
                reconnect_args = ["connect", self.device]
                answer = self.run_raw(reconnect_args, with_device=False,
                                      timeout=30)
                shown = reconnect_args
            elif self.device:
                reconnect_args = ["reconnect"]
                answer = self.run_raw(reconnect_args, timeout=30)
                shown = ["-s", self.device, "reconnect"]
            else:
                reconnect_args = ["reconnect"]
                answer = self.run_raw(reconnect_args, with_device=False,
                                      timeout=30)
                shown = reconnect_args
            reconnect = "adb %s (exit %s): %s" % (
                " ".join(shown), answer.code, " ".join(answer.output))
        result.attempts = attempt
        result.reconnect = reconnect
        return result

    def checked(self, arguments: Sequence[str], *, optional: bool = False,
                timeout: float = 120) -> List[str]:
        result = self.retry(arguments, timeout=timeout)
        if result.code != 0 and not optional:
            raise DeviceError(format_adb_failure(arguments, result))
        return filtered_lines(result.output)

    def shell(self, *arguments: str, optional: bool = False,
              timeout: float = 120) -> List[str]:
        return self.checked(["shell"] + list(arguments),
                            optional=optional, timeout=timeout)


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
    """Executable of the process listening on TCP ``port`` (Windows).

    netstat for the PID, then PowerShell Get-Process for the path.
    Returns None when either lookup fails (caller refuses).
    """
    env = stripped_adb_env(environ)
    try:
        proc = subprocess.run(["netstat", "-ano", "-p", "TCP"],
                              stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=15, env=env)
    except (OSError, subprocess.TimeoutExpired):
        return None
    pid = None
    needle = ":%d " % port
    for line in proc.stdout.decode("utf-8", errors="replace").splitlines():
        if needle in line and "LISTENING" in line:
            parts = line.split()
            if parts:
                try:
                    pid = int(parts[-1])
                except ValueError:
                    pid = None
    if not pid:
        return None
    if which is None:
        which = vlacky.make_which(environ)
    powershell = which("powershell") or which("pwsh")
    if not powershell:
        return None
    try:
        proc = subprocess.run(
            [powershell, "-NoProfile", "-NonInteractive", "-Command",
             "(Get-Process -Id %d -ErrorAction Stop).Path" % pid],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=15,
            env=env)
    except (OSError, subprocess.TimeoutExpired):
        return None
    path = proc.stdout.decode("utf-8", errors="replace").strip()
    return path or None


def check_adb_server(adb_path: str, server: str,
                     environ: Mapping[str, str],
                     connector=socket.create_connection,
                     platform_name: Optional[str] = None,
                     process_resolver=None,
                     which=None) -> Optional[str]:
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
    host, port = parse_adb_server(server)
    is_default_local = port == 5037 and host.lower() in (
        "127.0.0.1", "localhost", "::1")
    if platform_name == "win32" and is_default_local:
        resolver = process_resolver or (
            lambda p: _windows_listening_exe(p, environ, which))
        expected = str(Path(adb_path).resolve())
        actual = resolver(port)
        if actual:
            actual_resolved = str(Path(actual).resolve())
            if actual_resolved.lower() != expected.lower():
                raise DeviceError(
                    "the adb server on the default local endpoint "
                    "(%s) belongs to a different adb executable (%s "
                    "!= %s); refusing: a mismatched client kills the "
                    "server and drops other people's wireless "
                    "connections" % (server, actual_resolved, expected))
        else:
            # No process identified as listening: only acceptable
            # when nothing is listening at all (probed below). If
            # something answers, the version check decides - but a
            # listening socket we cannot attribute stays refused
            # when the probe below connects successfully.
            pass
    try:
        conn = connector((host, port), timeout=2)
    except ConnectionRefusedError:
        return None
    except OSError as exc:
        raise DeviceError(
            "cannot verify the adb server at %s:%d (%s); refusing to use "
            "it unverified" % (host, port, exc.strerror or exc))
    if platform_name == "win32" and is_default_local:
        resolver = process_resolver or (
            lambda p: _windows_listening_exe(p, environ, which))
        if not resolver(port):
            try:
                conn.close()
            except Exception:
                pass
            raise DeviceError(
                "cannot identify the process listening on the default "
                "adb endpoint (%s); refusing to use it unverified"
                % server)
    try:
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
        except Exception:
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
    """Probe the effective endpoint (explicit server or the default
    local 127.0.0.1:5037) before the first client call (fix D2-7)."""
    return check_adb_server(adb_path, server or "127.0.0.1:5037",
                            environ, **kwargs)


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
    pm_path_ok: bool = False
    pm_path_error: str = ""
    absent: bool = False
    paths: List[str] = field(default_factory=list)
    installed_version_code: str = ""
    installed_version_name: str = ""
    sha256: str = ""
    hash_source: str = ""
    hash_error: str = ""

    def to_dict(self) -> dict:
        return {
            "PmPathOk": self.pm_path_ok, "PmPathError": self.pm_path_error,
            "Absent": self.absent,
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
    if pm.code != 0:
        # Fix D2-11: `pm path` exits 1 for a missing package. Confirm
        # absence with a successful exact-match-free list; any other
        # failure stays inconclusive.
        listing = client.retry(
            ["shell", "pm", "list", "packages", package])
        if listing.code == 0:
            listed = {line.strip() for line in listing.output
                      if line.strip() == "package:" + package}
            if not listed:
                evidence.absent = True
                evidence.pm_path_error = (
                    "package %s is not installed (pm path failed and "
                    "pm list packages has no exact match)" % package)
                return evidence
        evidence.pm_path_error = format_adb_failure(
            ["shell", "pm", "path", package], pm)
        return evidence
    evidence.pm_path_ok = True
    evidence.paths = parse_pm_paths(pm.output)
    for path in evidence.paths:
        if not _REMOTE_APK_RE.match(path):
            # Fix D2-14: strict shape for device-reported APK paths.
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


# --- Session: resolve, server check, devices, lock --------------------------

@dataclass
class DeviceSession:
    tools: android_mod.AndroidTools
    client: AdbClient
    lock: DeviceLock
    serials: List[str]
    device: str
    server: Optional[str]
    platform_name: str = ""
    sleep: Callable[[float], None] = time.sleep
    monotonic: Callable[[], float] = time.monotonic
    release_failed: bool = False

    def close(self) -> bool:
        """Release the lock; True only when release was confirmed."""
        try:
            self.lock.release()
        except Exception:
            return False
        return bool(getattr(self.lock, "release_ok", True))

    def __enter__(self) -> "DeviceSession":
        return self

    def __exit__(self, exc_type, exc, tb) -> bool:
        self.release_failed = not self.close()
        return False


def _resolve_tools_for_device(*, godot_override, jdk_override, sdk_override,
                              environ, platform_name, which, user_reader,
                              version_runner, adb_override,
                              git_runner_unused=None):
    tools = android_mod.resolve_android_tools(
        godot_override, jdk_override, sdk_override, environ=environ,
        platform_name=platform_name, which=which, user_reader=user_reader,
        version_runner=version_runner)
    if adb_override:
        # Test-only injection point; the CLI never exposes an adb path.
        tools = android_mod.AndroidTools(
            godot=tools.godot, version=tools.version,
            godot_version_text=tools.godot_version_text, jdk=tools.jdk,
            sdk=tools.sdk, platform=tools.platform,
            build_tools=tools.build_tools, adb=Path(adb_override),
            templates=tools.templates)
    return tools


def open_device_session(*, device: str, server: Optional[str] = None,
                        godot_override=None, jdk_override=None,
                        sdk_override=None, environ=None, platform_name=None,
                        which=None, user_reader=None, version_runner=None,
                        adb_override=None, retry_delay: float = 0.7,
                        sleep: Callable[[float], None] = time.sleep,
                        monotonic: Callable[[], float] = time.monotonic,
                        lock_backend: str = "auto",
                        lock_temp_root: Optional[Path] = None,
                        holder_script: Optional[Path] = None,
                        server_checker=None) -> DeviceSession:
    """Resolve tools, verify the device, then lock — in brief order.

    Only ``adb devices`` and (for ``ip:port``) one ``getprop ro.serialno``
    read precede the lock; everything else happens under it.
    """
    environ = os.environ if environ is None else environ
    platform_name = sys.platform if platform_name is None else platform_name
    which = vlacky.make_which(environ) if which is None else which
    if not device or not _SERIAL_RE.match(device):
        raise DeviceUsageError(
            "invalid device identifier %r; pass --device <serial-or-ip:port>"
            % (device,))
    tools = _resolve_tools_for_device(
        godot_override=godot_override, jdk_override=jdk_override,
        sdk_override=sdk_override, environ=environ,
        platform_name=platform_name, which=which, user_reader=user_reader,
        version_runner=version_runner, adb_override=adb_override)
    if server:
        parse_adb_server(server)  # validate before anything else
    # Fix D2-7: probe the effective endpoint (explicit or default
    # local) before the first adb client call, and re-probe before
    # every reconnect retry.
    checker = server_checker or probe_adb_server
    checker(str(tools.adb), server, environ)
    client = AdbClient(
        str(tools.adb), device, server=server,
        environ=environ, retry_delay=retry_delay, sleep=sleep,
        server_probe=(lambda: checker(str(tools.adb), server, environ)))
    devices = client.run_raw(["devices", "-l"], with_device=False,
                             timeout=30)
    if devices.code != 0:
        raise DeviceError(
            "adb devices failed: %s" % " ".join(devices.output))
    rows = _parse_device_rows(filtered_lines(devices.output))
    present = {row["serial"] for row in rows if row["state"] == "device"}
    if device not in present:
        raise DeviceError(
            "Device '%s' is not an authorized online device. Unlock the "
            "tablet/phone and allow USB/wireless debugging, or pass a "
            "different --device." % device)
    # Fix D2-9: an alias transport of the same physical device
    # (identical product+model+device) that is locked by someone
    # else must refuse before we lock only our own transport name.
    _refuse_locked_alias(device, rows, environ, platform_name,
                         lock_temp_root)
    serials = [device]
    if _WIRELESS_RE.search(device) or device.startswith("adb-"):
        result = client.run_raw(["shell", "getprop", "ro.serialno"],
                                timeout=30)
        hardware = ""
        if result.code == 0 and filtered_lines(result.output):
            hardware = " ".join(filtered_lines(result.output)).strip() \
                .split()[0]
        if not hardware:
            # Fix D2-9: without the hardware serial we cannot lock
            # the physical device under both names; refuse.
            raise DeviceError(
                "cannot read ro.serialno for wireless device '%s'; "
                "refusing: the hardware serial cannot be locked "
                "alongside the transport address" % device)
        if hardware != device:
            serials.append(hardware)
    lock = acquire_device_lock(
        serials, environ=environ, platform_name=platform_name, which=which,
        temp_root=lock_temp_root, backend=lock_backend,
        holder_script=holder_script)
    client.lock = lock
    return DeviceSession(tools=tools, client=client, lock=lock,
                         serials=lock.serials, device=device, server=server,
                         platform_name=platform_name, sleep=sleep,
                         monotonic=monotonic)


# --- Certificate guard and benchmark install --------------------------------

def _pull_installed_base(client: AdbClient, remote_path: str,
                         temp_root: Path) -> Optional[Path]:
    _validate_remote_apk_path(remote_path)  # fix D2-14
    local = Path(temp_root) / ("vlacky-installed-apk-%s.apk"
                               % secrets.token_hex(16))
    result = client.retry(["pull", remote_path, str(local)], timeout=600)
    if result.code == 0 and local.is_file() and local.stat().st_size > 0:
        return local
    try:
        local.unlink()
    except OSError:
        pass
    return None


def check_certificate_compatible(client: AdbClient, apk: Path,
                                 tools: android_mod.AndroidTools,
                                 platform_name: str, temp_root: Path,
                                 tool_runner: Optional[ToolRunner] = None,
                                 evidence: Optional[InstalledEvidence] = None
                                 ) -> None:
    """Refuse (before any install) on cert mismatch or unverifiable cert.

    Only called while the lock is held. A package that is not installed
    needs no comparison. Nothing is ever uninstalled to work around a
    mismatch.
    """
    if evidence is None:
        evidence = get_installed_evidence(client, BENCHMARK_PACKAGE,
                                          temp_root)
    if not evidence.pm_path_ok:
        raise DeviceError(
            "cannot verify the installed benchmark package before "
            "installing (%s); refusing to install. Nothing was "
            "uninstalled." % evidence.pm_path_error)
    if not evidence.paths:
        return  # not installed: nothing to be incompatible with
    if len(evidence.paths) != 1:
        raise DeviceError(
            "installed benchmark package is split across %d APKs; "
            "refusing to install over it (nothing was uninstalled)"
            % len(evidence.paths))
    supplied = apksigner_cert_digests(Path(apk), tools, platform_name,
                                      tool_runner)
    if supplied is None:
        raise DeviceError(
            "cannot read the signing certificate of the supplied APK "
            "with apksigner; refusing to install unverified. Nothing was "
            "uninstalled.")
    pulled = _pull_installed_base(client, evidence.paths[0], temp_root)
    if pulled is None:
        raise DeviceError(
            "cannot pull the installed benchmark APK to verify its "
            "signing certificate; refusing to install unverified. "
            "Nothing was uninstalled.")
    try:
        installed = apksigner_cert_digests(pulled, tools, platform_name,
                                           tool_runner)
    finally:
        try:
            pulled.unlink()
        except OSError:
            pass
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


def install_benchmark_apk(client: AdbClient, apk: Path) -> None:
    result = client.retry(["install", "--no-incremental", "-r", str(apk)],
                          timeout=600)
    if result.code != 0:
        raise DeviceError(
            "installing the supplied benchmark APK failed; no removal "
            "or user-data clear was attempted: %s"
            % format_adb_failure(
                ["install", "--no-incremental", "-r", str(apk)], result))


def _verify_installed_matches(client: AdbClient, apk: Path,
                              identity: Optional[dict],
                              temp_root: Path) -> None:
    """After install, the installed SHA-256 must equal the copy's
    SHA-256 before anything is measured (fix D2-8)."""
    expected = ((identity or {}).get("Sha256") or "").lower() or \
        android_mod.file_digest(apk, "sha256").lower()
    evidence = get_installed_evidence(client, BENCHMARK_PACKAGE, temp_root)
    if not evidence.sha256:
        raise DeviceError(
            "cannot verify the installed APK hash after install "
            "(%s); refusing to measure"
            % (evidence.hash_error or "no installed hash"))
    if evidence.sha256.lower() != expected:
        raise DeviceError(
            "installed APK SHA-256 (%s) does not match the supplied "
            "copy (%s) after install; refusing to measure"
            % (evidence.sha256, expected))


def _load_supplied_benchmark_apk(apk: Path,
                                 tools: android_mod.AndroidTools,
                                 platform_name: str,
                                 tool_runner: Optional[ToolRunner] = None
                                 ) -> dict:
    apk = Path(apk)
    if not apk.is_file():
        raise DeviceUsageError("APK not found: %s" % apk)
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


# --- device / install commands ----------------------------------------------

def run_device(*, device: str, server: Optional[str] = None,
               godot_override=None, jdk_override=None, sdk_override=None,
               environ=None, platform_name=None, which=None,
               user_reader=None, version_runner=None, adb_override=None,
               lock_backend: str = "auto",
               lock_temp_root: Optional[Path] = None,
               retry_delay: float = 0.7, server_checker=None) -> int:
    """`device --device ID`: read-only identity + installed evidence."""
    environ = os.environ if environ is None else environ
    environ = runner.scrubbed_environ(environ)  # one scrubbed env (D1-3)
    platform_name = sys.platform if platform_name is None else platform_name
    restore_signals = runner._install_signal_handlers()
    try:
        with open_device_session(
                device=device, server=server,
                godot_override=godot_override, jdk_override=jdk_override,
                sdk_override=sdk_override, environ=environ,
                platform_name=platform_name, which=which,
                user_reader=user_reader, version_runner=version_runner,
                adb_override=adb_override, retry_delay=retry_delay,
                lock_backend=lock_backend, lock_temp_root=lock_temp_root,
                server_checker=server_checker,
                ) as session:
            params = get_device_parameters(session.client)
            evidence = get_installed_evidence(
                session.client, BENCHMARK_PACKAGE,
                android_mod.temp_root(environ))
            payload = {
                "Device": params,
                "RequestedDevice": device,
                "LockedSerials": session.serials,
                "AdbServer": server,
                "InstalledBenchmark": evidence.to_dict(),
            }
            session.lock.assert_alive()  # before publishing (D2-10)
            print(json.dumps(payload, ensure_ascii=False, indent=2))
        if getattr(session, "release_failed", False):
            print("Error: device lock release could not be confirmed",
                  file=sys.stderr)
            return 1
        return EXIT_PASS
    except (KeyboardInterrupt, runner._Interrupted):
        print("Interrupted.", file=sys.stderr)
        return EXIT_INTERRUPTED
    except android_mod.AndroidError as exc:
        print("Error: %s" % exc, file=sys.stderr)
        return exc.exit_code
    finally:
        restore_signals()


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
    environ = os.environ if environ is None else environ
    environ = runner.scrubbed_environ(environ)  # one scrubbed env (D1-3)
    platform_name = sys.platform if platform_name is None else platform_name
    restore_signals = runner._install_signal_handlers()
    try:
        tools = _resolve_tools_for_device(
            godot_override=godot_override, jdk_override=jdk_override,
            sdk_override=sdk_override, environ=environ,
            platform_name=platform_name, which=which,
            user_reader=user_reader, version_runner=version_runner,
            adb_override=adb_override)
        apk_path = Path(apk).expanduser().resolve()
        _load_supplied_benchmark_apk(apk_path, tools, platform_name,
                                    tool_runner)
        with open_device_session(
                device=device, server=server,
                godot_override=godot_override, jdk_override=jdk_override,
                sdk_override=sdk_override, environ=environ,
                platform_name=platform_name, which=which,
                user_reader=user_reader, version_runner=version_runner,
                adb_override=adb_override, retry_delay=retry_delay,
                lock_backend=lock_backend, lock_temp_root=lock_temp_root,
                server_checker=server_checker,
                ) as session:
            temp_root = android_mod.temp_root(environ)
            check_certificate_compatible(session.client, apk_path,
                                         session.tools, platform_name,
                                         temp_root, tool_runner)
            install_benchmark_apk(session.client, apk_path)
            session.lock.assert_alive()  # before publishing (D2-10)
            print("Installed benchmark APK in place (user data kept): %s"
                  % apk_path)
        if getattr(session, "release_failed", False):
            print("Error: device lock release could not be confirmed",
                  file=sys.stderr)
            return 1
        return EXIT_PASS
    except (KeyboardInterrupt, runner._Interrupted):
        print("Interrupted.", file=sys.stderr)
        return EXIT_INTERRUPTED
    except android_mod.AndroidError as exc:
        print("Error: %s" % exc, file=sys.stderr)
        return exc.exit_code
    finally:
        restore_signals()


# --- benchmark: shared helpers ----------------------------------------------

def _new_run_dir(temp_root: Path, prefix: str) -> Path:
    directory = temp_root / (prefix + secrets.token_hex(16))
    directory.mkdir(parents=True)
    android_mod._make_owner_only(directory)
    return directory


def _write_json(path: Path, value) -> None:
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n",
                    encoding="utf-8")


def _force_stop_if_locked(session: DeviceSession) -> None:
    try:
        session.lock.assert_alive()
    except DeviceLockLost:
        print("Warning: device lock is lost; not force-stopping the app "
              "(another owner may have the device now).", file=sys.stderr)
        return
    try:
        session.client.shell("am", "force-stop", BENCHMARK_PACKAGE,
                             optional=True)
    except Exception:
        pass


def _build_probe_apk(*, root, variant, signing, output, rendering_method,
                     picture_factor, tools_overrides, environ,
                     platform_name, which, user_reader, version_runner,
                     backend, git_runner, fetcher) -> int:
    return android_mod.run_android_build(
        root, variant=variant, signing=signing,
        rendering_method=rendering_method, picture_factor=picture_factor,
        output=str(output), godot_override=tools_overrides[0],
        jdk_override=tools_overrides[1], sdk_override=tools_overrides[2],
        environ=environ, platform_name=platform_name, which=which,
        user_reader=user_reader, version_runner=version_runner,
        backend=backend, git_runner=git_runner, fetcher=fetcher,
        announce=False)


def _pidof(client: AdbClient, package: str = BENCHMARK_PACKAGE) -> str:
    lines = client.shell("pidof", package, optional=True)
    for line in lines:
        if re.fullmatch(r"\d+", line.strip()):
            return line.strip()
    return ""


def _expected_performance_cases(root: Path) -> List[str]:
    """Case identities derived from tools/performance_scene.gd.

    The literal ``_measure("name", ...)`` calls plus the fixture
    loop (``fixture_<kind>_wide`` / ``fixture_<kind>_near`` for each
    kind in the ``for kind in [...]`` list of ``_measure_fixtures``).
    """
    scene = Path(root) / "tools" / "performance_scene.gd"
    try:
        text = scene.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return []
    cases: List[str] = []
    for name in re.findall(r'_measure\("([^"]+)"', text):
        if name not in cases:
            cases.append(name)
    # Insert fixture cases at the _measure_fixtures position: the
    # literal calls already include lake_transit after the loop, so
    # append fixture cases before it when present.
    kinds: List[str] = []
    fixtures_at = text.find("func _measure_fixtures")
    if fixtures_at >= 0:
        loop = re.search(r"for kind in \[([^\]]+)\]",
                         text[fixtures_at:])
        if loop:
            kinds = re.findall(r'"([^"]+)"', loop.group(1))
    generated = []
    for kind in kinds:
        generated.append("fixture_%s_wide" % kind)
        generated.append("fixture_%s_near" % kind)
    if generated and "lake_transit" in cases:
        at = cases.index("lake_transit")
        cases = cases[:at] + generated + cases[at:]
    else:
        for name in generated:
            if name not in cases:
                cases.append(name)
    return cases


_PERF_METRIC_KEYS = ("frame_ms_mean", "frame_ms_p95", "frame_ms_max",
                     "draw_calls_mean", "update_ms_mean", "render_ms_mean",
                     "save_ms", "frame_ms", "samples")


def _validate_performance_results(results: List[dict], *,
                                  expected_cases: int, root: Path,
                                  directory: Path) -> None:
    """Exact case set (when the count matches the scene-derived
    set), no duplicates, finite metrics (fix D2-13)."""
    import math as _math
    identities = []
    for result in results:
        case = result.get("case") or result.get("mode")
        if not isinstance(case, str) or not case:
            raise DeviceError(
                "performance result without a case identity: %s"
                % directory)
        identities.append(case)
        finite_seen = False
        for key in _PERF_METRIC_KEYS:
            if key in result:
                value = result[key]
                if isinstance(value, bool) or \
                        not isinstance(value, (int, float)) or \
                        not _math.isfinite(value):
                    raise DeviceError(
                        "performance metric %s of case %s is not "
                        "finite (%r): %s" % (key, case, value, directory))
                finite_seen = True
        if not finite_seen:
            raise DeviceError(
                "performance result for case %s carries no finite "
                "metrics: %s" % (case, directory))
    if len(set(identities)) != len(identities):
        raise DeviceError(
            "duplicate performance cases %s: %s" % (identities, directory))
    derived = _expected_performance_cases(Path(root))
    if derived and len(derived) == expected_cases and \
            set(identities) != set(derived):
        raise DeviceError(
            "performance cases do not match the expected set from "
            "performance_scene.gd (missing %s, unexpected %s): %s"
            % (sorted(set(derived) - set(identities)),
               sorted(set(identities) - set(derived)), directory))


def _run_performance_probe(session: DeviceSession, *, directory: Path,
                           apk: Path, identity: dict, timeout_seconds: int,
                           expected_cases: int, apk_provided: bool,
                           signing: str, build_type: str = "unknown",
                           source_start, git_runner, root,
                           started_at, environ,
                           tool_runner: Optional[ToolRunner] = None) -> int:
    """Port of tools/performance_android.ps1's measurement loop."""
    client = session.client
    temp_root = android_mod.temp_root(environ)
    check_certificate_compatible(client, apk, session.tools,
                                 session.platform_name, temp_root,
                                 tool_runner)
    install_benchmark_apk(client, apk)
    _verify_installed_matches(client, apk, identity, temp_root)
    client.shell("am", "force-stop", BENCHMARK_PACKAGE)
    # Fix D2-12: device-side time boundary just before launch, so
    # logcat only considers this run's lines.
    log_epoch: Optional[int] = None
    for line in client.shell("date", "+%s", optional=True):
        if re.fullmatch(r"\d+", line.strip()):
            log_epoch = int(line.strip())
            break
    client.shell("am", "start", "-n",
                 "%s/%s" % (BENCHMARK_PACKAGE, LAUNCHER_COMPONENT))
    app_pid = ""
    for _attempt in range(20):
        app_pid = _pidof(client)
        if re.fullmatch(r"\d+", app_pid or ""):
            break
        session.sleep(0.25)
    if not re.fullmatch(r"\d+", app_pid):
        raise DeviceError("measurement app is not running. Logs: %s"
                          % directory)
    deadline = session.monotonic() + timeout_seconds
    seen = 0
    log_lines: List[str] = []
    bench_lines: List[str] = []
    while True:
        logcat_args = ["logcat", "-d"]
        if log_epoch is not None:
            logcat_args += ["-T", str(log_epoch)]
        logcat_args += ["--pid=%s" % app_pid, "-v", "brief", "-s",
                        "godot:I"]
        log_lines = client.checked(logcat_args)
        (directory / "godot.log").write_text(
            "\n".join(log_lines) + ("\n" if log_lines else ""),
            encoding="utf-8")
        bench_lines = [l for l in log_lines if "BENCH {" in l]
        if len(bench_lines) > seen:
            for line in bench_lines[seen:]:
                print(line)
            seen = len(bench_lines)
        if any("SCRIPT ERROR:" in l or "ERROR:" in l for l in log_lines):
            raise DeviceError("measurement reported an error. Logs: %s"
                              % directory)
        if any("PROBE_DONE" in l for l in log_lines):
            break
        if session.monotonic() >= deadline:
            raise DeviceError(
                "measurement exceeded the time limit. Logs: %s" % directory)
        session.sleep(2)
    # Fix D2-12: errors are checked before completion is accepted.
    if any("SCRIPT ERROR:" in l or "ERROR:" in l for l in log_lines):
        raise DeviceError("measurement reported an error. Logs: %s"
                          % directory)
    results = []
    for line in bench_lines:
        payload = line[line.index("BENCH ") + len("BENCH "):]
        results.append(json.loads(payload))
    if len(results) != expected_cases:
        raise DeviceError(
            "incomplete measurement: %d/%d cases. Logs: %s"
            % (len(results), expected_cases, directory))
    _validate_performance_results(results, expected_cases=expected_cases,
                                  root=root, directory=directory)
    configuration = {
        "Script": "tools/vlacky.py benchmark",
        "Kind": "performance",
        "ApkProvided": apk_provided,
        "Signing": signing,
        "BuildType": build_type,
        "ExpectedCases": expected_cases,
        "TimeoutSeconds": timeout_seconds,
    }
    device_params = get_device_parameters(client)
    effective = runner.get_source_provenance_after_run(
        source_start, Path(root), git_runner)
    provenance = build_benchmark_provenance(
        kind="android-performance-probe", source_start=source_start,
        source_effective=effective, started_at=started_at,
        finished_at=datetime.now(timezone.utc),
        godot_version_text=session.tools.godot_version_text,
        configuration=configuration, device=device_params,
        apk_identity=identity)
    add_provenance(results, provenance)
    session.lock.assert_alive()  # before publishing (fix D2-10)
    _write_json(directory / "results.json", results)
    profiles = []
    for line in log_lines:
        if "PROFILE {" in line:
            payload = line[line.index("PROFILE ") + len("PROFILE "):]
            profiles.append(json.loads(payload))
    add_provenance(profiles, provenance)
    _write_json(directory / "profile.json", profiles)
    print("Provenance: %s%s" % (provenance["Status"],
          (" (%s)" % provenance["Reason"]) if provenance["Reason"] else ""))
    print("Results and logs: %s" % directory)
    print("Reusable APK: %s" % apk)
    return EXIT_PASS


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
HITCH_PROFILES = ("hitch_gameplay", "drive_lift", "drive_wash",
                  "drive_hitches", "drive_sheets")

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
    # Fix D2-16: the same numeric ranges as the PowerShell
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
    if hitch.hitch_views not in ("near", "cab", "both", "map"):
        raise DeviceUsageError(
            "--hitch-views must be one of near, cab, both, map")
    if hitch.hitch_shadows not in ("", "on", "off"):
        raise DeviceUsageError("--hitch-shadows must be on or off")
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
    client = session.client
    captures = [
        (["logcat", "-d", "-v", "threadtime"], "failure-logcat.txt"),
        (["shell", "dumpsys", "activity", "activities"],
         "failure-activity.txt"),
        (["shell", "dumpsys", "power"], "failure-power.txt"),
    ]
    for arguments, name in captures:
        try:
            lines = client.checked(arguments, optional=True)
        except Exception:
            lines = []
        (directory / name).write_text(
            "\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")


def _stop_probe(session: DeviceSession, directory: Path) -> None:
    session.client.shell("am", "force-stop", BENCHMARK_PACKAGE)
    for _attempt in range(40):
        if not _pidof(session.client):
            return
        session.sleep(0.25)
    raise DeviceError(
        "the benchmark process did not stop before the request: %s"
        % directory)


def _read_log(session: DeviceSession, directory: Path,
              process_id: str,
              after_line: Optional[str] = None) -> List[str]:
    lines = session.client.checked(
        ["logcat", "-d", "--pid=%s" % process_id, "-v", "brief", "-s",
         "godot:I"])
    if after_line is not None and after_line in lines:
        # Fix D2-12: only this request's lines, from our own
        # VIEW3D_REQUEST confirm line onward (never stale lines a
        # reused PID left in the buffer).
        lines = lines[lines.index(after_line):]
    if any("SCRIPT ERROR:" in l or "ERROR:" in l for l in lines):
        (directory / "failure.log").write_text(
            "\n".join(lines) + "\n", encoding="utf-8")
        _save_failure_diagnostics(session, directory)
        raise DeviceError("3D reported an error: %s" % directory)
    return lines


def _start_probe(session: DeviceSession, directory: Path, request_id: str,
                 process_holder: dict) -> str:
    """Launch and wait for our request's confirm line; return it
    (the log boundary for this run, fix D2-12)."""
    client = session.client
    client.shell("am", "start", "-n",
                 "%s/%s" % (BENCHMARK_PACKAGE, LAUNCHER_COMPONENT))
    started = session.monotonic()
    menu_since: Optional[float] = None
    for _attempt in range(240):
        app_id = _pidof(client)
        if app_id:
            process_holder["pid"] = app_id
            lines = _read_log(session, directory, app_id)
            if menu_since is None and any(
                    "VIEW3D_READY {" in l for l in lines):
                menu_since = session.monotonic()
            if menu_since is not None and \
                    session.monotonic() - menu_since > 20 and not any(
                        "VIEW3D_REQUEST {" in l or "VIEW3D_PLAY " in l
                        for l in lines):
                break
            failed = [l for l in lines if "VIEW3D_FAILED" in l]
            if failed:
                (directory / "failure.log").write_text(
                    "\n".join(lines) + "\n", encoding="utf-8")
                raise DeviceError(
                    "the benchmark rejected the request: %s (%s)"
                    % (failed[0], directory))
            for line in lines:
                if "VIEW3D_REQUEST {" in line:
                    payload = line[line.index("VIEW3D_REQUEST ")
                                   + len("VIEW3D_REQUEST "):]
                    try:
                        confirm = json.loads(payload)
                    except ValueError:
                        continue
                    if isinstance(confirm, dict) and \
                            confirm.get("id") == request_id:
                        return line
        session.sleep(0.3)
    process_id = process_holder.get("pid", "")
    lines = []
    if process_id:
        try:
            lines = client.checked(
                ["logcat", "-d", "--pid=%s" % process_id, "-v", "brief",
                 "-s", "godot:I"], optional=True)
        except Exception:
            lines = []
    if any("VIEW3D_READY {" in l for l in lines):
        raise DeviceError(
            "the installed benchmark APK does not support launch "
            "requests (it stayed in the menu). Build and install a new "
            "APK: %s" % directory)
    raise DeviceError("3D launcher did not start: %s (after %.1f s)"
                      % (directory, session.monotonic() - started))


def _write_benchmark_request(session: DeviceSession, directory: Path,
                             fixture: str, action: str, request_id: str,
                             hitch: HitchOptions,
                             request_path: str) -> dict:
    """Push the request JSON (via a .tmp sibling); returns the dict
    actually sent so results can record it (fix D2-16)."""
    request = build_benchmark_request(
        fixture=fixture, action=action, request_id=request_id, hitch=hitch)
    local = directory / ("request-%s.json" % secrets.token_hex(16))
    local.write_text(json.dumps(request, separators=(",", ":")),
                     encoding="utf-8")
    temporary = request_path + ".tmp"
    try:
        external = request_path[: request_path.rfind("/")]
        session.client.shell("mkdir", "-p", external)
        session.client.checked(["push", str(local), temporary],
                               timeout=300)
        remote = session.client.shell("sha256sum", temporary)
        remote_hash = remote[0].split()[0] if remote and \
            remote[0].split() else ""
        local_hash = android_mod.file_digest(local, "sha256")
        if remote_hash.lower() != local_hash.lower():
            raise DeviceError("benchmark request transfer digest mismatch")
        session.client.shell("mv", temporary, request_path)
    finally:
        try:
            local.unlink()
        except OSError:
            pass
        # Fix D2-16: never leave the remote .tmp request behind.
        session.client.shell("rm", "-f", temporary, optional=True)
    return request


def _clear_hitch_files(session: DeviceSession, remote_files: str,
                       verify: bool = False) -> None:
    """Delete old hitch files. Before a run (verify=True) a failed
    deletion or a leftover file is a hard error (fix D2-13)."""
    if verify:
        session.client.shell("rm", "-f", remote_files + "/hitch-*.json")
        leftovers = [n.strip() for n in
                     session.client.shell("ls", remote_files,
                                          optional=True)
                     if _HITCH_NAME_RE.match(n.strip())]
        if leftovers:
            raise DeviceError(
                "could not delete old hitch files before the run "
                "(%s still present); refusing to measure"
                % ", ".join(sorted(leftovers)))
    else:
        session.client.shell("rm", "-f", remote_files + "/hitch-*.json",
                             optional=True)


def _pull_hitch_files(session: DeviceSession, directory: Path,
                      remote_files: str, setting: str) -> List[str]:
    pulled = []
    names = session.client.shell("ls", remote_files, optional=True)
    try:
        for name in names:
            name = name.strip()
            if _HITCH_NAME_RE.match(name):
                local = directory / ("%s-%s" % (setting, name))
                # Fix D2-14: the destination must stay inside the
                # run directory (pattern already forbids separators;
                # verify anyway).
                if local.resolve().parent != directory.resolve():
                    raise DeviceError(
                        "hitch file name %r escapes the run "
                        "directory; refusing to pull it" % name)
                session.client.checked(
                    ["pull", "%s/%s" % (remote_files, name), str(local)],
                    timeout=300)
                pulled.append(str(local))
    except BaseException:
        # Clean up partial local pulls (fix D2-16).
        for local in pulled:
            try:
                Path(local).unlink()
            except OSError:
                pass
        raise
    _clear_hitch_files(session, remote_files)
    return pulled


def _validate_hitch_file_contents(hitch_files: Sequence[str],
                                  results: List[dict],
                                  directory: Path) -> None:
    """Pulled hitch files must parse and belong to this run's
    cases (fix D2-13)."""
    modes = {r.get("mode") for r in results}
    for path_text in hitch_files:
        path = Path(path_text)
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            raise DeviceError(
                "pulled hitch file %s does not parse as JSON (%s): %s"
                % (path.name, exc, directory))
        if not isinstance(data, dict):
            raise DeviceError(
                "pulled hitch file %s is not a JSON object: %s"
                % (path.name, directory))
        scenario = path.name
        # Local names are "<setting>-hitch-<scenario>.json".
        scenario = scenario.split("-hitch-", 1)[-1]
        if scenario.endswith(".json"):
            scenario = scenario[:-len(".json")]
        if scenario not in modes:
            raise DeviceError(
                "hitch file %s belongs to case %r, which is not one "
                "of this run's cases %s: %s"
                % (path.name, scenario, sorted(str(m) for m in modes),
                   directory))
        for key in ("case", "mode", "scenario"):
            identity = data.get(key)
            if isinstance(identity, str) and identity not in modes:
                raise DeviceError(
                    "hitch file %s declares case %r, not one of "
                    "this run's cases: %s" % (path.name, identity,
                                               directory))


def _json_payloads(lines: Sequence[str], marker: str) -> List[dict]:
    """JSON objects after a marker like "BENCH_3D {" (the brace stays in
    the payload, so "BENCH_3D_WORST {...}" and "VIEW3D_META_TEXT {...}"
    do not match the shorter markers)."""
    if marker.endswith(" {"):
        marker = marker[:-2] + " "
    payloads = []
    for line in lines:
        if marker in line:
            payload = line[line.index(marker) + len(marker):]
            if not payload.startswith("{"):
                continue
            try:
                value = json.loads(payload)
            except ValueError:
                continue
            if isinstance(value, dict):
                payloads.append(value)
    return payloads


def _validate_view3d_results(*, setting: str, fixture: str,
                             results: List[dict], metadata: dict,
                             hitch_files: List[str], hitch: HitchOptions,
                             directory: Path) -> None:
    modes = [r.get("mode") for r in results]
    if len(results) != metadata.get("cases") or \
            len(set(modes)) != metadata.get("cases") or \
            any(r.get("profile") != setting for r in results) or \
            metadata.get("fixture") != fixture:
        raise DeviceError("incomplete or mismatched 3D comparison: %s"
                          % directory)
    if hitch_files:
        _validate_hitch_file_contents(hitch_files, results, directory)
    if setting in ("drive_lift", "drive_wash") and \
            len(hitch_files) != len(results):
        raise DeviceError(
            "%s saved %d of %d case files: %s"
            % (setting, len(hitch_files), len(results), directory))
    if setting == "hitch_gameplay":
        expected = 2 if hitch.hitch_views == "both" else 1
        hitch_meta = metadata.get("hitch") or {}
        if len(results) != expected:
            raise DeviceError(
                "hitch_gameplay expected %d cases, got %d: %s"
                % (expected, len(results), directory))
        if metadata.get("frame_guard") != "on":
            raise DeviceError(
                "hitch_gameplay did not run frame guard on: %s" % directory)
        if hitch.hitch_no_probes and hitch_meta.get("no_probes") is not True:
            raise DeviceError(
                "hitch_gameplay did not run the probe-free recorder: %s"
                % directory)
        if not hitch.hitch_no_probes and \
                hitch_meta.get("no_probes") is True:
            raise DeviceError(
                "hitch_gameplay unexpectedly ran the probe-free "
                "recorder: %s" % directory)
        if len(hitch_files) != expected:
            raise DeviceError(
                "hitch_gameplay saved %d of %d hitch JSON files: %s"
                % (len(hitch_files), expected, directory))
        if not hitch.hitch_traffic_off and any(
                (r.get("car_distance_world") or 0) <= 0
                or (r.get("train_distance_world") or 0) <= 0
                for r in results):
            raise DeviceError(
                "hitch_gameplay did not move the vehicles: %s" % directory)
        if hitch.hitch_shadows == "off" and any(
                r.get("shadows") is not False for r in results):
            raise DeviceError(
                "hitch_gameplay shadows were not off: %s" % directory)
        if hitch.hitch_shadows == "on" and not any(
                r.get("mode") == "cab" and r.get("shadows") is True
                for r in results):
            raise DeviceError(
                "hitch_gameplay shadows were not on in the cab view: %s"
                % directory)
        if (hitch.hitch_traffic_off or hitch.hitch_viewport_scale < 1.0
                or hitch.hitch_walk_limit != "") and \
                "traffic_paused" not in hitch_meta:
            raise DeviceError(
                "installed APK does not support the VII-A hitch switches; "
                "rebuild it: %s" % directory)
        if hitch.hitch_walk_limit != "" and \
                hitch_meta.get("walk_limit") != int(hitch.hitch_walk_limit):
            raise DeviceError(
                "hitch_gameplay did not run walk limit %s: %s"
                % (hitch.hitch_walk_limit, directory))
        if "traffic_paused" in hitch_meta and \
                bool(hitch_meta.get("traffic_paused")) != \
                bool(hitch.hitch_traffic_off):
            raise DeviceError(
                "hitch_gameplay traffic pause mismatch: %s" % directory)
        if "viewport_scale" in hitch_meta and abs(
                float(hitch_meta.get("viewport_scale") or 0)
                - hitch.hitch_viewport_scale) > 0.001:
            raise DeviceError(
                "hitch_gameplay did not run viewport scale %s: %s"
                % (hitch.hitch_viewport_scale, directory))
        if hitch.hitch_threshold > 0 and abs(
                float(hitch_meta.get("threshold_ms") or 0)
                - hitch.hitch_threshold) > 0.001:
            raise DeviceError(
                "hitch_gameplay used threshold %s, not %s: %s"
                % (hitch_meta.get("threshold_ms"), hitch.hitch_threshold,
                   directory))
    blank = [str(r.get("mode")) for r in results
             if isinstance(r.get("picture_colors"), (int, float))
             and 0 <= r["picture_colors"] < 12]
    if blank:
        raise DeviceError(
            "3D picture looks blank (flat colour) in: %s. Frame times "
            "are meaningless: %s" % (", ".join(blank), directory))


def _run_view3d_profile(session: DeviceSession, *, directory: Path,
                        fixture: str, setting: str, hitch: HitchOptions,
                        timeout_seconds: Optional[int],
                        request_path: str,
                        remote_files: str) -> dict:
    process_holder: dict = {}
    request_id = secrets.token_hex(16)
    _stop_probe(session, directory)
    if setting in HITCH_PROFILES:
        _clear_hitch_files(session, remote_files, verify=True)
    sent_request = _write_benchmark_request(
        session, directory, fixture, setting, request_id, hitch,
        request_path)
    boundary_line = _start_probe(session, directory, request_id,
                                 process_holder)
    profile_timeout = timeout_seconds if timeout_seconds is not None else \
        VIEW3D_PROFILE_TIMEOUTS.get(setting, VIEW3D_DEFAULT_TIMEOUT)
    deadline = session.monotonic() + profile_timeout
    seen_bench = 0
    seen_cases = 0
    captured: List[str] = []
    known = set()
    lines: List[str] = []
    while True:
        for line in _read_log(session, directory,
                              process_holder.get("pid", ""),
                              after_line=boundary_line):
            if line not in known:
                known.add(line)
                captured.append(line)
        lines = list(captured)
        (directory / ("%s.log" % setting)).write_text(
            "\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")
        bench = [l for l in lines if "BENCH_3D {" in l]
        if len(bench) > seen_bench:
            for line in bench[seen_bench:]:
                print(line)
            seen_bench = len(bench)
        cases = [l for l in lines
                 if "HLOD_CASE {" in l or "RAILSIDE_CASE {" in l]
        if len(cases) > seen_cases:
            for line in cases[seen_cases:]:
                print(line)
            seen_cases = len(cases)
        # MODEL_CAPTURE/MODEL_MEM screenshots stay PowerShell-only.
        if any("VIEW3D_DONE %s %s" % (fixture, setting) in l for l in lines):
            break
        if any("VIEW3D_FAILED" in l for l in lines):
            _save_failure_diagnostics(session, directory)
            raise DeviceError("3D measurement failed: %s" % directory)
        if session.monotonic() >= deadline:
            _save_failure_diagnostics(session, directory)
            raise DeviceError(
                "3D measurement timed out after %d s (%d cases captured): "
                "%s" % (profile_timeout, len(bench), directory))
        if not _pidof(session.client):
            _save_failure_diagnostics(session, directory)
            raise DeviceError(
                "3D application exited during %s; full logcat is in %s"
                % (setting, directory))
        session.sleep(2)
    hitch_files: List[str] = []
    if setting in HITCH_PROFILES:
        hitch_files = _pull_hitch_files(session, directory, remote_files,
                                        setting)
    results = _json_payloads(lines, "BENCH_3D {")
    worst = _json_payloads(lines, "BENCH_3D_WORST {")
    steady = _json_payloads(lines, "BENCH_3D_STEADY {")
    memory_reports = _json_payloads(lines, "BENCH_3D_MEM {")
    field_reports = _json_payloads(lines, "BENCH_FIELD {")
    for result in results:
        field_entries = [f for f in field_reports
                         if f.get("mode") == result.get("mode")]
        if field_entries:
            result["field"] = field_entries[-1]
        entries = [w for w in worst
                   if w.get("mode") == result.get("mode")
                   and w.get("profile") == result.get("profile")]
        if entries:
            result["worst_frame"] = entries[-1].get("frame")
        steady_entries = [s for s in steady
                          if s.get("mode") == result.get("mode")
                          and s.get("profile") == result.get("profile")]
        if steady_entries:
            result["steady"] = steady_entries[-1].get("steady")
        memory_entries = [m for m in memory_reports
                          if m.get("mode") == result.get("mode")
                          and m.get("profile") == result.get("profile")]
        if memory_entries:
            result["memory"] = memory_entries[-1]
    meta_lines = _json_payloads(lines, "VIEW3D_META {")
    if not meta_lines:
        raise DeviceError(
            "incomplete 3D result: no VIEW3D_META line: %s" % directory)
    metadata = dict(meta_lines[-1])
    for name, value in (_json_payloads(lines, "VIEW3D_META_TEXT {")[-1]
                        if _json_payloads(lines, "VIEW3D_META_TEXT {")
                        else {}).items():
        metadata[name] = value
    _validate_view3d_results(setting=setting, fixture=fixture,
                             results=results, metadata=metadata,
                             hitch_files=hitch_files, hitch=hitch,
                             directory=directory)
    activity = _json_payloads(lines, "BENCH_3D_ACTIVITY {")
    counters = _json_payloads(lines, "BENCH_3D_ACTIVITY_COUNTERS {")
    for entry in activity:
        extra = [c for c in counters if c.get("mode") == entry.get("mode")]
        if extra:
            entry["counters"] = extra[-1].get("counters")
    if any(entry.get("ok") is False for entry in activity):
        (directory / ("%s.log" % setting)).write_text(
            "\n".join(lines) + "\n", encoding="utf-8")
        raise DeviceError(
            "scenario activity did not happen in %s: %s"
            % (setting, directory))
    return {
        # Fix D2-16: the request parameters actually sent.
        "request": sent_request,
        "metadata": metadata,
        "results": results,
        "windows": _json_payloads(lines, "BENCH_3D_WINDOW {"),
        "hitches": _json_payloads(lines, "BENCH_HITCH {"),
        "cpu": _json_payloads(lines, "BENCH_3D_CPU {"),
        "people": _json_payloads(lines, "BENCH_3D_PEOPLE {"),
        "prep": _json_payloads(lines, "BENCH_3D_PREP {"),
        "memory": memory_reports,
        "mesh": _json_payloads(lines, "BENCH_3D_MESH {"),
        "draws_2d": _json_payloads(lines, "BENCH_2D_DRAWS {"),
        "queues_2d": _json_payloads(lines, "BENCH_2D_QUEUES {"),
        "switch_diag": _json_payloads(lines, "BENCH_3D_SWITCH {"),
        "activity": activity,
        "character_variant": "D",
        "hitch_files": hitch_files,
    }


def _run_view3d(session: DeviceSession, *, directory: Path, apk: Path,
                identity: dict, fixture: str, profiles: Sequence[str],
                hitch: HitchOptions, timeout_seconds: Optional[int],
                reuse_installed: bool, signing: str, build_type: str = "unknown",
                rendering_method: str, picture_factor: float,
                source_start, git_runner, root, started_at,
                environ,
                tool_runner: Optional[ToolRunner] = None) -> int:
    """Port of tools/experiment-3d-android.ps1's measurement flow."""
    client = session.client
    temp_root = android_mod.temp_root(environ)
    reuse_evidence = None
    reuse_decision = None
    after_evidence = None
    if reuse_installed:
        reuse_evidence = get_installed_evidence(client, BENCHMARK_PACKAGE,
                                                temp_root)
        reuse_decision = get_apk_reuse_decision(
            supplied_sha256=identity.get("Sha256") or "",
            supplied_version_code=identity.get("VersionCode") or "",
            supplied_version_name=identity.get("VersionName") or "",
            installed_paths=reuse_evidence.paths,
            installed_sha256=reuse_evidence.sha256,
            hash_source=reuse_evidence.hash_source,
            installed_version_code=reuse_evidence.installed_version_code,
            installed_version_name=reuse_evidence.installed_version_name,
            pm_path_failed=not reuse_evidence.pm_path_ok,
            pm_path_error=reuse_evidence.pm_path_error,
            hash_error=reuse_evidence.hash_error)
        print(reuse_decision["Message"])
        if reuse_decision["Action"] == "Fail":
            raise DeviceError(
                "installed APK identity could not be verified for "
                "--reuse-installed: %s" % reuse_decision["Message"])
    install_required = (not reuse_installed) or \
        (reuse_decision is not None and reuse_decision["Action"] == "Install")
    if install_required:
        check_certificate_compatible(client, apk, session.tools,
                                     session.platform_name, temp_root,
                                     tool_runner, evidence=reuse_evidence)
        install_benchmark_apk(client, apk)
        if not reuse_installed:
            _verify_installed_matches(client, apk, identity, temp_root)
        if reuse_installed:
            after_evidence = get_installed_evidence(
                client, BENCHMARK_PACKAGE, temp_root)
            after = get_apk_reuse_decision(
                supplied_sha256=identity.get("Sha256") or "",
                supplied_version_code=identity.get("VersionCode") or "",
                supplied_version_name=identity.get("VersionName") or "",
                installed_paths=after_evidence.paths,
                installed_sha256=after_evidence.sha256,
                hash_source=after_evidence.hash_source,
                installed_version_code=
                after_evidence.installed_version_code,
                installed_version_name=after_evidence.installed_version_name,
                pm_path_failed=not after_evidence.pm_path_ok,
                pm_path_error=after_evidence.pm_path_error,
                hash_error=after_evidence.hash_error)
            if after["Action"] != "Reuse":
                raise DeviceError(
                    "installed APK identity could not be verified after "
                    "installing the supplied APK: %s" % after["Message"])
            print("Installed APK verified after in-place install "
                  "(SHA-256 %s)." % after_evidence.sha256)
    if not reuse_installed:
        reuse_action = "installed"
    elif reuse_decision["Action"] == "Reuse":
        reuse_action = "reused"
    else:
        reuse_action = "installed-correct-apk"
    identity = dict(identity)
    identity["Reuse"] = {
        "Requested": bool(reuse_installed),
        "Decision": reuse_decision["Reason"] if reuse_decision
        else "not-requested",
        "Action": reuse_action,
        "HashSource": (after_evidence.hash_source if after_evidence
                       and after_evidence.hash_source
                       else reuse_evidence.hash_source
                       if reuse_evidence else None) or None,
        "InstalledSha256Before": (reuse_evidence.sha256
                                  if reuse_evidence
                                  and reuse_evidence.sha256 else None),
        "InstalledSha256AfterInstall": (after_evidence.sha256
                                        if after_evidence
                                        and after_evidence.sha256 else None),
        "InstalledVersionCodeBefore": (
            reuse_evidence.installed_version_code
            if reuse_evidence
            and reuse_evidence.installed_version_code else None),
        "VerifiedAfterInstall": (True if reuse_installed and
                                 (reuse_decision["Action"] == "Reuse"
                                  or after_evidence) else None),
    }
    remote_files = "/sdcard/Android/data/%s/files" % BENCHMARK_PACKAGE
    request_path = remote_files + "/vlacky-benchmark-request.json"
    entries = []
    try:
        for setting in profiles:
            entries.append(_run_view3d_profile(
                session, directory=directory, fixture=fixture,
                setting=setting, hitch=hitch,
                timeout_seconds=timeout_seconds,
                request_path=request_path, remote_files=remote_files))
    finally:
        try:
            client.shell("rm", "-f", request_path, optional=True)
        except Exception:
            pass
    device_params = get_device_parameters(client)
    if entries:
        meta = entries[0].get("metadata") or {}
        for device_key, meta_key in (("Gpu", "device"),
                                     ("Renderer", "renderer"),
                                     ("GodotOs", "os"),
                                     ("GodotModel", "model"),
                                     ("Viewport", "viewport")):
            if meta.get(meta_key) is not None:
                device_params[device_key] = meta[meta_key]
    configuration = {
        "Script": "tools/vlacky.py benchmark",
        "Kind": "view3d",
        "Fixture": fixture,
        "Profiles": list(profiles),
        "FrameGuard": "on",
        "RenderingMethod": rendering_method,
        "PictureFactor": picture_factor,
        "ReuseInstalled": bool(reuse_installed),
        "Signing": signing,
        "BuildType": build_type,
        "TimeoutSeconds": timeout_seconds,
        "MeasureSeconds": hitch.measure_seconds,
        "HitchThreshold": hitch.hitch_threshold,
        "HitchViews": hitch.hitch_views,
        "HitchNoProbes": bool(hitch.hitch_no_probes),
        "HitchShadows": hitch.hitch_shadows,
        "HitchWalkLimit": hitch.hitch_walk_limit,
        "HitchTrafficOff": bool(hitch.hitch_traffic_off),
        "HitchViewportScale": hitch.hitch_viewport_scale,
    }
    effective = runner.get_source_provenance_after_run(
        source_start, Path(root), git_runner)
    provenance = build_benchmark_provenance(
        kind="android-3d", source_start=source_start,
        source_effective=effective, started_at=started_at,
        finished_at=datetime.now(timezone.utc),
        godot_version_text=session.tools.godot_version_text,
        configuration=configuration, device=device_params,
        apk_identity=identity)
    add_provenance(entries, provenance)
    session.lock.assert_alive()  # before publishing (fix D2-10)
    print("Provenance: %s%s" % (provenance["Status"],
          (" (%s)" % provenance["Reason"]) if provenance["Reason"] else ""))
    if entries:
        _write_json(directory / "results.json", entries)
    print("Results: %s" % directory)
    print("Reusable APK: %s" % apk)
    print("The benchmark remains installed; the normal game is untouched.")
    return EXIT_PASS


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
                  expected_cases: int = 15,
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
    """`benchmark --device ID --kind performance|view3d` (lock held inside)."""
    environ = os.environ if environ is None else environ
    # One scrubbed environment for every device-side child (fix
    # D1-3), created once here. The D1 build below receives the raw
    # environment so it can extract signing inputs itself (it then
    # scrubs before any child of its own).
    scrubbed = runner.scrubbed_environ(environ)
    platform_name = sys.platform if platform_name is None else platform_name
    which = vlacky.make_which(scrubbed) if which is None else which
    root = Path(root)
    hitch = hitch or HitchOptions()
    session = None
    restore_signals = runner._install_signal_handlers()
    try:
        if not keep_installed:
            raise DeviceUsageError(
                "--keep-installed is required (Family Link policy): the "
                "benchmark package stays installed and is never "
                "uninstalled by this command")
        if kind not in ("performance", "view3d"):
            raise DeviceUsageError(
                "unknown --kind %r (known: performance, view3d)" % (kind,))
        # Fix D2-16: PowerShell ValidateSet/ValidateRange values.
        if rendering_method and rendering_method not in \
                android_mod.RENDERING_METHODS:
            raise DeviceUsageError(
                "unknown --rendering-method %r (known: %s)"
                % (rendering_method,
                   ", ".join(android_mod.RENDERING_METHODS)))
        if not 0 <= picture_factor <= 4:
            raise DeviceUsageError(
                "--picture-factor must be between 0 and 4")
        if kind == "performance":
            if reuse_installed:
                raise DeviceUsageError(
                    "--reuse-installed is only supported for "
                    "--kind view3d")
            if profiles and tuple(profiles) != ("gameplay",):
                raise DeviceUsageError(
                    "--profile applies only to --kind view3d")
            if fixture != "demo":
                raise DeviceUsageError(
                    "--fixture applies only to --kind view3d")
            if timeout_seconds is None:
                timeout_seconds = 180
            if not 30 <= timeout_seconds <= 300:
                raise DeviceUsageError(
                    "--timeout-seconds for performance must be between "
                    "30 and 300")
            if not 1 <= expected_cases <= 100:
                raise DeviceUsageError(
                    "--expected-cases must be between 1 and 100")
        else:
            validate_view3d(
                profiles=profiles, fixture=fixture, hitch=hitch,
                reuse_installed=reuse_installed,
                apk_provided=bool(apk), timeout_seconds=timeout_seconds)
            fixture = fixture.lower()
            profiles = tuple(str(p).lower() for p in profiles)
        if git_runner is None:
            git_runner = runner.make_default_git_runner(
                root, which, env=scrubbed)
        started_at = datetime.now(timezone.utc)
        source_start = runner.get_source_provenance(root, git_runner)
        _assert_project_not_busy(root, platform_name, backend, which)
        temp_root = android_mod.temp_root(scrubbed)
        temp_root.mkdir(parents=True, exist_ok=True)
        if kind == "performance":
            directory = _new_run_dir(temp_root, "vlacky-tablet-probe-")
            variant = "performance-probe"
        else:
            directory = _new_run_dir(temp_root, "vlacky-tablet-3d-")
            variant = "view3d-probe"
        print("Benchmark directory: %s" % directory)
        apk_provided = bool(apk)
        if apk:
            # Fix D2-8: copy the supplied APK once into the private
            # run directory; hash, badging, certificate, engine
            # check, install and provenance all use only this copy.
            source_apk = Path(apk).expanduser().resolve()
            apk_path = directory / "supplied.apk"
            shutil.copyfile(source_apk, apk_path)
            source_record = android_mod.apk_build_record_path(source_apk)
            if source_record.is_file():
                shutil.copyfile(
                    source_record,
                    android_mod.apk_build_record_path(apk_path))
            tools = _resolve_tools_for_device(
                godot_override=godot_override, jdk_override=jdk_override,
                sdk_override=sdk_override, environ=scrubbed,
                platform_name=platform_name, which=which,
                user_reader=user_reader, version_runner=version_runner,
                adb_override=adb_override)
            identity = _load_supplied_benchmark_apk(
                apk_path, tools, platform_name, tool_runner)
        else:
            apk_path = directory / ("performance.apk"
                                    if kind == "performance"
                                    else "view3d.apk")
            build_code = _build_probe_apk(
                root=root, variant=variant, signing=signing,
                output=apk_path, rendering_method=rendering_method,
                picture_factor=picture_factor,
                tools_overrides=(godot_override, jdk_override, sdk_override),
                environ=environ, platform_name=platform_name, which=which,
                user_reader=user_reader, version_runner=version_runner,
                backend=backend, git_runner=git_runner, fetcher=fetcher)
            if build_code != 0:
                return build_code
            tools = _resolve_tools_for_device(
                godot_override=godot_override, jdk_override=jdk_override,
                sdk_override=sdk_override, environ=scrubbed,
                platform_name=platform_name, which=which,
                user_reader=user_reader, version_runner=version_runner,
                adb_override=adb_override)
            identity = _load_supplied_benchmark_apk(
                apk_path, tools, platform_name, tool_runner)
        # Item 18: measurement kinds need the release engine
        # template. A supplied APK with debug engine libraries is
        # refused before any device session (and lock) is taken; a
        # built probe is release by construction.
        detected_type = android_mod.apk_build_type(apk_path)
        if apk:
            build_type = detected_type
            # Fix D1-6: only positive release-engine evidence is
            # accepted; debug libraries and unknown APKs refuse.
            if build_type != "release":
                raise DeviceError(
                    "refusing to benchmark an APK without positive "
                    "release-engine evidence (detected build type: "
                    "%s; %s): debug-template timings are not "
                    "comparable. Build the probe variant; it exports "
                    "the release template whatever key signs it."
                    % (build_type, apk_path))
        else:
            build_type = android_mod.export_build_type(variant, signing)
        session = open_device_session(
            device=device, server=server, godot_override=godot_override,
            jdk_override=jdk_override, sdk_override=sdk_override,
            environ=scrubbed, platform_name=platform_name, which=which,
            user_reader=user_reader, version_runner=version_runner,
            adb_override=adb_override, retry_delay=retry_delay, sleep=sleep,
            monotonic=monotonic, lock_backend=lock_backend,
            lock_temp_root=lock_temp_root, server_checker=server_checker)
        try:
            if kind == "performance":
                result_code = _run_performance_probe(
                    session, directory=directory, apk=apk_path,
                    identity=identity, timeout_seconds=timeout_seconds,
                    expected_cases=expected_cases,
                    apk_provided=apk_provided, signing=signing,
                    build_type=build_type,
                    source_start=source_start, git_runner=git_runner,
                    root=root, started_at=started_at, environ=scrubbed,
                    tool_runner=tool_runner)
            else:
                result_code = _run_view3d(
                    session, directory=directory, apk=apk_path,
                    identity=identity, fixture=fixture, profiles=profiles,
                    hitch=hitch, timeout_seconds=timeout_seconds,
                    reuse_installed=reuse_installed, signing=signing,
                    build_type=build_type,
                    rendering_method=rendering_method or "",
                    picture_factor=picture_factor,
                    source_start=source_start,
                    git_runner=git_runner, root=root,
                    started_at=started_at,
                    environ=scrubbed, tool_runner=tool_runner)
        finally:
            _force_stop_if_locked(session)
        if not session.close():
            # Fix D2-10: an unconfirmed release is a failed run.
            print("Error: device lock release could not be confirmed",
                  file=sys.stderr)
            return 1
        return result_code
    except (KeyboardInterrupt, runner._Interrupted):
        print("Interrupted; the benchmark app was force-stopped while "
              "the lock was held.", file=sys.stderr)
        return EXIT_INTERRUPTED
    except android_mod.AndroidError as exc:
        print("Error: %s" % exc, file=sys.stderr)
        return exc.exit_code
    finally:
        restore_signals()
        if session is not None:
            session.close()  # idempotent; release already confirmed