#!/usr/bin/env python3
"""Offline tests for the Stage D1 Python Android tooling.

Covers doctor --android, build --platform android and templates
--platform android (tools/vlacky_android.py) with fake JDK/SDK/Godot
fixtures, a fake process backend running a small python fake tool, a
canned git runner and synthetic archives. No real Godot, adb, device,
network or signing directory is involved: the fake adb is a text file
that would fail if executed, and the suite asserts it never runs. Run
from the repository root:

    python tools/test_vlacky_android.py
"""
from __future__ import annotations

import contextlib
import hashlib
import io
import itertools
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import threading
import unittest
import zipfile
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import vlacky  # noqa: E402
import vlacky_android as android  # noqa: E402
import vlacky_runner as runner  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parent.parent
# Captured at import time: fixture tests patch the live pin dicts with
# synthetic-archive hashes, and the drift test must see the real pin.
_WORKFLOW_PIN_AT_IMPORT = android.GODOT_TEMPLATES_SHA512["4.7.2"]
HEAD_SHA = "0123456789abcdef0123456789abcdef01234567"
GODOT_VERSION_LINE = "4.7.2.stable.official.ed1daf0bf"
SECRET_PASSWORD = "secret-password-12345"
SECRET_ALIAS = "secret-alias"
SECRET_KEYSTORE = "/secret/location/release.keystore"

_FAKE_TOOL_CODE = r"""
import json, os, subprocess, sys, time, zipfile
behavior = json.loads(os.environ.get("FAKE_ANDROID", "{}"))
capture = os.environ.get("FAKE_CAPTURE", "")
argv = sys.argv[1:]
def opt_after(flag):
    if flag in argv:
        return argv[argv.index(flag) + 1]
    return ""
def write_log(lines):
    log = opt_after("--log-file")
    if log:
        with open(log, "w", encoding="utf-8") as fh:
            fh.write("\n".join(lines) + "\n")
def bump_counter(name):
    if not capture:
        return 0
    path = os.path.join(capture, name + ".count")
    try:
        with open(path) as fh:
            value = int(fh.read().strip() or "0")
    except (OSError, ValueError):
        value = 0
    value += 1
    with open(path, "w") as fh:
        fh.write(str(value))
    return value
exe = os.path.basename(argv[0]) if argv else ""
if "javac" in exe:
    out_dir = opt_after("-d")
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "Dummy.class"), "wb") as fh:
        fh.write(b"class")
    raise SystemExit(int(behavior.get("javac_exit", 0)))
if "jar" in exe:
    out = argv[2]
    src = argv[argv.index("-C") + 1]
    with zipfile.ZipFile(out, "w") as zf:
        zf.writestr("Dummy.class", b"class")
    raise SystemExit(int(behavior.get("jar_exit", 0)))
if "keytool" in exe:
    # Real keytool reads "-storepass env:X" as the LITERAL password
    # "env:X" and fails; only "-storepass:env X" looks up the env var.
    if "-storepass" in argv:
        _idx = argv.index("-storepass")
        if _idx + 1 < len(argv) and argv[_idx + 1].startswith("env:"):
            raise SystemExit(9)
    if "-exportcert" in argv:
        cert_file = opt_after("-file")
        with open(cert_file, "wb") as fh:
            fh.write(b"cert-der")
        raise SystemExit(int(behavior.get("keytool_exit", 0)))
    target = opt_after("-keystore")
    with open(target, "wb") as fh:
        fh.write(b"keystore-bytes")
    raise SystemExit(int(behavior.get("keytool_exit", 0)))
joined = " ".join(argv)
is_apksigner = exe.startswith("apksigner") or "apksigner.jar" in joined
if "apksigner" in joined and not is_apksigner:
    raise SystemExit(99)
if is_apksigner:
    if "sign" in argv:
        out = opt_after("--out")
        src = argv[-1]
        entries = []
        try:
            with zipfile.ZipFile(src) as zf:
                entries = [(n, zf.read(n)) for n in zf.namelist()]
        except Exception:
            entries = []
        with zipfile.ZipFile(out, "w") as zf:
            for name, data in entries:
                zf.writestr(name, data)
            zf.writestr("META-INF/MANIFEST.MF", b"manifest")
            zf.writestr("META-INF/CERT.SF", b"sig")
        raise SystemExit(int(behavior.get("sign_exit", 0)))
    if "--print-certs" in argv:
        hashlib = __import__("hashlib")
        digest = behavior.get("cert_digest_override") or hashlib.sha256(b"cert-der").hexdigest()
        print("Signer #1 certificate SHA-256 digest: " + digest)
        raise SystemExit(int(behavior.get("apksigner_exit", 0)))
    if behavior.get("apksigner_exit") is not None:
        raise SystemExit(int(behavior["apksigner_exit"]))
    try:
        with zipfile.ZipFile(argv[-1]) as zf:
            signed = "META-INF/CERT.SF" in zf.namelist()
    except Exception:
        signed = False
    raise SystemExit(0 if signed else 1)
for stem in ("aapt", "zipalign"):
    if stem in exe and not exe.startswith(stem):
        raise SystemExit(99)
if exe.startswith("aapt"):
    try:
        with open(os.path.join(os.getcwd(), "export_presets.cfg"), encoding="utf-8") as fh:
            text = fh.read()
    except OSError:
        text = ""
    import re
    def field(name):
        m = re.search(re.escape(name) + r'\s*=\s*"?([^"\n]*)"?', text)
        return m.group(1).strip() if m else ""
    package = behavior.get("badging_package") or field("package/unique_name") or "cz.vlacky.hra"
    version_name = behavior.get("badging_version_name") or field("version/name") or "1.0"
    version_code = behavior.get("badging_version_code") or field("version/code") or "1"
    print("package: name='%s' versionCode='%s' versionName='%s'" % (package, version_code, version_name))
    raise SystemExit(int(behavior.get("aapt_exit", 0)))
if exe.startswith("zipalign"):
    if "-c" in argv:
        raise SystemExit(int(behavior.get("zipalign_verify_exit", 0)))
    src, dst = argv[-2], argv[-1]
    with zipfile.ZipFile(src) as zin, zipfile.ZipFile(dst, "w") as zout:
        for name in zin.namelist():
            zout.writestr(name, zin.read(name))
    raise SystemExit(int(behavior.get("zipalign_exit", 0)))
# Godot calls.
is_import = "--import" in argv
is_export = any(a.startswith("--export-") for a in argv)
if behavior.get("spawn_survivor") and (is_import or is_export) and capture:
    stage_arg = opt_after("--path")
    kw = {}
    if os.name == "posix":
        kw["start_new_session"] = True
    else:
        kw["creationflags"] = 0x00000200
    child = subprocess.Popen(
        [sys.executable, "-c", "import time; time.sleep(60)", stage_arg],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, **kw)
    with open(os.path.join(capture, "survivor.pid"), "w") as fh:
        fh.write(str(child.pid))
log_lines = list(behavior.get("godot_log_lines", ["INFO ok"]))
if is_import and behavior.get("import_log_error"):
    log_lines = ["ERROR: fake import error"]
if is_export and behavior.get("export_log_error"):
    log_lines = ["ERROR: fake export error"]
write_log(log_lines)
if behavior.get("sleep_godot"):
    time.sleep(float(behavior["sleep_godot"]))
if is_export:
    attempt = bump_counter("export")
    stage = opt_after("--path")
    if capture and stage:
        info = {}
        for rel in ("export_presets.cfg", "project.godot",
                    "performance_scene.gd",
                    "android/.build_version",
                    "android/build/gradle.properties",
                    "android/build/gradle/wrapper/gradle-wrapper.properties",
                    "updates/release.json", "diagnostics/sentry.json",
                    "performance_probe.tscn"):
            src = os.path.join(stage, rel)
            if os.path.isfile(src):
                name = rel.replace("/", "__")
                with open(src, "rb") as fh:
                    data = fh.read()
                with open(os.path.join(capture, name), "wb") as fh:
                    fh.write(data)
                info[rel] = True
        gradlew = os.path.join(stage, "android/build/gradlew")
        info["gradlew_mode"] = oct(os.stat(gradlew).st_mode) if os.path.exists(gradlew) else None
        info["verification_metadata"] = os.path.isfile(
            os.path.join(stage, "android/build/gradle/verification-metadata.xml"))
        aar = os.path.join(stage, "addons/android_updates/bin/updates.aar")
        info["aar_entries"] = []
        if os.path.isfile(aar):
            with zipfile.ZipFile(aar) as zf:
                info["aar_entries"] = sorted(zf.namelist())
        info["sentry_files"] = sorted([
            os.path.relpath(os.path.join(dp, f), stage)
            for dp, _dn, fn in os.walk(os.path.join(stage, "addons/sentry"))
            for f in fn]) if os.path.isdir(os.path.join(stage, "addons/sentry")) else []
        with open(os.path.join(capture, "capture.json"), "w", encoding="utf-8") as fh:
            fh.write(json.dumps(info))
    exits = behavior.get("export_exits") or [0]
    code = exits[min(attempt - 1, len(exits) - 1)] if exits else 0
    if code == 0:
        out_apk = argv[-1]
        abi = behavior.get("zip_abi")
        if not abi and stage:
            try:
                with open(os.path.join(stage, "export_presets.cfg"), encoding="utf-8") as fh:
                    preset_text = fh.read()
            except OSError:
                preset_text = ""
            if "architectures/arm64-v8a=true" in preset_text:
                abi = "arm64-v8a"
            elif "architectures/x86_64=true" in preset_text:
                abi = "x86_64"
            else:
                abi = "arm64-v8a"
        debug_export = "--export-debug" in argv
        with zipfile.ZipFile(out_apk, "w") as zf:
            zf.writestr("AndroidManifest.xml", b"manifest")
            zf.writestr("lib/%s/libgodot.so" % abi, b"so")
            if debug_export or behavior.get("signed_apk"):
                zf.writestr("META-INF/CERT.SF", b"sig")
            if behavior.get("apk_linux"):
                zf.writestr("addons/sentry/bin/linux/x86_64/libsentry.so", b"linux")
    raise SystemExit(int(code))
raise SystemExit(int(behavior.get("godot_exit", 0)))
"""


def _pid_alive(pid: int) -> bool:
    if os.name == "posix":
        try:
            os.kill(pid, 0)
            return True
        except OSError:
            return False
    proc = subprocess.run(["tasklist", "/FI", "PID eq %d" % pid],
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          timeout=30)
    return str(pid).encode() in (proc.stdout or b"")


class FakeBackend:
    """Real subprocesses running the python fake tool; no supervisor."""

    def __init__(self, behavior=None, exit_code_overrides=None):
        self.behavior = behavior or {}
        self.exit_code_overrides = list(exit_code_overrides or [])
        self.launches = []

    def launch_command(self, argv, cwd, env, out_path, err_path,
                       timeout_seconds=0, spec_dir=None, base_name="run"):
        index = len(self.launches)
        self.launches.append({
            "index": index, "argv": list(argv), "cwd": cwd,
            "env": dict(env), "timeout": timeout_seconds,
            "base_name": base_name})
        child_env = dict(env)
        child_env["FAKE_ANDROID"] = json.dumps(self.behavior)
        if self.behavior.get("capture"):
            child_env["FAKE_CAPTURE"] = self.behavior["capture"]
        out_file = open(out_path, "wb")
        err_file = open(err_path, "wb")
        proc = subprocess.Popen(
            [sys.executable, "-c", _FAKE_TOOL_CODE] + list(argv),
            cwd=str(cwd), env=child_env, stdout=out_file,
            stderr=err_file)
        handle = runner.ExecHandle(
            kind="fake", popen=proc, pid=proc.pid, out_path=out_path,
            err_path=err_path, files=[out_file, err_file])
        handle._launch_index = index
        return handle

    def poll(self, handle):
        return handle.popen.poll() is not None

    def wait_exit(self, handle, timeout):
        try:
            handle.popen.wait(timeout=max(timeout, 0.0))
            return True
        except subprocess.TimeoutExpired:
            return False

    def exit_code(self, handle):
        index = getattr(handle, "_launch_index", -1)
        if 0 <= index < len(self.exit_code_overrides):
            return self.exit_code_overrides[index]
        return handle.popen.returncode

    def was_forced(self, handle):
        return False

    def scan_processes(self, root, current_pid):
        capture = self.behavior.get("capture")
        if not capture:
            return True, "", []
        pidfile = Path(capture) / "survivor.pid"
        if not pidfile.is_file():
            return True, "", []
        try:
            pid = int(pidfile.read_text(encoding="utf-8").strip() or 0)
        except (OSError, ValueError):
            return True, "", []
        if pid and _pid_alive(pid):
            from types import SimpleNamespace
            return True, "", [SimpleNamespace(
                pid=pid, name="java",
                command_line="java org.gradle %s" % root)]
        return True, "", []

    def update_tracking(self, handle, final=False):
        return True

    def terminate(self, handle, grace=2.0, verify=5.0):
        try:
            handle.popen.kill()
        except OSError:
            pass
        self.wait_exit(handle, verify)
        return self.poll(handle)

    def cleanup_after_exit(self, handle):
        return self.poll(handle)

    def kill_hard(self, handle):
        try:
            handle.popen.kill()
        except OSError:
            pass

    def close_files(self, handle):
        for stream in handle.files:
            try:
                stream.close()
            except OSError:
                pass
        handle.files = []


class FakeGit:
    def __init__(self, tracked=(), untracked=()):
        self.tracked = list(tracked)
        self.untracked = list(untracked)
        self.calls = []

    def __call__(self, args):
        args = list(args)
        self.calls.append(args)
        if args == ["ls-files", "-z"]:
            return runner.GitResult(
                True, ("\x00".join(self.tracked) + "\x00").encode())
        if args == ["ls-files", "--others", "--exclude-standard", "-z"]:
            return runner.GitResult(
                True, ("\x00".join(self.untracked) + "\x00").encode())
        if args == ["rev-parse", "HEAD"]:
            return runner.GitResult(True, (HEAD_SHA + "\n").encode())
        if "status" in args:
            return runner.GitResult(True, b"")
        if "diff" in args:
            return runner.GitResult(True, b"")
        return runner.GitResult(False, b"", "unexpected", 1, "git-failed")


def _zip_bytes(entries):
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as zf:
        for name, data in entries.items():
            zf.writestr(name, data)
    return buffer.getvalue()


def _source_zip_bytes():
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("gradle.properties", "org.gradle.jvmargs=-Xmx1g\n")
        zf.writestr("gradle/wrapper/gradle-wrapper.properties",
                    "distributionUrl=https\\://example.invalid/dist.zip\n")
        zf.writestr("build.gradle", "// synthetic\n")
        info = zipfile.ZipInfo("gradlew")
        info.create_system = 3
        info.external_attr = 0o100755 << 16
        zf.writestr(info, "#!/bin/sh\n")
        zf.writestr("gradlew.bat", "@echo off\r\n")
    return buffer.getvalue()


def make_jdk(directory: Path, platform: str, version_line='JAVA_VERSION="17.0.9"'):
    (directory / "bin").mkdir(parents=True, exist_ok=True)
    suffix = ".exe" if platform == "win32" else ""
    for tool in ("javac", "jar", "keytool", "java"):
        (directory / "bin" / (tool + suffix)).write_bytes(b"fake")
    (directory / "release").write_text(version_line + "\n", encoding="utf-8")
    return directory


def make_sdk(directory: Path, platform: str, *, platforms=(34, 35),
             build_tools=(("34.0.0", True), ("35.0.0", True),
                          ("36.0.0", False)), apksigner_jar=False):
    suffix = ".exe" if platform == "win32" else ""
    adb = directory / "platform-tools" / ("adb" + suffix)
    adb.parent.mkdir(parents=True, exist_ok=True)
    adb.write_text("ADB-MUST-NOT-RUN\n", encoding="utf-8")
    for number in platforms:
        android_jar = directory / "platforms" / ("android-%d" % number) / "android.jar"
        android_jar.parent.mkdir(parents=True, exist_ok=True)
        android_jar.write_bytes(b"jar")
    for name, complete in build_tools:
        tools_dir = directory / "build-tools" / name
        tools_dir.mkdir(parents=True, exist_ok=True)
        signer = "apksigner.bat" if platform == "win32" else "apksigner"
        aapt = "aapt.exe" if platform == "win32" else "aapt"
        (tools_dir / signer).write_bytes(b"signer")
        if complete:
            (tools_dir / aapt).write_bytes(b"aapt")
            (tools_dir / ("zipalign.exe" if platform == "win32"
                          else "zipalign")).write_bytes(b"zipalign")
            if apksigner_jar:
                lib = tools_dir / "lib"
                lib.mkdir(parents=True, exist_ok=True)
                (lib / "apksigner.jar").write_bytes(b"jar")
    return directory


class AndroidFixture:
    """A fake root/JDK/SDK/templates tree under one temp directory."""

    def __init__(self, base: Path, platform: str = "win32"):
        self.base = base
        self.platform = platform
        self.root = base / "repo"
        self.root.mkdir(parents=True, exist_ok=True)
        for rel in ("project.godot", "export_presets.cfg",
                    "updates/release.json"):
            source = REPO_ROOT / rel
            target = self.root / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
        # Tool sources must come from the given root (fix round item 9).
        for rel in ("tools/performance_scene.gd",
                    "tools/simulation_fixture.gd",
                    "tools/gradle-verification-metadata.xml",
                    "tools/android-plugin/AndroidManifest.xml",
                    "tools/android-plugin/InstallReceiver.java",
                    "tools/android-plugin/UpdatePlugin.java"):
            source = REPO_ROOT / rel
            target = self.root / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
        (self.root / "main.tscn").write_text("[gd_scene format=3]\n",
                                             encoding="utf-8")
        view = self.root / "experiments" / "view3d"
        view.mkdir(parents=True, exist_ok=True)
        (view / "tablet_entry.tscn").write_text("VIEW3D-SCENE\n",
                                                encoding="utf-8")
        (view / "walk_benchmark.tscn").write_text("WALK-SCENE\n",
                                                  encoding="utf-8")
        self.jdk = make_jdk(base / "jdk17", platform)
        self.jdk_alt = make_jdk(base / "jdk-alt", platform)
        self.sdk = make_sdk(base / "sdk", platform)
        self.sdk_alt = make_sdk(base / "sdk-alt", platform)
        self.appdata = base / "appdata"
        self.localappdata = base / "localappdata"
        self.home = base / "home"
        self.xdg = base / "xdg-data"
        for path in (self.appdata, self.localappdata, self.home, self.xdg):
            path.mkdir(parents=True, exist_ok=True)
        self.godot = base / ("Godot_v4.7.2-stable_win64_console.exe"
                             if platform == "win32" else "godot")
        self.godot.write_bytes(b"fake-godot")
        self.tmp = base / "tmp"
        self.tmp.mkdir(parents=True, exist_ok=True)
        self.templates = android.templates_dir(self.environ(), platform,
                                               "4.7.2")
        self.templates.mkdir(parents=True, exist_ok=True)
        (self.templates / "android_source.zip").write_bytes(_source_zip_bytes())
        (self.templates / "android_debug.apk").write_bytes(b"debug-template")
        (self.templates / "android_release.apk").write_bytes(b"rel-template")
        self.capture = base / "capture"
        self.capture.mkdir(parents=True, exist_ok=True)
        self.aar_bytes = _zip_bytes({"classes.jar": b"classes",
                                     "AndroidManifest.xml": b"<manifest/>"})
        self.sentry_bytes = _zip_bytes({
            "addons/sentry/sentry.gdextension": b"[configuration]\n",
            "addons/sentry/LICENSE.md": b"license\n",
            "addons/sentry/bin/windows/x86_64/sentry.dll": b"dll",
            "addons/sentry/bin/linux/x86_64/libsentry.so": b"linux-so",
            "addons/sentry/bin/android/arm64-v8a/libsentry.so": b"so",
        })
        self.tpz_bytes = _zip_bytes({
            "templates/android_source.zip": _source_zip_bytes(),
            "templates/android_debug.apk": b"debug-template",
            "templates/android_release.apk": b"rel-template",
            "templates/version.txt": b"4.7.2",
        })

    def environ(self, **extra):
        env = {
            "PATH": "",
            "APPDATA": str(self.appdata),
            "LOCALAPPDATA": str(self.localappdata),
            "HOME": str(self.home),
            "XDG_DATA_HOME": str(self.xdg),
            "ProgramFiles": str(self.base / "Program Files"),
            "TMPDIR": str(self.tmp),
            "TEMP": str(self.tmp),
            "TMP": str(self.tmp),
            "GODOT_CONSOLE": str(self.godot),
        }
        env.update(extra)
        return env

    def version_runner(self, godot):
        return 0, GODOT_VERSION_LINE + "\n", ""

    def fetcher(self, url, dest):
        if "godot-lib" in url:
            data = self.aar_bytes
        elif "sentry" in url:
            data = self.sentry_bytes
        elif url.endswith(".tpz"):
            data = self.tpz_bytes
        else:
            raise AssertionError("unexpected download URL %r" % (url,))
        Path(dest).write_bytes(data)

    def pin_patches(self):
        patches = [
            mock.patch.dict(android.GODOT_LIB_SHA256,
                            {"4.7.2": hashlib.sha256(self.aar_bytes).hexdigest()}),
            mock.patch.dict(android.GODOT_TEMPLATES_SHA512,
                            {"4.7.2": hashlib.sha512(self.tpz_bytes).hexdigest()}),
        ]
        original = android.SENTRY_SDK_SHA256
        patches.append(mock.patch.object(
            android, "SENTRY_SDK_SHA256",
            hashlib.sha256(self.sentry_bytes).hexdigest()))
        self._original_sentry_pin = original
        return patches

    def write_machine_config(self, **values):
        path = self.localappdata / "Vlacky" / "android-tools.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(values), encoding="utf-8")
        return path

    def git(self, tracked=None, untracked=()):
        if tracked is None:
            tracked = ["project.godot", "export_presets.cfg",
                       "updates/release.json", "main.tscn",
                       "experiments/view3d/tablet_entry.tscn",
                       "experiments/view3d/walk_benchmark.tscn"]
        return FakeGit(tracked, untracked)

    def run_build(self, behavior=None, *, platform=None, environ=None,
                  git=None, backend=None, **kwargs):
        behavior = dict(behavior or {})
        behavior.setdefault("capture", str(self.capture))
        backend = backend or FakeBackend(behavior)
        stdout = io.StringIO()
        stderr = io.StringIO()
        with contextlib.redirect_stdout(stdout), \
                contextlib.redirect_stderr(stderr):
            code = android.run_android_build(
                self.root,
                output=str(self.base / "out" / "vlacky.apk"),
                environ=environ or self.environ(),
                platform_name=platform or self.platform,
                which=lambda cmd: None, user_reader=lambda: "",
                version_runner=self.version_runner, backend=backend,
                git_runner=git or self.git(), fetcher=self.fetcher,
                announce=False, **kwargs)
        return code, stdout.getvalue(), stderr.getvalue(), backend

    def captured(self):
        path = self.capture / "capture.json"
        if not path.is_file():
            return {}
        return json.loads(path.read_text(encoding="utf-8"))

    def captured_text(self, rel):
        return (self.capture / rel.replace("/", "__")).read_text(
            encoding="utf-8")


class FixtureTestCase(unittest.TestCase):
    platform = "win32"

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="vlacky-android-test-")
        self.addCleanup(self._tmp.cleanup)
        self.base = Path(self._tmp.name).resolve()
        self.fx = AndroidFixture(self.base, self.platform)
        self._patches = self.fx.pin_patches()
        for patch in self._patches:
            patch.start()
            self.addCleanup(patch.stop)


class LinuxFixtureTestCase(FixtureTestCase):
    platform = "linux"


class DiscoveryTests(FixtureTestCase):
    def test_explicit_jdk_wins_over_java_home(self):
        env = self.fx.environ(JAVA_HOME=str(self.fx.jdk_alt))
        self.assertEqual(
            android.find_jdk(str(self.fx.jdk), env, "win32"), str(self.fx.jdk))

    def test_invalid_explicit_jdk_falls_through_to_java_home(self):
        bad = make_jdk(self.base / "jdk21", "win32",
                       'JAVA_VERSION="21.0.1"')
        env = self.fx.environ(JAVA_HOME=str(self.fx.jdk_alt))
        self.assertEqual(
            android.find_jdk(str(bad), env, "win32"), str(self.fx.jdk_alt))

    def test_jdk_requires_javac_and_release(self):
        env = self.fx.environ(JAVA_HOME="")
        bare = self.base / "jdk-bare"
        (bare / "bin").mkdir(parents=True)
        (bare / "release").write_text('JAVA_VERSION="17.0.9"\n',
                                       encoding="utf-8")
        self.assertIsNone(android.find_jdk(str(bare), env, "win32"))
        no_release = make_jdk(self.base / "jdk-norel", "win32")
        (no_release / "release").unlink()
        self.assertIsNone(android.find_jdk(str(no_release), env, "win32"))

    def test_machine_config_jdk_only_when_env_unset(self):
        self.fx.write_machine_config(Jdk=str(self.fx.jdk_alt),
                                     Sdk=str(self.fx.sdk_alt),
                                     Godot=str(self.fx.godot))
        env = self.fx.environ()
        env.pop("JAVA_HOME", None)
        self.assertEqual(android.find_jdk(None, env, "win32"),
                         str(self.fx.jdk_alt))
        env_with_home = self.fx.environ(JAVA_HOME=str(self.fx.jdk))
        self.assertEqual(android.find_jdk(None, env_with_home, "win32"),
                         str(self.fx.jdk))

    def test_explicit_sdk_wins_and_env_fallback(self):
        env = self.fx.environ(ANDROID_HOME=str(self.fx.sdk_alt))
        self.assertEqual(
            android.find_sdk(str(self.fx.sdk), env, "win32"), str(self.fx.sdk))
        self.assertEqual(android.find_sdk(None, env, "win32"),
                         str(self.fx.sdk_alt))

    def test_path_adb_is_never_picked(self):
        env = self.fx.environ()
        env.pop("ANDROID_HOME", None)
        env.pop("ANDROID_SDK_ROOT", None)
        which = lambda cmd: "/fake/path/adb.exe" if cmd == "adb" else None
        self.assertIsNone(android.find_sdk(None, env, "win32"))
        # Even with a which() that resolves adb, discovery must not use it.
        self.assertFalse(android._valid_sdk("/fake/path", "win32"))

    def test_highest_platform_and_build_tools(self):
        self.assertEqual(android.find_platform(str(self.fx.sdk)).name,
                         "android-35")
        self.assertEqual(
            android.find_build_tools(str(self.fx.sdk), "win32").name, "35.0.0")

    def test_linux_mnt_sdk_rejected(self):
        self.assertFalse(android._valid_sdk("/mnt/c/Android/Sdk", "linux"))
        self.assertTrue(android._is_windows_drive_mount("/mnt/c/Users/x"))
        self.assertFalse(android._is_windows_drive_mount("/mnt/data/sdk"))
        linux_sdk = make_sdk(self.base / "sdk-linux", "linux")
        env = self.fx.environ(ANDROID_HOME=str(linux_sdk))
        found = android.find_sdk("/mnt/c/Android/Sdk", env, "linux")
        self.assertEqual(found, str(linux_sdk))

    def test_resolve_tools_requires_stable_godot(self):
        env = self.fx.environ(JAVA_HOME=str(self.fx.jdk),
                              ANDROID_HOME=str(self.fx.sdk))
        tools = android.resolve_android_tools(
            environ=env, platform_name="win32", which=lambda c: None,
            user_reader=lambda: "", version_runner=self.fx.version_runner)
        self.assertEqual(tools.version, "4.7.2")
        self.assertEqual(tools.godot_version_text, GODOT_VERSION_LINE)
        with self.assertRaises(android.AndroidError):
            android.resolve_android_tools(
                environ=env, platform_name="win32", which=lambda c: None,
                user_reader=lambda: "",
                version_runner=lambda g: (0, "4.8.dev.custom\n", ""))


class _DoctorGitRunner:
    """Canned runner for the core doctor git/Godot checks."""

    def __init__(self, root):
        self.root = str(root)
        self.calls = []

    def __call__(self, argv, timeout):
        argv = list(argv)
        self.calls.append(argv)
        if Path(argv[0]).name.startswith("git"):
            args = argv[1:]
            if args == ["--version"]:
                return 0, "git version 2.40.0\n", ""
            if "--show-toplevel" in args:
                return 0, self.root + "\n", ""
            if "rev-parse" in args:
                return 0, HEAD_SHA + "\n", ""
            if "status" in args:
                return 0, "", ""
        if "--version" in argv:
            return 0, GODOT_VERSION_LINE + "\n", ""
        return 1, "", "unexpected argv"


class DoctorTests(FixtureTestCase):
    def doctor(self, *, android_flag=True, platform="win32", **env_extra):
        (self.fx.root / ".godot" / "imported").mkdir(parents=True,
                                                     exist_ok=True)
        (self.fx.root / ".godot" / "imported" / "x.bin").write_bytes(b"x")
        godot = self.fx.base / "godot.exe"
        godot.write_bytes(b"MZ" + b"\x00" * 30)
        env = {"PATH": ""}
        env.update(self.fx.environ())
        env["GODOT_CONSOLE"] = str(godot)
        env.update(env_extra)
        runner_cmd = _DoctorGitRunner(self.fx.root)
        result = vlacky.run_doctor(
            self.fx.root, environ=env, platform_name=platform,
            which=lambda cmd: None, run_cmd=runner_cmd,
            user_reader=lambda: "", version_info=(3, 12, 0),
            android=android_flag,
            jdk_override=str(self.fx.jdk), sdk_override=str(self.fx.sdk))
        return result, runner_cmd

    def test_android_checks_pass_and_never_run_adb(self):
        result, runner_cmd = self.doctor()
        by_name = {c.name: c for c in result.checks}
        for name in ("android-jdk", "android-sdk", "android-platform",
                     "android-build-tools", "android-templates"):
            self.assertEqual(by_name[name].status, vlacky.STATUS_PASS, name)
        for call in runner_cmd.calls:
            self.assertNotIn("adb", Path(call[0]).name)

    def test_without_android_flag_no_android_checks(self):
        result, _cmd = self.doctor(android_flag=False)
        self.assertFalse([c for c in result.checks
                          if c.name.startswith("android-")])

    def test_missing_templates_fail_with_android(self):
        (self.fx.templates / "android_debug.apk").unlink()
        result, _cmd = self.doctor()
        by_name = {c.name: c for c in result.checks}
        self.assertEqual(by_name["android-templates"].status,
                         vlacky.STATUS_FAIL)
        self.assertEqual(vlacky.exit_code(result), 1)

    def test_missing_prerequisites_fail(self):
        env = {"PATH": "", "APPDATA": str(self.fx.appdata),
               "LOCALAPPDATA": str(self.fx.localappdata),
               "ProgramFiles": str(self.base / "no-such-files")}
        checks = android.android_doctor_checks(env, "win32")
        by_name = {c.name: c for c in checks}
        self.assertEqual(by_name["android-jdk"].status, vlacky.STATUS_FAIL)
        self.assertEqual(by_name["android-sdk"].status, vlacky.STATUS_FAIL)
        self.assertEqual(by_name["android-platform"].status,
                         vlacky.STATUS_FAIL)
        self.assertEqual(by_name["android-build-tools"].status,
                         vlacky.STATUS_FAIL)


class VersionAndValidationTests(unittest.TestCase):
    def test_release_code_bounds(self):
        self.assertEqual(android.get_release_code("0.0.2"), 2)
        self.assertEqual(android.get_release_code("4.7.2"), 4007002)
        self.assertEqual(android.get_release_code("999.999.999"), 999999999)
        for bad in ("0.0.1", "0.0.0", "01.0.0", "1000.0.0", "1.2", "",
                    "1.2.3.4", "1.2.x", " 1.2.3"):
            with self.assertRaises(android.AndroidUsageError) as caught:
                android.get_release_code(bad)
            self.assertEqual(caught.exception.exit_code, 2)

    def test_combination_rules(self):
        base = dict(variant="game", signing="debug", architecture="arm64",
                    rendering_method="", picture_factor=0.0, walk_mode="",
                    walk_limit="")
        android.validate_build_options(**base)
        android.validate_build_options(
            **{**base, "variant": "walk-probe", "walk_mode": "a7",
               "walk_limit": "8"})
        android.validate_build_options(
            **{**base, "signing": "unsigned"})
        cases = [
            {**base, "signing": "unsigned", "variant": "performance-probe"},
            {**base, "signing": "keystore", "variant": "game-benchmark"},
            {**base, "signing": "unsigned", "variant": "game-benchmark"},
            {**base, "walk_mode": "a7"},
            {**base, "walk_limit": "8", "variant": "view3d-probe"},
            {**base, "picture_factor": 4.5},
            {**base, "picture_factor": -1.0},
        ]
        for case in cases:
            with self.assertRaises(android.AndroidUsageError, msg=str(case)):
                android.validate_build_options(**case)


class PresetProjectEditTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.preset = (REPO_ROOT / "export_presets.cfg").read_text(
            encoding="utf-8")
        cls.project = (REPO_ROOT / "project.godot").read_text(
            encoding="utf-8")

    def preset_edits(self, text=None, **overrides):
        kwargs = dict(version="1.2.3", version_code=1002003, signing="debug",
                      architecture="arm64", variant="game",
                      debug_keystore=Path("/keys/debug.keystore"))
        kwargs.update(overrides)
        return android.apply_preset_edits(text or self.preset, **kwargs)

    def project_edits(self, text=None, **overrides):
        kwargs = dict(version="1.2.3", variant="game", rendering_method="",
                      walk_mode="", walk_limit="", picture_factor=0.0)
        kwargs.update(overrides)
        return android.apply_project_edits(text or self.project, **kwargs)

    def test_game_variant(self):
        preset = self.preset_edits()
        self.assertIn("version/code=1002003", preset)
        self.assertIn('version/name="1.2.3"', preset)
        self.assertIn('package/unique_name="cz.vlacky.hra"', preset)
        self.assertIn("package/signed=true", preset)
        self.assertIn('keystore/debug="/keys/debug.keystore"', preset)
        project = self.project_edits()
        self.assertIn('config/version="1.2.3"', project)
        self.assertIn('run/main_scene="res://main.tscn"', project)
        self.assertTrue(project.endswith(
            "\n[editor]\n\nimport/use_multiple_threads=false\n"))

    def test_performance_probe_variant(self):
        preset = self.preset_edits(variant="performance-probe")
        self.assertIn('package/unique_name="cz.vlacky.hra.benchmark"', preset)
        self.assertNotIn('package/unique_name="cz.vlacky.hra"\n', preset)
        self.assertIn("m\u011b\u0159en\u00ed", preset)
        self.assertIn(", experiments/*", preset)  # plain probe keeps fixture
        project = self.project_edits(variant="performance-probe")
        self.assertIn('run/main_scene="res://performance_probe.tscn"', project)
        self.assertIn("enabled=PackedStringArray()\n", project)

    def test_view3d_and_walk_probes_drop_experiments_exclusion(self):
        for variant in ("view3d-probe", "walk-probe"):
            preset = self.preset_edits(variant=variant)
            self.assertNotIn(", experiments/*", preset)
            project = self.project_edits(variant=variant)
            self.assertIn('run/main_scene="res://performance_probe.tscn"',
                          project)

    def test_game_benchmark_variant(self):
        preset = self.preset_edits(variant="game-benchmark")
        self.assertIn(
            'package/unique_name="cz.vlacky.hra.benchmark"\n'
            "package/debuggable=true", preset)
        project = self.project_edits(variant="game-benchmark")
        self.assertIn('run/main_scene="res://main.tscn"', project)
        self.assertIn("enabled=PackedStringArray()\n", project)

    def test_unsigned_x86_and_rendering(self):
        preset = self.preset_edits(signing="unsigned", architecture="x86_64")
        self.assertIn("package/signed=false", preset)
        self.assertIn("architectures/arm64-v8a=false", preset)
        self.assertIn("architectures/x86_64=true", preset)
        project = self.project_edits(rendering_method="mobile")
        self.assertIn('renderer/rendering_method="mobile"', project)
        self.assertIn('renderer/rendering_method.mobile="mobile"', project)
        self.assertIn('config/features=PackedStringArray("4.7", "Mobile")',
                      project)

    def test_walk_and_picture_appends(self):
        project = self.project_edits(variant="walk-probe", walk_mode="a7",
                                     walk_limit="8", picture_factor=1.5)
        self.assertIn('\n[experiment]\n\nwalk_mode="a7"\n', project)
        self.assertIn("\n[experiment]\n\nwalk_limit=8\n", project)
        self.assertIn("\n[experiment]\n\npicture_factor=1.5\n", project)

    def test_keystore_lines_land_in_android_options_and_runnable_false(self):
        preset = self.preset_edits()
        lines = preset.splitlines()
        android_options = lines.index("[preset.0.options]")
        keystore_at = next(i for i, line in enumerate(lines)
                           if line.startswith("keystore/debug="))
        windows_at = lines.index("[preset.1]")
        self.assertLess(android_options, keystore_at)
        self.assertLess(keystore_at, windows_at)
        # runnable=false only in the Android block; Windows stays true.
        self.assertEqual(lines[4], "runnable=false")
        self.assertIn("runnable=true", preset)
        # keystore signing also forces signed=false (separate signer).
        signed = self.preset_edits(signing="keystore")
        self.assertIn("package/signed=false", signed)

    def test_loud_failure_on_missing_package_name(self):
        broken = self.preset.replace('package/unique_name="cz.vlacky.hra"', "")
        with self.assertRaises(android.AndroidError):
            self.preset_edits(broken, variant="performance-probe")
        with self.assertRaises(android.AndroidError):
            self.preset_edits(broken, variant="game-benchmark")

    def test_loud_failure_on_missing_main_scene(self):
        broken = self.project.replace('run/main_scene="res://main.tscn"', "")
        with self.assertRaises(android.AndroidError):
            self.project_edits(broken, variant="performance-probe")

    def test_loud_failure_on_missing_signed_flag(self):
        broken = self.preset.replace("package/signed=true", "")
        with self.assertRaises(android.AndroidError):
            self.preset_edits(broken, signing="unsigned")

    def test_loud_failure_on_missing_rendering_values(self):
        broken = self.project.replace(
            'renderer/rendering_method="gl_compatibility"', "")
        with self.assertRaises(android.AndroidError):
            self.project_edits(broken, rendering_method="forward_plus")


class BuildIntegrationTests(FixtureTestCase):
    def env(self, **extra):
        env = self.fx.environ(JAVA_HOME=str(self.fx.jdk),
                              ANDROID_HOME=str(self.fx.sdk))
        env.update(extra)
        return env

    def test_game_build_end_to_end(self):
        before = {rel: hashlib.sha256((self.fx.root / rel).read_bytes())
                  .hexdigest()
                  for rel in ("project.godot", "export_presets.cfg",
                              "updates/release.json")}
        code, out, err, backend = self.fx.run_build(environ=self.env())
        self.assertEqual(code, 0, err)
        apk = self.base / "out" / "vlacky.apk"
        with zipfile.ZipFile(apk) as zf:
            self.assertIn("lib/arm64-v8a/libgodot.so", zf.namelist())
            self.assertIn("META-INF/CERT.SF", zf.namelist())
        # Sidecar schema, key names and value types.
        record = json.loads(android.apk_build_record_path(apk).read_text(
            encoding="utf-8"))
        self.assertEqual(list(record), [
            "Format", "Status", "Reason", "ApkSha256", "SourceCommit",
            "SourceDirty", "SourceDiffHash", "GodotVersion", "BuiltAt"])
        self.assertEqual(record["Format"], "vlacky-apk-build-record/1")
        self.assertEqual(record["Status"], "verified")
        self.assertIsNone(record["Reason"])
        self.assertEqual(record["SourceCommit"], HEAD_SHA)
        self.assertIs(record["SourceDirty"], False)
        self.assertIsNone(record["SourceDiffHash"])
        self.assertEqual(record["GodotVersion"], GODOT_VERSION_LINE)
        self.assertEqual(record["ApkSha256"],
                         hashlib.sha256(apk.read_bytes()).hexdigest())
        # Checkout untouched, stage and portable removed.
        for rel, digest in before.items():
            self.assertEqual(
                hashlib.sha256((self.fx.root / rel).read_bytes()).hexdigest(),
                digest)
        leftovers = [p.name for p in self.fx.tmp.iterdir()
                     if p.name.startswith("vlacky-export-")
                     or p.name.startswith("vlacky-godot-")]
        self.assertEqual(leftovers, [])
        # Captured stage content.
        captured = self.fx.captured()
        self.assertEqual(
            self.fx.captured_text("android/.build_version"), "4.7.2.stable")
        self.assertIn("org.gradle.daemon=false",
                      self.fx.captured_text("android/build/gradle.properties"))
        self.assertEqual(captured["aar_entries"],
                         ["AndroidManifest.xml", "classes.jar"])
        self.assertIn(
            "addons/sentry/bin/android/arm64-v8a/libsentry.so",
            {p.replace("\\", "/") for p in captured["sentry_files"]})
        self.assertIn(
            "addons/sentry/bin/linux/x86_64/libsentry.so",
            {p.replace("\\", "/") for p in captured["sentry_files"]})
        preset = self.fx.captured_text("export_presets.cfg")
        self.assertIn("version/code=22001", preset)  # updates/release.json
        self.assertIn('package/unique_name="cz.vlacky.hra"', preset)
        project = self.fx.captured_text("project.godot")
        self.assertIn('config/version="0.22.1"', project)
        # Call order: javac, jar, keytool, import, export, aapt,
        # apksigner verify (attestation runs only through the apksigner
        # process; javac/jar/keytool here are the debug keystore prep).
        kinds = []
        for launch in backend.launches:
            exe = Path(launch["argv"][0]).name
            args = launch["argv"][1:]
            if "javac" in exe:
                kinds.append("javac")
                self.assertIn(os.pathsep, args[args.index("-classpath") + 1])
            elif exe.startswith("jar"):
                kinds.append("jar")
            elif "keytool" in exe:
                kinds.append("keytool")
            elif "--import" in args:
                kinds.append("import")
                self.assertIn("--editor", args)
            elif any(a.startswith("--export-") for a in args):
                kinds.append("export")
            elif exe.startswith("aapt"):
                kinds.append("aapt")
            elif "apksigner" in exe:
                kinds.append("apksigner")
            else:
                kinds.append(exe)
        self.assertEqual(kinds, ["javac", "jar", "keytool", "import",
                                 "export", "aapt", "apksigner"])
        self.assertNotIn("adb", out + err)

    def _guarded_timeouts(self, backend):
        return [launch["timeout"] for launch in backend.launches
                if launch["timeout"]]

    def test_timeout_scale_env_scales_godot_guard(self):
        code, _out, err, backend = self.fx.run_build(
            environ=self.env(VLACKY_TIMEOUT_SCALE="2"))
        self.assertEqual(code, 0, err)
        self.assertEqual(self._guarded_timeouts(backend), [2400, 2400])

    def test_timeout_scale_kwarg_scales_godot_guard(self):
        code, _out, err, backend = self.fx.run_build(
            environ=self.env(), timeout_scale=3)
        self.assertEqual(code, 0, err)
        self.assertEqual(self._guarded_timeouts(backend), [3600, 3600])

    def test_explicit_timeout_stays_absolute_under_scale(self):
        code, _out, err, backend = self.fx.run_build(
            environ=self.env(VLACKY_TIMEOUT_SCALE="4"), timeout_seconds=9)
        self.assertEqual(code, 0, err)
        self.assertEqual(self._guarded_timeouts(backend), [9, 9])

    def test_invalid_timeout_scale_env_is_usage_error(self):
        code, _out, err, backend = self.fx.run_build(
            environ=self.env(VLACKY_TIMEOUT_SCALE="bogus"))
        self.assertEqual(code, 2, err)
        self.assertIn("invalid VLACKY_TIMEOUT_SCALE", err)
        self.assertEqual(backend.launches, [])

    def test_signer_direct_timeout_is_forwarded(self):
        log_dir = self.base / "signer-logs"
        log_dir.mkdir(exist_ok=True)
        with self.assertRaises(android.AndroidError) as caught:
            android._signer_checked(
                None, True,
                [sys.executable, "-c", "import time; time.sleep(5)"],
                self.base, {}, log_dir, "sleepy signer", "sleepy",
                self.platform, timeout=0.2)
        self.assertIn("timed out after 0.2s", str(caught.exception))

    def test_version_probe_timeout_scales(self):
        seen = {}

        def fake_runner(godot, timeout=15):
            seen["timeout"] = timeout
            return 0, GODOT_VERSION_LINE + "\n", ""

        env = self.env(VLACKY_TIMEOUT_SCALE="4")
        with mock.patch.object(android, "default_version_runner",
                               fake_runner):
            android.resolve_android_tools(
                environ=env, platform_name=self.platform,
                which=lambda cmd: None, user_reader=lambda: "",
                timeout_scale=4.0)
        self.assertEqual(seen["timeout"], 60)

    def test_apksigner_prefers_java_jar_when_present(self):
        sdk_jar = make_sdk(self.base / "sdk-jar", "win32", apksigner_jar=True)
        env = self.env(ANDROID_HOME=str(sdk_jar))
        code, _out, err, backend = self.fx.run_build(environ=env)
        self.assertEqual(code, 0, err)
        signer = [l for l in backend.launches
                  if "apksigner.jar" in " ".join(l["argv"])]
        self.assertEqual(len(signer), 1)
        self.assertTrue(signer[0]["argv"][0].endswith("java.exe"))
        self.assertIn("-jar", signer[0]["argv"])

    def test_debug_keystore_created_only_when_missing(self):
        keystore = android.debug_keystore_path(self.env(), "win32")
        self.assertFalse(keystore.exists())
        code, _out, err, backend = self.fx.run_build(environ=self.env())
        self.assertEqual(code, 0, err)
        self.assertEqual(keystore.read_bytes(), b"keystore-bytes")
        code2, _o2, err2, backend2 = self.fx.run_build(environ=self.env())
        self.assertEqual(code2, 0, err2)
        self.assertFalse(any("keytool" in Path(l["argv"][0]).name
                             for l in backend2.launches))

    def test_unsigned_release_skips_apksigner_signing_and_verifies(self):
        code, _out, err, backend = self.fx.run_build(
            environ=self.env(), signing="unsigned", version="9.9.9")
        self.assertEqual(code, 0, err)
        self.assertTrue(self.fx.captured()["verification_metadata"])
        # No signing step, but the unsigned APK must fail signature
        # verification: that attestation runs exactly once.
        signer_launches = [l for l in backend.launches
                           if "apksigner" in Path(l["argv"][0]).name
                           or "apksigner.jar" in " ".join(l["argv"])]
        self.assertEqual(len(signer_launches), 1)
        self.assertIn("verify", signer_launches[0]["argv"])
        self.assertNotIn("sign", signer_launches[0]["argv"])
        self.assertFalse(any(
            Path(l["argv"][0]).name.startswith("zipalign")
            for l in backend.launches))
        preset = self.fx.captured_text("export_presets.cfg")
        self.assertIn("package/signed=false", preset)
        self.assertIn("version/code=9009009", preset)

    def test_probe_variants_export_release_and_sign_separately(self):
        # Fix item 18: measurement probes always use the release
        # engine template; the debug key signs in the separate
        # apksigner step, never inside Godot/Gradle.
        for variant in ("performance-probe", "view3d-probe", "walk-probe"):
            with self.subTest(variant=variant):
                code, out, err, backend = self.fx.run_build(
                    environ=self.env(), variant=variant)
                self.assertEqual(code, 0, err)
                exports = [l for l in backend.launches
                           if any(a.startswith("--export-")
                                  for a in l["argv"])]
                self.assertTrue(exports)
                for launch in exports:
                    self.assertIn("--export-release", launch["argv"])
                    self.assertNotIn("--export-debug", launch["argv"])
                signs = [l for l in backend.launches
                         if "sign" in l["argv"]
                         and any("apksigner" in a for a in l["argv"])]
                self.assertTrue(signs, "debug-signed probe must be "
                                      "signed by the separate step")
                self.assertIn("build type: release", out)
                preset = self.fx.captured_text("export_presets.cfg")
                self.assertIn("package/signed=false", preset)
                with zipfile.ZipFile(self.base / "out" / "vlacky.apk") as zf:
                    self.assertIn("META-INF/CERT.SF", zf.namelist())

    def test_game_benchmark_stays_export_debug(self):
        # Fix item 18: game-benchmark keeps the debug template.
        code, out, err, backend = self.fx.run_build(
            environ=self.env(), variant="game-benchmark")
        self.assertEqual(code, 0, err)
        exports = [l for l in backend.launches
                   if any(a.startswith("--export-") for a in l["argv"])]
        for launch in exports:
            self.assertIn("--export-debug", launch["argv"])
        self.assertIn("build type: debug", out)

    def test_os_file_lock_blocks_second_acquire(self):
        # Fix D1-4: the persistent OS lock is exclusive; a second
        # acquire times out instead of stealing by PID record.
        lock_path = self.base / "out" / "x.apk.lock"
        first = android._OsFileLock(lock_path, sys.platform, timeout=5)
        first.acquire()
        try:
            second = android._OsFileLock(lock_path, sys.platform,
                                          timeout=0.3)
            with self.assertRaises(android.AndroidError):
                second.acquire()
        finally:
            first.release()
        again = android._OsFileLock(lock_path, sys.platform, timeout=5)
        again.acquire()
        again.release()
        self.assertTrue(lock_path.is_file())  # persistent, never deleted

    def test_debug_keystore_never_overwritten_by_parallel_creator(self):
        # Fix item 17: when a parallel build publishes its debug
        # keystore while this build is generating its own, the
        # existing file wins byte for byte (one certificate for all
        # debug-signed builds).
        env = self.fx.environ()
        keystore = android.debug_keystore_path(env, "win32")
        if keystore.exists():
            keystore.unlink()
        keystore.parent.mkdir(parents=True, exist_ok=True)
        log_dir = self.base / "logs"
        log_dir.mkdir()

        class RacingBackend(FakeBackend):
            def launch_command(self, argv, cwd, env2, out_path, err_path,
                               timeout_seconds=0, spec_dir=None,
                               base_name="run"):
                if "-genkeypair" in argv:
                    keystore.write_bytes(b"winner-keystore")
                return super().launch_command(
                    argv, cwd, env2, out_path, err_path,
                    timeout_seconds=timeout_seconds, spec_dir=spec_dir,
                    base_name=base_name)

        from types import SimpleNamespace
        tools = SimpleNamespace(jdk=str(self.fx.jdk))
        result = android._ensure_debug_keystore(
            tools, backend=RacingBackend({}), env={}, log_dir=log_dir,
            temp=self.fx.tmp, environ=env, platform_name="win32")
        self.assertEqual(result, keystore)
        self.assertEqual(keystore.read_bytes(), b"winner-keystore")

    def test_attempt_package_mismatch_is_not_published(self):
        # Fix item 8: a validated-attempt mismatch (benchmark package
        # in a game build) must never reach the output path.
        code, _out, err, _b = self.fx.run_build(
            behavior={"badging_package": "cz.vlacky.hra.benchmark"},
            environ=self.env())
        self.assertEqual(code, 1)
        self.assertIn("identity mismatch", err)
        self.assertFalse((self.base / "out" / "vlacky.apk").exists())
        self.assertFalse(android.apk_build_record_path(
            self.base / "out" / "vlacky.apk").exists())

    def test_crashed_first_attempt_retried_to_fresh_path(self):
        # Fix item 8: the repeat export goes to a NEW attempt path;
        # the crashed attempt's file never counts as the result.
        behavior = {"capture": str(self.fx.capture)}
        backend = FakeBackend(
            behavior,
            exit_code_overrides=[0, 0, 0, 0, -1073741824])
        code, _out, err, _b = self.fx.run_build(
            environ=self.env(), backend=backend)
        self.assertEqual(code, 0, err)
        exports = [l for l in backend.launches
                   if any(a.startswith("--export-") for a in l["argv"])]
        self.assertEqual(len(exports), 2)
        self.assertNotEqual(exports[0]["argv"][-1], exports[1]["argv"][-1])
        self.assertNotEqual(
            exports[1]["argv"][-1],
            str(self.base / "out" / "vlacky.apk"))
        self.assertTrue((self.base / "out" / "vlacky.apk").is_file())

    def test_walk_probe_build(self):
        code, _out, err, _backend = self.fx.run_build(
            environ=self.env(), variant="walk-probe", walk_mode="a7r",
            walk_limit="16", picture_factor=2.0)
        self.assertEqual(code, 0, err)
        self.assertEqual(self.fx.captured_text("performance_probe.tscn"),
                         "WALK-SCENE\n")
        project = self.fx.captured_text("project.godot")
        self.assertIn('walk_mode="a7r"', project)
        self.assertIn("walk_limit=16", project)
        self.assertIn("picture_factor=2", project)

    def test_failed_build_keeps_previous_apk_sidecar_pair(self):
        # Fix D1-4: the previous pair stays until a new validated
        # attempt publishes; a failed build leaves the old verified
        # pair byte-identical (never a half-replaced pair).
        apk = self.base / "out" / "vlacky.apk"
        apk.parent.mkdir(parents=True, exist_ok=True)
        apk.write_bytes(b"OLD")
        record = android.apk_build_record_path(apk)
        record.write_text(json.dumps({
            "Format": "vlacky-apk-build-record/1", "Status": "verified",
            "Reason": None,
            "ApkSha256": hashlib.sha256(b"OLD").hexdigest(),
            "SourceCommit": HEAD_SHA, "SourceDirty": False,
            "SourceDiffHash": None, "GodotVersion": GODOT_VERSION_LINE,
            "BuiltAt": "2026-01-01T00:00:00.000Z"}), encoding="utf-8")
        before = record.read_bytes()
        code, _out, err, _b = self.fx.run_build(
            behavior={"export_log_error": True}, environ=self.env())
        self.assertEqual(code, 1)  # log error at exit 0 fails the build
        self.assertEqual(apk.read_bytes(), b"OLD")
        self.assertEqual(record.read_bytes(), before)
        self.assertIn("error lines", err)

    def test_stage_kept_on_failure(self):
        code, out, err, _b = self.fx.run_build(
            behavior={"javac_exit": 3}, environ=self.env())
        self.assertEqual(code, 1)
        stages = [p for p in self.fx.tmp.iterdir()
                  if p.name.startswith("vlacky-export-")]
        self.assertEqual(len(stages), 1)
        self.assertIn(str(stages[0]), out + err)

    def test_missing_package_name_fails_before_export(self):
        preset = self.fx.root / "export_presets.cfg"
        preset.write_text(preset.read_text(encoding="utf-8").replace(
            'package/unique_name="cz.vlacky.hra"', ""), encoding="utf-8")
        code, _out, err, backend = self.fx.run_build(
            environ=self.env(), variant="performance-probe")
        self.assertEqual(code, 1)
        self.assertIn("package/unique_name", err)
        self.assertFalse(any("--export-debug" in l["argv"]
                             or "--export-release" in l["argv"]
                             for l in backend.launches))

    def test_probe_sources_taken_from_root(self):
        sentinel = self.fx.root / "tools" / "performance_scene.gd"
        sentinel.write_text("ROOT-SENTINEL\n", encoding="utf-8")
        code, _out, err, _b = self.fx.run_build(
            environ=self.env(), variant="performance-probe")
        self.assertEqual(code, 0, err)
        self.assertEqual(
            self.fx.captured_text("performance_scene.gd"),
            "ROOT-SENTINEL\n")

    def test_provenance_snapshot_before_version_probe(self):
        events = []

        def version_runner(godot):
            events.append("version")
            return 0, GODOT_VERSION_LINE + "\n", ""

        class RecordingGit(FakeGit):
            def __call__(self, args):
                events.append("git")
                return super().__call__(args)

        apk = self.base / "out" / "vlacky.apk"
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout), \
                contextlib.redirect_stderr(io.StringIO()):
            code = android.run_android_build(
                self.fx.root, output=str(apk), environ=self.env(),
                platform_name="win32", which=lambda cmd: None,
                user_reader=lambda: "", version_runner=version_runner,
                backend=FakeBackend({"capture": str(self.fx.capture)}),
                git_runner=RecordingGit(
                    ["project.godot", "export_presets.cfg",
                     "updates/release.json", "main.tscn"]),
                fetcher=self.fx.fetcher, announce=False)
        self.assertEqual(code, 0)
        self.assertLess(events.index("git"), events.index("version"))

    def test_signing_input_inside_root_refused_before_staging(self):
        keystore = self.fx.root / "release.keystore"
        keystore.write_bytes(b"secret")
        env = self.env(
            **{android.KEYSTORE_PATH_ENV: str(keystore),
               android.KEYSTORE_ALIAS_ENV: SECRET_ALIAS,
               android.KEYSTORE_PASSWORD_ENV: SECRET_PASSWORD})
        code, _out, err, backend = self.fx.run_build(
            environ=env, signing="keystore")
        self.assertEqual(code, 1)
        self.assertIn("lies inside the checkout", err)
        self.assertNotIn(str(keystore), err)
        self.assertEqual(backend.launches, [])
        stages = [p for p in self.fx.tmp.iterdir()
                  if p.name.startswith("vlacky-export-")]
        self.assertEqual(stages, [])

    def test_gradle_survivor_killed_after_godot(self):
        code, out, err, _b = self.fx.run_build(
            behavior={"spawn_survivor": True}, environ=self.env())
        self.assertEqual(code, 0, err)
        self.assertIn("survived the Godot run", out + err)
        pid = int((self.fx.capture / "survivor.pid").read_text(
            encoding="utf-8").strip())
        self.assertFalse(_pid_alive(pid))

    def test_sigterm_handler_installed_during_build(self):
        import signal as signal_mod
        seen = {}

        class RecordingBackend(FakeBackend):
            def launch_command(self, *args, **kwargs):
                seen["handler"] = signal_mod.getsignal(
                    signal_mod.SIGTERM)
                return super().launch_command(*args, **kwargs)

        code, _out, err, _b = self.fx.run_build(
            environ=self.env(), backend=RecordingBackend(
                {"capture": str(self.fx.capture)}))
        self.assertEqual(code, 0, err)
        self.assertIsNotNone(seen.get("handler"))
        self.assertNotIn(seen["handler"],
                         (signal_mod.SIG_DFL, signal_mod.SIG_IGN))

    def test_apk_with_desktop_sentry_library_rejected(self):
        code, _out, err, _b = self.fx.run_build(
            behavior={"zip_apk": True, "apk_linux": True},
            environ=self.env())
        self.assertEqual(code, 1)
        self.assertIn("desktop Sentry libraries", err)

    def test_cleanup_failure_after_verified_apk_is_warning(self):
        with mock.patch.object(android, "remove_export_stage",
                               side_effect=OSError("locked by gradle")):
            code, out, err, _b = self.fx.run_build(environ=self.env())
        self.assertEqual(code, 0, err)
        self.assertIn("could not remove the export stage", out + err)
        self.assertTrue((self.base / "out" / "vlacky.apk").is_file())


class StageSymlinkTests(FixtureTestCase):
    def _symlink(self, target: Path, link: Path):
        try:
            link.symlink_to(target, target_is_directory=target.is_dir())
        except (OSError, NotImplementedError):
            self.skipTest("symlink creation unavailable")

    def test_symlink_resolving_outside_root_refused(self):
        # Fix D1-2: staging must not silently follow a symlink out of
        # the checkout (on the old code it copied the target content).
        outside = self.base / "outside-secret.txt"
        outside.write_text("secret", encoding="utf-8")
        link = self.fx.root / "linked.gd"
        self._symlink(outside, link)
        if not link.is_symlink():
            self.skipTest("symlink creation unavailable")
        stage = self.base / "stage-out"
        stage.mkdir()
        with self.assertRaises(android.AndroidError) as caught:
            android.copy_stage_files(self.fx.root, stage, ["linked.gd"])
        self.assertIn("resolves outside", str(caught.exception))
        self.assertFalse((stage / "linked.gd").exists())

    def test_missing_listed_file_refused_not_skipped(self):
        stage = self.base / "stage-missing"
        stage.mkdir()
        with self.assertRaises(android.AndroidError):
            android.copy_stage_files(self.fx.root, stage, ["nope.gd"])

    def test_keystore_path_inside_root_refused_in_debug_mode(self):
        # Fix D1-2: the inside-checkout refusal applies in every
        # signing mode when the path variables are set.
        inside = self.fx.root / "throwaway.keystore"
        inside.write_bytes(b"x")
        env = self.fx.environ(
            **{android.KEYSTORE_PATH_ENV: str(inside)})
        code, _out, err, backend = self.fx.run_build(environ=env)
        self.assertEqual(code, 1)
        self.assertIn("lies inside the checkout", err)
        self.assertFalse(backend.launches)


class StageSelectionTests(unittest.TestCase):
    def test_selection_rules(self):
        git = FakeGit(
            tracked=["project.godot", "tools/x.py", "tests/y.gd", "README.md",
                     "main.tscn", "work/z.md", "docs/a.MD", "src/main.gd"],
            untracked=["newfile.gd", "tools/new.py", "notes.md",
                       "project.godot"])
        selected = android.select_stage_files(Path("/unused"), git)
        self.assertEqual(selected,
                         ["project.godot", "main.tscn", "src/main.gd",
                          "newfile.gd"])

    @unittest.skipUnless(shutil.which("git"), "git not available")
    def test_selection_real_git_non_ascii_name(self):
        with tempfile.TemporaryDirectory(prefix="vlacky-lsfiles-") as tmp:
            repo = Path(tmp)
            subprocess.run(["git", "init", "-q"], cwd=str(repo), check=True)
            name = "p\u0159\u00edli\u0161-\u017elu\u0165ou\u010dk\xfd.gd"
            (repo / name).write_text("x", encoding="utf-8")
            (repo / "plain.gd").write_text("x", encoding="utf-8")
            subprocess.run(["git", "add", "--", "."], cwd=str(repo),
                           check=True)
            git_runner = runner.make_default_git_runner(
                repo, vlacky.make_which(os.environ))
            selected = android.select_stage_files(repo, git_runner)
            self.assertIn(name, selected)
            self.assertIn("plain.gd", selected)

    @unittest.skipUnless(shutil.which("git"), "git not available")
    def test_selection_against_real_git_ls_files(self):
        git_runner = runner.make_default_git_runner(
            REPO_ROOT, vlacky.make_which(os.environ))
        selected = android.select_stage_files(REPO_ROOT, git_runner)
        for expected in ("project.godot", "export_presets.cfg", "main.tscn"):
            self.assertIn(expected, selected)
        for rel in selected:
            self.assertFalse(rel.startswith(("tools/", "tests/", "work/",
                                             ".git/")), rel)
            self.assertFalse(rel.lower().endswith(".md"), rel)


class CleanupGuardTests(FixtureTestCase):
    @unittest.skipUnless(os.name == "posix", "owner-only modes are POSIX")
    def test_stage_is_owner_only(self):
        stage = android.make_export_stage(self.fx.tmp)
        mode = stat.S_IMODE(os.stat(stage).st_mode)
        self.assertEqual(mode, 0o700)

    def test_valid_stage_removed(self):
        stage = android.make_export_stage(self.fx.tmp)
        self.assertRegex(stage.name, r"^vlacky-export-[a-f0-9]{32}$")
        (stage / "keep.txt").write_text("x", encoding="utf-8")
        self.assertTrue(android.remove_export_stage(stage, self.fx.tmp))
        self.assertFalse(stage.exists())

    def test_unexpected_paths_refused_and_kept(self):
        candidates = []
        plain = self.fx.tmp / "important-data"
        plain.mkdir()
        (plain / "sentinel.txt").write_text("keep", encoding="utf-8")
        candidates.append(plain)
        bad_name = self.fx.tmp / "vlacky-export-nothex"
        bad_name.mkdir()
        candidates.append(bad_name)
        stage = android.make_export_stage(self.fx.tmp)
        nested = stage / "inner"
        nested.mkdir()
        candidates.append(nested)
        outside = self.base / ("vlacky-export-" + "a" * 32)
        outside.mkdir()
        candidates.append(outside)
        for candidate in candidates:
            with self.assertRaises(android.AndroidError, msg=str(candidate)):
                android.remove_export_stage(candidate, self.fx.tmp)
            self.assertTrue(candidate.exists(), str(candidate))
        self.assertEqual((plain / "sentinel.txt").read_text(encoding="utf-8"),
                         "keep")
        self.assertTrue(android.remove_export_stage(stage, self.fx.tmp)
                        is False or not stage.exists())


class SidecarTests(FixtureTestCase):
    def test_schema_and_unverified_paths(self):
        apk = self.base / "a.apk"
        apk.write_bytes(b"abc")
        clean = runner.Provenance(commit=HEAD_SHA, dirty=False,
                                  status="verified")
        record = android.write_apk_build_record(apk, clean, GODOT_VERSION_LINE)
        data = json.loads(android.apk_build_record_path(apk).read_text(
            encoding="utf-8"))
        self.assertEqual(data["Status"], "verified")
        self.assertIs(data["SourceDirty"], False)
        dirty_no_hash = runner.Provenance(commit=HEAD_SHA, dirty=True,
                                          status="verified")
        android.write_apk_build_record(apk, dirty_no_hash, GODOT_VERSION_LINE)
        data = json.loads(android.apk_build_record_path(apk).read_text(
            encoding="utf-8"))
        self.assertEqual(data["Status"], "unverified")
        self.assertIn("DiffHash", data["Reason"])
        self.assertIsNone(data["SourceCommit"])
        missing_src = android.write_apk_build_record(apk, None, "")
        self.assertEqual(missing_src["Status"], "unverified")

    @unittest.skipUnless(sys.platform == "win32", "PowerShell round-trip is Windows-only")
    def test_powershell_round_trip(self):
        powershell = shutil.which("powershell") or shutil.which("pwsh")
        if not powershell:
            self.skipTest("PowerShell not available")
        code, _out, err, _b = self.fx.run_build(
            environ=self.fx.environ(JAVA_HOME=str(self.fx.jdk),
                                    ANDROID_HOME=str(self.fx.sdk)))
        self.assertEqual(code, 0, err)
        apk = self.base / "out" / "vlacky.apk"
        script_path = self.base / "roundtrip.ps1"
        script_path.write_text(
            ". $env:VLACKY_TEST_PROV\n"
            "$r = Get-ApkBuildProvenance -Apk $env:VLACKY_TEST_APK\n"
            "$r | ConvertTo-Json -Compress\n", encoding="utf-8")
        env = dict(os.environ)
        env["VLACKY_TEST_PROV"] = str(
            REPO_ROOT / "tools" / "provenance-common.ps1")
        env["VLACKY_TEST_APK"] = str(apk)
        proc = subprocess.run(
            [powershell, "-NoProfile", "-NonInteractive", "-File",
             str(script_path)],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60,
            env=env)
        self.assertEqual(proc.returncode, 0,
                         proc.stderr.decode("utf-8", errors="replace"))
        data = json.loads(proc.stdout.decode("utf-8"))
        self.assertEqual(data["Status"], "verified")
        self.assertEqual(data["SourceCommit"], HEAD_SHA)


class ZipSafetyTests(FixtureTestCase):
    def test_traversal_and_absolute_entries_rejected(self):
        for name in ("../evil.txt", "sub/../../evil.txt", "/abs.txt",
                     "..\\evil.txt"):
            archive = self.base / "bad.zip"
            archive.write_bytes(_zip_bytes({name: b"x", "ok.txt": b"y"}))
            dest = self.base / "extract"
            with self.assertRaises(android.AndroidError, msg=name):
                android.safe_extract_zip(archive, dest)
            self.assertFalse((self.base / "evil.txt").exists())

    def test_symlink_entry_rejected(self):
        buffer = io.BytesIO()
        with zipfile.ZipFile(buffer, "w") as zf:
            info = zipfile.ZipInfo("link")
            info.create_system = 3
            info.external_attr = 0o120777 << 16
            zf.writestr(info, "/etc/passwd")
        archive = self.base / "link.zip"
        archive.write_bytes(buffer.getvalue())
        with self.assertRaises(android.AndroidError):
            android.safe_extract_zip(archive, self.base / "out-link")

    @unittest.skipUnless(os.name == "posix", "unix modes are POSIX-only")
    def test_executable_bit_restored(self):
        archive = self.base / "src.zip"
        archive.write_bytes(_source_zip_bytes())
        dest = self.base / "src-out"
        android.safe_extract_zip(archive, dest, restore_modes=True)
        mode = stat.S_IMODE(os.stat(dest / "gradlew").st_mode)
        self.assertTrue(mode & 0o111, oct(mode))


class PortableEditorTests(FixtureTestCase):
    def tools(self):
        return android.resolve_android_tools(
            environ=self.fx.environ(JAVA_HOME=str(self.fx.jdk),
                                    ANDROID_HOME=str(self.fx.sdk)),
            platform_name="win32", which=lambda c: None,
            user_reader=lambda: "", version_runner=self.fx.version_runner)

    def test_per_run_directories_are_complete_and_independent(self):
        tools = self.tools()
        first, _ = android.prepare_portable_editor(tools, self.fx.tmp)
        second, _ = android.prepare_portable_editor(tools, self.fx.tmp)
        self.assertNotEqual(first, second)
        for portable in (first, second):
            self.assertTrue((portable / "_sc_").is_file())
            settings = next(portable.glob("editor_data/editor_settings-*.tres"))
            text = settings.read_text(encoding="utf-8")
            self.assertIn("shutdown_adb_on_exit = false", text)
            self.assertIn(str(self.fx.jdk).replace("\\", "/"), text)
            for name in android.ANDROID_TEMPLATE_FILES:
                self.assertTrue(
                    (portable / "editor_data" / "export_templates"
                     / "4.7.2.stable" / name).is_file())
        self.assertTrue(android._remove_portable(first, self.fx.tmp))
        self.assertFalse(first.exists())
        self.assertTrue(second.exists())

    def test_concurrent_preparation(self):
        tools = self.tools()
        results = []
        errors = []

        def prepare():
            try:
                results.append(android.prepare_portable_editor(
                    tools, self.fx.tmp)[0])
            except Exception as exc:  # pragma: no cover - failure path
                errors.append(exc)

        threads = [threading.Thread(target=prepare) for _ in range(4)]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join()
        self.assertEqual(errors, [])
        self.assertEqual(len({str(p) for p in results}), 4)
        for portable in results:
            self.assertTrue((portable / "_sc_").exists())


class RetryRuleTests(FixtureTestCase):
    def run_step(self, behavior, *, exit_overrides=None, timeout=30,
                 platform="win32"):
        behavior = dict(behavior)
        behavior.setdefault("capture", str(self.fx.capture))
        backend = FakeBackend(behavior, exit_overrides)
        log_dir = self.base / "step-logs"
        log_dir.mkdir(exist_ok=True)
        engine_log = log_dir / "engine.log"
        argv = [str(self.fx.godot), "--headless", "--log-file",
                str(engine_log), "--export-debug", "Android",
                str(self.base / "step.apk")]
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            outcome = android._run_backend_step(
                backend, argv, self.base, self.fx.environ(),
                log_dir, "Android export", "export", timeout, engine_log,
                platform)
        return outcome, backend, stdout.getvalue()

    def test_timeout_repeats_once(self):
        outcome, backend, _out = self.run_step(
            {"sleep_godot": 3}, timeout=1)
        self.assertTrue(outcome.timed_out)
        self.assertEqual(len(backend.launches), 2)

    def test_crash_repeats_once_when_log_clean(self):
        outcome, backend, _out = self.run_step(
            {}, exit_overrides=[-1073741824, 0])
        self.assertEqual(len(backend.launches), 2)
        self.assertEqual(outcome.exit_code, 0)

    def test_crash_with_log_errors_does_not_repeat(self):
        outcome, backend, _out = self.run_step(
            {"export_log_error": True}, exit_overrides=[-1073741824, 0])
        self.assertEqual(len(backend.launches), 1)
        self.assertTrue(outcome.crashed)

    def test_ordinary_failure_does_not_repeat(self):
        outcome, backend, _out = self.run_step({"export_exits": [2, 0]})
        self.assertEqual(len(backend.launches), 1)
        self.assertEqual(outcome.exit_code, 2)

    def test_log_errors_fail_even_at_exit_zero(self):
        backend = FakeBackend({"export_log_error": True,
                               "capture": str(self.fx.capture)})
        log_dir = self.base / "step-logs2"
        log_dir.mkdir(exist_ok=True)
        engine_log = log_dir / "engine.log"
        argv = [str(self.fx.godot), "--log-file", str(engine_log),
                "--export-debug", "Android", str(self.base / "x.apk")]
        with contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(android.AndroidError) as caught:
                android._checked(backend, argv, self.base, self.fx.environ(),
                                 log_dir, "Android export", "export", 30,
                                 engine_log, "win32")
        self.assertIn("error lines", str(caught.exception))

    def test_non_godot_tool_runs_once(self):
        backend = FakeBackend({"javac_exit": 3})
        log_dir = self.base / "step-logs3"
        log_dir.mkdir(exist_ok=True)
        with contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(android.AndroidError):
                android._checked(
                    backend, [str(self.fx.jdk / "bin" / "javac.exe"),
                              "-d", str(self.base)],
                    self.base, self.fx.environ(), log_dir, "javac", "javac",
                    0, None, "win32")
        self.assertEqual(len(backend.launches), 1)


class SecretsTests(FixtureTestCase):
    def env(self, **secrets):
        env = self.fx.environ(JAVA_HOME=str(self.fx.jdk),
                              ANDROID_HOME=str(self.fx.sdk))
        env.update(secrets)
        return env

    def keystore_env(self):
        keystore = self.base / "throwaway.keystore"
        keystore.write_bytes(b"throwaway")
        if os.name == "posix":
            keystore.chmod(0o600)
        self._keystore_path = str(keystore)
        return self.env(
            **{android.KEYSTORE_PATH_ENV: self._keystore_path,
               android.KEYSTORE_ALIAS_ENV: SECRET_ALIAS,
               android.KEYSTORE_PASSWORD_ENV: SECRET_PASSWORD})

    def assert_secret_absent(self, text):
        for secret in (SECRET_PASSWORD, SECRET_ALIAS, SECRET_KEYSTORE):
            self.assertNotIn(secret, text)

    def test_keystore_secrets_only_in_signer_steps(self):
        # Fix item 1: Godot/Gradle never see credentials. The export
        # runs unsigned; only zipalign+apksigner sign (password through
        # env: references, value only in the signer child env), and
        # the published APK is verified against the keystore cert.
        code, out, err, backend = self.fx.run_build(
            environ=self.keystore_env(), signing="keystore")
        self.assertEqual(code, 0, err)
        self.assert_secret_absent(out + err)
        sidecar = android.apk_build_record_path(
            self.base / "out" / "vlacky.apk").read_text(encoding="utf-8")
        self.assert_secret_absent(sidecar)
        saw_sign = saw_exportcert = False
        for launch in backend.launches:
            joined = " ".join(launch["argv"])
            self.assertNotIn(SECRET_PASSWORD, joined)
            # The keystore path and alias are signer arguments
            # (--ks/--ks-key-alias have no env: form); the password
            # never appears in any argv.
            self.assertNotIn("env:" + SECRET_PASSWORD, joined)
            env = launch["env"]
            argv = launch["argv"]
            is_signer = "sign" in argv and any(
                "apksigner" in a for a in argv)
            is_cert_export = "-exportcert" in argv
            if is_signer:
                saw_sign = True
                self.assertIn("env:VLACKY_SIGNER_KS_PASS", argv)
                self.assertIn("env:VLACKY_SIGNER_KEY_PASS", argv)
                self.assertIn("--ks", argv)
                self.assertIn("--ks-key-alias", argv)
                self.assertEqual(env.get("VLACKY_SIGNER_KS_PASS"),
                                 SECRET_PASSWORD)
                self.assertEqual(env.get("VLACKY_SIGNER_KEY_PASS"),
                                 SECRET_PASSWORD)
            elif is_cert_export:
                saw_exportcert = True
                self.assertEqual(env.get("VLACKY_SIGNER_KS_PASS"),
                                 SECRET_PASSWORD)
            else:
                self.assertNotIn(SECRET_ALIAS, joined)
                for name in (android.KEYSTORE_PATH_ENV,
                             android.KEYSTORE_ALIAS_ENV,
                             android.KEYSTORE_PASSWORD_ENV,
                             android.KEYSTORE_PASSWORD_FILE_ENV,
                             "GODOT_ANDROID_KEYSTORE_RELEASE_PATH",
                             "GODOT_ANDROID_KEYSTORE_RELEASE_USER",
                             "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD",
                             "VLACKY_SIGNER_KS_PASS",
                             "VLACKY_SIGNER_KEY_PASS"):
                    self.assertNotIn(name, env)
        self.assertTrue(saw_sign)
        self.assertTrue(saw_exportcert)
        with zipfile.ZipFile(self.base / "out" / "vlacky.apk") as zf:
            self.assertIn("META-INF/CERT.SF", zf.namelist())

    def test_keystore_certificate_mismatch_is_refused(self):
        # Fix item 1: the signed APK must verify against the
        # keystore's own certificate.
        code, _out, err, _b = self.fx.run_build(
            behavior={"cert_digest_override": "00" * 32},
            environ=self.keystore_env(), signing="keystore")
        self.assertEqual(code, 1)
        self.assertIn("certificate", err)
        self.assertFalse((self.base / "out" / "vlacky.apk").exists())

    def test_debug_build_strips_signing_env_everywhere(self):
        code, out, err, backend = self.fx.run_build(
            environ=self.keystore_env())
        self.assertEqual(code, 0, err)
        self.assert_secret_absent(out + err)
        for launch in backend.launches:
            for name in android.SIGNING_ENV_VARS:
                self.assertNotIn(name, launch["env"])

    def test_keystore_missing_password_fails_without_leaking(self):
        env = self.keystore_env()
        del env[android.KEYSTORE_PASSWORD_ENV]
        code, out, err, backend = self.fx.run_build(
            environ=env, signing="keystore")
        self.assertEqual(code, 2)  # usage error: no default location
        self.assertIn(android.KEYSTORE_PASSWORD_ENV, err)
        self.assertIn(android.KEYSTORE_PASSWORD_FILE_ENV, err)
        self.assertNotIn(SECRET_ALIAS, err)
        self.assertNotIn(self._keystore_path, err)
        self.assertFalse(any(a.startswith("--export-")
                             for l in backend.launches for a in l["argv"]))

    def test_password_file_supplies_password(self):
        env = self.keystore_env()
        del env[android.KEYSTORE_PASSWORD_ENV]
        password_file = self.base / "ks-password.txt"
        password_file.write_bytes(b" file-password \r\n")
        if os.name == "posix":
            password_file.chmod(0o600)
        env[android.KEYSTORE_PASSWORD_FILE_ENV] = str(password_file)
        code, out, err, backend = self.fx.run_build(
            environ=env, signing="keystore")
        self.assertEqual(code, 0, err)
        self.assertNotIn("file-password", out + err)
        self.assertNotIn(str(password_file), out + err)
        for launch in backend.launches:
            argv = launch["argv"]
            is_signer = "sign" in argv and any(
                "apksigner" in a for a in argv)
            if is_signer or "-exportcert" in argv:
                # Only the trailing CRLF is stripped; spaces stay.
                self.assertEqual(
                    launch["env"].get("VLACKY_SIGNER_KS_PASS"),
                    " file-password ")
            else:
                self.assertNotIn("file-password",
                                 " ".join(launch["env"].values()))

    def test_password_and_password_file_conflict(self):
        env = self.keystore_env()
        env[android.KEYSTORE_PASSWORD_FILE_ENV] = \
            str(self.base / "whatever.txt")
        code, _out, err, backend = self.fx.run_build(
            environ=env, signing="keystore")
        self.assertEqual(code, 2)
        self.assertIn("exactly one of", err)
        self.assertNotIn(SECRET_PASSWORD, err)
        self.assertFalse(any(a.startswith("--export-")
                             for l in backend.launches for a in l["argv"]))

    def test_empty_password_file_refused(self):
        env = self.keystore_env()
        del env[android.KEYSTORE_PASSWORD_ENV]
        password_file = self.base / "empty-password.txt"
        password_file.write_bytes(b"\n")
        env[android.KEYSTORE_PASSWORD_FILE_ENV] = str(password_file)
        code, _out, err, backend = self.fx.run_build(
            environ=env, signing="keystore")
        self.assertEqual(code, 1)
        self.assertIn("is empty", err)
        self.assertFalse(any(a.startswith("--export-")
                             for l in backend.launches for a in l["argv"]))

    def test_secret_file_permission_rules_unit(self):
        target = self.base / "unit-secret"
        target.write_bytes(b"x")
        group_readable = type("S", (), {
            "st_mode": stat.S_IFREG | 0o644,
            "st_uid": os.getuid() if hasattr(os, "getuid") else 0})()
        with self.assertRaises(android.AndroidError) as caught:
            android._check_secret_file_permissions(
                str(target), android.KEYSTORE_PASSWORD_FILE_ENV, "linux",
                stat_result=group_readable)
        self.assertIn("readable by group", str(caught.exception))
        if hasattr(os, "getuid"):
            foreign = type("S", (), {
                "st_mode": stat.S_IFREG | 0o600,
                "st_uid": os.getuid() + 1})()
            with self.assertRaises(android.AndroidError) as caught:
                android._check_secret_file_permissions(
                    str(target), android.KEYSTORE_PATH_ENV, "linux",
                    stat_result=foreign)
            self.assertIn("not owned by the current user",
                          str(caught.exception))

    def test_sentry_dsn_not_printed(self):
        dsn = "https://abcdef0123456789@o0.ingest.sentry.io/1234567"
        code, out, err, _b = self.fx.run_build(
            environ=self.env(SENTRY_DSN=dsn))
        self.assertEqual(code, 0, err)
        self.assertNotIn(dsn, out + err)
        written = json.loads(self.fx.captured_text("diagnostics/sentry.json"))
        self.assertEqual(written["dsn"], dsn)

    def test_invalid_sentry_dsn_rejected(self):
        with self.assertRaises(android.AndroidError):
            android.prepare_sentry_sdk(
                self.base / "sentry-out", dsn="not-a-dsn",
                temp=self.fx.tmp, fetcher=self.fx.fetcher)


class DownloadHardeningTests(FixtureTestCase):
    def test_symlinked_cache_parent_refused(self):
        if os.name != "posix":
            self.skipTest("symlink refusal is POSIX-enforced")
        real = self.base / "real-cache"
        real.mkdir()
        link = self.base / "link-cache"
        link.symlink_to(real, target_is_directory=True)
        called = []

        def fetcher(url, dest):
            called.append(url)
            Path(dest).write_bytes(b"x")

        with self.assertRaises(android.AndroidError) as caught:
            android.fetch_verified(
                "https://example.invalid/x", link / "f.bin", "sha256",
                "0" * 64, fetcher=fetcher, temp_root=self.fx.tmp)
        self.assertIn("symlinked", str(caught.exception))
        self.assertEqual(called, [])

    @unittest.skipUnless(os.name == "posix", "owner-only modes are POSIX")
    def test_cache_dir_owner_only_and_private_copy(self):
        cache = self.fx.tmp / "vlacky-android-setup" / "f.bin"
        data = b"payload"
        private = android.fetch_verified(
            "https://example.invalid/x", cache, "sha256",
            hashlib.sha256(data).hexdigest(),
            fetcher=lambda url, dest: Path(dest).write_bytes(data),
            temp_root=self.fx.tmp)
        try:
            self.assertEqual(private.read_bytes(), data)
            self.assertNotEqual(private, cache)
            mode = stat.S_IMODE(os.stat(cache.parent).st_mode)
            self.assertEqual(mode, 0o700)
            pmode = stat.S_IMODE(os.stat(private).st_mode)
            self.assertEqual(pmode, 0o600)
        finally:
            private.unlink()


class TemplatesTests(FixtureTestCase):
    def run_templates(self, **kwargs):
        kwargs.setdefault("environ", self.fx.environ())
        kwargs.setdefault("platform_name", "win32")
        kwargs.setdefault("which", lambda c: None)
        kwargs.setdefault("user_reader", lambda: "")
        kwargs.setdefault("version_runner", self.fx.version_runner)
        kwargs.setdefault("fetcher", self.fx.fetcher)
        stdout = io.StringIO()
        stderr = io.StringIO()
        with contextlib.redirect_stdout(stdout), \
                contextlib.redirect_stderr(stderr):
            code = android.run_templates(**kwargs)
        return code, stdout.getvalue(), stderr.getvalue()

    def test_workflow_pin_matches_python_pin(self):
        workflow = (REPO_ROOT / ".github" / "workflows" / "build.yml") \
            .read_text(encoding="utf-8")
        match = re.search(r"GODOT_TEMPLATES_SHA512:\s*([0-9a-f]{128})",
                          workflow)
        self.assertIsNotNone(match)
        self.assertEqual(match.group(1), _WORKFLOW_PIN_AT_IMPORT)

    def test_install_from_download(self):
        dest = android.templates_dir(self.fx.environ(), "win32", "4.7.2")
        shutil.rmtree(dest)
        code, out, err = self.run_templates(version_override="4.7.2")
        self.assertEqual(code, 0, err)
        for name in android.ANDROID_TEMPLATE_FILES:
            self.assertTrue((dest / name).is_file(), name)
        cache = android.download_cache_dir(
            self.fx.environ(), "win32") / \
            "Godot_v4.7.2-stable_export_templates.tpz"
        self.assertTrue(cache.is_file())

    def test_install_from_archive_argument(self):
        archive = self.base / "local.tpz"
        archive.write_bytes(self.fx.tpz_bytes)
        dest = android.templates_dir(self.fx.environ(), "win32", "4.7.2")
        shutil.rmtree(dest)
        code, _out, err = self.run_templates(archive=str(archive),
                                             version_override="4.7.2")
        self.assertEqual(code, 0, err)
        self.assertTrue((dest / "android_source.zip").is_file())

    def test_archive_with_wrong_hash_refused(self):
        archive = self.base / "bad.tpz"
        archive.write_bytes(b"junk")
        dest = android.templates_dir(self.fx.environ(), "win32", "4.7.2")
        shutil.rmtree(dest)
        code, _out, err = self.run_templates(archive=str(archive),
                                             version_override="4.7.2")
        self.assertEqual(code, 1)
        self.assertIn("SHA-512 mismatch", err)
        self.assertFalse(dest.exists())

    def test_unknown_version_refused(self):
        code, _out, err = self.run_templates(version_override="9.9.9")
        self.assertEqual(code, 1)
        self.assertIn("no pinned SHA-512", err)

    def test_valid_installation_not_overwritten(self):
        dest = android.templates_dir(self.fx.environ(), "win32", "4.7.2")
        marker = dest / "android_debug.apk"
        marker.write_bytes(b"SENTINEL")
        archive = self.base / "local.tpz"
        archive.write_bytes(self.fx.tpz_bytes)
        code, _out, err = self.run_templates(archive=str(archive),
                                             version_override="4.7.2")
        self.assertEqual(code, 0, err)
        self.assertEqual(marker.read_bytes(), b"SENTINEL")

    def test_install_keeps_other_platform_files(self):
        dest = android.templates_dir(self.fx.environ(), "win32", "4.7.2")
        (dest / "windows_debug_x86_64.exe").write_bytes(b"DESKTOP")
        (dest / "android_debug.apk").unlink()
        code, _out, err = self.run_templates(version_override="4.7.2")
        self.assertEqual(code, 0, err)
        self.assertEqual(
            (dest / "windows_debug_x86_64.exe").read_bytes(), b"DESKTOP")
        self.assertTrue((dest / "android_debug.apk").is_file())

    def test_partial_installation_replaced_wholly(self):
        dest = android.templates_dir(self.fx.environ(), "win32", "4.7.2")
        (dest / "android_debug.apk").unlink()
        (dest / "android_source.zip").write_bytes(b"PARTIAL")
        code, _out, err = self.run_templates(version_override="4.7.2")
        self.assertEqual(code, 0, err)
        self.assertTrue((dest / "android_debug.apk").is_file())
        self.assertEqual((dest / "android_debug.apk").read_bytes(),
                         b"debug-template")


class LinuxBuildTests(LinuxFixtureTestCase):
    def test_linux_game_build(self):
        env = self.fx.environ(JAVA_HOME=str(self.fx.jdk),
                              ANDROID_HOME=str(self.fx.sdk))
        code, out, err, backend = self.fx.run_build(environ=env)
        self.assertEqual(code, 0, err)
        preset = self.fx.captured_text("export_presets.cfg")
        expected_keystore = android.debug_keystore_path(env, "linux") \
            .__str__().replace("\\", "/")
        self.assertIn('keystore/debug="%s"' % expected_keystore, preset)
        for launch in backend.launches:
            exe = Path(launch["argv"][0]).name
            self.assertFalse(exe.endswith((".bat", ".exe")), exe)
            self.assertNotIn("adb", exe.split("/")[0])

    @unittest.skipUnless(os.name == "posix", "POSIX permission bits")
    def test_group_readable_password_file_refused(self):
        keystore = self.base / "throwaway.keystore"
        keystore.write_bytes(b"throwaway")
        keystore.chmod(0o600)
        password_file = self.base / "open-password.txt"
        password_file.write_bytes(b"file-password\n")
        password_file.chmod(0o640)
        env = self.fx.environ(
            JAVA_HOME=str(self.fx.jdk), ANDROID_HOME=str(self.fx.sdk),
            **{android.KEYSTORE_PATH_ENV: str(keystore),
               android.KEYSTORE_ALIAS_ENV: SECRET_ALIAS,
               android.KEYSTORE_PASSWORD_FILE_ENV: str(password_file)})
        code, _out, err, backend = self.fx.run_build(
            environ=env, signing="keystore")
        self.assertEqual(code, 1)
        self.assertIn("readable by group", err)
        self.assertNotIn("file-password", err)
        self.assertFalse(any(a.startswith("--export-")
                             for l in backend.launches for a in l["argv"]))


@unittest.skipUnless(sys.platform.startswith("linux")
                     and all(shutil.which(tool) for tool in
                             ("bash", "jq", "sha256sum", "curl")),
                     "tools/sentry-sdk.sh is the Linux staging script")
class LinuxSentryStagingTests(unittest.TestCase):
    """tools/sentry-sdk.sh against a synthetic cached archive (offline)."""

    LIBRARY = "addons/sentry/bin/linux/x86_64/"
    DSN = "https://public@o1.ingest.example.invalid/42"

    def setUp(self):
        self._temp = tempfile.TemporaryDirectory()
        self.addCleanup(self._temp.cleanup)
        self.base = Path(self._temp.name)
        self.project = self.base / "project"
        (self.project / "diagnostics").mkdir(parents=True)
        self.config = self.project / "diagnostics" / "sentry.json"
        self.config.write_text('{"dsn":"kept"}', encoding="utf-8")
        self.script = (REPO_ROOT / "tools" / "sentry-sdk.sh") \
            .read_text(encoding="utf-8")

    def entries(self):
        return {name: name.encode() for name in (
            "addons/sentry/sentry.gdextension",
            "addons/sentry/LICENSE.md",
            self.LIBRARY + "libsentry.linux.debug.x86_64.so",
            self.LIBRARY + "libsentry.linux.release.x86_64.so",
            self.LIBRARY + "crashpad_handler",
            "addons/sentry/bin/linux/arm64/libsentry.so",
            "addons/sentry/bin/windows/x86_64/sentry.dll",
            "addons/sentry/bin/android/libsentry.android.so")}

    def prepare_script(self, archive, dsn="", pin_archive=True):
        """Put `archive` into the script's cache; a test copy carries the
        synthetic archive's hash instead of the pin. Returns the command
        and environment to run it."""
        cache = self.base / ("vlacky-sentry-sdk-%d" % os.getuid()) \
            / android.SENTRY_SDK_VERSION
        cache.mkdir(parents=True, exist_ok=True)
        (cache / "sdk.zip").write_bytes(archive)
        script = self.script
        if pin_archive:
            script = script.replace(android.SENTRY_SDK_SHA256,
                                    hashlib.sha256(archive).hexdigest())
        copy = self.base / "sentry-sdk.sh"
        copy.write_text(script, encoding="utf-8")
        return (["bash", str(copy), str(self.project)],
                dict(os.environ, TMPDIR=str(self.base), SENTRY_DSN=dsn))

    def run_script(self, archive, **kwargs):
        command, env = self.prepare_script(archive, **kwargs)
        return subprocess.run(command, capture_output=True, text=True,
                              encoding="utf-8", timeout=60, env=env)

    def staged(self):
        return sorted(p.relative_to(self.project).as_posix()
                      for p in self.project.rglob("*") if p.is_file())

    def test_pin_matches_python_and_powershell(self):
        for value in (android.SENTRY_SDK_VERSION, android.SENTRY_SDK_SHA256):
            self.assertIn(value, self.script)
        powershell = (REPO_ROOT / "tools" / "sentry-sdk.ps1") \
            .read_text(encoding="utf-8-sig")
        self.assertIn(android.SENTRY_SDK_SHA256, powershell)
        self.assertEqual(
            android.SENTRY_SDK_URL,
            re.search(r'^url="([^"]+)"$', self.script, re.M).group(1)
            .replace("$version", android.SENTRY_SDK_VERSION))

    def test_stages_only_linux_x86_64_and_keeps_project_dsn(self):
        result = self.run_script(_zip_bytes(self.entries()))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.staged(), sorted([
            "addons/sentry/LICENSE.md",
            "addons/sentry/sentry.gdextension",
            self.LIBRARY + "crashpad_handler",
            self.LIBRARY + "libsentry.linux.debug.x86_64.so",
            self.LIBRARY + "libsentry.linux.release.x86_64.so",
            "diagnostics/Sentry-LICENSE.txt",
            "diagnostics/sentry.json"]))
        self.assertTrue(os.access(
            self.project / self.LIBRARY / "crashpad_handler", os.X_OK))
        self.assertEqual(self.config.read_text(encoding="utf-8"),
                         '{"dsn":"kept"}')

    def test_environment_dsn_replaces_project_dsn(self):
        result = self.run_script(_zip_bytes(self.entries()), dsn=self.DSN)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(self.config.read_text(encoding="utf-8")),
                         {"dsn": self.DSN})
        self.assertNotIn(self.DSN, result.stdout + result.stderr)

    def assert_dsn_write_refused(self, result, inside):
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn(self.DSN, result.stdout + result.stderr)
        # Nothing may have been moved inside the blocking directory,
        # and the temp config must be cleaned up.
        self.assertEqual(list(inside.iterdir()), [])
        self.assertEqual(
            [p.name for p in (self.project / "diagnostics").iterdir()
             if p.name.startswith(".sentry-json-")], [])

    def test_dsn_write_refuses_directory_at_target(self):
        # mv -fT: a directory at the target fails instead of receiving
        # the temp file inside it.
        self.config.unlink()
        self.config.mkdir()
        result = self.run_script(_zip_bytes(self.entries()), dsn=self.DSN)
        self.assert_dsn_write_refused(result, self.config)

    def test_dsn_write_refuses_symlink_to_directory_at_target(self):
        # mv -fT alone would happily replace the symlink itself; the
        # script must refuse a symlink-to-directory target instead.
        elsewhere = self.base / "elsewhere"
        elsewhere.mkdir()
        self.config.unlink()
        self.config.symlink_to(elsewhere, target_is_directory=True)
        result = self.run_script(_zip_bytes(self.entries()), dsn=self.DSN)
        self.assert_dsn_write_refused(result, elsewhere)
        self.assertTrue(self.config.is_symlink())

    def test_concurrent_runs_into_one_project(self):
        # Large members keep the runs writing at the same time.
        entries = self.entries()
        for name in list(entries):
            if name.startswith(self.LIBRARY):
                entries[name] = os.urandom(1024) * 4096
        command, env = self.prepare_script(_zip_bytes(entries), dsn=self.DSN)
        runs = [subprocess.Popen(command, env=env, text=True,
                                 encoding="utf-8", stdout=subprocess.PIPE,
                                 stderr=subprocess.PIPE) for _ in range(8)]
        for run in runs:
            _out, err = run.communicate(timeout=120)
            self.assertEqual(run.returncode, 0, err)
        self.assertEqual(self.staged(), sorted([
            "addons/sentry/LICENSE.md",
            "addons/sentry/sentry.gdextension",
            self.LIBRARY + "crashpad_handler",
            self.LIBRARY + "libsentry.linux.debug.x86_64.so",
            self.LIBRARY + "libsentry.linux.release.x86_64.so",
            "diagnostics/Sentry-LICENSE.txt",
            "diagnostics/sentry.json"]))
        for name, data in entries.items():
            if name.startswith(self.LIBRARY):
                self.assertEqual((self.project / name).read_bytes(), data)
        self.assertEqual(json.loads(self.config.read_text(encoding="utf-8")),
                         {"dsn": self.DSN})
        self.assertEqual(stat.S_IMODE(self.config.stat().st_mode), 0o644)

    def assert_refused(self, result, message):
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(message, result.stderr)
        self.assertEqual(self.staged(), ["diagnostics/sentry.json"])
        self.assertEqual(self.config.read_text(encoding="utf-8"),
                         '{"dsn":"kept"}')

    def test_invalid_dsn_rejected(self):
        for dsn in ("sntrys_access_token", "http://public@host.invalid/1",
                    self.DSN + "\nextra"):
            result = self.run_script(_zip_bytes(self.entries()), dsn=dsn)
            self.assert_refused(result, "SENTRY_DSN")
            self.assertNotIn(dsn, result.stderr)

    def test_cached_archive_with_wrong_hash_rejected(self):
        self.assert_refused(
            self.run_script(_zip_bytes(self.entries()), pin_archive=False),
            "SHA-256")

    def test_traversal_and_symlink_entries_rejected(self):
        escaping = dict(self.entries(), **{"addons/../../escape": b"x"})
        self.assert_refused(self.run_script(_zip_bytes(escaping)), "cesta")
        buffer = io.BytesIO(_zip_bytes(self.entries()))
        with zipfile.ZipFile(buffer, "a") as bundle:
            link = zipfile.ZipInfo("addons/sentry/link")
            link.external_attr = (stat.S_IFLNK | 0o777) << 16
            bundle.writestr(link, "/etc/passwd")
        self.assert_refused(self.run_script(buffer.getvalue()), "odkaz")


@unittest.skipUnless(sys.platform.startswith("linux")
                     and shutil.which("bash"),
                     "tools/linux-launcher.sh runs on Linux with bash")
class LinuxLauncherTests(unittest.TestCase):
    """tools/linux-launcher.sh (packaged as Vlacky.sh) against a fake
    game binary that dumps its environment and argv as JSON (offline)."""

    def setUp(self):
        self._temp = tempfile.TemporaryDirectory()
        self.addCleanup(self._temp.cleanup)
        self.base = Path(self._temp.name)
        # A directory with spaces: quoting must survive everywhere.
        self.game = self.base / "game dir with spaces"
        self.game.mkdir(parents=True)
        launcher = self.game / "Vlacky.sh"
        shutil.copyfile(REPO_ROOT / "tools" / "linux-launcher.sh", launcher)
        launcher.chmod(0o755)
        fake = self.game / "Vlacky.x86_64"
        python = os.path.abspath(sys.executable)
        fake.write_text(
            "#!%s\n"
            "import json, os, sys\n"
            "sys.stdout.write(json.dumps(\n"
            "    {'env': dict(os.environ), 'argv': sys.argv[1:],\n"
            "     'cwd': os.getcwd()}))\n"
            % python, encoding="utf-8")
        fake.chmod(0o755)
        self.launcher = launcher

    def run_launcher(self, env, args=(), target=None, cwd=None):
        result = subprocess.run(
            [str(target or self.launcher), *args],
            capture_output=True, text=True, encoding="utf-8", timeout=30,
            env=env, cwd=cwd)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def base_env(self):
        return {
            "PATH": "/usr/bin:/bin",
            "HOME": "/home/tester",
            "DISPLAY": ":99",
            "XAUTHORITY": "/home/tester/.Xauthority",
            "WAYLAND_DISPLAY": "wayland-1",
            "XDG_RUNTIME_DIR": "/run/user/1000",
            "XDG_DATA_HOME": "/home/tester/.local/share",
            "LANG": "cs_CZ.UTF-8",
            "LIBGL_ALWAYS_SOFTWARE": "1",
            "LD_LIBRARY_PATH": "/opt/game-libs",
            "DBUS_SESSION_BUS_ADDRESS": "unix:path=/run/user/1000/bus",
            "PULSE_SERVER": "unix:/run/user/1000/pulse/native",
            "TZ": "Europe/Prague",
        }

    def test_allowlisted_forwarded_secrets_dropped(self):
        env = self.base_env()
        secrets = {
            "GH_TOKEN": "gh-secret-value",
            "USER": "tester",
            "LOGNAME": "tester",
            "SENTRY_DSN": "https://public@example.invalid/42",
            "MY_SECRET_TOKEN": "another-secret",
            "VLACKY_SECRET_CANARY": "do_not_leak",
            "SSH_AUTH_SOCK": "/run/ssh-agent",
            "SHELL": "/bin/bash",
            "PWD": "/tmp/secret-pwd",
            "OLDPWD": "/tmp/secret-oldpwd",
        }
        env.update(secrets)
        seen = self.run_launcher(env)["env"]
        for name, value in self.base_env().items():
            self.assertEqual(seen.get(name), value, name)
        for name in secrets:
            self.assertNotIn(name, seen)
        for value in secrets.values():
            self.assertNotIn(value, seen.values())
        # Allowlisted but unset in the caller: must not be created.
        # (LC_CTYPE is excluded: bash itself may default it.)
        for name in ("XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME",
                     "MESA_LOADER_DRIVER_OVERRIDE", "PIPEWIRE_REMOTE",
                     "TMPDIR", "LC_TIME"):
            self.assertNotIn(name, seen)

    def test_arguments_forwarded_verbatim(self):
        args = ["--display-driver", "x11", "--quit-after", "120",
                "arg with spaces", "--flag=value with spaces", ""]
        seen = self.run_launcher(self.base_env(), args)
        self.assertEqual(seen["argv"], args)

    def test_path_fallback_when_unset_or_empty(self):
        # Unset PATH: Bash invents a non-exported default of its own;
        # the launcher must still forward the documented fallback.
        env = self.base_env()
        del env["PATH"]
        env["GH_TOKEN"] = "gh-secret-value"
        seen = self.run_launcher(env)["env"]
        self.assertEqual(seen.get("PATH"), "/usr/local/bin:/usr/bin:/bin")
        self.assertNotIn("GH_TOKEN", seen)

        env = self.base_env()
        env["PATH"] = ""
        seen = self.run_launcher(env)["env"]
        self.assertEqual(seen.get("PATH"), "/usr/local/bin:/usr/bin:/bin")

    def make_game(self, directory):
        directory.mkdir(parents=True, exist_ok=True)
        launcher = directory / "Vlacky.sh"
        shutil.copyfile(REPO_ROOT / "tools" / "linux-launcher.sh", launcher)
        launcher.chmod(0o755)
        fake = directory / "Vlacky.x86_64"
        python = os.path.abspath(sys.executable)
        fake.write_text(
            "#!%s\n"
            "import json, os, sys\n"
            "sys.stdout.write(json.dumps(\n"
            "    {'env': dict(os.environ), 'argv': sys.argv[1:],\n"
            "     'cwd': os.getcwd()}))\n"
            % python, encoding="utf-8")
        fake.chmod(0o755)
        return launcher

    def test_bash_startup_hooks_ignored(self):
        # bash -p: BASH_ENV must not run and exported shell functions
        # must neither execute nor leak into the game environment.
        hook_marker = self.base / "bash-env-ran"
        func_marker = self.base / "func-ran"
        hook = self.base / "hook.sh"
        hook.write_text("touch '%s'\n" % hook_marker, encoding="utf-8")
        env = self.base_env()
        env["BASH_ENV"] = str(hook)
        env["BASH_FUNC_pwn%%"] = "() { touch '%s'; }" % func_marker
        env["GH_TOKEN"] = "gh-secret-value"
        seen = self.run_launcher(env, ["--flag"])["env"]
        self.assertFalse(hook_marker.exists())
        self.assertFalse(func_marker.exists())
        self.assertNotIn("BASH_ENV", seen)
        self.assertFalse([k for k in seen if k.startswith("BASH_FUNC")])
        self.assertNotIn("GH_TOKEN", seen)
        self.assertEqual(seen.get("VLACKY_CLEAN_ENV"), "1")

    def test_poisoned_caller_path_wrappers_ignored(self):
        # Fake env/readlink/dirname/basename ahead of /usr/bin in the
        # caller's PATH must never run; the launcher uses its trusted
        # system helpers and still forwards the caller's PATH verbatim.
        fakebin = self.base / "fakebin"
        fakebin.mkdir()
        marker = self.base / "wrapper-ran"
        for tool in ("env", "readlink", "dirname", "basename"):
            wrapper = fakebin / tool
            wrapper.write_text(
                "#!/bin/sh\ntouch '%s'\nexit 99\n" % marker,
                encoding="utf-8")
            wrapper.chmod(0o755)
        env = self.base_env()
        env["PATH"] = "%s:/usr/bin:/bin" % fakebin
        env["GH_TOKEN"] = "gh-secret-value"
        seen = self.run_launcher(env)["env"]
        self.assertFalse(marker.exists())
        self.assertEqual(seen.get("PATH"), env["PATH"])
        self.assertEqual(seen.get("HOME"), "/home/tester")
        self.assertNotIn("GH_TOKEN", seen)
        self.assertEqual(seen.get("VLACKY_CLEAN_ENV"), "1")

    def test_directory_with_equals_and_spaces(self):
        # GNU env mistakes a program path containing "=" for another
        # NAME=VALUE assignment; the launcher must still launch it, in
        # the caller's working directory and with no shell-added
        # variables (PWD/OLDPWD/SHLVL/_) in the game environment.
        launcher = self.make_game(self.base / "game=dir with spaces")
        caller_cwd = self.base / "caller cwd"
        caller_cwd.mkdir()
        seen = self.run_launcher(self.base_env(), ["a b", "--flag=x"],
                                 target=launcher, cwd=str(caller_cwd))
        self.assertEqual(seen["argv"], ["a b", "--flag=x"])
        self.assertEqual(seen["cwd"], str(caller_cwd))
        self.assertEqual(seen["env"].get("HOME"), "/home/tester")
        self.assertEqual(seen["env"].get("VLACKY_CLEAN_ENV"), "1")
        allowlist = {
            "HOME", "PATH", "TMPDIR", "DISPLAY", "XAUTHORITY",
            "WAYLAND_DISPLAY", "XDG_RUNTIME_DIR", "XDG_DATA_HOME",
            "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME",
            "XDG_SESSION_TYPE", "XDG_CURRENT_DESKTOP", "XDG_DATA_DIRS",
            "DBUS_SESSION_BUS_ADDRESS", "PULSE_SERVER",
            "PULSE_RUNTIME_PATH", "PIPEWIRE_RUNTIME_DIR", "PIPEWIRE_REMOTE",
            "ALSA_CONFIG_PATH", "LANG", "LANGUAGE", "LC_ALL", "LC_CTYPE",
            "LC_MESSAGES", "LC_NUMERIC", "LC_TIME", "TZ",
            "LIBGL_ALWAYS_SOFTWARE", "DRI_PRIME",
            "__GLX_VENDOR_LIBRARY_NAME", "__NV_PRIME_RENDER_OFFLOAD",
            "MESA_LOADER_DRIVER_OVERRIDE", "MESA_GL_VERSION_OVERRIDE",
            "GALLIUM_DRIVER", "LD_LIBRARY_PATH", "VLACKY_CLEAN_ENV"}
        self.assertLessEqual(set(seen["env"]), allowlist)

    def test_allowlist_parity_with_crash_reports(self):
        # The GDScript gate allowlist must match the launcher allowlist
        # exactly (plus VLACKY_CLEAN_ENV, which only the launcher sets
        # and the GDScript side adds through its CLEAN_ENV_VAR const).
        launcher_text = (REPO_ROOT / "tools" / "linux-launcher.sh") \
            .read_text(encoding="utf-8")
        block = re.search(r"allowlist=\((.*?)\)", launcher_text, re.S) \
            .group(1)
        stripped = "\n".join(line.split("#", 1)[0]
                             for line in block.splitlines())
        launcher_names = re.findall(r"[A-Za-z_][A-Za-z0-9_]*", stripped)
        self.assertEqual(len(launcher_names), len(set(launcher_names)))
        self.assertNotIn("VLACKY_CLEAN_ENV", launcher_names)

        reports = (REPO_ROOT / "scripts" / "diagnostics"
                   / "crash_reports.gd").read_text(encoding="utf-8")
        self.assertIn('const CLEAN_ENV_VAR := "VLACKY_CLEAN_ENV"', reports)
        gd_block = re.search(r"CLEAN_ENV_ALLOWLIST\s*:=\s*\[(.*?)\]",
                             reports, re.S).group(1)
        gd_names = re.findall(r'"([^"]+)"', gd_block)
        self.assertEqual(len(gd_names), len(set(gd_names)))
        self.assertIn("CLEAN_ENV_VAR", gd_block)
        self.assertNotIn("VLACKY_CLEAN_ENV", gd_names)
        self.assertEqual(set(launcher_names), set(gd_names))

    def test_invoked_via_symlink_from_other_directory(self):
        link_dir = self.base / "link dir"
        link_dir.mkdir()
        link = link_dir / "Vlacky-link.sh"
        link.symlink_to(self.launcher)
        env = self.base_env()
        env["DISPLAY"] = ":7"
        seen = self.run_launcher(env, ["--flag"], target=link,
                                 cwd=str(link_dir))
        self.assertEqual(seen["argv"], ["--flag"])
        self.assertEqual(seen["env"].get("DISPLAY"), ":7")
        self.assertEqual(seen["env"].get("HOME"), "/home/tester")


class _DoctorRunCmd:
    """Minimal run_cmd fake for vlacky.main doctor tests."""

    def __init__(self):
        self.calls = []

    def __call__(self, argv, timeout):
        argv = list(argv)
        self.calls.append(argv)
        args = argv[1:]
        if Path(argv[0]).name.startswith("git"):
            if args == ["--version"]:
                return 0, "git version 2.40.0\n", ""
            if "--show-toplevel" in args:
                return 0, argv[argv.index("-C") + 1] + "\n", ""
            if "rev-parse" in args:
                return 0, HEAD_SHA + "\n", ""
            if "status" in args:
                return 0, "", ""
        if "--version" in args:
            return 0, GODOT_VERSION_LINE + "\n", ""
        return 1, "", "unexpected argv: %r" % (argv,)


class CliWiringTests(FixtureTestCase):
    def test_build_templates_subcommands_parse(self):
        args = vlacky.build_parser().parse_args(
            ["build", "--platform", "android", "--variant", "walk-probe",
             "--walk-mode", "a7", "--signing", "unsigned"])
        # The combination itself is rejected later by validation, but the
        # parser must accept and expose the options.
        self.assertEqual(args.variant, "walk-probe")
        self.assertEqual(args.signing, "unsigned")
        args = vlacky.build_parser().parse_args(
            ["templates", "--platform", "android", "--archive", "x.tpz"])
        self.assertEqual(args.archive, "x.tpz")
        args = vlacky.build_parser().parse_args(
            ["doctor", "--android", "--jdk", "/j", "--sdk", "/s"])
        self.assertTrue(args.android)

    def test_main_templates_android(self):
        # Fix item 15: templates has no --root; main() must not crash
        # with AttributeError and must install through the CLI wiring.
        archive = self.base / "local.tpz"
        archive.write_bytes(self.fx.tpz_bytes)
        dest = android.templates_dir(self.fx.environ(), "win32", "4.7.2")
        shutil.rmtree(dest)
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            code = vlacky.main(
                ["templates", "--platform", "android",
                 "--archive", str(archive),
                 "--godot", str(self.fx.godot)],
                environ=self.fx.environ(), platform_name="win32",
                which=lambda c: None, user_reader=lambda: "",
                android_version_runner=self.fx.version_runner,
                android_fetcher=self.fx.fetcher)
        self.assertEqual(code, 0, err.getvalue())
        self.assertTrue((dest / "android_source.zip").is_file())

    def test_main_build_android(self):
        # Fix item 15: build through main() end to end (offline fakes).
        out_apk = self.base / "out" / "cli.apk"
        behavior = {"capture": str(self.fx.capture)}
        backend = FakeBackend(behavior)
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            code = vlacky.main(
                ["build", "--platform", "android",
                 "--root", str(self.fx.root),
                 "--output", str(out_apk),
                 "--godot", str(self.fx.godot),
                 "--jdk", str(self.fx.jdk), "--sdk", str(self.fx.sdk)],
                environ=self.fx.environ(), platform_name="win32",
                which=lambda c: None, user_reader=lambda: "",
                android_backend=backend,
                android_git_runner=self.fx.git(),
                android_version_runner=self.fx.version_runner,
                android_fetcher=self.fx.fetcher)
        self.assertEqual(code, 0, err.getvalue())
        self.assertTrue(out_apk.is_file())
        self.assertTrue(android.apk_build_record_path(out_apk).is_file())

    def test_main_doctor_android(self):
        # Fix item 15: doctor --android through main(); read-only and
        # never invokes adb.
        runner = _DoctorRunCmd()
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            code = vlacky.main(
                ["doctor", "--android", "--root", str(self.fx.root),
                 "--godot", str(self.fx.godot),
                 "--jdk", str(self.fx.jdk), "--sdk", str(self.fx.sdk)],
                environ=self.fx.environ(), platform_name="win32",
                which=lambda c: {"git": "git"}.get(c),
                run_cmd=runner, user_reader=lambda: "",
                version_info=(3, 12, 0))
        self.assertEqual(code, 0, err.getvalue() + out.getvalue())
        self.assertIn("android", out.getvalue().lower())
        self.assertFalse(any(Path(c[0]).name == "adb" or
                             c[0].endswith("adb.exe")
                             for c in runner.calls))


class RealSignerToolsTests(unittest.TestCase):
    """Real keytool + zipalign + apksigner with a throwaway keystore.

    Runs only when a JDK 17 and an Android SDK build-tools directory
    are discoverable (WSL/dev machines); skipped in plain CI. This is
    the test that proves the ``-storepass:env`` colon syntax and the
    ``env:`` password references against the real tools (fix D1-1).
    """

    def _toolchain(self):
        env = dict(os.environ)
        win = os.name == "nt"
        jdk = env.get("JAVA_HOME") or (
            "/usr/lib/jvm/java-17-openjdk-amd64" if not win else "")
        suffix = ".exe" if win else ""
        keytool = Path(jdk) / "bin" / ("keytool" + suffix) if jdk else None
        java = Path(jdk) / "bin" / ("java" + suffix) if jdk else None
        sdk = env.get("ANDROID_HOME") or env.get("ANDROID_SDK_ROOT") or (
            str(Path.home() / "Android" / "Sdk") if not win else "")
        build_tools = None
        zipalign = jar = None
        if sdk:
            root = Path(sdk) / "build-tools"
            if root.is_dir():
                candidates = sorted(p for p in root.iterdir() if p.is_dir())
                for cand in reversed(candidates):
                    z = cand / ("zipalign" + suffix)
                    j = cand / "lib" / "apksigner.jar"
                    if z.is_file() and j.is_file():
                        build_tools, zipalign, jar = cand, z, j
                        break
        if not (keytool and keytool.is_file() and java and java.is_file()
                and zipalign):
            return None
        return keytool, java, zipalign, jar

    def test_real_signing_round_trip(self):
        toolchain = self._toolchain()
        if toolchain is None:
            self.skipTest("real JDK 17 / SDK build-tools not available")
        keytool, java, zipalign, jar = toolchain
        password = "throwaway-test-password"
        env = runner.scrubbed_environ(os.environ)
        env["VLACKY_TEST_KS_PASS"] = password

        def run(argv):
            proc = subprocess.run(argv, stdout=subprocess.PIPE,
                                  stderr=subprocess.PIPE, timeout=180,
                                  env=env)
            self.assertEqual(
                proc.returncode, 0,
                "%s failed: %s" % (argv[0],
                                   proc.stderr.decode("utf-8",
                                                      errors="replace")))
            return proc.stdout.decode("utf-8", errors="replace")

        with tempfile.TemporaryDirectory(prefix="vlacky-real-sign-") as td:
            base = Path(td)
            keystore = base / "throwaway.keystore"
            run([str(keytool), "-genkeypair", "-keystore", str(keystore),
                 "-alias", "testkey", "-keyalg", "RSA", "-keysize", "2048",
                 "-validity", "10000", "-storepass:env",
                 "VLACKY_TEST_KS_PASS", "-keypass:env",
                 "VLACKY_TEST_KS_PASS", "-dname",
                 "CN=Test,O=Test,C=US"])
            unsigned = base / "unsigned.apk"
            with zipfile.ZipFile(unsigned, "w") as zf:
                zf.writestr("AndroidManifest.xml", b"manifest")
                zf.writestr("lib/arm64-v8a/libgodot.so", b"so")
            aligned = base / "aligned.apk"
            run([str(zipalign), "-f", "-p", "4", str(unsigned),
                 str(aligned)])
            run([str(zipalign), "-c", "-p", "4", str(aligned)])
            signed = base / "signed.apk"
            # The synthetic manifest is not binary XML, so apksigner
            # needs the min-sdk override (real Godot APKs carry a
            # binary manifest and need nothing).
            run([str(java), "-jar", str(jar), "sign", "--ks",
                 str(keystore), "--ks-key-alias", "testkey",
                 "--ks-pass", "env:VLACKY_TEST_KS_PASS", "--key-pass",
                 "env:VLACKY_TEST_KS_PASS", "--min-sdk-version", "24",
                 "--out", str(signed), str(aligned)])
            cert_file = base / "cert.der"
            run([str(keytool), "-exportcert", "-keystore", str(keystore),
                 "-alias", "testkey", "-storepass:env",
                 "VLACKY_TEST_KS_PASS", "-file", str(cert_file)])
            expected = hashlib.sha256(cert_file.read_bytes()).hexdigest()
            out = run([str(java), "-jar", str(jar), "verify",
                       "--min-sdk-version", "24",
                       "--print-certs", str(signed)])
            self.assertIn(expected, out.lower())
            with zipfile.ZipFile(signed) as zf:
                # Real apksigner names the signature file by alias
                # (META-INF/TESTKEY.SF), not CERT.SF.
                self.assertTrue(any(
                    n.startswith("META-INF/") and n.endswith(".SF")
                    for n in zf.namelist()))
            # The old literal-password form must fail with the real
            # keytool (the bug this test guards).
            proc = subprocess.run(
                [str(keytool), "-exportcert", "-keystore", str(keystore),
                 "-alias", "testkey", "-storepass",
                 "env:VLACKY_TEST_KS_PASS", "-file",
                 str(base / "cert2.der")],
                stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                timeout=180, env=env)
            self.assertNotEqual(proc.returncode, 0)


def _parse_changelog(text: str, unreleased: str) -> tuple[list[str], dict[str, str]]:
    """Headings in order and the stripped body of each version section.

    The unreleased heading is returned as "unreleased" in both languages.
    Sections are cut like Get-ChangelogSection in tools/android-common.ps1.
    """
    headings: list[str] = []
    sections: dict[str, str] = {}
    lines: list[str] = []
    name = ""
    for line in text.splitlines() + ["## [end]"]:
        match = re.match(r"## \[([^\]]+)\](.*)", line)
        if match is None:
            lines.append(line)
            continue
        if name:
            sections[name] = "\n".join(lines).strip()
        name, lines = match.group(1), []
        if name == unreleased:
            name = "unreleased"
        if line != "## [end]":
            headings.append(name + match.group(2).rstrip())
    return headings, sections


def changelog_parity_problems(czech: str, english: str) -> list[str]:
    """What keeps CHANGELOG.md and CHANGELOG.en.md from being one changelog."""
    problems: list[str] = []
    headings_cs, sections_cs = _parse_changelog(czech, "Nevydáno")
    headings_en, sections_en = _parse_changelog(english, "Unreleased")
    for label, headings in (("Czech", headings_cs), ("English", headings_en)):
        if headings[:1] != ["unreleased"]:
            problems.append(f"{label}: the unreleased section must come first")
        names = [heading.split(" ")[0] for heading in headings]
        if len(set(names)) != len(names):
            problems.append(f"{label}: a version is listed twice")
    if headings_cs != headings_en:
        for cs, en in itertools.zip_longest(headings_cs, headings_en):
            if cs != en:
                problems.append(f"first different heading: Czech {cs!r}, English {en!r}")
                break
    for version, section in sections_en.items():
        if version == "unreleased":
            continue
        summary = re.split(r"\n\s*\n", section)[0].strip()
        if not 1 <= len(summary) <= 140:
            problems.append(f"English {version}: summary has {len(summary)} characters (1-140)")
        if len(section) > 2000:
            problems.append(f"English {version}: section has {len(section)} characters (limit 2000)")
    bullets = [
        sum(line.startswith("- ") for line in sections.get("unreleased", "").splitlines())
        for sections in (sections_cs, sections_en)
    ]
    if bullets[0] != bullets[1]:
        problems.append(f"unreleased bullets: Czech {bullets[0]}, English {bullets[1]}")
    return problems


class ChangelogParityTests(unittest.TestCase):
    """CHANGELOG.md and CHANGELOG.en.md describe the same releases."""

    CZECH = (
        "# Novinky\n\n## [Nevydáno]\n\n- Jedna.\n- Dvě.\n\n"
        "## [0.2.0] – 2027-01-01\n\nShrnutí.\n\n- Bod.\n\n"
        "## [0.1.0] – 2026-12-01\n\nStarší.\n"
    )
    ENGLISH = (
        "# What's new\n\n## [Unreleased]\n\n- One.\n- Two.\n\n"
        "## [0.2.0] – 2027-01-01\n\nSummary.\n\n- Item.\n\n"
        "## [0.1.0] – 2026-12-01\n\nOlder.\n"
    )

    def test_repository_changelogs_match(self) -> None:
        english = REPO_ROOT / "CHANGELOG.en.md"
        self.assertTrue(english.is_file(), "CHANGELOG.en.md is missing")
        self.assertEqual([], changelog_parity_problems(
            (REPO_ROOT / "CHANGELOG.md").read_text(encoding="utf-8"),
            english.read_text(encoding="utf-8"),
        ))

    def test_matching_fixture_passes(self) -> None:
        self.assertEqual([], changelog_parity_problems(self.CZECH, self.ENGLISH))
        self.assertEqual([], changelog_parity_problems(
            self.CZECH, self.ENGLISH.replace("Summary.", "s" * 140)))
        self.assertEqual([], changelog_parity_problems(
            self.CZECH, self.ENGLISH.replace("- Item.", "- " + "i" * (2000 - 12))))

    def test_each_difference_is_reported(self) -> None:
        newest = "## [0.2.0] – 2027-01-01\n\nSummary.\n\n- Item.\n\n"
        oldest = "## [0.1.0] – 2026-12-01\n\nOlder.\n"
        for old, new, expected in (
            (newest, "", "first different heading"),
            ("2027-01-01", "2027-01-02", "first different heading"),
            (newest + oldest, oldest + "\n" + newest, "first different heading"),
            (oldest, oldest + "\n" + oldest, "listed twice"),
            ("[Unreleased]", "[Nevydáno]", "must come first"),
            ("- Two.\n", "", "unreleased bullets: Czech 2, English 1"),
            ("Summary.\n\n- Item.\n", "", "summary has 0"),
            ("Summary.", "s" * 141, "summary has 141"),
            ("- Item.", "- " + "i" * (2001 - 12), "section has 2001"),
        ):
            with self.subTest(expected=expected, new=new[:20]):
                self.assertIn(old, self.ENGLISH)
                problems = changelog_parity_problems(self.CZECH, self.ENGLISH.replace(old, new))
                self.assertTrue(any(expected in problem for problem in problems), problems)


if __name__ == "__main__":
    unittest.main(verbosity=2)
