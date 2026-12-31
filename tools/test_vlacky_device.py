#!/usr/bin/env python3
"""Offline tests for the Stage D2 Python device tooling.

Uses a scriptable fake adb (state + scenario JSON in a temp directory),
fake aapt/apksigner tools, a fake smart-socket server, fake JDK/SDK/
Godot fixtures and a canned git runner. No real adb, device, network
or signing directory is involved. On Windows the real PowerShell lock
code (tools/adb-lock-common.ps1 via tools/adb-lock-holder.ps1) is
exercised against temp lock directories with fake serials, in both
directions. Run from the repository root:

    python tools/test_vlacky_device.py
"""
from __future__ import annotations

import contextlib
import hashlib
import io
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import unittest
from pathlib import Path
from types import SimpleNamespace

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

_FAKE_ADB_CODE = r"""
import fnmatch, hashlib, json, os, subprocess, sys
state = os.environ.get("FAKE_ADB_STATE", "")
argv = sys.argv[1:]
def load(name, default):
    try:
        with open(os.path.join(state, name), encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return default
def save(name, value):
    with open(os.path.join(state, name), "w", encoding="utf-8") as fh:
        json.dump(value, fh)
os.makedirs(state, exist_ok=True)
with open(os.path.join(state, "log.jsonl"), "a", encoding="utf-8") as fh:
    fh.write(json.dumps({"argv": argv}) + "\n")
scenario = load("scenario.json", {})
counters = load("counters.json", {})
def bump(key):
    counters[key] = int(counters.get(key, 0)) + 1
    save("counters.json", counters)
    return counters[key]
runtime = load("runtime.json", {"stopped": True})
store = load("store.json", {})
def out(*lines):
    for line in lines:
        print(line)
# Strip global -H/-P/-s options.
rest = list(argv)
while rest and rest[0] in ("-H", "-P", "-s"):
    rest = rest[2:]
if not rest:
    raise SystemExit(0)
cmd = rest[0]
kill_on = scenario.get("kill_holder_on")
if kill_on == cmd:
    lock_dir = os.environ.get("FAKE_LOCK_DIR", "")
    try:
        import glob
        for path in glob.glob(os.path.join(lock_dir, "vlacky-adb-lock-*")):
            if path.endswith(".guard") or ".tmp" in path:
                continue
            with open(path, encoding="utf-8") as fh:
                record = json.load(fh)
            pid = int(record.get("pid") or 0)
            if pid and pid != os.getpid():
                if sys.platform == "win32":
                    subprocess.run(["taskkill", "/PID", str(pid), "/F"],
                                   capture_output=True)
                else:
                    os.kill(pid, 9)
    except Exception:
        pass
if cmd == "devices":
    out("List of devices attached")
    for entry in scenario.get("devices", [["FAKE-001", "device"]]):
        serial, st = entry[0], entry[1]
        attrs = entry[2] if len(entry) > 2 else ""
        line = "%s\t%s" % (serial, st)
        if attrs:
            line += " " + attrs
        out(line)
    out("")
    raise SystemExit(int(scenario.get("devices_exit", 0)))
if cmd == "version":
    for line in scenario.get("client_version_lines",
            ["Android Debug Bridge version 1.0.41", "Version 34.0.0"]):
        out(line)
    raise SystemExit(0)
if cmd == "connect":
    out("connected to %s" % rest[1])
    raise SystemExit(int(scenario.get("connect_exit", 0)))
if cmd == "reconnect":
    out("[%s] restart adbd" % (rest[-1] if len(rest) > 1 else "device"))
    raise SystemExit(int(scenario.get("reconnect_exit", 0)))
if cmd == "install":
    code = int(scenario.get("install_exit", 0))
    if code == 0:
        try:
            with open(rest[-1], "rb") as fh:
                data = fh.read()
            with open(os.path.join(state, "installed.bin"), "wb") as fh:
                fh.write(data)
        except (OSError, IndexError):
            pass
    out("Success")
    raise SystemExit(code)
if cmd == "push":
    with open(rest[1], "rb") as fh:
        data = fh.read()
    with open(os.path.join(state, "requests.jsonl"), "a", encoding="utf-8") as fh:
        fh.write(json.dumps({"path": rest[2],
                             "text": data.decode("utf-8", errors="replace")}) + "\n")
    store[rest[2]] = data.decode("utf-8", errors="replace")
    save("store.json", store)
    out("%s: 1 file pushed." % rest[1])
    raise SystemExit(0)
if cmd == "pull":
    remote, local = rest[1], rest[2]
    content = None
    if remote in store:
        content = store[remote].encode("utf-8")
    elif remote in scenario.get("device_files", {}):
        entry = scenario["device_files"][remote]
        content = entry.encode("utf-8") if isinstance(entry, str) else b""
    elif remote.endswith("base.apk"):
        installed_path = os.path.join(state, "installed.bin")
        if os.path.isfile(installed_path):
            with open(installed_path, "rb") as fh:
                content = fh.read()
        else:
            content = scenario.get("installed_apk_text", "installed-bytes").encode("utf-8")
    if content is None or scenario.get("pull_exit"):
        print("adb: error: failed to stat remote object", file=sys.stderr)
        raise SystemExit(int(scenario.get("pull_exit", 1)))
    with open(local, "wb") as fh:
        fh.write(content)
    out("%s: 1 file pulled." % remote)
    raise SystemExit(0)
if cmd == "logcat":
    count = bump("logcat")
    if count <= int(scenario.get("logcat_fail_first", 0)):
        print("error: device offline", file=sys.stderr)
        raise SystemExit(1)
    log_cfg = scenario.get("log", {})
    if "--pid" in " ".join(rest):
        pass
    # Performance probe has no request file; view3d picks by stored action.
    request_path = scenario.get("request_path", "")
    request_raw = store.get(request_path)
    if request_raw and "performance" not in scenario.get("log_mode", ""):
        try:
            request = json.loads(request_raw)
        except ValueError:
            request = {}
        action = str(request.get("action") or "")
        lines = list(log_cfg.get("run", {}).get(action, []))
        if scenario.get("echo_request", True):
            confirm = {"id": request.get("id")}
            ready = ["I godot: VIEW3D_REQUEST " + json.dumps(confirm)]
            lines = ready + lines
        for line in lines:
            out(line)
        raise SystemExit(0)
    if log_cfg.get("ready") is not None and request_raw is None and \
            scenario.get("log_mode") == "view3d":
        for line in log_cfg.get("ready", []):
            out(line)
        raise SystemExit(0)
    for line in log_cfg.get("performance", []):
        out(line)
    raise SystemExit(0)
if cmd == "shell":
    sub = rest[1:]
    if not sub:
        raise SystemExit(0)
    if sub[0] == "getprop" and len(sub) == 1:
        out(scenario.get("getprop",
            "[ro.product.manufacturer]: [Fake]\n"
            "[ro.product.model]: [Fake Tablet]\n"
            "[ro.product.device]: [fake]\n"
            "[ro.build.version.release]: [14]\n"
            "[ro.build.version.sdk]: [34]\n"
            "[ro.product.cpu.abi]: [arm64-v8a]\n"
            "[ro.hardware]: [fakehw]\n"))
        raise SystemExit(0)
    if sub[0] == "date":
        out(str(scenario.get("device_epoch", 1893456000)))
        raise SystemExit(0)
    if sub[0] == "getprop":
        if scenario.get("hw_serial_exit"):
            raise SystemExit(int(scenario["hw_serial_exit"]))
        out(scenario.get("hw_serial", "FAKE-HW-1"))
        raise SystemExit(0)
    if sub[0] == "pidof":
        if runtime.get("stopped"):
            raise SystemExit(1)
        seq = scenario.get("pidof_sequence")
        if seq:
            count = bump("pidof")
            value = seq[min(count - 1, len(seq) - 1)]
            if value:
                out(value)
                raise SystemExit(0)
            raise SystemExit(1)
        out("4242")
        raise SystemExit(0)
    if sub[0] == "pm" and len(sub) > 2 and sub[1] == "list":
        if scenario.get("pm_list_exit"):
            print("error: closed", file=sys.stderr)
            raise SystemExit(int(scenario["pm_list_exit"]))
        if scenario.get("installed", True):
            out("package:" + sub[3])
        raise SystemExit(0)
    if sub[0] == "pm" and len(sub) > 1 and sub[1] == "path":
        if scenario.get("pm_exit"):
            print("error: closed", file=sys.stderr)
            raise SystemExit(int(scenario["pm_exit"]))
        if scenario.get("pm_path_text") is not None:
            out(scenario["pm_path_text"])
        elif scenario.get("installed", True):
            extra = scenario.get("extra_paths", [])
            out("package:/data/app/~~fake/base.apk")
            for p in extra:
                out("package:" + p)
        raise SystemExit(0)
    if sub[0] == "dumpsys" and len(sub) > 1 and sub[1] == "package":
        out(scenario.get("dumpsys_package", "  versionCode=22001\n  versionName=0.22.1\n"))
        raise SystemExit(0)
    if sub[0] == "dumpsys" and len(sub) > 1 and sub[1] == "SurfaceFlinger":
        out(scenario.get("gles", "GLES: ARM, Mali-G710, OpenGL ES 3.2\n"))
        raise SystemExit(0)
    if sub[0] == "dumpsys":
        out(scenario.get("dumpsys_other", "fake dumpsys\n"))
        raise SystemExit(0)
    if sub[0] == "sha256sum":
        target = sub[1]
        if scenario.get("sha256sum_exit"):
            raise SystemExit(int(scenario["sha256sum_exit"]))
        if target in store:
            digest = hashlib.sha256(store[target].encode("utf-8")).hexdigest()
        elif target.endswith("base.apk"):
            installed_path = os.path.join(state, "installed.bin")
            if scenario.get("installed_sha_override"):
                digest = scenario["installed_sha_override"]
            elif os.path.isfile(installed_path):
                with open(installed_path, "rb") as fh:
                    digest = hashlib.sha256(fh.read()).hexdigest()
            else:
                digest = hashlib.sha256(scenario.get("installed_apk_text", "installed-bytes").encode("utf-8")).hexdigest()
        else:
            digest = hashlib.sha256(target.encode("utf-8")).hexdigest()
        out("%s  %s" % (digest, target))
        raise SystemExit(0)
    if sub[0] == "am" and len(sub) > 1 and sub[1] == "force-stop":
        runtime["stopped"] = True
        save("runtime.json", runtime)
        raise SystemExit(0)
    if sub[0] == "am" and len(sub) > 1 and sub[1] == "start":
        runtime["stopped"] = False
        save("runtime.json", runtime)
        out("Starting: Intent")
        raise SystemExit(0)
    if sub[0] == "mkdir":
        raise SystemExit(0)
    if sub[0] == "mv":
        if sub[1] in store:
            store[sub[2]] = store.pop(sub[1])
            save("store.json", store)
        raise SystemExit(int(scenario.get("mv_exit", 0)))
    if sub[0] == "rm":
        pattern = sub[-1]
        if len(pattern) >= 2 and pattern[0] == "'" and pattern[-1] == "'":
            pattern = pattern[1:-1].replace("'\\''", "'")
        for key in list(store.keys()):
            if fnmatch.fnmatch(key, pattern):
                del store[key]
        save("store.json", store)
        raise SystemExit(0)
    if sub[0] == "ls":
        directory = sub[-1].rstrip("/")
        # Scenario device_files model files the app produces during
        # the run: visible only while the app is running, so the
        # pre-run deletion check sees a clean directory.
        scenario_files = [] if runtime.get("stopped", True) else \
            list(scenario.get("device_files", {}).keys())
        names = set()
        for key in list(store.keys()) + scenario_files:
            if key.startswith(directory + "/"):
                rest_name = key[len(directory) + 1:]
                if "/" not in rest_name:
                    names.add(rest_name)
        for name in sorted(names):
            out(name)
        raise SystemExit(0)
    raise SystemExit(0)
raise SystemExit(0)
"""

_FAKE_AAPT_CODE = r"""
import json, os, sys
state = os.environ.get("FAKE_ADB_STATE", "")
try:
    with open(os.path.join(state, "scenario.json"), encoding="utf-8") as fh:
        scenario = json.load(fh)
except (OSError, ValueError):
    scenario = {}
with open(os.path.join(state, "log.jsonl"), "a", encoding="utf-8") as fh:
    fh.write(json.dumps({"argv": sys.argv[1:], "tool": "aapt"}) + "\n")
if scenario.get("aapt_exit"):
    raise SystemExit(int(scenario["aapt_exit"]))
print("package: name='%s' versionCode='%s' versionName='%s'" % (
    scenario.get("badging_package", "cz.vlacky.hra.benchmark"),
    scenario.get("badging_version_code", "22001"),
    scenario.get("badging_version_name", "0.22.1")))
"""

_FAKE_APKSIGNER_CODE = r"""
import json, os, sys
state = os.environ.get("FAKE_ADB_STATE", "")
try:
    with open(os.path.join(state, "scenario.json"), encoding="utf-8") as fh:
        scenario = json.load(fh)
except (OSError, ValueError):
    scenario = {}
with open(os.path.join(state, "log.jsonl"), "a", encoding="utf-8") as fh:
    fh.write(json.dumps({"argv": sys.argv[1:], "tool": "apksigner"}) + "\n")
args = sys.argv[1:]
target = args[-1] if args else ""
if "vlacky-installed-apk" in target and scenario.get("installed_cert_exit"):
    raise SystemExit(int(scenario["installed_cert_exit"]))
if scenario.get("apksigner_exit"):
    raise SystemExit(int(scenario["apksigner_exit"]))
if "--print-certs" in args:
    cert = scenario.get("installed_cert", "11" * 32) \
        if "vlacky-installed-apk" in target else \
        scenario.get("supplied_cert", "11" * 32)
    print("Signer #1 certificate SHA-256 digest: %s" % cert)
raise SystemExit(0)
"""


def _write_executable(path: Path, code: str) -> Path:
    if WINDOWS:
        shim = path.with_suffix(".cmd")
        script = path.with_name(path.stem + "_impl.py")
        script.write_text(code, encoding="utf-8")
        shim.write_text('@echo off\r\n"%s" "%s" %%*\r\n'
                        % (sys.executable, script), encoding="utf-8")
        return shim
    path.write_text("#!%s\n%s" % (sys.executable, code), encoding="utf-8")
    path.chmod(0o755)
    return path


class FakeClock:
    def __init__(self):
        self.now_value = 0.0
        self.sleeps = 0
        self.interrupt_on_sleep = None

    def monotonic(self):
        return self.now_value

    def sleep(self, seconds):
        self.sleeps += 1
        if self.interrupt_on_sleep is not None and \
                self.sleeps >= self.interrupt_on_sleep:
            raise KeyboardInterrupt
        self.now_value += float(seconds)


class FakeScanBackend:
    """Stage B backend stub: only the process scan is used by benchmark."""

    def __init__(self, conflicts=()):
        self._conflicts = list(conflicts)

    def scan_processes(self, root, current_pid):
        return True, "", list(self._conflicts)


class DeviceFixture:
    def __init__(self, base: Path):
        self.base = base
        self.platform = "win32" if WINDOWS else "linux"
        self.root = base / "repo"
        self.root.mkdir(parents=True, exist_ok=True)
        (self.root / "updates").mkdir(exist_ok=True)
        (self.root / "updates" / "release.json").write_text(
            json.dumps({"version": "0.22.1", "version_code": 22001}),
            encoding="utf-8")
        self.jdk = d1t.make_jdk(base / "jdk17", self.platform)
        self.sdk = d1t.make_sdk(base / "sdk", self.platform)
        self.appdata = base / "appdata"
        self.localappdata = base / "localappdata"
        self.home = base / "home"
        self.xdg = base / "xdg-data"
        for path in (self.appdata, self.localappdata, self.home, self.xdg):
            path.mkdir(parents=True, exist_ok=True)
        self.godot = base / "godot"
        self.godot.write_bytes(b"fake-godot")
        self.tmp = base / "tmp"
        self.tmp.mkdir(parents=True, exist_ok=True)
        self.locktemp = base / "locktemp"
        self.locktemp.mkdir(parents=True, exist_ok=True)
        self.state = base / "adb-state"
        self.state.mkdir(parents=True, exist_ok=True)
        (self.state / "runtime.json").write_text(
            json.dumps({"stopped": True}), encoding="utf-8")
        (base / "fakebin").mkdir(parents=True, exist_ok=True)
        self.adb = _write_executable(base / "fakebin" / "adb",
                                     _FAKE_ADB_CODE)
        self.aapt = _write_executable(base / "fakebin" / "aapt",
                                      _FAKE_AAPT_CODE)
        self.apksigner = _write_executable(
            base / "fakebin" / "apksigner", _FAKE_APKSIGNER_CODE)
        self.write_scenario({})
        self.clock = FakeClock()

    def which(self, cmd):
        if cmd in ("powershell", "pwsh", "powershell.exe", "pwsh.exe",
                   "wslpath", "wslpath.exe"):
            return shutil.which(cmd)
        return None

    def environ(self, **extra):
        # Based on the real environment (SystemRoot & friends are needed
        # for powershell.exe to load its CLR); fixture values override.
        env = dict(os.environ)
        env.update({
            "APPDATA": str(self.appdata),
            "LOCALAPPDATA": str(self.localappdata),
            "HOME": str(self.home),
            "XDG_DATA_HOME": str(self.xdg),
            "ProgramFiles": str(self.base / "Program Files"),
            "TMPDIR": str(self.tmp),
            "TEMP": str(self.tmp),
            "TMP": str(self.tmp),
            "GODOT_CONSOLE": str(self.godot),
            "JAVA_HOME": str(self.jdk),
            "ANDROID_HOME": str(self.sdk),
            "FAKE_ADB_STATE": str(self.state),
            "FAKE_LOCK_DIR": str(self.locktemp),
        })
        env.update(extra)
        return env

    def write_scenario(self, overrides: dict) -> dict:
        scenario = {
            "getprop": ("[ro.product.manufacturer]: [Fake]\n"
                        "[ro.product.model]: [Fake Tablet]\n"
                        "[ro.product.device]: [fake]\n"
                        "[ro.build.version.release]: [14]\n"
                        "[ro.build.version.sdk]: [34]\n"
                        "[ro.product.cpu.abi]: [arm64-v8a]\n"
                        "[ro.hardware]: [fakehw]\n"),
            "gles": "GLES: ARM, Mali-G710, OpenGL ES 3.2\n",
            "log": {"performance": [], "ready": [], "run": {}},
            "request_path": ("/sdcard/Android/data/"
                             "cz.vlacky.hra.benchmark/files/"
                             "vlacky-benchmark-request.json"),
        }
        scenario.update(overrides)
        (self.state / "scenario.json").write_text(
            json.dumps(scenario), encoding="utf-8")
        return scenario

    def version_runner(self, godot):
        return 0, GODOT_VERSION_LINE + "\n", ""

    def tool_runner(self, argv):
        argv = list(argv)
        exe = Path(argv[0]).name.lower()
        if exe.startswith("aapt"):
            argv[0] = str(self.aapt)
        elif exe.startswith("apksigner") or \
                any("apksigner.jar" in str(a) for a in argv):
            # Route java -jar apksigner.jar (and the .bat) to the fake.
            rest = [a for a in argv[1:]
                    if "apksigner.jar" not in str(a) and str(a) != "-jar"]
            argv = [str(self.apksigner)] + rest
        try:
            proc = subprocess.run(argv, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, timeout=120,
                                  env=self.environ())
        except (OSError, subprocess.TimeoutExpired) as exc:
            return None, [str(exc)]
        text = proc.stdout.decode("utf-8", errors="replace") \
            if proc.stdout else ""
        return proc.returncode, text.splitlines()

    def adb_log(self):
        path = self.state / "log.jsonl"
        if not path.is_file():
            return []
        return [json.loads(line) for line in
                path.read_text(encoding="utf-8").splitlines() if line.strip()]

    def adb_argv(self):
        return [entry["argv"] for entry in self.adb_log()]

    def reset_log(self):
        (self.state / "counters.json").write_text("{}", encoding="utf-8")
        (self.state / "log.jsonl").write_text("", encoding="utf-8")
        (self.state / "store.json").write_text("{}", encoding="utf-8")
        installed = self.state / "installed.bin"
        if installed.exists():
            installed.unlink()
        (self.state / "deleted.json").write_text("[]", encoding="utf-8")
        (self.state / "runtime.json").write_text(
            json.dumps({"stopped": True}), encoding="utf-8")

    def supplied_apk(self, name="supplied.apk", content=None,
                     sidecar=True):
        if content is None:
            # Default: a release-template zip (positive release
            # evidence, fix D1-6).
            import zipfile as _zipfile
            buf = io.BytesIO()
            with _zipfile.ZipFile(buf, "w") as zf:
                zf.writestr("AndroidManifest.xml", b"manifest")
                zf.writestr("lib/arm64-v8a/libsentry.android.release.so",
                            b"so")
                zf.writestr("lib/arm64-v8a/libgodot.so", b"so")
            content = buf.getvalue()
        apk = self.base / name
        apk.write_bytes(content)
        if sidecar:
            android_mod.write_apk_build_record(
                apk, runner.Provenance(commit=HEAD_SHA, dirty=False,
                                       status="verified"),
                GODOT_VERSION_LINE)
        return apk

    def run_kwargs(self, **extra):
        kwargs = dict(
            environ=self.environ(), platform_name=self.platform,
            which=self.which, user_reader=lambda: "",
            version_runner=self.version_runner, adb_override=str(self.adb),
            lock_temp_root=self.locktemp, retry_delay=0.0,
            tool_runner=self.tool_runner,
            server_checker=lambda adb, server, environ: None)
        kwargs.update(extra)
        return kwargs

    def run_device(self, device="FAKE-001", **extra):
        kwargs = self.run_kwargs(**extra)
        kwargs.pop("tool_runner", None)  # device command takes no tool runner
        return device_mod.run_device(device=device, **kwargs)

    def capture(self, fn):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            code = fn()
        return code, out.getvalue(), err.getvalue()


class FixtureTestCase(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="vlacky-device-test-")
        self.addCleanup(self._tmp.cleanup)
        self.base = Path(self._tmp.name).resolve()
        self.fx = DeviceFixture(self.base)
        self.git = d1t.FakeGit(tracked=["project.godot"])


def assert_no_forbidden(case, fx: DeviceFixture):
    for argv in fx.adb_argv():
        tokens = [str(a) for a in argv]
        case.assertNotIn("kill-server", tokens)
        case.assertNotIn("start-server", tokens)
        case.assertNotIn("uninstall", tokens)
        case.assertNotIn("cz.vlacky.hra", tokens)
        for first, second in zip(tokens, tokens[1:]):
            case.assertFalse(first == "pm" and second == "clear",
                             str(tokens))


class LockBehaviourTests(FixtureTestCase):
    def test_holder_startup_timeout_tears_down(self):
        # Fix D2-15: a holder that never answers is killed after
        # the bounded startup window, stderr drained into the error.
        import threading as _threading

        class BlockingStdout:
            def readline(self):
                _threading.Event().wait(30)
                return b""

            def close(self):
                pass

        class FakeProc:
            def __init__(self):
                self.stdin = io.BytesIO()
                self.stdout = BlockingStdout()
                self.stderr = io.BytesIO(b"holder-boom\n")
                self.terminated = False
                self.killed = False

            def wait(self, timeout=None):
                return 0

            def poll(self):
                return 0

            def terminate(self):
                self.terminated = True

            def kill(self):
                self.killed = True

        proc = FakeProc()

        def factory(argv, **kwargs):
            return proc

        with self.assertRaises(device_mod.DeviceLockError) as caught:
            device_mod.acquire_device_lock(
                ["FAKE-001"], environ=self.fx.environ(),
                platform_name="win32", temp_root=self.fx.locktemp,
                backend="holder", which=lambda name: "powershell",
                popen_factory=factory, holder_startup_timeout=0.5)
        self.assertIn("did not answer within 0.5 s",
                      str(caught.exception))
        self.assertIn("holder-boom", str(caught.exception))

    def test_second_acquire_refused_while_held(self):
        first = device_mod.acquire_device_lock(
            ["FAKE-001"], environ=self.fx.environ(),
            platform_name=self.fx.platform, temp_root=self.fx.locktemp)
        try:
            with self.assertRaises(device_mod.DeviceLockError) as caught:
                device_mod.acquire_device_lock(
                    ["FAKE-001"], environ=self.fx.environ(),
                    platform_name=self.fx.platform,
                    temp_root=self.fx.locktemp)
            self.assertIn("locked for measurement", str(caught.exception))
        finally:
            first.release()
        # Released: a fresh acquire succeeds and cleans up.
        again = device_mod.acquire_device_lock(
            ["FAKE-001"], environ=self.fx.environ(),
            platform_name=self.fx.platform, temp_root=self.fx.locktemp)
        again.release()

    def test_stale_lock_record_taken_over(self):
        path = device_mod.lock_path_for(self.fx.locktemp, "FAKE-001")
        path.write_text(json.dumps({
            "serial": "FAKE-001", "pid": 4194303,
            "start_time": "2020-01-01T00:00:00.0000000Z",
            "token": "deadbeef", "created_at": "2020-01-01T00:00:00.0000000Z",
        }), encoding="utf-8")
        lock = device_mod.acquire_device_lock(
            ["FAKE-001"], environ=self.fx.environ(),
            platform_name=self.fx.platform, temp_root=self.fx.locktemp)
        try:
            record = lock.records[0]
            self.assertTrue(record.reclaimed)
            self.assertIn("stale", str(record.reclaimed))
        finally:
            lock.release()

    def test_unreadable_lock_record_taken_over(self):
        path = device_mod.lock_path_for(self.fx.locktemp, "FAKE-001")
        path.write_text("not json", encoding="utf-8")
        lock = device_mod.acquire_device_lock(
            ["FAKE-001"], environ=self.fx.environ(),
            platform_name=self.fx.platform, temp_root=self.fx.locktemp)
        try:
            self.assertTrue(lock.records[0].reclaimed)
        finally:
            lock.release()

    def test_wireless_locks_both_address_and_hardware_serial(self):
        self.fx.write_scenario({"hw_serial": "FAKE-HW-9",
                                "devices": [["192.168.1.50:5555", "device"]]})
        code, out, err = self.fx.capture(
            lambda: self.fx.run_device(device="192.168.1.50:5555"))
        self.assertEqual(code, 0, err)
        payload = json.loads(out)
        self.assertEqual(payload["LockedSerials"],
                         sorted(["192.168.1.50:5555", "FAKE-HW-9"]))
        # Exactly one unlocked getprop ro.serialno preceded the lock; the
        # second getprop (full dump inside the lock) is a different call.
        serial_reads = [a for a in self.fx.adb_argv()
                        if "shell" in a and "ro.serialno" in a]
        self.assertEqual(len(serial_reads), 1)

    def test_wsl_without_interop_refused(self):
        if WINDOWS:
            self.skipTest("WSL refusal is a Linux-path behaviour")
        env = self.fx.environ(WSL_DISTRO_NAME="Ubuntu")
        with self.assertRaises(device_mod.DeviceLockError) as caught:
            device_mod.acquire_device_lock(
                ["FAKE-001"], environ=env, platform_name="linux",
                which=lambda cmd: None, temp_root=self.fx.locktemp,
                backend="holder")
        self.assertIn("WSL interop unavailable", str(caught.exception))

    def test_invalid_lock_serial_rejected(self):
        with self.assertRaises(device_mod.DeviceUsageError):
            device_mod.acquire_device_lock(
                ["bad serial"], environ=self.fx.environ(),
                platform_name=self.fx.platform, temp_root=self.fx.locktemp)


@unittest.skipUnless(WINDOWS, "real holder cross-checks are Windows-only")
class PowerShellLockCrossTests(FixtureTestCase):
    def _spawn_ps_holder(self, serials):
        script = REPO_ROOT / "tools" / "adb-lock-holder.ps1"
        proc = subprocess.Popen(
            ["powershell", "-NoProfile", "-NonInteractive",
             "-ExecutionPolicy", "Bypass", "-File", str(script),
             "-Serial", ",".join(serials), "-TempRoot",
             str(self.fx.locktemp)],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE)
        line = proc.stdout.readline().decode("utf-8", errors="replace")
        payload = json.loads(line)
        self.assertTrue(payload.get("ok"), line)
        return proc

    def test_python_refused_while_powershell_holds_lock(self):
        proc = self._spawn_ps_holder(["FAKE-001"])
        try:
            with self.assertRaises(device_mod.DeviceLockError) as caught:
                device_mod.acquire_device_lock(
                    ["FAKE-001"], environ=self.fx.environ(),
                    platform_name="win32", temp_root=self.fx.locktemp)
            self.assertIn("locked for measurement", str(caught.exception))
        finally:
            proc.stdin.close()
            proc.wait(timeout=15)
            proc.stdout.close()
            proc.stderr.close()

    def test_powershell_refused_while_python_holds_lock(self):
        lock = device_mod.acquire_device_lock(
            ["FAKE-001"], environ=self.fx.environ(), platform_name="win32",
            temp_root=self.fx.locktemp)
        try:
            script = self.base / "trylock.ps1"
            script.write_text(
                ". $env:VLACKY_TEST_COMMON\n"
                "Enter-AdbDeviceLock -Serial FAKE-001 "
                "-TempRoot $env:VLACKY_TEST_TEMP | Out-Null\n"
                "Write-Output ACQUIRED\n", encoding="utf-8")
            env = dict(os.environ)
            env["VLACKY_TEST_COMMON"] = str(
                REPO_ROOT / "tools" / "adb-lock-common.ps1")
            env["VLACKY_TEST_TEMP"] = str(self.fx.locktemp)
            proc = subprocess.run(
                ["powershell", "-NoProfile", "-NonInteractive", "-File",
                 str(script)], stdout=subprocess.PIPE,
                stderr=subprocess.PIPE, timeout=60, env=env)
            self.assertNotEqual(proc.returncode, 0)
            combined = (proc.stdout + proc.stderr).decode(
                "utf-8", errors="replace")
            self.assertIn("locked for measurement", combined)
            self.assertNotIn("ACQUIRED", combined)
        finally:
            lock.release()

    def test_holder_death_detected_and_lock_stale(self):
        lock = device_mod.acquire_device_lock(
            ["FAKE-001"], environ=self.fx.environ(), platform_name="win32",
            temp_root=self.fx.locktemp)
        lock.assert_alive()
        lock._proc.kill()
        lock._proc.wait(timeout=10)
        with self.assertRaises(device_mod.DeviceLockLost):
            lock.assert_alive()
        lock.release()  # must not hang or raise
        # The stale record is reclaimable by the next contender.
        again = device_mod.acquire_device_lock(
            ["FAKE-001"], environ=self.fx.environ(), platform_name="win32",
            temp_root=self.fx.locktemp)
        try:
            self.assertTrue(again.records[0].reclaimed)
        finally:
            again.release()


@unittest.skipUnless(POSIX, "native fcntl lock is POSIX-only")
class NativeLockTests(FixtureTestCase):
    def test_native_lock_second_acquire_refused_even_with_token_env(self):
        # Fix C: no reentrancy and no token inheritance on the
        # Python side; VLACKY_ADB_LOCK_TOKEN is ignored outright.
        env = self.fx.environ()
        first = device_mod.acquire_device_lock(
            ["FAKE-001"], environ=env, platform_name="linux",
            temp_root=self.fx.locktemp, backend="native")
        try:
            with self.assertRaises(device_mod.DeviceLockError):
                device_mod.acquire_device_lock(
                    ["FAKE-001"], environ=env, platform_name="linux",
                    temp_root=self.fx.locktemp, backend="native")
            token_env = dict(env)
            token_env["VLACKY_ADB_LOCK_TOKEN"] = first.records[0].token
            with self.assertRaises(device_mod.DeviceLockError):
                device_mod.acquire_device_lock(
                    ["FAKE-001"], environ=token_env, platform_name="linux",
                    temp_root=self.fx.locktemp, backend="native")
            first.assert_alive()
        finally:
            first.release()
        self.assertFalse(
            device_mod.lock_path_for(self.fx.locktemp, "FAKE-001").exists())


class AdbClientTests(FixtureTestCase):
    def client(self, device="FAKE-001", **kwargs):
        return device_mod.AdbClient(str(self.fx.adb), device,
                                    environ=self.fx.environ(),
                                    retry_delay=0.0, **kwargs)

    def test_forbidden_commands_refused_before_execution(self):
        client = self.client()
        for arguments in (["kill-server"], ["start-server"],
                          ["uninstall", "cz.vlacky.hra.benchmark"],
                          ["shell", "pm", "clear", "cz.vlacky.hra.benchmark"],
                          ["shell", "pm", "path", "cz.vlacky.hra"]):
            with self.assertRaises(device_mod.DeviceError,
                                   msg=str(arguments)):
                client.run_raw(arguments)
        self.assertEqual(self.fx.adb_log(), [])

    def test_server_env_never_inherited(self):
        env = self.fx.environ(ADB_SERVER_SOCKET="tcp:9.9.9.9:1",
                              ANDROID_ADB_SERVER_HOST="9.9.9.9",
                              ANDROID_ADB_SERVER_PORT="1")
        client = device_mod.AdbClient(str(self.fx.adb), "FAKE-001",
                                      environ=env, retry_delay=0.0)
        result = client.run_raw(["devices"], with_device=False)
        self.assertEqual(result.code, 0)
        self.assertNotIn("-H", self.fx.adb_argv()[-1])

    def test_explicit_server_flags_passed(self):
        client = self.client(server="192.168.1.9:5037")
        client.run_raw(["devices"], with_device=False)
        self.assertEqual(self.fx.adb_argv()[-1][:4],
                         ["-H", "192.168.1.9", "-P", "5037"])

    def test_invalid_server_rejected(self):
        for bad in ("localhost", "host:0", "host:70000", ":5037", "a:b:c"):
            with self.assertRaises(device_mod.DeviceUsageError, msg=bad):
                device_mod.parse_adb_server(bad)

    def test_retry_reprobes_server_before_reconnect(self):
        # Fix D2-7: the endpoint is re-probed before each reconnect.
        self.fx.write_scenario({"logcat_fail_first": 1})
        probes = []
        client = device_mod.AdbClient(
            str(self.fx.adb), "192.168.1.50:5555",
            environ=self.fx.environ(), retry_delay=0.0,
            server_probe=lambda: probes.append(1))
        result = client.retry(["logcat", "-d"])
        self.assertEqual(result.code, 0)
        self.assertEqual(len(probes), 1)

    def test_retry_reconnects_wireless_by_address(self):
        self.fx.write_scenario({"logcat_fail_first": 1})
        client = self.client(device="192.168.1.50:5555",
                             server=None)
        result = client.retry(["logcat", "-d"])
        self.assertEqual(result.code, 0)
        self.assertEqual(result.attempts, 2)
        self.assertIn("connect 192.168.1.50:5555", result.reconnect)
        assert_no_forbidden(self, self.fx)


class _FakeSmartServer:
    """Real adb smart-socket wire format: raw OKAY status, then a
    4-hex length frame whose payload is the version as hex
    (``0029`` = 41)."""

    def __init__(self, version_int):
        self.version = version_int
        self.requests = []
        self._sock = socket.socket()
        self._sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self._sock.bind(("127.0.0.1", 0))
        self.port = self._sock.getsockname()[1]
        self._sock.listen(4)
        self._thread = threading.Thread(target=self._serve, daemon=True)

    def __enter__(self):
        self._thread.start()
        return self

    def __exit__(self, *args):
        try:
            self._sock.close()
        except OSError:
            pass

    def _frame(self, payload: bytes) -> bytes:
        return ("%04x" % len(payload)).encode("ascii") + payload

    def _serve(self):
        self._sock.settimeout(10)
        try:
            while True:
                conn, _addr = self._sock.accept()
                with conn:
                    conn.settimeout(5)
                    header = conn.recv(4)
                    length = int(header.decode("ascii"), 16)
                    payload = b""
                    while len(payload) < length:
                        payload += conn.recv(length - len(payload))
                    self.requests.append(payload)
                    if payload == b"host:version":
                        body = ("%04x" % self.version).encode("ascii")
                        conn.sendall(b"OKAY" + self._frame(body))
                    else:
                        conn.sendall(b"FAIL" + self._frame(b"unknown"))
        except (OSError, ValueError):
            pass


class ServerVersionTests(FixtureTestCase):
    def test_mismatch_refuses_and_sends_only_host_version(self):
        with _FakeSmartServer(9) as server:
            with self.assertRaises(device_mod.DeviceError) as caught:
                device_mod.check_adb_server(
                    str(self.fx.adb), "127.0.0.1:%d" % server.port,
                    self.fx.environ())
            self.assertIn("version 1.0.9", str(caught.exception))
            self.assertIn("client is 1.0.41", str(caught.exception))
            self.assertEqual(server.requests, [b"host:version"])
        commands = [a for a in self.fx.adb_argv()
                    if a and a[0] != "version"]
        self.assertEqual(commands, [])

    def test_matching_server_accepted(self):
        with _FakeSmartServer(41) as server:
            version = device_mod.check_adb_server(
                str(self.fx.adb), "127.0.0.1:%d" % server.port,
                self.fx.environ())
            self.assertEqual(version, "1.0.41")
            self.assertEqual(server.requests, [b"host:version"])

    def test_no_server_means_client_may_start_one(self):
        def refused(address, timeout=None):
            raise ConnectionRefusedError("refused")

        self.assertIsNone(device_mod.check_adb_server(
            str(self.fx.adb), "127.0.0.1:5037", self.fx.environ(),
            connector=refused, platform_name="linux"))

    def test_locked_alias_transport_refused(self):
        # Fix D2-9: same product/model/device under another
        # transport name with a live lock record refuses the session.
        self.fx.write_scenario({"devices": [
            ["FAKE-001", "device", "usb:1-1 product:x model:y device:z"],
            ["USB-002", "device", "product:x model:y device:z"]]})
        alias_path = device_mod.lock_path_for(self.fx.locktemp, "USB-002")
        alias_path.parent.mkdir(parents=True, exist_ok=True)
        alias_path.write_text(json.dumps({
            "serial": "USB-002", "pid": os.getpid(),
            "start_time": "2026-01-01T00:00:00.0000000Z",
            "token": "other-token"}), encoding="utf-8")
        kwargs = self.fx.run_kwargs()
        kwargs.pop("tool_runner", None)
        with self.assertRaises(device_mod.DeviceError) as caught:
            device_mod.open_device_session(device="FAKE-001", **kwargs)
        self.assertIn("also appears as 'USB-002'", str(caught.exception))

    def test_wireless_without_serialno_refused(self):
        # Fix D2-9: ip:port without a readable ro.serialno refuses.
        self.fx.write_scenario({
            "devices": [["192.168.1.50:5555", "device"]],
            "hw_serial_exit": 1})
        kwargs = self.fx.run_kwargs()
        kwargs.pop("tool_runner", None)
        with self.assertRaises(device_mod.DeviceError) as caught:
            device_mod.open_device_session(
                device="192.168.1.50:5555", **kwargs)
        self.assertIn("cannot read ro.serialno", str(caught.exception))

    def test_holder_record_token_change_detected(self):
        # Fix D2-10: assert_alive re-reads the on-disk record.
        path = device_mod.lock_path_for(self.fx.locktemp, "FAKE-001")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({
            "serial": "FAKE-001", "pid": os.getpid(),
            "start_time": "2026-01-01T00:00:00.0000000Z",
            "token": "our-token"}), encoding="utf-8")

        class FakeProc:
            pid = 424242

            def poll(self):
                return None

        record = device_mod.LockRecord(
            serial="FAKE-001", path=path, pid=os.getpid(),
            start_time="2026-01-01T00:00:00.0000000Z", token="our-token")
        lock = device_mod.HolderDeviceLock(
            ["FAKE-001"], self.fx.locktemp, FakeProc(), [record])
        lock.assert_alive()
        path.write_text(json.dumps({
            "serial": "FAKE-001", "pid": os.getpid(),
            "start_time": "2026-01-01T00:00:00.0000000Z",
            "token": "tampered"}), encoding="utf-8")
        with self.assertRaises(device_mod.DeviceLockLost):
            lock.assert_alive()

    def test_windows_default_endpoint_requires_our_adb_executable(self):
        # Fix D2-7: on Windows the default local endpoint's listening
        # process must be exactly our SDK adb; anything else (or an
        # unattributable listener) refuses before any client call.
        class FakeConn:
            def __init__(self):
                self.buf = b"OKAY" + b"0004" + b"0029"
                self.sent = []

            def sendall(self, data):
                self.sent.append(data)

            def recv(self, n):
                chunk, self.buf = self.buf[:n], self.buf[n:]
                return chunk

            def close(self):
                pass

        def check(resolver):
            conn = FakeConn()
            return device_mod.check_adb_server(
                str(self.fx.adb), "127.0.0.1:5037", self.fx.environ(),
                connector=lambda address, timeout=None: conn,
                platform_name="win32", process_resolver=resolver)

        with self.assertRaises(device_mod.DeviceError) as caught:
            check(lambda port: r"C:\other\adb.exe")
        self.assertIn("different adb executable", str(caught.exception))
        with self.assertRaises(device_mod.DeviceError) as caught:
            check(lambda port: None)
        self.assertIn("cannot identify", str(caught.exception))
        self.assertEqual(check(lambda port: str(self.fx.adb)), "1.0.41")

    def test_session_probes_before_first_client_call(self):
        calls = []

        def checker(adb, server, environ):
            calls.append((adb, server))

        kwargs = self.fx.run_kwargs(server_checker=checker)
        kwargs.pop("tool_runner", None)
        session = device_mod.open_device_session(
            device="FAKE-001", **kwargs)
        try:
            self.assertEqual(len(calls), 1)
            self.assertIsNone(calls[0][1])  # default endpoint probed
        finally:
            session.close()

    def test_session_refuses_on_probe_mismatch_before_devices(self):
        def checker(adb, server, environ):
            raise device_mod.DeviceError("version mismatch (test)")

        kwargs = self.fx.run_kwargs(server_checker=checker)
        kwargs.pop("tool_runner", None)
        with self.assertRaises(device_mod.DeviceError):
            device_mod.open_device_session(device="FAKE-001", **kwargs)
        self.assertEqual(self.fx.adb_argv(), [])


class EvidenceAndReuseTests(FixtureTestCase):
    def client(self):
        return device_mod.AdbClient(str(self.fx.adb), "FAKE-001",
                                    environ=self.fx.environ(),
                                    retry_delay=0.0)

    def test_evidence_parsing(self):
        evidence = device_mod.get_installed_evidence(
            self.client(), device_mod.BENCHMARK_PACKAGE, self.fx.tmp)
        self.assertTrue(evidence.pm_path_ok)
        self.assertEqual(evidence.paths, ["/data/app/~~fake/base.apk"])
        self.assertEqual(evidence.installed_version_code, "22001")
        self.assertEqual(evidence.installed_version_name, "0.22.1")
        self.assertEqual(evidence.hash_source, "adb-shell-sha256sum")
        self.assertEqual(
            evidence.sha256,
            hashlib.sha256(b"installed-bytes").hexdigest())

    def test_evidence_not_installed(self):
        self.fx.write_scenario({"installed": False})
        evidence = device_mod.get_installed_evidence(
            self.client(), device_mod.BENCHMARK_PACKAGE, self.fx.tmp)
        self.assertTrue(evidence.pm_path_ok)
        self.assertEqual(evidence.paths, [])
        self.assertEqual(evidence.sha256, "")

    def test_evidence_rejects_nonconforming_remote_apk_path(self):
        # Fix D2-14: device-reported paths must match the strict shape.
        self.fx.write_scenario({"pm_path_text": "package:/etc/passwd"})
        evidence = device_mod.get_installed_evidence(
            self.client(), device_mod.BENCHMARK_PACKAGE, self.fx.tmp)
        self.assertTrue(evidence.pm_path_ok)
        self.assertIn("strict validation", evidence.hash_error)
        self.assertEqual(evidence.sha256, "")

    def test_shell_arguments_quoted_for_device(self):
        # Fix D2-14.
        client = self.client()
        argv = client.build_argv(
            ["shell", "rm", "-f", "/data/app/x y/hitch-*.json"])
        self.assertIn("'/data/app/x y/hitch-*.json'", argv)
        safe = client.build_argv(
            ["shell", "sha256sum", "/data/app/~~a+b/base.apk"])
        self.assertIn("/data/app/~~a+b/base.apk", safe)

    def test_evidence_absent_confirmed_by_pm_list(self):
        # Fix D2-11: pm path exit 1 + successful empty exact-match
        # list means confirmed absent, not inconclusive.
        self.fx.write_scenario({"pm_exit": 1, "installed": False})
        evidence = device_mod.get_installed_evidence(
            self.client(), device_mod.BENCHMARK_PACKAGE, self.fx.tmp)
        self.assertTrue(evidence.absent)
        self.assertFalse(evidence.pm_path_ok)
        self.assertTrue(evidence.to_dict()["Absent"])

    def test_evidence_absent_inconclusive_when_list_fails(self):
        self.fx.write_scenario({"pm_exit": 1, "pm_list_exit": 1})
        evidence = device_mod.get_installed_evidence(
            self.client(), device_mod.BENCHMARK_PACKAGE, self.fx.tmp)
        self.assertFalse(evidence.absent)

    def test_evidence_pull_fallback(self):
        self.fx.write_scenario({"sha256sum_exit": 1})
        evidence = device_mod.get_installed_evidence(
            self.client(), device_mod.BENCHMARK_PACKAGE, self.fx.tmp)
        self.assertEqual(evidence.hash_source, "adb-pull-sha256")
        self.assertEqual(evidence.sha256,
                         hashlib.sha256(b"installed-bytes").hexdigest())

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


class InstallAndDeviceTests(FixtureTestCase):
    def run_install(self, apk, **extra):
        return self.fx.capture(lambda: device_mod.run_install(
            device="FAKE-001", apk=str(apk), **self.fx.run_kwargs(**extra)))

    def test_device_command_json(self):
        code, out, err = self.fx.capture(lambda: self.fx.run_device())
        self.assertEqual(code, 0, err)
        payload = json.loads(out)
        self.assertEqual(payload["Device"]["Status"], "verified")
        self.assertEqual(payload["Device"]["Model"], "Fake Tablet")
        self.assertEqual(payload["Device"]["Gpu"], "Mali-G710")
        self.assertEqual(payload["InstalledBenchmark"]["Paths"],
                         ["/data/app/~~fake/base.apk"])
        assert_no_forbidden(self, self.fx)

    def test_device_not_online_refused(self):
        self.fx.write_scenario({"devices": [["OTHER-1", "device"]]})
        code, _out, err = self.fx.capture(lambda: self.fx.run_device())
        self.assertEqual(code, 1)
        self.assertIn("not an authorized online device", err)

    def test_install_happy_path(self):
        self.fx.write_scenario({"installed_apk_text": "installed-bytes"})
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_install(apk)
        self.assertEqual(code, 0, err)
        installs = [a for a in self.fx.adb_argv() if "install" in a]
        self.assertEqual(len(installs), 1)
        self.assertIn("--no-incremental", installs[0])
        self.assertIn("-r", installs[0])
        assert_no_forbidden(self, self.fx)

    def test_install_cert_mismatch_refused_before_install(self):
        self.fx.write_scenario({"supplied_cert": "11" * 32,
                                "installed_cert": "22" * 32})
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_install(apk)
        self.assertEqual(code, 1)
        self.assertIn("signing certificate mismatch", err)
        self.assertIn("nothing was uninstalled", err.lower())
        self.assertFalse([a for a in self.fx.adb_argv()
                          if "install" in a])
        assert_no_forbidden(self, self.fx)

    def test_install_unverifiable_installed_cert_refused(self):
        self.fx.write_scenario({"installed_cert_exit": 1})
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_install(apk)
        self.assertEqual(code, 1)
        self.assertIn("cannot read the signing certificate of the "
                      "installed", err)
        self.assertFalse([a for a in self.fx.adb_argv()
                          if "install" in a])

    def test_install_game_package_apk_refused(self):
        self.fx.write_scenario({"badging_package": "cz.vlacky.hra"})
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_install(apk)
        self.assertEqual(code, 1)
        self.assertIn("isolated benchmark package", err)
        adb_only = [e["argv"] for e in self.fx.adb_log()
                    if "tool" not in e]
        self.assertEqual(adb_only, [])


def _bench_line(**overrides):
    entry = {"mode": "near", "profile": "gameplay", "frame_ms": 20.0,
             "picture_colors": 100}
    entry.update(overrides)
    return "I godot: BENCH " + json.dumps(entry)


class BenchmarkTests(FixtureTestCase):
    def run_perf(self, apk=None, **extra):
        kwargs = dict(root=self.fx.root, kind="performance",
                      device="FAKE-001", keep_installed=True,
                      expected_cases=2, git_runner=self.git,
                      backend=FakeScanBackend(),
                      sleep=self.fx.clock.sleep,
                      monotonic=self.fx.clock.monotonic,
                      **self.fx.run_kwargs())
        kwargs.update(extra)
        if apk is None:
            apk = kwargs.pop("apk", None)
        if apk is not None:
            kwargs["apk"] = str(apk)
        return self.fx.capture(
            lambda: device_mod.run_benchmark(**kwargs))

    def perf_scenario(self, snapshots, **extra):
        scenario = {"log": {"performance": snapshots}}
        scenario.update(extra)
        return self.fx.write_scenario(scenario)

    def test_performance_happy_path(self):
        self.perf_scenario([
            _bench_line(mode="near"),
            _bench_line(mode="cab"),
            "I godot: PROFILE {\"cpu\": 1}",
            "I godot: PROBE_DONE",
        ])
        apk = self.fx.supplied_apk()
        code, out, err = self.run_perf(apk)
        self.assertEqual(code, 0, err)
        directory = None
        for line in (out + err).splitlines():
            if line.startswith("Results and logs: "):
                directory = Path(line.split(": ", 1)[1])
        self.assertIsNotNone(directory)
        results = json.loads((directory / "results.json").read_text(
            encoding="utf-8"))
        self.assertEqual(len(results), 2)
        provenance = results[0]["provenance"]
        self.assertEqual(provenance["Format"],
                         "vlacky-benchmark-provenance/1")
        self.assertEqual(provenance["Status"], "verified")
        self.assertEqual(provenance["Kind"], "android-performance-probe")
        self.assertEqual(provenance["Apk"]["Build"]["Status"], "verified")
        self.assertTrue((directory / "profile.json").is_file())
        self.assertTrue(any("force-stop" in a for a in self.fx.adb_argv()))
        assert_no_forbidden(self, self.fx)

    def _zip_apk(self, entries):
        import io as _io
        import zipfile as _zipfile
        buf = _io.BytesIO()
        with _zipfile.ZipFile(buf, "w") as zf:
            zf.writestr("AndroidManifest.xml", b"manifest")
            for name in entries:
                zf.writestr(name, b"so")
        return buf.getvalue()

    def test_benchmark_refuses_debug_template_apk(self):
        # Fix item 18: a supplied debug-template APK is refused
        # before any device session, lock or adb command.
        apk = self.fx.supplied_apk(content=self._zip_apk(
            ["lib/arm64-v8a/libgodot.android.debug.so"]))
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 1)
        self.assertIn("detected build type: debug", err)
        # No device command ran (the aapt identity probe through the
        # fake tool runner is the only launch allowed).
        device_calls = [a for a in self.fx.adb_argv()
                        if "-s" in [str(x) for x in a]
                        or "shell" in [str(x) for x in a]
                        or "install" in [str(x) for x in a]]
        self.assertEqual(device_calls, [])

    def test_benchmark_refuses_unknown_build_type_apk(self):
        # Fix D1-6: no positive release evidence, no benchmark.
        apk = self.fx.supplied_apk(content=b"plain-bytes-not-a-zip")
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 1)
        self.assertIn("detected build type: unknown", err)
        self.assertEqual([a for a in self.fx.adb_argv()
                          if "install" in [str(x) for x in a]], [])

    def test_supplied_apk_is_copied_into_run_directory(self):
        # Fix D2-8: install and provenance use the private copy.
        self.perf_scenario([
            _bench_line(mode="near"),
            _bench_line(mode="cab"),
            "I godot: PROBE_DONE",
        ])
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 0, err)
        installs = [a for a in self.fx.adb_argv()
                    if "install" in [str(x) for x in a]]
        self.assertTrue(installs)
        installed_path = [str(x) for x in installs[0]][-1]
        self.assertTrue(installed_path.replace("\\", "/")
                        .endswith("/supplied.apk"))
        self.assertNotEqual(installed_path, str(apk))

    def test_performance_records_apk_build_type(self):
        # Fix item 18: the build type lands in the benchmark
        # Configuration data without touching the sidecar schema.
        self.perf_scenario([
            _bench_line(mode="near"),
            _bench_line(mode="cab"),
            "I godot: PROBE_DONE",
        ])
        apk = self.fx.supplied_apk(content=self._zip_apk(
            ["lib/arm64-v8a/libsentry.android.release.so"]))
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 0, err)
        directory = None
        for line in (_out + err).splitlines():
            if line.startswith("Results and logs: "):
                directory = Path(line.split(": ", 1)[1])
        results = json.loads((directory / "results.json").read_text(
            encoding="utf-8"))
        self.assertEqual(
            results[0]["provenance"]["Configuration"]["BuildType"],
            "release")

    def test_performance_duplicate_cases_fail(self):
        # Fix D2-13: duplicate case identities refuse.
        self.perf_scenario([
            _bench_line(mode="near"),
            _bench_line(mode="near"),
            "I godot: PROBE_DONE",
        ])
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 1)
        self.assertIn("duplicate performance cases", err)

    def test_performance_nonfinite_metric_fails(self):
        # Fix D2-13: non-finite metrics refuse.
        self.perf_scenario([
            _bench_line(mode="near", frame_ms=float("inf")),
            _bench_line(mode="cab"),
            "I godot: PROBE_DONE",
        ])
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 1)
        self.assertIn("not finite", err)

    def test_performance_incomplete_cases_fail(self):
        self.perf_scenario([_bench_line(mode="near"), "I godot: PROBE_DONE"])
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 1)
        self.assertIn("incomplete measurement: 1/2", err)

    def test_performance_script_error_fails(self):
        self.perf_scenario([
            "E godot: SCRIPT ERROR: boom", "I godot: PROBE_DONE"])
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 1)
        self.assertIn("measurement reported an error", err)

    def test_performance_app_never_starts(self):
        self.perf_scenario(["I godot: PROBE_DONE"], pidof_sequence=[""])
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 1)
        self.assertIn("measurement app is not running", err)

    def test_busy_project_refused_before_device(self):
        apk = self.fx.supplied_apk()
        busy = FakeScanBackend(conflicts=[
            runner.Conflict(pid=777, name="Godot.exe", command_line="x")])
        code, _out, err = self.run_perf(apk, backend=busy)
        self.assertEqual(code, 1)
        self.assertIn("Refusing measurement", err)
        self.assertIn("PID 777", err)
        self.assertEqual(self.fx.adb_log(), [])

    def test_keep_installed_required(self):
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_perf(apk, keep_installed=False)
        self.assertEqual(code, 2)
        self.assertIn("--keep-installed is required", err)

    def test_build_through_d1_when_no_apk(self):
        self.perf_scenario([
            _bench_line(mode="near"), _bench_line(mode="cab"),
            "I godot: PROBE_DONE"])
        calls = []

        def fake_build(root_arg, **kwargs):
            kwargs["root"] = root_arg
            calls.append(kwargs)
            out = Path(kwargs["output"])
            out.write_bytes(b"built-bytes")
            android_mod.write_apk_build_record(
                out, runner.Provenance(commit=HEAD_SHA, dirty=False,
                                       status="verified"),
                GODOT_VERSION_LINE)
            return 0

        with unittest.mock.patch.object(
                android_mod, "run_android_build", fake_build):
            code, _out, err = self.run_perf(signing="unsigned")
        self.assertEqual(code, 0, err)
        self.assertEqual(calls[0]["variant"], "performance-probe")
        self.assertEqual(calls[0]["signing"], "unsigned")

    def test_interruption_force_stops_while_locked(self):
        self.perf_scenario([_bench_line(mode="near")])  # never PROBE_DONE
        apk = self.fx.supplied_apk()
        self.fx.clock.interrupt_on_sleep = 3
        code, _out, err = self.run_perf(apk, timeout_seconds=120)
        self.assertEqual(code, 130)
        self.assertIn("Interrupted", err)
        self.assertTrue(any("force-stop" in a for a in self.fx.adb_argv()))
        # Lock was released afterwards.
        self.assertFalse(
            device_mod.lock_path_for(self.fx.locktemp, "FAKE-001").exists())

    def test_holder_death_mid_run_fails_without_touching_device(self):
        if not WINDOWS:
            self.skipTest("holder exists only on Windows/WSL")
        self.perf_scenario([_bench_line(mode="near")],
                            kill_holder_on="install")
        apk = self.fx.supplied_apk()
        code, _out, err = self.run_perf(apk)
        self.assertEqual(code, 1)
        self.assertIn("holder process", err)
        # The install killed the holder; the very next adb call (the
        # pre-run force-stop) must have been refused by the lock guard.
        installs = [i for i, a in enumerate(self.fx.adb_argv())
                    if "install" in a]
        force_stops = [i for i, a in enumerate(self.fx.adb_argv())
                       if "force-stop" in a]
        self.assertTrue(installs)
        self.assertFalse([i for i in force_stops if i > installs[0]])


class View3dRequestTests(unittest.TestCase):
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
            # Fix D2-16: PowerShell numeric ranges.
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(measure_seconds=601.0)),
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(hitch_threshold=1001.0)),
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(hitch_viewport_scale=0.1)),
            dict(profiles=("hitch_gameplay",), fixture="stress",
                 hitch=device_mod.HitchOptions(hitch_views="bogus")),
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


def _view3d_lines(setting, fixture="regular", modes=("near", "cab"),
                  **result_overrides):
    lines = []
    for mode in modes:
        entry = {"mode": mode, "profile": setting, "frame_ms": 20.0,
                 "picture_colors": 100}
        entry.update(result_overrides)
        entry["mode"] = mode
        lines.append("I godot: BENCH_3D " + json.dumps(entry))
    meta = {"fixture": fixture, "cases": len(modes), "frame_guard": "on"}
    if setting == "hitch_gameplay":
        meta["hitch"] = {"threshold_ms": 33.0, "no_probes": False}
    lines.append("I godot: VIEW3D_META " + json.dumps(meta))
    lines.append("I godot: VIEW3D_DONE %s %s" % (fixture, setting))
    return lines


class View3dRunTests(FixtureTestCase):
    def run_view3d(self, apk=None, **extra):
        kwargs = dict(root=self.fx.root, kind="view3d", device="FAKE-001",
                      keep_installed=True, fixture="regular",
                      profiles=("gameplay",), git_runner=self.git,
                      backend=FakeScanBackend(),
                      sleep=self.fx.clock.sleep,
                      monotonic=self.fx.clock.monotonic,
                      **self.fx.run_kwargs())
        kwargs.update(extra)
        if apk is not None:
            kwargs["apk"] = str(apk)
        return self.fx.capture(lambda: device_mod.run_benchmark(**kwargs))

    def scenario_for(self, setting, lines, **extra):
        scenario = {
            "log": {"ready": ["I godot: VIEW3D_READY {}"],
                    "run": {setting: lines}},
            "device_files": {},
        }
        scenario.update(extra)
        return self.fx.write_scenario(scenario)

    def test_gameplay_happy_and_request_pushed(self):
        apk = self.fx.supplied_apk()
        self.scenario_for("gameplay", _view3d_lines("gameplay"))
        code, out, err = self.run_view3d(apk)
        self.assertEqual(code, 0, err)
        directory = None
        for line in (out + err).splitlines():
            if line.startswith("Results: "):
                directory = Path(line.split(": ", 1)[1])
        self.assertIsNotNone(directory)
        entries = json.loads((directory / "results.json").read_text(
            encoding="utf-8"))
        self.assertEqual(len(entries), 1)
        self.assertEqual(entries[0]["provenance"]["Status"], "verified")
        self.assertEqual(entries[0]["provenance"]["Kind"], "android-3d")
        self.assertEqual(entries[0]["metadata"]["fixture"], "regular")
        pushed = [json.loads(line) for line in
                  (self.fx.state / "requests.jsonl").read_text(
                      encoding="utf-8").splitlines() if line.strip()]
        self.assertEqual(len(pushed), 1)
        request = json.loads(pushed[0]["text"])
        self.assertEqual(request["action"], "gameplay")
        self.assertEqual(request["fixture"], "regular")
        self.assertEqual(request["frame_guard"], "on")
        self.assertTrue(any("force-stop" in a for a in self.fx.adb_argv()))
        assert_no_forbidden(self, self.fx)

    def test_incomplete_results_fail(self):
        apk = self.fx.supplied_apk()
        lines = _view3d_lines("gameplay")[:1] + \
            _view3d_lines("gameplay")[2:]  # drop second BENCH_3D
        self.scenario_for("gameplay", lines)
        code, _out, err = self.run_view3d(apk)
        self.assertEqual(code, 1)
        self.assertIn("incomplete or mismatched", err)

    def test_script_error_in_log_fails_with_diagnostics(self):
        apk = self.fx.supplied_apk()
        lines = ["E godot: SCRIPT ERROR: boom"] + \
            _view3d_lines("gameplay")
        self.scenario_for("gameplay", lines)
        code, out, err = self.run_view3d(apk)
        self.assertEqual(code, 1)
        self.assertIn("3D reported an error", err)
        directory = None
        for line in (out + err).splitlines():
            m = re.search(r"(\S*vlacky-tablet-3d-[0-9a-f]+)", line)
            if m:
                directory = Path(m.group(1))
        self.assertIsNotNone(directory)
        self.assertTrue((directory / "failure.log").is_file())
        self.assertTrue((directory / "failure-logcat.txt").is_file())

    def test_app_never_starts(self):
        apk = self.fx.supplied_apk()
        self.scenario_for("gameplay", [])
        self.fx.write_scenario({
            "log": {"ready": [], "run": {}},
            "pidof_sequence": [""],
        })
        code, _out, err = self.run_view3d(apk)
        self.assertEqual(code, 1)
        self.assertIn("did not start", err)

    def test_hitch_stationary_vehicle_fails(self):
        apk = self.fx.supplied_apk()
        remote_dir = ("/sdcard/Android/data/cz.vlacky.hra.benchmark/files")
        lines = _view3d_lines(
            "hitch_gameplay", fixture="stress", modes=("near", "cab"),
            car_distance_world=0.0, train_distance_world=5.0,
            shadows=True)
        self.scenario_for(
            "hitch_gameplay", lines,
            device_files={
                remote_dir + "/hitch-near.json": "{}",
                remote_dir + "/hitch-cab.json": "{}",
            })
        code, _out, err = self.run_view3d(
            apk, profiles=("hitch_gameplay",), fixture="stress")
        self.assertEqual(code, 1)
        self.assertIn("did not move the vehicles", err)

    def test_hitch_corrupt_file_fails(self):
        # Fix D2-13: pulled hitch files must parse as JSON.
        apk = self.fx.supplied_apk()
        remote_dir = ("/sdcard/Android/data/cz.vlacky.hra.benchmark/files")
        lines = _view3d_lines(
            "hitch_gameplay", fixture="stress", modes=("near", "cab"),
            car_distance_world=5.0, train_distance_world=5.0,
            shadows=True)
        self.scenario_for(
            "hitch_gameplay", lines,
            device_files={
                remote_dir + "/hitch-near.json": "not json",
                remote_dir + "/hitch-cab.json": "{}",
            })
        code, _out, err = self.run_view3d(
            apk, profiles=("hitch_gameplay",), fixture="stress")
        self.assertEqual(code, 1)
        self.assertIn("does not parse", err)

    def test_hitch_unknown_case_file_fails(self):
        # Fix D2-13: a hitch file outside this run's cases refuses.
        apk = self.fx.supplied_apk()
        remote_dir = ("/sdcard/Android/data/cz.vlacky.hra.benchmark/files")
        lines = _view3d_lines(
            "hitch_gameplay", fixture="stress", modes=("near", "cab"),
            car_distance_world=5.0, train_distance_world=5.0,
            shadows=True)
        self.scenario_for(
            "hitch_gameplay", lines,
            device_files={
                remote_dir + "/hitch-near.json": "{}",
                remote_dir + "/hitch-cab.json": "{}",
                remote_dir + "/hitch-other.json": "{}",
            })
        code, _out, err = self.run_view3d(
            apk, profiles=("hitch_gameplay",), fixture="stress")
        self.assertEqual(code, 1)
        self.assertIn("not one of this run's cases", err)

    def test_hitch_happy_pulls_files(self):
        apk = self.fx.supplied_apk()
        remote_dir = ("/sdcard/Android/data/cz.vlacky.hra.benchmark/files")
        lines = _view3d_lines(
            "hitch_gameplay", fixture="stress", modes=("near", "cab"),
            car_distance_world=5.0, train_distance_world=5.0,
            shadows=True)
        self.scenario_for(
            "hitch_gameplay", lines,
            device_files={
                remote_dir + "/hitch-near.json": "{}",
                remote_dir + "/hitch-cab.json": "{}",
            })
        code, out, err = self.run_view3d(
            apk, profiles=("hitch_gameplay",), fixture="stress")
        self.assertEqual(code, 0, err)
        directory = None
        for line in (out + err).splitlines():
            if line.startswith("Results: "):
                directory = Path(line.split(": ", 1)[1])
        self.assertIsNotNone(directory)
        pulled = sorted(p.name for p in directory.glob("hitch_gameplay-*"))
        self.assertEqual(len(pulled), 2)

    def test_reuse_installed_identical_skips_install(self):
        apk = self.fx.supplied_apk()
        (self.fx.state / "installed.bin").write_bytes(apk.read_bytes())
        self.fx.write_scenario({
            "log": {"ready": ["I godot: VIEW3D_READY {}"],
                    "run": {"gameplay": _view3d_lines("gameplay")}},
        })
        code, _out, err = self.run_view3d(apk, reuse_installed=True)
        self.assertEqual(code, 0, err)
        self.assertFalse([a for a in self.fx.adb_argv()
                          if "install" in a])

    def test_reuse_installed_unverifiable_refused(self):
        apk = self.fx.supplied_apk()
        self.fx.write_scenario({"sha256sum_exit": 1, "pull_exit": 1})
        code, _out, err = self.run_view3d(apk, reuse_installed=True)
        self.assertEqual(code, 1)
        self.assertIn("identity could not be verified", err)


class CliWiringTests(FixtureTestCase):
    def test_parser_accepts_device_commands(self):
        args = vlacky.build_parser().parse_args(
            ["benchmark", "--device", "X", "--kind", "view3d",
             "--keep-installed", "--profile", "gameplay,drive_lift",
             "--fixture", "village", "--hitch-walk-limit", "8"])
        self.assertEqual(args.kind, "view3d")
        self.assertEqual(args.profile, ["gameplay,drive_lift"])
        args = vlacky.build_parser().parse_args(
            ["install", "--device", "X", "--apk", "a.apk"])
        self.assertEqual(args.apk, "a.apk")

    def test_main_benchmark_without_keep_installed_is_usage_error(self):
        apk = self.fx.supplied_apk()
        cwd = Path.cwd()
        os.chdir(REPO_ROOT)
        try:
            err = io.StringIO()
            with contextlib.redirect_stderr(err), \
                    contextlib.redirect_stdout(io.StringIO()):
                code = vlacky.main(
                    ["benchmark", "--device", "FAKE-001", "--kind",
                     "performance", "--apk", str(apk)],
                    environ=self.fx.environ(), platform_name=self.fx.platform,
                    which=lambda cmd: None, user_reader=lambda: "",
                    android_version_runner=self.fx.version_runner,
                    android_git_runner=self.git,
                    device_adb_override=str(self.fx.adb),
                    device_lock_temp_root=self.fx.locktemp,
                    device_tool_runner=self.fx.tool_runner,
                    device_sleep=self.fx.clock.sleep,
                    device_monotonic=self.fx.clock.monotonic)
        finally:
            os.chdir(cwd)
        self.assertEqual(code, 2)
        self.assertIn("--keep-installed is required", err.getvalue())

    def _main_kwargs(self):
        return dict(
            environ=self.fx.environ(), platform_name=self.fx.platform,
            which=self.fx.which, user_reader=lambda: "",
            android_version_runner=self.fx.version_runner,
            device_adb_override=str(self.fx.adb),
            device_lock_temp_root=self.fx.locktemp,
            device_tool_runner=self.fx.tool_runner,
            device_sleep=self.fx.clock.sleep,
            device_server_checker=lambda adb, server, environ: None,
            device_monotonic=self.fx.clock.monotonic)

    def test_main_device_reports_identity(self):
        # Fix item 15: device through main() end to end.
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            code = vlacky.main(["device", "--device", "FAKE-001"],
                               **self._main_kwargs())
        self.assertEqual(code, 0, err.getvalue())
        self.assertIn("FAKE-001", out.getvalue())
        assert_no_forbidden(self, self.fx)

    def test_main_install_benchmark_apk(self):
        # Fix item 15: install through main() end to end.
        apk = self.fx.supplied_apk()
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            code = vlacky.main(
                ["install", "--device", "FAKE-001", "--apk", str(apk)],
                **self._main_kwargs())
        self.assertEqual(code, 0, err.getvalue())
        installs = [a for a in self.fx.adb_argv()
                    if "install" in [str(x) for x in a]]
        self.assertTrue(installs)
        flat = [str(x) for argv in installs for x in argv]
        self.assertIn("--no-incremental", flat)
        self.assertIn(str(apk), flat)
        assert_no_forbidden(self, self.fx)

    def test_main_device_requires_device_flag(self):
        err = io.StringIO()
        with contextlib.redirect_stderr(err), \
                contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(SystemExit) as caught:
                vlacky.main(["device"], **self._main_kwargs())
        self.assertEqual(caught.exception.code, 2)
        self.assertIn("--device", err.getvalue())


if __name__ == "__main__":
    unittest.main(verbosity=2)