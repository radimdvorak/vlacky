#!/usr/bin/env python3
"""Offline tests for the Stage D2 Python device tooling.

No real adb, device, network or signing directory is involved. FakeDevice
answers adb commands the way Android does, as read from its sources (logd
and liblog for logcat, toybox for pidof and date, the shell for quoting)
and from real benchmark logs. ``testdata/vlacky_device_view3d.json`` is
reduced from real tablet runs. On Windows the real PowerShell lock code
runs against temporary lock directories with fake serials. Run from the
repository root:

    python tools/test_vlacky_device.py
"""
from __future__ import annotations

import _thread
import contextlib
import errno
import fnmatch
import hashlib
import io
import json
import os
import re
import shlex
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import unittest.mock
import zipfile
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import vlacky  # noqa: E402
import vlacky_android as android_mod  # noqa: E402
import vlacky_device as device_mod  # noqa: E402
import vlacky_runner as runner  # noqa: E402
import test_vlacky_android as d1t  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parent.parent
HEAD_SHA = d1t.HEAD_SHA
GODOT_VERSION_LINE = d1t.GODOT_VERSION_LINE
WINDOWS = sys.platform == "win32"
POSIX = os.name == "posix"
WIRELESS = "192.168.1.50:5555"
FILES = "/sdcard/Android/data/cz.vlacky.hra.benchmark/files"
REAL = json.loads((Path(__file__).resolve().parent / "testdata" /
                   "vlacky_device_view3d.json").read_text(
                       encoding="utf-8"))["profiles"]
REAL_RUN = subprocess.run


class FakeDevice:
    """One Android device behind one adb server; ``s`` is plain JSON data."""

    def __init__(self, state=None):
        self.s = {
            "rows": [["FAKE-001", "device",
                      "product:gta4 model:SM_T500 device:gta4l"]],
            "hw_serial": "FAKE-HW-1",
            "hw_serial_after_connect": None,
            "now_ms": 1893456000000,
            "date_output": None,    # instead of a time with a fraction
            "epoch_format": True,
            "installed": None,      # bytes of the APK as latin-1 text
            "packages": ["android", "cz.vlacky.hra"],
            "pm_broken": False,
            "sha256sum_exit": 0,
            "remote_sha": None,
            "pull_exit": 0,
            "files": {},
            "undeletable": [],
            "log": [],              # [time_ms, pid, priority, message]
            "running": [],
            "next_pid": 4242,
            "starts": True,
            "force_stop_exit": 0,
            "force_stop_works": True,
            "supports_requests": True,
            "performance": [],      # messages of the performance scene
            "runs": {},             # action -> {"log": [], "hitch_files": {}}
            "failures": [],         # [text in the command, output, times]
            "calls": [],
        }
        self.s.update(state or {})
        self.hooks = []             # [text in the command, function]

    # The app.

    def _write_log(self, pid, messages):
        for message in messages:
            priority = "I"
            if isinstance(message, list):
                priority, message = message
            self.s["now_ms"] += 5
            self.s["log"].append([self.s["now_ms"], pid, priority, message])

    def _start_app(self):
        if not self.s["starts"]:
            return
        pid = self.s["next_pid"]
        self.s["running"] = [pid]
        raw = self.s["files"].pop(device_mod.REQUEST_PATH, None) \
            if self.s["supports_requests"] else None
        if raw is None:
            self._write_log(pid, self.s["performance"] or
                            ['VIEW3D_READY {"gameplay":[138,300]}'])
            return
        request = json.loads(raw)
        run = self.s["runs"].get(request["action"], {})
        self._write_log(pid, run.get("before", []))
        self._write_log(pid, ['VIEW3D_READY {"gameplay":[138,300]}',
                              "VIEW3D_REQUEST " + json.dumps(
                                  {k: request[k] for k in
                                   ("action", "fixture", "id")})])
        self._write_log(pid, run.get("log", []))
        for name, data in run.get("hitch_files", {}).items():
            self.s["files"]["%s/%s" % (FILES, name)] = \
                data if isinstance(data, str) else json.dumps(data)
        if run.get("exits"):
            self.s["running"] = []

    # adb.

    def adb(self, argv):
        """(exit code, output) of one adb call."""
        self.s["calls"].append(list(argv))
        self.s["now_ms"] += 40
        args = list(argv)
        while args and args[0] in ("-H", "-P", "-s"):
            args = args[2:]
        text = " ".join(args)
        for hook in list(self.hooks):
            if hook[0] in text:
                self.hooks.remove(hook)
                hook[1]()
                break
        for failure in self.s["failures"]:
            if failure[0] in text and failure[2] > 0:
                failure[2] -= 1
                return 1, failure[1]
        if args[0] == "shell":
            return self._shell(" ".join(args[1:]))
        return getattr(self, "_" + args[0])(args[1:])

    def _devices(self, _args):
        return 0, "List of devices attached\n%s\n\n" % "\n".join(
            "%-22s %s %s transport_id:%d" % (*row, i + 1)
            for i, row in enumerate(self.s["rows"]))

    def _version(self, _args):
        return 0, "Android Debug Bridge version 1.0.41\nVersion 36.0.0\n"

    def _connect(self, args):
        if self.s["hw_serial_after_connect"] is not None:
            self.s["hw_serial"] = self.s["hw_serial_after_connect"]
        return 0, "connected to %s\n" % args[0]

    def _reconnect(self, _args):
        return 0, "reconnecting\n"

    def _install(self, args):
        self.s["installed"] = Path(args[-1]).read_bytes().decode("latin-1")
        self.s["packages"].append(device_mod.BENCHMARK_PACKAGE)
        return 0, "Performing Streamed Install\nSuccess\n"

    def _push(self, args):
        self.s["files"][args[1]] = Path(args[0]).read_text(encoding="utf-8")
        return 0, "%s: 1 file pushed.\n" % args[0]

    def _pull(self, args):
        data = self.s["installed"] if args[0].endswith("/base.apk") \
            else self.s["files"].get(args[0])
        if data is None or self.s["pull_exit"]:
            return 1, "adb: error: failed to stat remote object\n"
        Path(args[1]).write_bytes(data.encode("latin-1"))
        return 0, "%s: 1 file pulled.\n" % args[0]

    def _logcat(self, args):
        since, pid, minimum = None, None, "V"
        for i, arg in enumerate(args):
            if arg == "-T":
                since = args[i + 1]
            if arg.startswith("--pid="):
                pid = int(arg[6:])
        entries = [e for e in self.s["log"] if pid is None or e[1] == pid]
        if since is not None and since.isdigit():
            entries = entries[-int(since):]  # digits are a line count
        elif since is not None:
            seconds, fraction = since.split(".")
            start = int(seconds) * 1000 + int(fraction[:3])
            newer = [i for i, e in enumerate(entries) if e[0] >= start]
            # logd starts one entry too early.
            entries = entries[max(newer[0] - 1, 0):] if newer else []
        lines = ["--------- beginning of main"] if entries else []
        for time_ms, owner, priority, message in entries:
            if self.s["epoch_format"]:
                lines.append("%19d.%03d %5d %5d %s %-8s: %s" % (
                    time_ms // 1000, time_ms % 1000, owner, owner + 18,
                    priority, "godot", message))
            else:
                lines.append("12-31 08:00:00.123 %5d %5d %s %-8s: %s" % (
                    owner, owner + 18, priority, "godot", message))
        return 0, "".join(line + "\n" for line in lines)

    def _shell(self, command):
        words = shlex.split(command)
        name = " ".join(words[:2])
        if name == "getprop ro.serialno":
            return 0, self.s["hw_serial"] + "\n"
        if words[0] == "getprop":
            return 0, ("[ro.product.manufacturer]: [Fake]\n"
                       "[ro.product.model]: [Fake Tablet]\n"
                       "[ro.product.device]: [fake]\n"
                       "[ro.build.version.release]: [14]\n"
                       "[ro.build.version.sdk]: [34]\n"
                       "[ro.product.cpu.abi]: [arm64-v8a]\n"
                       "[ro.hardware]: [fakehw]\n")
        if words[0] == "date":
            return 0, (self.s["date_output"] or "%d.%03d456789" % divmod(
                self.s["now_ms"], 1000)) + "\n"
        if words[0] == "pidof":
            pids = self.s["running"]
            return (0, " ".join(map(str, pids)) + "\n") if pids else (1, "")
        if name == "pm path":
            if self.s["installed"] is None or self.s["pm_broken"]:
                return 1, ""  # says nothing in both cases
            return 0, "package:/data/app/~~fA1==/%s-Zz==/base.apk\n" % words[2]
        if name == "pm list":
            if self.s["pm_broken"]:
                return 0, ""
            return 0, "".join("package:%s\n" % p for p in self.s["packages"])
        if name == "dumpsys package":
            return 0, "  versionCode=22001 minSdk=24\n  versionName=0.22.1\n"
        if name == "dumpsys SurfaceFlinger":
            return 0, "GLES: ARM, Mali-G710, OpenGL ES 3.2\n"
        if words[0] == "dumpsys":
            return 0, "fake dumpsys\n"
        if words[0] == "sha256sum":
            data = self.s["installed"] if words[1].endswith("/base.apk") \
                else self.s["files"].get(words[1])
            if self.s["sha256sum_exit"] or data is None:
                return 1, "sha256sum: %s: No such file\n" % words[1]
            digest = hashlib.sha256(data.encode("latin-1")).hexdigest()
            return 0, "%s  %s\n" % (self.s["remote_sha"] or digest, words[1])
        if name == "am start":
            self._start_app()
            return 0, "Starting: Intent { cmp=... }\n"
        if name == "am force-stop":
            if self.s["force_stop_exit"]:
                return self.s["force_stop_exit"], "Error: closed\n"
            if self.s["force_stop_works"]:
                self.s["running"] = []
            return 0, ""
        if words[0] == "mkdir":
            return 0, ""
        if words[0] == "mv":
            self.s["files"][words[2]] = self.s["files"].pop(words[1])
            return 0, ""
        if words[0] == "ls":
            return 0, "".join(sorted(
                path[len(words[-1]) + 1:] + "\n" for path in self.s["files"]
                if path.startswith(words[-1] + "/")))
        if words[0] == "rm":
            # A quoted pattern is a plain name; only a bare one expands.
            for path in list(self.s["files"]):
                if path not in self.s["undeletable"] and (
                        path == words[-1] or "'" not in command and
                        fnmatch.fnmatch(path, words[-1])):
                    del self.s["files"][path]
            return 0, ""
        raise AssertionError("unexpected shell command: " + command)

    def commands(self, text):
        """Indexes of the calls that contain ``text``."""
        return [i for i, argv in enumerate(self.s["calls"])
                if text in " ".join(argv)]


def fake_adb_main(state_path, argv):
    """The fake as a real program, for the end-to-end test."""
    device = FakeDevice(json.loads(Path(state_path).read_text("utf-8")))
    code, output = device.adb(argv)
    Path(state_path).write_text(json.dumps(device.s), encoding="utf-8")
    sys.stdout.write(output)
    return code


class FakeClock:
    def __init__(self):
        self.now = 0.0

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.now += float(seconds)


class FakeScanBackend:
    """Stage B backend stub: only the process scan is used by benchmark."""

    def __init__(self, conflicts=()):
        self._conflicts = list(conflicts)

    def scan_processes(self, root, current_pid):
        return True, "", list(self._conflicts)


def release_apk(marker=b"", library="libsentry.android.release.so"):
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        # ZipInfo has a fixed time, so equal contents give equal bytes.
        archive.writestr(zipfile.ZipInfo("AndroidManifest.xml"),
                         b"manifest" + marker)
        archive.writestr(zipfile.ZipInfo("lib/arm64-v8a/" + library), b"so")
    return buffer.getvalue()


class FixtureTestCase(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="vlacky-device-test-")
        self.addCleanup(temporary.cleanup)
        self.base = Path(temporary.name).resolve()
        self.platform = "win32" if WINDOWS else "linux"
        self.root = self.base / "repo"
        (self.root / "updates").mkdir(parents=True)
        (self.root / "updates" / "release.json").write_text(
            json.dumps({"version": "0.22.1", "version_code": 22001}),
            encoding="utf-8")
        self.jdk = d1t.make_jdk(self.base / "jdk17", self.platform)
        self.sdk = d1t.make_sdk(self.base / "sdk", self.platform)
        self.tmp = self.base / "tmp"
        self.locktemp = self.base / "locktemp"
        for path in (self.tmp, self.locktemp, self.base / "home"):
            path.mkdir()
        self.godot = self.base / "godot"
        self.godot.write_bytes(b"fake-godot")
        self.adb = self.base / "fake-adb"
        self.git = d1t.FakeGit(tracked=["project.godot"])
        self.clock = FakeClock()
        self.device = FakeDevice()
        self.package = device_mod.BENCHMARK_PACKAGE
        self.supplied_cert = self.installed_cert = "11" * 32
        patcher = unittest.mock.patch.object(subprocess, "run", self._run)
        patcher.start()
        self.addCleanup(patcher.stop)

    def _run(self, argv, **kwargs):
        if argv[0] != str(self.adb):
            return REAL_RUN(argv, **kwargs)
        self.assertNotIn("ANDROID_ADB_SERVER_PORT", kwargs["env"])
        self.assertNotIn("VLACKY_ADB_LOCK_TOKEN", kwargs["env"])
        code, output = self.device.adb(argv[1:])
        return subprocess.CompletedProcess(argv, code, output.encode("utf-8"))

    def which(self, command):
        return shutil.which(command) if command in (
            "powershell", "pwsh", "powershell.exe", "wslpath") else None

    def environ(self, **extra):
        env = dict(os.environ)
        env.update({
            "APPDATA": str(self.base), "LOCALAPPDATA": str(self.base),
            "HOME": str(self.base / "home"),
            "XDG_DATA_HOME": str(self.base),
            "TMPDIR": str(self.tmp), "TEMP": str(self.tmp),
            "TMP": str(self.tmp), "GODOT_CONSOLE": str(self.godot),
            "JAVA_HOME": str(self.jdk), "ANDROID_HOME": str(self.sdk),
        })
        env.update(extra)
        return env

    def tool_runner(self, argv):
        """aapt and apksigner; the installed APK is known by its name."""
        text = " ".join(map(str, argv))
        if "badging" in argv:
            return 0, ["package: name='%s' versionCode='22001' "
                       "versionName='0.22.1'" % self.package]
        self.assertIn("--print-certs", argv)
        cert = self.installed_cert if "vlacky-installed-apk" in text \
            else self.supplied_cert
        return (0, ["Signer #1 certificate SHA-256 digest: " + cert]) \
            if cert else (1, ["DOES NOT VERIFY"])

    def supplied_apk(self, content=None):
        apk = self.base / "my build.apk"
        apk.write_bytes(release_apk() if content is None else content)
        android_mod.write_apk_build_record(
            apk, runner.Provenance(commit=HEAD_SHA, dirty=False,
                                   status="verified"), GODOT_VERSION_LINE)
        return apk

    def kwargs(self, **extra):
        kwargs = dict(
            device="FAKE-001", environ=self.environ(),
            platform_name=self.platform, which=self.which,
            user_reader=lambda: "",
            version_runner=lambda godot: (0, GODOT_VERSION_LINE + "\n", ""),
            adb_override=str(self.adb), lock_temp_root=self.locktemp,
            retry_delay=0.0, server_checker=lambda *_args: None)
        # Under WSL "auto" means the Windows holder, which has its own
        # tests; the commands are tested with the lock of this system.
        kwargs["lock_backend"] = "holder" if WINDOWS else "native"
        kwargs.update(extra)
        return kwargs

    def capture(self, function, **kwargs):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            code = function(**kwargs)
        self.assert_no_forbidden()
        return code, out.getvalue(), err.getvalue()

    def assert_no_forbidden(self):
        for argv in self.device.s["calls"]:
            text = " ".join(argv)
            self.assertNotRegex(
                text, r"kill-server|start-server|uninstall|pm clear|"
                r"cz\.vlacky\.hra(?!\.benchmark)")

    def lock(self, serials=("FAKE-001",), aliases=(), **extra):
        options = dict(environ=self.environ(), platform_name=self.platform,
                       which=self.which, temp_root=self.locktemp,
                       backend="holder" if WINDOWS else "native")
        options.update(extra)
        lock = device_mod.create_device_lock(serials, aliases, **options)
        self.addCleanup(lock.release)
        return lock

    def lock_files(self):
        return sorted(p.name for p in self.locktemp.iterdir()
                      if not p.name.endswith(".guard"))

    def steal_lock(self):
        """Another owner replaces our record behind our back."""
        for name in self.lock_files():
            path = self.locktemp / name
            record = json.loads(path.read_text(encoding="utf-8-sig"))
            record["token"] = "someone-else"
            path.write_text(json.dumps(record), encoding="utf-8")


def with_signals(function):
    """Run with the handlers of a command, as every session does."""
    restore = runner._install_signal_handlers()
    try:
        return function()
    finally:
        restore()


class LockTests(FixtureTestCase):
    """The lock of this system: the holder on Windows, else native."""

    def test_second_owner_refused_until_release(self):
        first = self.lock()
        first.acquire()
        first.assert_alive()
        with self.assertRaisesRegex(device_mod.DeviceLockError,
                                    "locked for measurement"):
            self.lock().acquire()
        first.assert_alive()
        self.assertTrue(first.release())
        self.assertEqual(self.lock_files(), [])
        self.lock().acquire()

    def test_all_or_nothing(self):
        self.lock(["FAKE-HW-1"]).acquire()
        with self.assertRaises(device_mod.DeviceLockError):
            self.lock(["FAKE-001", "FAKE-HW-1"]).acquire()
        self.assertEqual(self.lock_files(), ["vlacky-adb-lock-FAKE-HW-1"])

    def test_stale_and_unreadable_records_are_replaced(self):
        for content in ("not json", json.dumps({
                "serial": "FAKE-001", "pid": 4194303,
                "start_time": "2020-01-01T00:00:00.0000000Z",
                "token": "dead"})):
            path = device_mod.lock_path_for(self.locktemp, "FAKE-001")
            path.write_text(content, encoding="utf-8")
            lock = self.lock()
            lock.acquire()
            self.assertTrue(lock.records[0].reclaimed)
            self.assertTrue(lock.release())

    def test_live_alias_refuses_and_leaves_nothing(self):
        other = self.lock([WIRELESS])
        other.acquire()
        with self.assertRaisesRegex(device_mod.DeviceLockError,
                                    "another connection of the same device"):
            self.lock(aliases=[WIRELESS]).acquire()
        self.assertEqual(len(self.lock_files()), 1)
        other.release()
        self.lock(aliases=[WIRELESS]).acquire()  # free alias: no obstacle
        self.assertEqual(self.lock_files(), ["vlacky-adb-lock-FAKE-001"])

    def test_dead_alias_record_does_not_refuse(self):
        device_mod.lock_path_for(self.locktemp, "OTHER").write_text(
            json.dumps({"serial": "OTHER", "pid": 4194303, "token": "dead",
                        "start_time": "2020-01-01T00:00:00.0000000Z"}),
            encoding="utf-8")
        self.lock(aliases=["OTHER"]).acquire()

    def test_changed_record_is_a_lost_lock(self):
        lock = self.lock()
        lock.acquire()
        self.steal_lock()
        with self.assertRaises(device_mod.DeviceLockLost):
            lock.assert_alive()
        self.assertFalse(lock.release())
        self.assertEqual(len(self.lock_files()), 1)  # not ours to remove

    def test_invalid_serial_rejected(self):
        for serials, aliases in ((["bad serial"], []), ([], []),
                                 (["FAKE-001"], ["a,b"])):
            with self.assertRaises(device_mod.DeviceUsageError):
                self.lock(serials, aliases)

    def test_wsl_without_interop_refused(self):
        lock = self.lock(environ=self.environ(WSL_DISTRO_NAME="Ubuntu"),
                         platform_name="linux", which=lambda _name: None,
                         backend="auto")
        with self.assertRaisesRegex(device_mod.DeviceLockError,
                                    "WSL interop unavailable"):
            lock.acquire()


class HolderProcessTests(FixtureTestCase):
    """HolderDeviceLock against real child processes that misbehave."""

    ANSWER = ("import json,sys\n"
              "path = %r\n"
              "json.dump({'serial':'FAKE-001','pid':1,'start_time':'x',"
              "'token':'T'}, open(path,'w'))\n"
              "print(json.dumps({'ok':True,'locks':[{'serial':'FAKE-001',"
              "'path':path,'pid':1,'start_time':'x','token':'T'}]}),"
              "flush=True)\n")

    def holder(self, code, timeout=20.0, after_spawn=None):
        code = code.replace("ANSWER", self.ANSWER % str(
            device_mod.lock_path_for(self.locktemp, "FAKE-001")))
        self.spawned = []

        def spawn(_argv, **kwargs):
            self.spawned.append(subprocess.Popen(
                [sys.executable, "-c", code], **kwargs))
            if after_spawn:
                after_spawn()
            return self.spawned[0]

        lock = device_mod.HolderDeviceLock(
            ["FAKE-001"], (), lambda: ["holder"], self.environ(), spawn,
            timeout)
        self.addCleanup(lock.release)
        return lock

    def assert_ended(self):
        self.assertEqual(len(self.spawned), 1)
        self.assertIsNotNone(self.spawned[0].poll())

    def test_silent_holder_times_out(self):
        lock = self.holder("import sys,time\n"
                           "print('boom', file=sys.stderr, flush=True)\n"
                           "sys.stdin.read()", timeout=1.5)
        with self.assertRaisesRegex(device_mod.DeviceLockError,
                                    "did not answer within 1.5 s.*boom"):
            lock.acquire()
        self.assert_ended()

    def test_invalid_answers_end_the_holder(self):
        for answer in ("'hello'", "'null'", "'{\"ok\":true}'",
                       "'{\"ok\":true,\"locks\":[]}'", "''"):
            lock = self.holder("import sys\nprint(%s, flush=True)\n"
                               "sys.stdin.read()" % answer)
            with self.assertRaisesRegex(device_mod.DeviceLockError,
                                        "no valid answer"):
                lock.acquire()
            self.assert_ended()

    def test_interrupt_right_after_spawn_ends_the_holder(self):
        lock = self.holder("import sys\nsys.stdin.read()",
                           after_spawn=lambda: signal.raise_signal(
                               signal.SIGINT))
        with self.assertRaises(runner._Interrupted):
            with_signals(lock.acquire)
        self.assert_ended()

    def test_interrupt_while_waiting_ends_the_holder(self):
        lock = self.holder("import sys\nsys.stdin.read()")
        timer = threading.Timer(0.5, _thread.interrupt_main)
        timer.start()
        with self.assertRaises(runner._Interrupted):
            with_signals(lock.acquire)
        self.assert_ended()

    def test_good_release_is_confirmed(self):
        lock = self.holder("import os\nANSWER\nsys.stdin.read()\n"
                           "os.unlink(path)")
        lock.acquire()
        lock.assert_alive()
        self.assertTrue(lock.release())
        self.assert_ended()

    def test_unconfirmed_releases_are_reported(self):
        for end in ("",  # the record stays behind
                    "os.unlink(path); sys.exit(1)"):
            lock = self.holder("import os\nANSWER\nsys.stdin.read()\n" + end)
            lock.acquire()
            self.assertFalse(lock.release(), end)
            self.assert_ended()

    def test_holder_death_is_a_lost_lock(self):
        lock = self.holder("ANSWER\nsys.stdin.read()")
        lock.acquire()
        self.spawned[0].kill()
        self.spawned[0].wait(10)
        with self.assertRaises(device_mod.DeviceLockLost):
            lock.assert_alive()
        self.assertFalse(lock.release())

    @unittest.skipUnless(POSIX, "Windows paths need no translation")
    def test_wsl_record_path_comes_from_wslpath(self):
        """The mount point of Windows drives is configurable in WSL."""
        def fake_run(argv, **_kwargs):
            self.assertEqual(argv, ["/bin/wslpath", "-u", "D:\\t\\lock"])
            return subprocess.CompletedProcess(argv, 0, b"/drives/d/lock\n")

        lock = self.lock(which=lambda name: "/bin/" + name,
                         backend="holder", platform_name="linux")
        with unittest.mock.patch.object(subprocess, "run", fake_run):
            record, = lock._parse_answer(json.dumps({"ok": True, "locks": [{
                "serial": "FAKE-001", "path": "D:\\t\\lock", "pid": 1,
                "start_time": "x", "token": "T"}]}))
        self.assertEqual(record.path, Path("/drives/d/lock"))

    def test_holder_is_detached_from_console_interrupts(self):
        seen = {}

        def spawn(_argv, **kwargs):
            seen.update(kwargs)
            raise OSError("stop here")

        with self.assertRaises(device_mod.DeviceLockError):
            device_mod.HolderDeviceLock(["A"], (), lambda: [], {},
                                        spawn).acquire()
        if WINDOWS:
            self.assertEqual(seen["creationflags"],
                             subprocess.CREATE_NEW_PROCESS_GROUP)
        else:
            self.assertTrue(seen["start_new_session"])


@unittest.skipUnless(WINDOWS, "real PowerShell lock code is Windows-only")
class PowerShellLockTests(FixtureTestCase):
    def powershell(self, code, **popen):
        script = self.base / "script.ps1"
        script.write_text(
            "$ErrorActionPreference = 'Stop'\n. '%s'\n%s\n"
            % (REPO_ROOT / "tools" / "adb-lock-common.ps1", code),
            encoding="utf-8")
        process = subprocess.Popen(
            ["powershell", "-NoProfile", "-NonInteractive",
             "-ExecutionPolicy", "Bypass", "-File", str(script)],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT)
        self.addCleanup(process.stdout.close)
        self.addCleanup(process.wait, 30)
        self.addCleanup(process.stdin.close)
        return process

    def enter(self, serial):
        return "$lock = Enter-AdbDeviceLock -Serial '%s' -TempRoot '%s'" % (
            serial, self.locktemp)

    def hold(self, serial):
        process = self.powershell(
            self.enter(serial) + "\nWrite-Output HELD\n"
            "[Console]::In.ReadLine() | Out-Null\nExit-AdbDeviceLock $lock")
        self.assertEqual(process.stdout.readline().strip(), b"HELD")
        return process

    def test_python_refused_by_a_powershell_script(self):
        self.hold("FAKE-001")
        with self.assertRaisesRegex(device_mod.DeviceLockError,
                                    "locked for measurement"):
            self.lock().acquire()

    def test_powershell_script_refused_by_python(self):
        self.lock().acquire()
        process = self.powershell(self.enter("FAKE-001"))
        output, _ = process.communicate(timeout=60)
        self.assertNotEqual(process.returncode, 0)
        self.assertIn(b"locked for measurement", output)

    def test_device_locked_by_powershell_under_its_other_address(self):
        attributes = "product:gta4 model:SM_T500 device:gta4l"
        self.device.s["rows"] = [["FAKE-001", "device", attributes],
                                 [WIRELESS, "device", attributes]]
        self.hold(WIRELESS)
        code, _out, err = self.capture(device_mod.run_device,
                                       **self.kwargs())
        self.assertEqual(code, 1)
        self.assertIn("another connection of the same device", err)
        self.assertEqual(self.device.commands("shell"), [])

    def test_alias_locked_during_the_acquire(self):
        scripts = self.base / "scripts"
        scripts.mkdir()
        shutil.copy(REPO_ROOT / "tools" / "adb-lock-holder.ps1", scripts)
        common = (REPO_ROOT / "tools" / "adb-lock-common.ps1").read_text(
            encoding="utf-8-sig")
        (scripts / "adb-lock-common.ps1").write_text(common + r"""
$script:original = ${function:Enter-AdbDeviceLock}
function Enter-AdbDeviceLock {
    param([string]$Serial, [string]$TempRoot)
    $lock = & $script:original -Serial $Serial -TempRoot $TempRoot
    $text = [IO.File]::ReadAllText($lock.Path)
    [IO.File]::WriteAllText((Get-AdbLockPath -Serial 'OTHER' -TempRoot $TempRoot), $text)
    return $lock
}
""", encoding="utf-8-sig")
        with unittest.mock.patch.object(device_mod, "SCRIPTS_DIR", scripts):
            with self.assertRaisesRegex(device_mod.DeviceLockError,
                                        "'OTHER' .another connection"):
                self.lock(aliases=["OTHER"]).acquire()
        self.assertEqual(self.lock_files(), ["vlacky-adb-lock-OTHER"])

    def test_killed_holder_leaves_a_replaceable_record(self):
        lock = self.lock()
        lock.acquire()
        lock._proc.kill()
        lock._proc.wait(timeout=10)
        with self.assertRaises(device_mod.DeviceLockLost):
            lock.assert_alive()
        self.assertFalse(lock.release())
        again = self.lock()
        again.acquire()
        self.assertTrue(again.records[0].reclaimed)

    def test_path_with_diacritics(self):
        self.locktemp = self.base / "zámek ěšč"
        self.locktemp.mkdir()
        lock = self.lock()
        lock.acquire()
        lock.assert_alive()
        self.assertTrue(lock.release())


@unittest.skipUnless(POSIX, "the native lock is POSIX-only")
class NativeLockTests(FixtureTestCase):
    def test_no_token_inheritance(self):
        first = self.lock()
        first.acquire()
        with self.assertRaises(device_mod.DeviceLockError):
            self.lock(environ=self.environ(
                VLACKY_ADB_LOCK_TOKEN=first.records[0].token)).acquire()

    def test_alias_locked_during_the_acquire(self):
        lock = self.lock(aliases=["OTHER"])
        original = lock._acquire_one

        def acquire_one(serial):
            original(serial)
            self.lock(["OTHER"]).acquire()

        lock._acquire_one = acquire_one
        with self.assertRaisesRegex(device_mod.DeviceLockError, "'OTHER'"):
            lock.acquire()
        self.assertEqual(self.lock_files(), ["vlacky-adb-lock-OTHER"])

    def test_owner_is_compared_by_exact_start_ticks(self):
        start = device_mod._proc_start_time(os.getpid())
        self.assertRegex(start, r"^ticks:\d+$")
        record = {"pid": os.getpid(), "start_time": start}
        self.assertTrue(device_mod._record_owner_alive(record))
        record["start_time"] = start + "1"
        self.assertFalse(device_mod._record_owner_alive(record))


class AdbClientTests(FixtureTestCase):
    def client(self, device="FAKE-001", **kwargs):
        return device_mod.AdbClient(str(self.adb), device,
                                    environ=self.environ(),
                                    retry_delay=0.0, **kwargs)

    def test_forbidden_commands_refused_before_execution(self):
        for arguments in (
                ["kill-server"], ["start-server"],
                ["uninstall", "cz.vlacky.hra.benchmark"],
                ["shell", "pm", "clear", "cz.vlacky.hra.benchmark"],
                ["shell", "pm", "path", "cz.vlacky.hra"],
                ["shell", "am", "start", "-n", "cz.vlacky.hra/x"],
                ["shell", "ls", "/sdcard/Android/data/cz.vlacky.hra/files"],
                ["shell", "echo", "cz.vlacky.hra.benchmark",
                 "cz.vlacky.hra"]):
            with self.assertRaises(device_mod.DeviceError,
                                   msg=str(arguments)):
                self.client().run_raw(arguments)
        self.assertEqual(self.device.s["calls"], [])

    def test_server_is_explicit_and_never_inherited(self):
        client = device_mod.AdbClient(
            str(self.adb), "FAKE-001", environ=self.environ(
                ADB_SERVER_SOCKET="tcp:9.9.9.9:1",
                ANDROID_ADB_SERVER_PORT="1", VLACKY_ADB_LOCK_TOKEN="x"))
        client.run_raw(["devices"], with_device=False)
        self.assertEqual(self.device.s["calls"][-1], ["devices"])
        self.client(server="192.168.1.9:5037").run_raw(["version"])
        self.assertEqual(self.device.s["calls"][-1], [
            "-H", "192.168.1.9", "-P", "5037", "-s", "FAKE-001", "version"])
        for bad in ("localhost", "host:0", "host:70000", ":5037", "a:b:c"):
            with self.assertRaises(device_mod.DeviceUsageError, msg=bad):
                device_mod.parse_adb_server(bad)

    def test_shell_arguments_quoted_for_device(self):
        argv = self.client().build_argv(
            ["shell", "rm", "-f", "/data/x y/hitch-*.json", "/a/~~b+c/d.apk"])
        self.assertEqual(argv[-2:], ["'/data/x y/hitch-*.json'",
                                     "/a/~~b+c/d.apk"])

    def test_retry_probes_the_server_and_reconnects_by_address(self):
        self.device.s["failures"] = [["logcat", "error: device offline", 1]]
        probes = []
        result = self.client(WIRELESS, server_probe=lambda: probes.append(
            len(self.device.s["calls"]))).retry(["logcat", "-d"])
        self.assertEqual((result.code, result.attempts), (0, 2))
        self.assertIn("connect " + WIRELESS, result.reconnect)
        self.assertEqual(probes, [1])  # before the reconnect

    def test_reconnect_to_another_device_stops(self):
        self.device.s.update(
            failures=[["date", "error: device offline", 1]],
            hw_serial_after_connect="FAKE-HW-2")
        client = self.client(WIRELESS)
        client.hardware_serial = "FAKE-HW-1"
        client.verify_hardware_serial()
        with self.assertRaisesRegex(device_mod.DeviceError,
                                    "leads to another device"):
            client.shell("date", "+%s")
        self.assertEqual(len(self.device.commands("date")), 1)

    def test_unreadable_serial_after_reconnect_runs_nothing(self):
        self.device.s["failures"] = [
            ["date", "error: device offline", 1],
            ["ro.serialno", "error: device offline", 9]]
        client = self.client(WIRELESS)
        client.hardware_serial = "FAKE-HW-1"
        with self.assertRaisesRegex(device_mod.DeviceError, "offline"):
            client.shell("date", "+%s")
        self.assertEqual(len(self.device.commands("date")), 1)


class FakeSmartServer:
    """Real adb wire format: a raw OKAY status, then a 4-hex length frame
    whose payload is the version as hex (``0029`` = 41)."""

    def __init__(self, version):
        self.version = version
        self.requests = []
        self._socket = socket.socket()
        self._socket.bind(("127.0.0.1", 0))
        self._socket.listen(4)
        self._socket.settimeout(10)
        self.address = "127.0.0.1:%d" % self._socket.getsockname()[1]
        self._thread = threading.Thread(target=self._serve, daemon=True)

    def __enter__(self):
        self._thread.start()
        return self

    def __exit__(self, *_args):
        self._socket.close()

    def _serve(self):
        try:
            while True:
                connection, _address = self._socket.accept()
                with connection:
                    header = connection.recv(4)
                    if not header:
                        continue  # refused before it asked anything
                    length = int(header.decode("ascii"), 16)
                    self.requests.append(connection.recv(length))
                    connection.sendall(b"OKAY0004%04x" % self.version)
        except (OSError, ValueError):
            pass


def in_wsl():
    return device_mod.is_wsl(os.environ, sys.platform) and \
        shutil.which("powershell.exe") is not None


@unittest.skipUnless(sys.platform.startswith("linux"), "needs /proc")
class BridgeCallerTests(FixtureTestCase):
    """Who may use the bridge: real sockets and the real /proc/net/tcp."""

    def ask(self):
        """(answer, whether a helper started, last_error)"""
        marker = self.base / "started"
        bridge = device_mod.WindowsAdbBridge(
            [sys.executable, "-c", "import sys; open(sys.argv[1], 'w'); "
             "print('answer', end='')", str(marker)], os.environ)
        self.addCleanup(bridge.close)
        host, port = bridge.address.split(":")
        with socket.create_connection((host, int(port)), 20) as connection:
            answer = connection.recv(100)
        return answer, marker.exists(), bridge.last_error

    def test_own_user_is_served(self):
        self.assertEqual(self.ask(), (b"answer", True, ""))

    def test_another_user_is_refused_without_a_helper(self):
        with unittest.mock.patch.object(os, "getuid",
                                        return_value=os.getuid() + 1):
            answer, started, error = self.ask()
        self.assertEqual((answer, started), (b"", False))
        self.assertIn("refused", error)

    def test_undeterminable_user_is_refused_without_a_helper(self):
        empty = self.base / "tcp"
        empty.write_text("header\n", encoding="ascii")
        for table in (empty, self.base / "missing"):
            with unittest.mock.patch.object(device_mod, "PROC_NET_TCP",
                                            str(table)):
                answer, started, error = self.ask()
            self.assertEqual((answer, started), (b"", False), table)
            self.assertIn("refused", error)

    def test_failed_lookups_do_not_end_a_live_upload(self):
        bridge = device_mod.WindowsAdbBridge(
            [sys.executable, "-c", "import sys; "
             "print(len(sys.stdin.buffer.read()), end='')"], os.environ)
        self.addCleanup(bridge.close)
        lookups = []

        def flaky(_connection):  # admitted, then two of three fail
            lookups.append(1)
            return os.getuid() if len(lookups) % 3 == 1 else None

        host, port = bridge.address.split(":")
        with unittest.mock.patch.object(device_mod, "_client_uid", flaky), \
                socket.create_connection((host, int(port)), 20) as connection:
            connection.sendall(b"first")
            deadline = time.monotonic() + 15
            while len(lookups) < 6 and time.monotonic() < deadline:
                time.sleep(0.05)
            connection.sendall(b"second")
            connection.shutdown(socket.SHUT_WR)
            self.assertEqual(connection.recv(100), b"11")
        self.assertGreaterEqual(len(lookups), 6)

    def test_a_half_closed_client_is_known_and_a_closed_one_is_not(self):
        with socket.create_server(("127.0.0.1", 0)) as listener:
            client = socket.create_connection(listener.getsockname(), 20)
            with listener.accept()[0] as connection:
                client.shutdown(socket.SHUT_WR)
                self.assertEqual(device_mod._client_uid(connection),
                                 os.getuid())
                client.close()
                self.assertIsNone(device_mod._client_uid(connection))


@unittest.skipUnless(WINDOWS or in_wsl(), "needs PowerShell on Windows")
class BridgeTests(FixtureTestCase):
    """adb-bridge.ps1 for real, against a fake server on a random port."""

    # echo: answers with what it got, after the client ended its direction;
    # slow: then sends six pieces 0.6 s apart; silent: then nothing;
    # stall: never reads; flood: sends without end.
    SERVER = r"""
param([string]$Mode, [string]$Address, [int]$Port)
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Parse($Address), $Port)
$listener.Start()
[Console]::Out.WriteLine($listener.LocalEndpoint.Port)
[Console]::Out.WriteLine((Get-Process -Id $PID).Path)
while ($true) {
    $client = $listener.AcceptTcpClient()
    $stream = $client.GetStream()
    $memory = [IO.MemoryStream]::new()
    try {
        if ($Mode -eq 'flood') {
            $block = [byte[]]::new(65536)
            while ($true) { $stream.Write($block, 0, $block.Length) }
        }
        if ($Mode -eq 'stall') { Start-Sleep 600 }
        $stream.CopyTo($memory, 1048576)
        if ($Mode -eq 'silent') { Start-Sleep 600 }
        if ($Mode -eq 'slow') {
            foreach ($value in 1..6) {
                Start-Sleep -Milliseconds 600
                $stream.WriteByte($value)
            }
        } else {
            $memory.Position = 0
            $memory.CopyTo($stream, 1048576)
        }
    } catch { }
    [Console]::Out.WriteLine($memory.Length)
    $client.Close()
}
"""

    def argv(self, name):
        return device_mod._powershell_script_argv(
            name, environ=os.environ, platform_name=self.platform,
            which=shutil.which)

    def setUp(self):
        super().setUp()
        (self.base / "server.ps1").write_text(self.SERVER, encoding="utf-8")
        if WINDOWS:  # the class is used in WSL only; no uid here
            for target, name in ((os, "getuid"), (device_mod, "_client_uid")):
                patcher = unittest.mock.patch.object(
                    target, name, return_value=1, create=True)
                patcher.start()
                self.addCleanup(patcher.stop)

    def server(self, mode="echo", address="127.0.0.1", port=0, x86=False):
        """(port, executable, stdout) of a new fake server."""
        with unittest.mock.patch.object(device_mod, "SCRIPTS_DIR",
                                        self.base):
            argv = self.argv("server.ps1")
        if x86:  # a different executable that runs the same script
            argv[0] = re.sub("(?i)system32", "SysWOW64", argv[0])
        server = subprocess.Popen(argv + [mode, address, str(port)],
                                  stdin=subprocess.DEVNULL,
                                  stdout=subprocess.PIPE)
        self.addCleanup(server.stdout.close)
        self.addCleanup(server.wait)
        self.addCleanup(server.kill)
        return (int(server.stdout.readline()),
                server.stdout.readline().decode().strip(), server.stdout)

    def bridge(self, port, executable, *extra):
        bridge = device_mod.WindowsAdbBridge(
            self.argv(device_mod.BRIDGE_SCRIPT_NAME) + [
                "-TestPort", str(port), "-TestExecutable", executable,
                *extra], os.environ)
        self.addCleanup(bridge.close)
        return bridge

    def connect(self, bridge):
        host, port = bridge.address.split(":")
        connection = socket.create_connection((host, int(port)), 60)
        self.addCleanup(connection.close)
        return connection

    def block_upload(self, bridge):
        """A client whose upload no longer moves, and its helper."""
        connection = self.connect(bridge)
        connection.settimeout(3)
        with self.assertRaises(socket.timeout):
            while True:
                connection.sendall(bytes(1 << 20))
        helper, = bridge._active
        return connection, helper

    def assert_idle(self, bridge, seconds):
        deadline = time.monotonic() + seconds
        while bridge._active and time.monotonic() < deadline:
            time.sleep(0.05)
        self.assertEqual(bridge._active, {})

    def echo(self, bridge, data):
        host, port = bridge.address.split(":")
        with socket.create_connection((host, int(port)), 60) as connection:
            def send():
                connection.sendall(data)
                connection.shutdown(socket.SHUT_WR)

            sender = threading.Thread(target=send)
            sender.start()
            answer = bytearray()
            while True:
                chunk = connection.recv(1 << 20)
                if not chunk:
                    break
                answer += chunk
            sender.join()
        return bytes(answer)

    def test_bytes_survive_both_directions_and_half_close(self):
        bridge = self.bridge(*self.server()[:2])
        # Every byte value, line ends and ^Z in all pairs, then random.
        every = bytes(b for a in range(256) for c in range(256)
                      for b in (a, c))
        for data in (b"\x00", b"\r\n\x1a", every, os.urandom(8 << 20)):
            self.assertTrue(self.echo(bridge, data) == data, len(data))
        self.assertEqual(bridge.last_error, "")

    def test_only_the_sdk_adb_is_accepted(self):
        port, _executable, output = self.server()
        bridge = self.bridge(port, r"C:\sdk\platform-tools\adb.exe")
        with self.assertRaises(ConnectionError):
            if self.echo(bridge, b"host:version") == b"":
                raise ConnectionError("closed without an answer")
        self.assertIn("is not the Windows SDK adb", bridge.last_error)
        self.assertEqual(int(output.readline()), 0)  # bytes it received

    def test_a_listener_on_another_address_does_not_matter(self):
        port, executable, _output = self.server()
        other = self.server(address="127.0.0.2", port=port, x86=True)[1]
        self.assertNotEqual(other.lower(), executable.lower())
        bridge = self.bridge(port, executable)
        self.assertEqual(self.echo(bridge, b"request"), b"request")
        self.assertEqual(bridge.last_error, "")
        # The right executable only listens elsewhere: still refused.
        bridge = self.bridge(port, other)
        try:
            self.assertEqual(self.echo(bridge, b"request"), b"")
        except ConnectionError:
            pass
        self.assertIn("is not the Windows SDK adb", bridge.last_error)

    def test_a_slow_answer_outlasts_the_idle_limit(self):
        bridge = self.bridge(*self.server("slow")[:2],
                             "-IdleMilliseconds", "1500")
        start = time.monotonic()
        self.assertEqual(self.echo(bridge, b"x"), bytes(range(1, 7)))
        self.assertGreater(time.monotonic() - start, 3)

    def test_a_silent_server_is_left_after_the_idle_limit(self):
        bridge = self.bridge(*self.server("silent")[:2],
                             "-IdleMilliseconds", "1500")
        start = time.monotonic()
        self.assertEqual(self.echo(bridge, b"x"), b"")
        self.assertLess(time.monotonic() - start, 15)

    @unittest.skipIf(WINDOWS, "needs /proc")
    def test_a_client_gone_during_a_blocked_upload_ends_the_helper(self):
        for reset in (False, True):
            bridge = self.bridge(*self.server("stall")[:2])
            connection, helper = self.block_upload(bridge)
            if reset:
                connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER,
                                      struct.pack("ii", 1, 0))
            connection.close()
            self.assert_idle(bridge, 5)
            self.assertIsNotNone(helper.poll())

    def test_close_is_bounded_with_blocked_transfers(self):
        # On Windows, where the class is not used, a shutdown does not wake
        # a blocked send.
        for mode in ("stall",) if WINDOWS else ("stall", "flood"):
            bridge = self.bridge(*self.server(mode)[:2])
            if mode == "stall":
                _connection, helper = self.block_upload(bridge)
            else:
                connection = self.connect(bridge)
                connection.recv(1)
                time.sleep(2)  # the client reads no more: all buffers fill
                helper, = bridge._active
            start = time.monotonic()
            bridge.close()
            self.assertLess(time.monotonic() - start, 6, mode)
            self.assertIsNotNone(helper.poll())
            self.assert_idle(bridge, 5)

    def test_no_server_is_not_started(self):
        with socket.socket() as unused:
            unused.bind(("127.0.0.1", 0))
            bridge = self.bridge(unused.getsockname()[1], "adb.exe")
            try:
                self.assertEqual(self.echo(bridge, b"x"), b"")
            except ConnectionError:
                pass
        self.assertIn("no adb server runs on Windows", bridge.last_error)

    def test_close_ends_open_connections_and_helpers(self):
        bridge = self.bridge(*self.server()[:2])
        host, port = bridge.address.split(":")
        with socket.create_connection((host, int(port)), 60) as connection:
            connection.sendall(b"never finished")
            for _attempt in range(100):
                if bridge._active:
                    break
                time.sleep(0.05)
            helper, = bridge._active
            bridge.close()
            self.assertIsNotNone(helper.poll())
            try:
                self.assertEqual(connection.recv(1), b"")
            except ConnectionError:
                pass
        with self.assertRaises(OSError):
            socket.create_connection((host, int(port)), 2).close()


class ServerTests(FixtureTestCase):
    def check(self, address, **kwargs):
        return device_mod.check_adb_server(str(self.adb), address,
                                           self.environ(), **kwargs)

    def test_versions_must_match(self):
        with FakeSmartServer(41) as server:
            self.assertEqual(self.check(server.address), "1.0.41")
        with FakeSmartServer(9) as server:
            with self.assertRaisesRegex(device_mod.DeviceError,
                                        "version 1.0.9 .*client is 1.0.41"):
                self.check(server.address)
            self.assertEqual(server.requests, [b"host:version"])
        self.assertEqual(self.device.s["calls"], [["version"]] * 2)

    def test_no_server_means_client_may_start_one(self):
        def refused(_address, timeout=None):
            raise ConnectionRefusedError("refused")

        self.assertIsNone(self.check(
            "127.0.0.1:5037", connector=refused, platform_name="win32",
            process_resolver=lambda port: self.fail("nothing listens")))

    def test_default_endpoint_covers_both_loopbacks_on_posix(self):
        asked = []

        def connect(answers):
            def connector(address, timeout=None):
                asked.append(address)
                answer = answers[address[0]]
                if isinstance(answer, OSError):
                    raise answer
                host, port = answer.split(":")
                return socket.create_connection((host, int(port)), 5)
            return connector

        def probe(ipv4, ipv6, platform="linux"):
            return device_mod.probe_adb_server(
                str(self.adb), None, self.environ(), platform_name=platform,
                connector=connect({"127.0.0.1": ipv4, "::1": ipv6}))

        refused = ConnectionRefusedError("refused")
        self.assertIsNone(probe(refused, refused))
        self.assertEqual(asked, [("127.0.0.1", 5037), ("::1", 5037)])
        self.assertIsNone(probe(refused, OSError(errno.EADDRNOTAVAIL, "")))
        with self.assertRaises(device_mod.DeviceError):
            probe(refused, OSError(errno.ETIMEDOUT, ""))
        with FakeSmartServer(9) as other, FakeSmartServer(41) as ours:
            for ipv4 in (refused, ours.address):
                with self.assertRaisesRegex(device_mod.DeviceError,
                                            "at ::1:5037 is version 1.0.9"):
                    probe(ipv4, other.address)
            self.assertEqual(probe(refused, ours.address), "1.0.41")
        del asked[:]
        self.assertIsNone(probe(refused, refused, "win32"))
        self.assertEqual(asked, [("127.0.0.1", 5037)])

    def test_windows_default_endpoint_requires_our_adb_executable(self):
        with FakeSmartServer(41) as server:
            def connect(_address, timeout=None):
                host, port = server.address.split(":")
                return socket.create_connection((host, int(port)), 5)

            def check(path):
                return self.check("127.0.0.1:5037", connector=connect,
                                  platform_name="win32",
                                  process_resolver=lambda port: path)

            with self.assertRaisesRegex(device_mod.DeviceError,
                                        "different adb executable"):
                check(r"C:\other\adb.exe")
            with self.assertRaisesRegex(device_mod.DeviceError,
                                        "cannot identify"):
                check(None)
            self.assertEqual(check(str(self.adb)), "1.0.41")

    @unittest.skipUnless(WINDOWS, "Windows process lookup")
    def test_listening_process_lookup(self):
        with FakeSmartServer(41) as server:
            path = device_mod._windows_listening_exe(
                int(server.address.split(":")[1]), self.environ(), self.which)
        self.assertRegex(path or "", r"(?i)python[\d.]*\.exe$")


class SessionTests(FixtureTestCase):
    def run_device(self, **extra):
        return self.capture(device_mod.run_device, **self.kwargs(**extra))

    def test_device_command(self):
        self.device.s["installed"] = "bytes"
        code, out, err = self.run_device()
        self.assertEqual(code, 0, err)
        payload = json.loads(out)
        self.assertEqual(payload["Device"]["Status"], "verified")
        self.assertEqual(payload["Device"]["Gpu"], "Mali-G710")
        self.assertEqual(payload["LockedSerials"], ["FAKE-001"])
        self.assertEqual(payload["InstalledBenchmark"]["Sha256"],
                         hashlib.sha256(b"bytes").hexdigest())
        self.assertEqual(self.lock_files(), [])

    def test_offline_device_refused(self):
        for rows in ([["OTHER-1", "device", "product:x"]],
                     [["FAKE-001", "unauthorized", ""]]):
            self.device.s["rows"] = rows
            code, _out, err = self.run_device()
            self.assertEqual(code, 1)
            self.assertIn("not an authorized online device", err)

    def test_wireless_locks_address_and_hardware_serial(self):
        self.device.s["rows"][0][0] = WIRELESS
        code, out, err = self.run_device(device=WIRELESS)
        self.assertEqual(code, 0, err)
        self.assertEqual(json.loads(out)["LockedSerials"],
                         sorted([WIRELESS, "FAKE-HW-1"]))

    def test_wireless_without_serialno_refused(self):
        self.device.s["rows"][0][0] = WIRELESS
        for serial in ("", "unknown", "two words"):
            self.device.s["hw_serial"] = serial
            code, _out, err = self.run_device(device=WIRELESS)
            self.assertEqual(code, 1)
            self.assertIn("cannot read ro.serialno", err)

    def test_device_changed_while_locking_is_refused(self):
        self.device.s["rows"][0][0] = WIRELESS
        original = device_mod.DeviceLock.acquire

        def acquire(lock):
            original(lock)
            self.device.s["hw_serial"] = "FAKE-HW-2"

        with unittest.mock.patch.object(device_mod.DeviceLock, "acquire",
                                        acquire):
            code, _out, err = self.run_device(device=WIRELESS)
        self.assertEqual(code, 1)
        self.assertIn("leads to another device", err)

    def test_aliases_of_the_same_device(self):
        def row(serial, model="b", state="device"):
            return {"serial": serial, "state": state, "attrs": {
                "product": "a", "model": model, "device": "c"}}

        offline = {"serial": "OFF", "state": "offline", "attrs": {}}
        self.assertEqual(device_mod._alias_serials(
            "ME", [row("ME"), row("SAME"), row("OTHER", "x"), offline]),
            ["SAME", "OFF"])
        bare = {"serial": "ME", "state": "device", "attrs": {}}
        self.assertEqual(device_mod._alias_serials("ME", [bare]), [])
        with self.assertRaises(device_mod.DeviceError):
            device_mod._alias_serials("ME", [bare, row("SAME")])

    def test_server_probe_comes_first(self):
        def checker(_adb, server, _environ):
            self.assertIsNone(server)
            raise device_mod.DeviceError("version mismatch")

        code, _out, err = self.run_device(server_checker=checker)
        self.assertEqual(code, 1)
        self.assertIn("version mismatch", err)
        self.assertEqual(self.device.s["calls"], [])

    def test_windows_server_only_in_wsl(self):
        with unittest.mock.patch.object(device_mod, "is_wsl",
                                        lambda *_args: False):
            code, _out, err = self.run_device(server="windows")
        self.assertEqual(code, 2)
        self.assertIn("only for WSL", err)
        self.assertEqual(self.device.s["calls"], [])

    def run_over_bridge(self, checker):
        if WINDOWS:
            self.skipTest("the option exists only in WSL")
        bridges = []

        class Bridge(device_mod.WindowsAdbBridge):
            def __init__(bridge, argv, environ):
                self.assertIn("adb-bridge.ps1", " ".join(argv))
                super().__init__(argv, environ)
                bridge.closed_with = None
                bridges.append(bridge)

            def close(bridge):
                # The app is stopped and the lock released before.
                bridge.closed_with = self.lock_files()
                super().close()

        with unittest.mock.patch.multiple(
                device_mod, is_wsl=lambda *_args: True,
                WindowsAdbBridge=Bridge, _powershell_script_argv=lambda
                name, **_kwargs: [name]):
            result = self.run_device(server="windows",
                                     server_checker=checker)
        bridge, = bridges
        self.assertEqual(bridge.closed_with, [])
        host, port = bridge.address.split(":")
        with self.assertRaises(OSError):
            socket.create_connection((host, int(port)), 2).close()
        return bridge, result

    def test_windows_server_is_used_and_closed(self):
        seen = []
        bridge, (code, out, err) = self.run_over_bridge(
            lambda _adb, server, _environ, timeout: seen.append(server))
        self.assertEqual(code, 0, err)
        self.assertEqual(seen, [bridge.address])
        self.assertEqual(json.loads(out)["AdbServer"], "windows")
        for argv in self.device.s["calls"]:
            self.assertEqual(argv[:4], ["-H", "127.0.0.1", "-P",
                                        bridge.address.split(":")[1]])

    def test_windows_server_is_closed_after_a_failure(self):
        def refuse(*_args, **_kwargs):
            raise device_mod.DeviceError("closed early")

        def interrupt(*_args, **_kwargs):
            signal.raise_signal(signal.SIGINT)

        for checker, expected in ((refuse, 1), (interrupt, 130)):
            _bridge, (code, _out, _err) = self.run_over_bridge(checker)
            self.assertEqual(code, expected)

    def test_unconfirmed_release_fails_a_good_run(self):
        self.device.hooks = [["pm list", lambda: None]]
        original = device_mod.DeviceLock.release

        def release(lock):
            original(lock)
            return False

        with unittest.mock.patch.object(device_mod.DeviceLock, "release",
                                        release):
            code, _out, err = self.run_device()
        self.assertEqual(code, 1)
        self.assertIn("release could not be confirmed", err)

    def test_interrupts_during_the_acquire_leave_no_lock(self):
        for text in ("devices", "getprop"):
            self.device.hooks = [
                [text, lambda: signal.raise_signal(signal.SIGINT)]]
            code, _out, _err = self.run_device()
            self.assertEqual(code, 130)
            self.assertEqual(self.lock_files(), [])


class EvidenceAndReuseTests(FixtureTestCase):
    def evidence(self):
        return device_mod.get_installed_evidence(
            device_mod.AdbClient(str(self.adb), "FAKE-001",
                                 environ=self.environ(), retry_delay=0.0),
            device_mod.BENCHMARK_PACKAGE, self.tmp)

    def test_installed(self):
        self.device.s["installed"] = "bytes"
        evidence = self.evidence()
        self.assertTrue(evidence.pm_path_ok)
        self.assertEqual(len(evidence.paths), 1)
        self.assertEqual(evidence.installed_version_code, "22001")
        self.assertEqual(evidence.installed_version_name, "0.22.1")
        self.assertEqual(evidence.hash_source, "adb-shell-sha256sum")
        self.device.s["sha256sum_exit"] = 1
        pulled = self.evidence()
        self.assertEqual(pulled.hash_source, "adb-pull-sha256")
        self.assertEqual(pulled.sha256, evidence.sha256)
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_absence_needs_a_complete_package_list(self):
        evidence = self.evidence()
        self.assertTrue(evidence.pm_path_ok)
        self.assertTrue(evidence.to_dict()["Absent"])
        broken = (dict(pm_broken=True),
                  dict(packages=["android", device_mod.BENCHMARK_PACKAGE]),
                  dict(packages=[]),
                  dict(failures=[["pm list", "Error: closed", 9]]))
        for state in broken:
            self.device = FakeDevice(state)
            evidence = self.evidence()
            self.assertFalse(evidence.pm_path_ok, state)
            self.assertFalse(evidence.to_dict()["Absent"])

    def test_unexpected_remote_apk_path_is_not_used(self):
        self.device.s["installed"] = "bytes"
        with unittest.mock.patch.object(
                device_mod, "parse_pm_paths", lambda _l: ["/etc/passwd"]):
            evidence = self.evidence()
        self.assertIn("strict validation", evidence.hash_error)
        self.assertEqual(self.device.commands("sha256sum"), [])

    def test_reuse_decision_table_python(self):
        sha_a = "a" * 64
        sha_b = "b" * 64
        base = dict(supplied_sha256=sha_a, installed_paths=["/x/base.apk"],
                    installed_sha256=sha_a, hash_source="adb-shell-sha256sum",
                    supplied_version_code="22001",
                    installed_version_code="22001",
                    supplied_version_name="0.22.1",
                    installed_version_name="0.22.1")
        cases = [
            (dict(base, installed_paths=[], installed_sha256=""), "Install", "not-installed"),
            (dict(base), "Reuse", "identical"),
            (dict(base, installed_version_code="22000"), "Reuse", "identical"),
            (dict(base, installed_sha256=sha_b), "Install", "hash-mismatch"),
            (dict(base, installed_sha256=sha_b, installed_paths=["/a", "/b"]), "Fail", "split-apk"),
            (dict(base, installed_sha256="", hash_error="nope"), "Fail", "hash-unavailable"),
            (dict(base, pm_path_failed=True, pm_path_error="boom"), "Fail", "pm-path-failed"),
            (dict(base, supplied_sha256=""), "Fail", "supplied-hash-unavailable"),
        ]
        for kwargs, action, reason in cases:
            result = device_mod.get_apk_reuse_decision(**kwargs)
            self.assertEqual(
                (result["Action"], result["Reason"]), (action, reason),
                str(kwargs))

    @unittest.skipUnless(WINDOWS, "PowerShell comparison is Windows-only")
    def test_reuse_decision_table_matches_powershell(self):
        powershell = shutil.which("powershell") or shutil.which("pwsh")
        if not powershell:
            self.skipTest("PowerShell not available")
        cases = [
            {"name": "not-installed", "supplied": "a" * 64, "paths": [],
             "installed": "", "code_sup": "1", "code_inst": "",
             "pm_failed": False, "pm_error": "", "hash_error": ""},
            {"name": "identical", "supplied": "a" * 64, "paths": ["/x"],
             "installed": "a" * 64, "code_sup": "22001", "code_inst": "22001",
             "pm_failed": False, "pm_error": "", "hash_error": ""},
            {"name": "identical-diff-code", "supplied": "a" * 64,
             "paths": ["/x"], "installed": "a" * 64, "code_sup": "22001",
             "code_inst": "22000", "pm_failed": False, "pm_error": "",
             "hash_error": ""},
            {"name": "mismatch", "supplied": "a" * 64, "paths": ["/x"],
             "installed": "b" * 64, "code_sup": "22001", "code_inst": "22000",
             "pm_failed": False, "pm_error": "", "hash_error": ""},
            {"name": "mismatch-equal-code", "supplied": "a" * 64,
             "paths": ["/x"], "installed": "b" * 64, "code_sup": "22001",
             "code_inst": "22001", "pm_failed": False, "pm_error": "",
             "hash_error": ""},
            {"name": "split", "supplied": "a" * 64, "paths": ["/a", "/b"],
             "installed": "b" * 64, "code_sup": "1", "code_inst": "1",
             "pm_failed": False, "pm_error": "", "hash_error": ""},
            {"name": "hash-unavailable", "supplied": "a" * 64, "paths": ["/x"],
             "installed": "", "code_sup": "1", "code_inst": "",
             "pm_failed": False, "pm_error": "", "hash_error": "nope"},
            {"name": "pm-failed", "supplied": "a" * 64, "paths": [],
             "installed": "", "code_sup": "1", "code_inst": "",
             "pm_failed": True, "pm_error": "boom", "hash_error": ""},
            {"name": "supplied-invalid", "supplied": "", "paths": ["/x"],
             "installed": "b" * 64, "code_sup": "1", "code_inst": "1",
             "pm_failed": False, "pm_error": "", "hash_error": ""},
        ]
        cases_path = self.base / "reuse-cases.json"
        cases_path.write_text(json.dumps(cases), encoding="utf-8")
        script = self.base / "reuse-compare.ps1"
        script.write_text(
            ". $env:VLACKY_TEST_COMMON\n"
            "$cases = Get-Content -Raw $env:VLACKY_TEST_CASES "
            "| ConvertFrom-Json\n"
            "$results = @()\n"
            "foreach ($c in $cases) {\n"
            "  $r = Get-ApkReuseDecision -SuppliedSha256 $c.supplied "
            "-SuppliedVersionCode $c.code_sup -SuppliedVersionName '' "
            "-InstalledPaths @($c.paths) -InstalledSha256 $c.installed "
            "-HashSource 'adb-shell-sha256sum' "
            "-InstalledVersionCode $c.code_inst -InstalledVersionName '' "
            "-PmPathFailed:([bool]$c.pm_failed) "
            "-PmPathError $c.pm_error -HashError $c.hash_error\n"
            "  $results += [ordered]@{ name = $c.name; "
            "Action = $r.Action; Reason = $r.Reason; "
            "Message = $r.Message }\n"
            "}\n"
            "$results | ConvertTo-Json -Compress -Depth 4\n",
            encoding="utf-8")
        env = dict(os.environ)
        env["VLACKY_TEST_COMMON"] = str(
            REPO_ROOT / "tools" / "android-common.ps1")
        env["VLACKY_TEST_CASES"] = str(cases_path)
        proc = subprocess.run(
            [powershell, "-NoProfile", "-NonInteractive", "-File",
             str(script)], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            timeout=120, env=env)
        self.assertEqual(proc.returncode, 0,
                         proc.stderr.decode("utf-8", errors="replace"))
        ps_results = {r["name"]: r for r in
                      json.loads(proc.stdout.decode("utf-8"))}
        for case in cases:
            python_result = device_mod.get_apk_reuse_decision(
                supplied_sha256=case["supplied"],
                supplied_version_code=case["code_sup"],
                supplied_version_name="",
                installed_paths=case["paths"],
                installed_sha256=case["installed"],
                hash_source="adb-shell-sha256sum",
                installed_version_code=case["code_inst"],
                installed_version_name="",
                pm_path_failed=case["pm_failed"],
                pm_path_error=case["pm_error"],
                hash_error=case["hash_error"])
            ps_result = ps_results[case["name"]]
            self.assertEqual(python_result["Action"], ps_result["Action"],
                             case["name"])
            self.assertEqual(python_result["Reason"], ps_result["Reason"],
                             case["name"])
            self.assertEqual(python_result["Message"], ps_result["Message"],
                             case["name"])


class InstallTests(FixtureTestCase):
    def install(self, apk=None, **extra):
        return self.capture(
            device_mod.run_install, apk=str(apk or self.supplied_apk()),
            tool_runner=self.tool_runner, **self.kwargs(**extra))

    def assert_not_installed(self):
        self.assertEqual(self.device.commands("install --no-incr"), [])

    def test_first_install_on_a_device_without_the_package(self):
        code, out, err = self.install()
        self.assertEqual(code, 0, err)
        self.assertIn("Installed APK verified", out)
        self.assertEqual(len(self.device.commands(
            "install --no-incremental -r")), 1)
        self.assertEqual(self.device.commands("pull"), [])
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_update_in_place(self):
        self.device.s["installed"] = "older build"
        code, _out, err = self.install()
        self.assertEqual(code, 0, err)
        self.assertEqual(self.device.s["installed"].encode("latin-1"),
                         release_apk())

    def test_replaced_original_changes_nothing(self):
        """The APK path is rebuilt by another thread after our checks."""
        self.device.s["installed"] = "older build"
        apk = self.supplied_apk()
        original = apk.read_bytes()
        for moment in ("devices", "pm path", "pull", "install"):
            apk.write_bytes(original)
            self.device.hooks = [
                [moment, lambda: apk.write_bytes(b"another build")]]
            code, _out, err = self.install(apk)
            self.assertEqual(code, 0, err)
            self.assertEqual(apk.read_bytes(), b"another build")
            self.assertEqual(self.device.s["installed"].encode("latin-1"),
                             original)

    def test_unknown_state_refuses(self):
        self.device.s["pm_broken"] = True
        code, _out, err = self.install()
        self.assertEqual(code, 1)
        self.assertIn("cannot verify the installed benchmark package", err)
        self.assert_not_installed()

    def test_certificates_must_match_and_be_readable(self):
        self.device.s["installed"] = "older build"
        for supplied, installed, message in (
                ("11" * 32, "22" * 32, "signing certificate mismatch"),
                ("11" * 32, "", "certificate of the installed"),
                ("", "11" * 32, "certificate of the supplied")):
            self.supplied_cert, self.installed_cert = supplied, installed
            code, _out, err = self.install()
            self.assertEqual(code, 1)
            self.assertIn(message, err)
            self.assertIn("nothing was uninstalled", err.lower())
        self.assert_not_installed()

    def test_wrong_bytes_after_install_fail(self):
        self.device.s["remote_sha"] = "0" * 64
        code, _out, err = self.install()
        self.assertEqual(code, 1)
        self.assertIn("is not the supplied one after install", err)

    def test_game_package_refused_before_any_adb(self):
        self.package = "cz.vlacky.hra"
        code, _out, err = self.install()
        self.assertEqual(code, 1)
        self.assertIn("isolated benchmark package", err)
        self.assertEqual(self.device.s["calls"], [])

    def test_missing_apk_is_a_usage_error(self):
        code, _out, err = self.install(self.base / "none.apk")
        self.assertEqual(code, 2)
        self.assertIn("APK not found", err)


def performance_log(cases=device_mod.PERFORMANCE_CASES, **changes):
    """BENCH lines with the keys written by tools/performance_scene.gd."""
    lines = []
    for case in cases:
        result = {
            "case": case, "renderer": "current", "samples": 90,
            "frame_ms_mean": 16.7, "frame_ms_p95": 17.1,
            "frame_ms_max": 21.5, "frames_over_33ms": 0,
            "draw_calls_mean": 210.5, "update_ms_mean": 0, "render_ms_mean":
            2.5, "save_ms": [31.2, 28.9] if case == "vehicles_save" else [],
            "background_save": True, "slow_frames": []}
        result.update(changes.get(case, {}))
        lines.append("BENCH " + json.dumps(result))
    return lines + ['PROFILE {"case":"fixed_traffic","samples":240}',
                    "PROBE_DONE"]


class BenchmarkTestCase(FixtureTestCase):
    def benchmark(self, **extra):
        options = dict(
            root=self.root, keep_installed=True, git_runner=self.git,
            backend=FakeScanBackend(), sleep=self.clock.sleep,
            monotonic=self.clock.monotonic, tool_runner=self.tool_runner)
        options.update(self.kwargs())
        options.update(extra)
        if "apk" not in options:
            options["apk"] = str(self.supplied_apk())
        return self.capture(device_mod.run_benchmark, **options)

    def run_directory(self):
        return next(self.tmp.glob("vlacky-tablet-*"))

    def results(self):
        return json.loads((self.run_directory() / "results.json").read_text(
            encoding="utf-8"))

    def assert_no_results(self):
        self.assertEqual(list(self.tmp.glob("*/results.json")), [])

    def assert_failed(self, result, message, code=1):
        self.assertEqual(result[0], code, result)
        self.assertRegex(result[2], message)
        self.assert_no_results()


class PerformanceTests(BenchmarkTestCase):
    def setUp(self):
        super().setUp()
        self.device.s["performance"] = performance_log()

    def performance(self, **extra):
        return self.benchmark(kind="performance", **extra)

    def test_expected_cases_are_those_of_the_scene(self):
        source = (REPO_ROOT / "tools" / "performance_scene.gd").read_text(
            encoding="utf-8")
        cases = []
        for name in re.findall(r'^\t+await _measure\((".*?), [\d.f]',
                               source, re.M):
            cases += [json.loads('"%s"' % name.replace('" + kind + "', kind)
                                 .strip('"'))
                      for kind in (("regular", "stress") if "kind" in name
                                   else ("",))]
        self.assertEqual(sorted(cases), sorted(device_mod.PERFORMANCE_CASES))
        self.assertIn('for kind in ["regular", "stress"]', source)
        result = re.search(r"var result := (\{.*\})", source).group(1)
        self.assertEqual(
            re.findall(r'"(\w+)":', result),
            list(json.loads(performance_log()[0][6:])))

    def test_complete_run(self):
        code, out, err = self.performance()
        self.assertEqual(code, 0, err)
        results = self.results()
        self.assertEqual([r["case"] for r in results],
                         list(device_mod.PERFORMANCE_CASES))
        provenance = results[0]["provenance"]
        self.assertEqual(provenance["Format"],
                         "vlacky-benchmark-provenance/1")
        self.assertEqual(provenance["Status"], "verified",
                         provenance["Reason"])
        self.assertEqual(provenance["Kind"], "android-performance-probe")
        self.assertEqual(provenance["Apk"]["Build"]["Status"], "verified")
        self.assertEqual(provenance["Configuration"]["BuildType"], "release")
        self.assertEqual(provenance["Configuration"]["ExpectedCases"], 15)
        profile = json.loads((self.run_directory() / "profile.json")
                             .read_text(encoding="utf-8"))
        self.assertEqual(profile[0]["case"], "fixed_traffic")
        self.assertIn("The benchmark app is stopped.", out)
        self.assertEqual(self.device.s["running"], [])
        self.assertEqual(self.lock_files(), [])

    def test_incomplete_or_wrong_cases_fail(self):
        names = device_mod.PERFORMANCE_CASES
        for cases, message in (
                (names[:-1], r"missing \['lake_transit'\]"),
                (names + ("extra",), r"unexpected or repeated \['extra'\]"),
                (names + ("meadow",), r"unexpected or repeated \['meadow'\]"),
                (names[1:] + ("other",), "missing .*meadow")):
            self.device.s["performance"] = performance_log(cases)
            self.assert_failed(self.performance(), message)

    def test_metrics_must_be_numbers(self):
        for case, change, message in (
                ("meadow", {"frame_ms_p95": None}, "frame_ms_p95 of case"),
                ("meadow", {"frame_ms_max": float("nan")}, "frame_ms_max"),
                ("meadow", {"samples": "90"}, "samples of case meadow"),
                ("meadow", {"save_ms": [1.0]}, "save_ms of case meadow"),
                ("meadow", {"save_ms": 0}, "save_ms of case meadow"),
                ("vehicles_save", {"save_ms": []}, "save_ms of case veh"),
                ("vehicles_save", {"save_ms": [1.0, None]}, "save_ms of")):
            self.device.s["performance"] = performance_log(**{case: change})
            self.assert_failed(self.performance(), message)

    def test_another_scene_is_checked_by_count(self):
        """Cases as in the real probe logs of other scenes."""
        self.device.s["performance"] = [
            'BENCH {"case":"road_off","frame_ms_mean":12.5}',
            'BENCH {"case":"road_on","frame_ms_mean":13.5}',
            "PROBE_DONE cases=2 modes=2"]
        self.assert_failed(self.performance(), "missing")
        self.assert_failed(self.performance(expected_cases=3), "2 of 3")
        code, _out, err = self.performance(expected_cases=2)
        self.assertEqual(code, 0, err)

    def test_script_error_fails(self):
        self.device.s["performance"].insert(3, ["E", "SCRIPT ERROR: boom"])
        self.assert_failed(self.performance(), "reported an error.*boom")

    def test_app_that_never_starts(self):
        self.device.s["starts"] = False
        self.assert_failed(self.performance(), "app is not running")

    def test_time_limit(self):
        self.device.s["performance"].pop()
        self.assert_failed(self.performance(), "exceeded the time limit")

    def test_older_lines_of_a_reused_pid_are_not_ours(self):
        self.device.s["log"] = [
            [self.device.s["now_ms"] - 5000, 4242, "E", "ERROR: old"],
            [self.device.s["now_ms"] - 4000, 4242, "I", "PROBE_DONE"]]
        code, _out, err = self.performance()
        self.assertEqual(code, 0, err)
        self.device.s["performance"] = ["starting"]
        self.assert_failed_again(self.performance(), "time limit")

    def assert_failed_again(self, result, message):
        self.assertEqual(result[0], 1)
        self.assertRegex(result[2], message)

    def test_no_log_boundary_no_measurement(self):
        for output in ("1893456000", "1893456000.%N", "1893456000.N", ""):
            self.device.s["date_output"] = output or "\n"
            self.assert_failed(self.performance(), "no time with a fraction")
            self.assertEqual(self.device.commands("am start"), [])
        self.device.s.update(date_output=None, epoch_format=False)
        self.assert_failed(self.performance(), "did not print epoch times")

    def test_lines_lost_from_the_ring_buffer_are_kept(self):
        done = self.device.s["performance"].pop()
        device = self.device

        def rotate():
            device.s["log"].clear()
            device._write_log(4242, [done])

        original = self.clock.sleep

        def sleep(seconds):
            original(seconds)
            if len(device.commands("logcat")) == 2 and device.s["log"]:
                rotate()

        self.clock.sleep = sleep
        code, _out, err = self.performance()
        self.assertEqual(code, 0, err)
        self.assertEqual(len(self.results()), 15)

    def test_supplied_apk_must_be_a_release_template(self):
        for content, kind in (
                (release_apk(library="libgodot.android.debug.so"), "debug"),
                (b"not a zip", "unknown")):
            self.assert_failed(
                self.performance(apk=str(self.supplied_apk(content))),
                "detected build type: " + kind)
        self.assertEqual(self.device.s["calls"], [])

    def test_first_install_and_the_private_copy(self):
        apk = self.supplied_apk()
        self.device.hooks = [["devices", lambda: apk.write_bytes(b"other")]]
        code, _out, err = self.performance(apk=str(apk))
        self.assertEqual(code, 0, err)
        self.assertEqual(self.device.s["installed"].encode("latin-1"),
                         release_apk())
        self.assertEqual(self.results()[0]["provenance"]["Apk"]["Sha256"],
                         hashlib.sha256(release_apk()).hexdigest())

    def test_build_through_d1_when_no_apk(self):
        calls = []

        def build(_root, **kwargs):
            calls.append(kwargs)
            Path(kwargs["output"]).write_bytes(release_apk(b"built"))
            android_mod.write_apk_build_record(
                Path(kwargs["output"]), runner.Provenance(
                    commit=HEAD_SHA, dirty=False, status="verified"),
                GODOT_VERSION_LINE)
            return 0

        with unittest.mock.patch.object(android_mod, "run_android_build",
                                        build):
            code, _out, err = self.performance(apk=None, signing="unsigned")
        self.assertEqual(code, 0, err)
        self.assertEqual(calls[0]["variant"], "performance-probe")
        self.assertEqual(calls[0]["signing"], "unsigned")
        self.assertEqual(self.device.s["installed"].encode("latin-1"),
                         release_apk(b"built"))

    def test_timeout_scale_reaches_only_the_internal_build(self):
        calls = []

        def build(_root, **kwargs):
            calls.append(kwargs)
            Path(kwargs["output"]).write_bytes(release_apk(b"built"))
            android_mod.write_apk_build_record(
                Path(kwargs["output"]), runner.Provenance(
                    commit=HEAD_SHA, dirty=False, status="verified"),
                GODOT_VERSION_LINE)
            return 0

        with unittest.mock.patch.object(android_mod, "run_android_build",
                                        build):
            code, _out, err = self.performance(
                apk=None, signing="unsigned", timeout_scale=3.0,
                timeout_seconds=45)
        self.assertEqual(code, 0, err)
        self.assertEqual(calls[0]["timeout_scale"], 3.0)
        # The phone-side limit is the explicit one, unchanged.
        record = self.results()[0]
        self.assertEqual(
            record["provenance"]["Configuration"]["TimeoutSeconds"], 45)

    def test_resolve_tools_passes_timeout_scale(self):
        seen = {}

        def fake_resolve(*args, **kwargs):
            seen.update(kwargs)
            return object()

        with unittest.mock.patch.object(android_mod, "resolve_android_tools",
                                        fake_resolve):
            device_mod._resolve_tools_for_device(
                godot_override=None, jdk_override=None, sdk_override=None,
                environ=self.environ(), platform_name=self.platform,
                which=lambda cmd: None, user_reader=lambda: "",
                version_runner=None, adb_override=None, timeout_scale=3.0)
        self.assertEqual(seen.get("timeout_scale"), 3.0)

    def test_invalid_timeout_scale_env_is_usage_error(self):
        self.assert_failed(
            self.performance(
                environ=self.environ(VLACKY_TIMEOUT_SCALE="bogus")),
            "invalid VLACKY_TIMEOUT_SCALE", code=2)
        self.assertEqual(self.device.s["calls"], [])

    def test_refusals_before_any_adb(self):
        busy = FakeScanBackend([runner.Conflict(
            pid=777, name="Godot.exe", command_line="x")])
        self.assert_failed(self.performance(backend=busy), "PID 777")
        for options, message in (
                (dict(keep_installed=False), "--keep-installed is required"),
                (dict(expected_cases=0), "--expected-cases"),
                (dict(timeout_seconds=301), "--timeout-seconds"),
                (dict(reuse_installed=True), "only supported for"),
                (dict(fixture="town"), "--fixture"),
                (dict(kind="other"), "unknown --kind")):
            options = {"kind": "performance", **options}
            self.assert_failed(self.benchmark(**options), message, code=2)
        self.assertEqual(self.device.s["calls"], [])


class CleanupTests(BenchmarkTestCase):
    """Whatever happens, the exit code and the messages tell the truth."""

    STOPPED = "The benchmark app is stopped."

    def setUp(self):
        super().setUp()
        self.device.s["performance"] = performance_log()

    def performance(self, **extra):
        return self.benchmark(kind="performance", **extra)

    def assert_not_claimed(self, result, message, code=1):
        self.assertEqual(result[0], code, result)
        self.assertNotIn(self.STOPPED, result[1])
        self.assertRegex(result[2], message)

    def at_end(self, function):
        """Run ``function`` after the results, before the cleanup."""
        write = device_mod._write_json

        def write_json(path, value):
            write(path, value)
            if path.name == "profile.json":
                function()

        patcher = unittest.mock.patch.object(device_mod, "_write_json",
                                             write_json)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_failed_force_stop(self):
        self.at_end(lambda: self.device.s.update(force_stop_exit=1))
        self.assert_not_claimed(self.performance(), "app may still run")

    def test_app_running_after_force_stop(self):
        self.at_end(lambda: self.device.s.update(force_stop_works=False))
        with unittest.mock.patch.object(device_mod.time, "sleep"):
            self.assert_not_claimed(self.performance(),
                                    "still runs after force-stop")

    def test_unreadable_pidof_is_not_stopped(self):
        self.at_end(lambda: self.device.s["failures"].append(
            ["pidof", "error: closed", 99]))
        self.assert_not_claimed(self.performance(), "app may still run")

    def test_lock_lost_at_the_end(self):
        self.at_end(self.steal_lock)
        before = []
        self.at_end(lambda: before.append(len(self.device.s["calls"])))
        result = self.performance()
        self.assert_not_claimed(result, "NOT stopped")
        self.assertIn("lock was lost", result[2])
        self.assertEqual(len(self.device.s["calls"]), before[0])

    def test_lock_lost_before_the_results(self):
        """After the last adb command, so nothing else would notice."""
        with unittest.mock.patch.object(device_mod, "add_provenance",
                                        lambda *_args: self.steal_lock()):
            self.assert_not_claimed(self.performance(),
                                    "changed or vanished")
        self.assert_no_results()

    def test_lock_lost_during_the_install(self):
        self.device.hooks = [["install --no", self.steal_lock]]
        self.assert_not_claimed(self.performance(), "changed or vanished")
        self.assertEqual(self.device.commands("force-stop"), [])

    def test_failed_release(self):
        lock_class = device_mod.HolderDeviceLock if WINDOWS \
            else device_mod.NativeDeviceLock
        release = lock_class._release

        def failing(lock):
            release(lock)
            return False

        with unittest.mock.patch.object(lock_class, "_release", failing):
            code, _out, err = self.performance()
        self.assertEqual(code, 1)
        self.assertIn("release could not be confirmed", err)

    def interrupt(self):
        signal.raise_signal(signal.SIGINT)

    def test_interrupt_at_any_command_stops_the_app_under_the_lock(self):
        for text in ("install --no", "force-stop", "am start", "logcat",
                     "pidof", "getprop"):
            self.device = FakeDevice({"performance": performance_log()})
            held = []
            self.device.hooks = [[text, self.interrupt]]
            force_stop = self.device._shell

            def shell(command, original=force_stop):
                if "force-stop" in command:
                    held.append(len(self.lock_files()))
                return original(command)

            self.device._shell = shell
            result = self.performance()
            self.assertEqual(result[0], 130, (text, result))
            self.assertEqual(self.device.s["running"], [], text)
            self.assertEqual(set(held) - {1}, set(), text)
            self.assertEqual(self.lock_files(), [], text)
            if text != "install --no":
                self.assertIn(self.STOPPED, result[1])
            self.assert_no_results()

    def test_more_interrupts_do_not_break_the_cleanup(self):
        # The first force-stop belongs to the start of the measurement.
        self.device.hooks = [["logcat", self.interrupt],
                             ["force-stop", lambda: None],
                             ["force-stop", self.interrupt],
                             ["force-stop", self.interrupt]]
        result = self.performance()
        self.assertEqual(result[0], 130)
        self.assertIn(self.STOPPED, result[1])
        self.assertEqual(self.device.s["running"], [])
        self.assertEqual(self.lock_files(), [])

    def test_interrupt_just_before_the_cleanup(self):
        original = device_mod.DeviceSession.finish
        calls = []

        def finish(session):
            calls.append(1)
            if len(calls) == 1:
                self.interrupt()
            return original(session)

        with unittest.mock.patch.object(device_mod.DeviceSession, "finish",
                                        finish):
            result = self.performance()
        self.assertEqual(result[0], 130)
        self.assertIn(self.STOPPED, result[1])
        self.assertEqual(self.device.s["running"], [])
        self.assertEqual(self.lock_files(), [])

    def test_interrupt_with_failed_force_stop(self):
        def fail():
            self.device.s["force_stop_exit"] = 1
            self.interrupt()

        self.device.hooks = [["logcat", fail]]
        self.assert_not_claimed(self.performance(), "app may still run", 130)

    @unittest.skipUnless(WINDOWS, "the holder needs PowerShell")
    def test_holder_killed_during_the_run(self):
        def kill():
            record = json.loads((self.locktemp / self.lock_files()[0])
                                .read_text(encoding="utf-8-sig"))
            os.kill(record["pid"], signal.SIGTERM)
            for _attempt in range(100):
                if b"%d" % record["pid"] not in REAL_RUN(
                        ["tasklist", "/FI", "PID eq %d" % record["pid"],
                         "/NH"], stdout=subprocess.PIPE).stdout:
                    return

        self.device.hooks = [["install --no", kill]]
        self.assert_not_claimed(self.performance(), "holder process exited")
        self.assertEqual(self.device.commands("force-stop"), [])


class View3dOptionTests(unittest.TestCase):
    def test_request_parity_per_profile(self):
        base = {"id": "ID", "reference": False, "people_only": False,
                "include_crowd": False, "script_diag": False,
                "switch_diag": False, "frame_guard": "on"}
        plain = device_mod.HitchOptions()
        cases = [
            ("regular", "gameplay", plain,
             {**base, "fixture": "regular", "action": "gameplay"}),
            ("village", "drive_preset", plain,
             {**base, "fixture": "village", "action": "drive_preset"}),
            ("village", "preset_build", plain,
             {**base, "fixture": "village", "action": "preset_build"}),
            ("town", "train_signals", plain,
             {**base, "fixture": "town", "action": "train_signals"}),
            ("town", "drive_lift", plain,
             {**base, "fixture": "town", "action": "drive_lift"}),
            ("waterside", "drive_wash", plain,
             {**base, "fixture": "waterside", "action": "drive_wash"}),
            ("regular", "gameplay",
             device_mod.HitchOptions(measure_seconds=30.0),
             {**base, "fixture": "regular", "action": "gameplay",
              "seconds": 30.0}),
            ("stress", "hitch_gameplay",
             device_mod.HitchOptions(
                 measure_seconds=45.0, hitch_threshold=33.0,
                 hitch_views="cab", hitch_no_probes=True,
                 hitch_walk_limit="8", hitch_shadows="off",
                 hitch_traffic_off=True, hitch_viewport_scale=0.75),
             {**base, "fixture": "stress", "action": "hitch_gameplay",
              "seconds": 45.0, "hitch_threshold": 33.0,
              "hitch_views": ["cab"], "hitch_no_probes": True,
              "hitch_shadows": 0, "hitch_walk_limit": 8,
              "hitch_traffic_off": True, "hitch_viewport_scale": 0.75}),
        ]
        for fixture, action, hitch, expected in cases:
            request = device_mod.build_benchmark_request(
                fixture=fixture, action=action, request_id="ID", hitch=hitch)
            self.assertEqual(request, expected, action)

    def test_validation_rules(self):
        plain = device_mod.HitchOptions()
        device_mod.validate_view3d(
            profiles=("gameplay",), fixture="regular", hitch=plain,
            reuse_installed=False, apk_provided=False, timeout_seconds=None)
        overview = device_mod.HitchOptions(hitch_views="overview")
        for fixture in ("village", "town", "waterside"):
            device_mod.validate_view3d(
                profiles=("hitch_gameplay",), fixture=fixture,
                hitch=overview, reuse_installed=False, apk_provided=False,
                timeout_seconds=None)
        self.assertEqual(device_mod.build_benchmark_request(
            fixture="village", action="hitch_gameplay", request_id="ID",
            hitch=overview)["hitch_views"], ["overview"])
        self.assertEqual(device_mod.expected_view3d_modes(
            "hitch_gameplay", "village", "overview"), ["overview"])
        bad = [
            dict(profiles=("tablet",), fixture="regular", hitch=plain),
            dict(profiles=("gameplay",), fixture="demo", hitch=plain),
            dict(profiles=("drive_preset",), fixture="regular", hitch=plain),
            dict(profiles=("hitch_gameplay", "gameplay"), fixture="stress",
                 hitch=plain),
            dict(profiles=("gameplay",), fixture="regular",
                 hitch=device_mod.HitchOptions(hitch_threshold=10.0)),
            dict(profiles=("gameplay",), fixture="regular",
                 hitch=device_mod.HitchOptions(hitch_traffic_off=True)),
            dict(profiles=("drive_preset",), fixture="village",
                 hitch=device_mod.HitchOptions(measure_seconds=5.0)),
            # Shadows can only be confirmed in the cab view.
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(hitch_views="near",
                                               hitch_shadows="on")),
            # PowerShell numeric ranges.
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(measure_seconds=601.0)),
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(hitch_threshold=1001.0)),
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(hitch_viewport_scale=0.1)),
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(hitch_views="bogus")),
            # Only the finished worlds have an overview case.
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(hitch_views="overview")),
        ]
        for kwargs in bad:
            with self.assertRaises(device_mod.DeviceUsageError,
                                   msg=str(kwargs)):
                device_mod.validate_view3d(
                    reuse_installed=False, apk_provided=False,
                    timeout_seconds=None, **kwargs)
        with self.assertRaises(device_mod.DeviceUsageError) as caught:
            device_mod.validate_view3d(
                profiles=("tablet",), fixture="regular", hitch=plain,
                reuse_installed=False, apk_provided=False,
                timeout_seconds=None)
        self.assertIn("PowerShell-only", str(caught.exception))


class View3dTests(BenchmarkTestCase):
    def prepare(self, key="gameplay", **device_state):
        real = json.loads(json.dumps(REAL[key]))  # a copy to change
        self.log, self.hitch_files = real["log"], real["hitch_files"]
        self.setting = key.replace("_preset", "") \
            if key == "gameplay_preset" else key
        self.fixture = self.log[-1].split()[1]
        self.device = FakeDevice(device_state)
        self.device.s["runs"][self.setting] = {
            "log": self.log, "hitch_files": self.hitch_files}

    def view3d(self, **extra):
        options = dict(kind="view3d", fixture=self.fixture,
                       profiles=(self.setting,))
        if self.setting == "hitch_gameplay":
            options["hitch"] = device_mod.HitchOptions(hitch_views="cab")
        options.update(extra)
        return self.benchmark(**options)

    def change_payload(self, marker, index, change):
        lines = [i for i, line in enumerate(self.log)
                 if line.startswith(marker + " {")]
        data = json.loads(self.log[lines[index]][len(marker) + 1:])
        change(data)
        self.log[lines[index]] = marker + " " + json.dumps(data)

    def test_expected_modes_are_those_of_the_scenes(self):
        def source(name):
            return (REPO_ROOT / "experiments" / "view3d" / name).read_text(
                encoding="utf-8")

        comparison = source("comparison.gd")
        cases = [re.findall(r'\["(\w+)", \d, "(?:train|car)"', block)
                 for block in re.findall(
                     r"\telif gameplay_cases.*?:\n.*?cases = \[\n(.*?)\n"
                     r"\t\t\]", comparison, re.S)]
        self.assertEqual(cases, [list(device_mod.PRESET_VIEWS),
                                 list(device_mod.GAMEPLAY_VIEWS)])
        self.assertIn('hitch_gameplay_views: Array = ["near", "cab"]',
                      comparison)
        self.assertIn('"seeds": [1, 2, 3]', comparison)
        self.assertIn('"mode": "%s_%d" % [fixture, seed_value]', comparison)
        signals = source("train_signals_bench.gd")
        self.assertIn("VIEW_ORDER := " + json.dumps(
            list(device_mod.SIGNAL_VIEWS)), signals)
        self.assertIn("VARIANT_ORDER := " + json.dumps(
            [c.split("_")[0] for c in device_mod.SIGNAL_ORDER]), signals)
        tracks = source("drive_tracks_bench.gd")
        self.assertIn("lift_order := " + json.dumps(
            [c.split("_")[0] for c in device_mod.LIFT_ORDER]), tracks)
        self.assertIn("wash_order := " + json.dumps(
            [c.split("_")[1::-1] for c in device_mod.WASH_ORDER]), tracks)
        for text in ('"roads_chase_%s_%d"', '"road_%s_%s_%d"',
                     '"preset_chase_%d"', '"%shitch-%02d_%s.json"',
                     'report.merge({"case": name, "order": _recorded})'):
            self.assertIn(text, tracks)

    def test_real_runs_of_every_profile(self):
        self.assertEqual({k.replace("gameplay_preset", "gameplay")
                          for k in REAL}, set(device_mod.VIEW3D_PROFILES))
        for key in REAL:
            with self.subTest(key):
                shutil.rmtree(self.tmp)
                self.tmp.mkdir()
                self.prepare(key)
                code, out, err = self.view3d()
                self.assertEqual(code, 0, err)
                entry, = self.results()
                self.assertEqual(
                    [r["mode"] for r in entry["results"]],
                    device_mod.expected_view3d_modes(
                        self.setting, self.fixture, "cab"))
                self.assertEqual(entry["provenance"]["Status"], "verified",
                                 entry["provenance"]["Reason"])
                self.assertEqual(entry["provenance"]["Kind"], "android-3d")
                self.assertEqual(entry["request"]["action"], self.setting)
                self.assertIn("method_revision", entry["metadata"])
                self.assertEqual(
                    [Path(p).name for p in entry["hitch_files"]],
                    ["%s-%s" % (self.setting, name)
                     for name in sorted(self.hitch_files)])
                self.assertEqual(self.device.s["files"], {})
                self.assertEqual(self.device.s["running"], [])
                self.assertIn("The benchmark app is stopped.", out)

    def test_every_missing_case_fails(self):
        for key in REAL:
            with self.subTest(key):
                self.prepare(key)
                last = max(i for i, line in enumerate(self.log)
                           if line.startswith("BENCH_3D {"))
                del self.log[last]
                # The app claims that this is all there is.
                self.change_payload("VIEW3D_META", 0, lambda data:
                                    data.update(cases=data["cases"] - 1))
                self.assert_failed(self.view3d(), "missing")

    def test_wrong_contents_fail(self):
        for marker, change, message in (
                ("BENCH_3D", {"p95_ms": None}, "metric p95_ms of case map"),
                ("BENCH_3D", {"profile": "other"}, "mismatched 3D"),
                ("BENCH_3D", {"picture_colors": 3}, "looks blank"),
                ("VIEW3D_META", {"fixture": "town"}, "mismatched 3D"),
                ("VIEW3D_META", {"cases": 3}, "mismatched 3D")):
            self.prepare()
            self.change_payload(marker, 0, lambda d: d.update(change))
            self.assert_failed(self.view3d(), message)
        self.prepare()
        self.log[5] = self.log[5][:len(self.log[5]) // 2]
        self.assert_failed(self.view3d(), "unreadable .* line, probably cut")
        self.prepare()
        self.log.insert(5, 'BENCH_3D_ACTIVITY {"mode":"map","ok":false}')
        self.assert_failed(self.view3d(), "activity did not happen")

    def test_errors_win_over_done(self):
        for line, message in (
                (["E", "SCRIPT ERROR: boom"], "reported an error.*boom"),
                ("VIEW3D_FAILED town gameplay", "3D measurement failed")):
            self.prepare()
            self.log.append(line)
            # Not before the request is confirmed.
            self.device.s["runs"][self.setting]["log"] = []
            log = self.log

            def later(device=self.device):
                device._write_log(4242, log)

            original = self.clock.sleep
            self.clock.sleep = lambda s: (later(), original(s))
            self.assert_failed(self.view3d(), message)
            self.clock.sleep = original
            names = {p.name for p in self.run_directory().iterdir()}
            self.assertLessEqual({"failure-logcat.txt", "gameplay.log",
                                  "failure-activity.txt"}, names)
            shutil.rmtree(self.run_directory())

    def test_done_of_another_run_is_not_ours(self):
        self.prepare()
        self.log[-1] += "_cost"
        self.assert_failed(self.view3d(), "timed out")

    def test_older_log_of_a_reused_pid_is_not_ours(self):
        self.prepare()
        now = self.device.s["now_ms"]
        self.device.s["log"] = [
            [now - 3000, 4242, "E", "ERROR: old"],
            [now - 2000, 4242, "I", "VIEW3D_FAILED regular gameplay"]]
        code, _out, err = self.view3d()
        self.assertEqual(code, 0, err)
        for argv in self.device.s["calls"]:
            if "logcat" in argv and "threadtime" in argv and "-T" not in argv:
                self.fail("full log dump: %s" % argv)

    def test_records_before_our_request_do_not_count(self):
        """Even in our own process and after our launch."""
        self.prepare()
        own = self.log[:]
        self.log.clear()
        self.device.s["runs"][self.setting]["before"] = [
            line for line in own if line.startswith(("BENCH_3D {",
                                                     "VIEW3D_"))]
        self.assert_failed(self.view3d(), "timed out")
        shutil.rmtree(self.run_directory())
        self.prepare()
        self.device.s["runs"][self.setting]["before"] = [
            self.log[4], next(line for line in self.log
                              if line.startswith("BENCH_3D {"))]
        code, _out, err = self.view3d()
        self.assertEqual(code, 0, err)
        self.assertEqual(len(self.results()[0]["results"]), 7)

    def test_app_problems(self):
        self.prepare(starts=False)
        self.assert_failed(self.view3d(), "did not start")
        self.prepare(supports_requests=False)
        self.assert_failed(self.view3d(), "does not support launch requests")
        self.assertEqual(self.device.s["files"], {})  # no request left
        self.prepare()
        del self.log[6:]
        self.device.s["runs"][self.setting]["exits"] = True
        self.assert_failed(self.view3d(), "did not start|exited during")

    def test_request_is_checked_before_the_launch(self):
        self.prepare(remote_sha="0" * 64)
        self.assert_failed(self.view3d(), "after install|digest mismatch")
        self.assertEqual(self.device.commands("am start"), [])

    def test_stale_hitch_files_are_deleted_first(self):
        self.prepare("hitch_gameplay")
        self.device.s["files"] = {FILES + "/hitch-old.json": "{}",
                                  FILES + "/settings.cfg": "keep"}
        code, _out, err = self.view3d()
        self.assertEqual(code, 0, err)
        self.assertEqual(self.device.s["files"],
                         {FILES + "/settings.cfg": "keep"})
        self.prepare("hitch_gameplay")
        stale = FILES + "/hitch-old.json"
        self.device.s.update(files={stale: "{}"}, undeletable=[stale])
        result = self.view3d()
        self.assertEqual(result[0], 1)
        self.assertIn("could not delete hitch files", result[2])
        self.assertEqual(self.device.commands("am start"), [])

    def test_leftover_after_the_pull_keeps_the_results(self):
        self.prepare("hitch_gameplay",
                     undeletable=[FILES + "/hitch-cab.json"])
        code, _out, err = self.view3d()
        self.assertEqual(code, 0)
        self.assertIn("Warning: could not delete hitch files", err)

    def test_hitch_files_must_match_the_cases(self):
        def drop(files):
            files.pop(sorted(files)[0])

        def swap(files):
            first, second = sorted(files)[:2]
            files[first], files[second] = files[second], files[first]

        def other_case(files):
            files[sorted(files)[0]]["case"] = "lift_4"

        def other_order(files):
            files[sorted(files)[0]]["order"] = 7

        def broken(files):
            files[sorted(files)[0]] = "not json"

        def extra(files):
            files["hitch-10_lift_9.json"] = {
                "case": "lift_9", "order": 10, "mode": "roads_chase_lift_9"}

        for change, message in ((drop, "saved hitch files for"),
                                (swap, "does not describe a case"),
                                (other_case, "does not describe a case"),
                                (other_order, "does not describe a case"),
                                (broken, "not readable JSON"),
                                (extra, "saved hitch files for")):
            self.prepare("drive_lift")
            change(self.hitch_files)
            self.assert_failed(self.view3d(), message)
        self.prepare("hitch_gameplay")
        self.hitch_files["hitch-cab.json"]["scenario"] = "near"
        self.assert_failed(self.view3d(), "does not describe a case")

    def test_hitch_switches_must_be_confirmed(self):
        options = device_mod.HitchOptions
        for hitch, message in (
                (options(hitch_no_probes=True), "wrong recorder"),
                (options(hitch_traffic_off=True), "traffic pause"),
                (options(hitch_viewport_scale=0.5), "viewport scale"),
                (options(hitch_walk_limit="8"), "walk limit"),
                (options(hitch_threshold=77.0), "used threshold")):
            hitch.hitch_views = "cab"
            self.prepare("hitch_gameplay")
            self.assert_failed(self.view3d(hitch=hitch), message)
        self.prepare("hitch_gameplay")
        shadows = json.loads(next(
            line for line in self.log if line.startswith("BENCH_3D {"))[9:]
        )["shadows"]
        self.assert_failed(self.view3d(hitch=options(
            hitch_views="cab", hitch_shadows="off" if shadows else "on")),
            "shadows were not")
        self.prepare("hitch_gameplay")
        self.change_payload("BENCH_3D", 0,
                            lambda d: d.update(car_distance_world=0))
        self.assert_failed(self.view3d(), "did not move the vehicles")
        self.prepare("hitch_gameplay")
        self.change_payload("VIEW3D_META", 0,
                            lambda d: d.update(frame_guard="off"))
        self.assert_failed(self.view3d(), "did not run frame guard on")

    def test_reuse_installed(self):
        apk = release_apk().decode("latin-1")
        for installed, action, installs in ((apk, "reused", 0),
                                            ("older",
                                             "installed-correct-apk", 1),
                                            (None,
                                             "installed-correct-apk", 1)):
            self.prepare(installed=installed)
            code, _out, err = self.view3d(reuse_installed=True)
            self.assertEqual(code, 0, err)
            self.assertEqual(
                self.results()[0]["provenance"]["Apk"]["Reuse"]["Action"],
                action)
            self.assertEqual(len(self.device.commands("install --no")),
                             installs)
            shutil.rmtree(self.run_directory())
        for state in (dict(installed="x", sha256sum_exit=1, pull_exit=1),
                      dict(pm_broken=True)):
            self.prepare(**state)
            self.assert_failed(self.view3d(reuse_installed=True),
                               "identity could not be verified")
            self.assertEqual(self.device.commands("install --no"), [])

    def test_another_device_after_a_reconnect_is_left_alone(self):
        self.prepare(rows=[[WIRELESS, "device", "model:x"]],
                     hw_serial_after_connect="FAKE-HW-2",
                     failures=[["logcat", "error: device offline", 1]])
        result = self.view3d(device=WIRELESS)
        self.assert_failed(result, "leads to another device")
        self.assertNotIn("is stopped", result[1])
        self.assertIn("may still run", result[2])
        self.assertEqual(
            [i for i in self.device.commands("force-stop")
             if i > self.device.commands("connect")[0]], [])


class CommandLineTests(FixtureTestCase):
    def main(self, *argv):
        options = self.kwargs()
        return self.capture(
            vlacky.main, argv=list(argv), environ=options["environ"],
            platform_name=self.platform, which=self.which,
            user_reader=lambda: "",
            android_version_runner=options["version_runner"],
            android_git_runner=self.git,
            android_backend=FakeScanBackend(),
            device_adb_override=str(self.adb),
            device_lock_backend=options["lock_backend"],
            device_lock_temp_root=self.locktemp,
            device_tool_runner=self.tool_runner,
            device_sleep=self.clock.sleep,
            device_monotonic=self.clock.monotonic,
            device_server_checker=options["server_checker"])

    def test_commands_end_to_end(self):
        apk = str(self.supplied_apk())
        code, out, err = self.main("device", "--device", "FAKE-001")
        self.assertEqual(code, 0, err)
        self.assertIn('"Absent": true', out)
        code, _out, err = self.main("install", "--device", "FAKE-001",
                                    "--apk", apk)
        self.assertEqual(code, 0, err)
        self.device.s["performance"] = performance_log()
        code, _out, err = self.main(
            "benchmark", "--device", "FAKE-001", "--kind", "performance",
            "--keep-installed", "--root", str(self.root), "--apk", apk)
        self.assertEqual(code, 0, err)
        self.device.s["runs"] = {"drive_lift": REAL["drive_lift"]}
        code, _out, err = self.main(
            "benchmark", "--device", "FAKE-001", "--kind", "view3d",
            "--keep-installed", "--root", str(self.root), "--apk", apk,
            "--reuse-installed", "--profile", "drive_lift",
            "--fixture", "regular")
        self.assertEqual(code, 0, err)

    def test_usage_errors(self):
        with contextlib.redirect_stderr(io.StringIO()) as err:
            with self.assertRaises(SystemExit) as caught:
                vlacky.main(["device"])
        self.assertEqual(caught.exception.code, 2)
        self.assertIn("--device", err.getvalue())
        code, _out, err = self.main(
            "benchmark", "--device", "FAKE-001", "--kind", "performance",
            "--apk", str(self.supplied_apk()))
        self.assertEqual(code, 2)
        self.assertIn("--keep-installed is required", err)

    def test_adb_as_a_real_program(self):
        """Real processes, argument passing and output decoding."""
        state = self.base / "device.json"
        state.write_text(json.dumps(self.device.s), encoding="utf-8")
        script = 'import sys; sys.path.insert(0, %r); ' \
            'import test_vlacky_device as t; ' \
            'sys.exit(t.fake_adb_main(%r, sys.argv[1:]))' % (
                str(REPO_ROOT / "tools"), str(state))
        launcher = self.base / "launch.py"
        launcher.write_text(script, encoding="utf-8")
        if WINDOWS:
            self.adb = self.base / "adb.cmd"
            self.adb.write_text('@"%s" "%s" %%*\r\n' % (
                sys.executable, launcher), encoding="utf-8")
        else:
            self.adb = self.base / "adb"
            self.adb.write_text("#!/bin/sh\nexec '%s' '%s' \"$@\"\n" % (
                sys.executable, launcher), encoding="utf-8")
            self.adb.chmod(0o755)
        with unittest.mock.patch.object(subprocess, "run", REAL_RUN):
            code, out, err = self.capture(device_mod.run_device,
                                          **self.kwargs())
        self.assertEqual(code, 0, err)
        self.assertEqual(json.loads(out)["Device"]["Model"], "Fake Tablet")


if __name__ == "__main__":
    unittest.main(verbosity=2)
