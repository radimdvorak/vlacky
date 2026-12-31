#!/usr/bin/env python3
"""Offline tests for the shared Python test runner (tools/vlacky_runner.py).

No real Godot, git repository or PowerShell is needed: suites and the
Windows supervisor are replaced by small python fakes, git by a canned
runner, and every fixture lives in a temporary directory. Run from the
repository root:

    python tools/test_vlacky_runner.py
"""
from __future__ import annotations

import contextlib
import hashlib
import io
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import vlacky  # noqa: E402
import vlacky_runner as runner  # noqa: E402

HEAD_SHA = "009e5d91d0259e3f01f6f67ce614d00356093237"
REPO_ROOT = Path(__file__).resolve().parent.parent

_FAKE_SUITE_CODE = """
import json, os, sys, time
behavior = json.loads(os.environ.get("FAKE_BEHAVIOR", "{}"))
time.sleep(float(behavior.get("sleep", 0)))
for line, location in behavior.get("errors", []):
    print(line, flush=True)
    if location:
        print("    at: " + location, flush=True)
if behavior.get("stderr"):
    print(behavior["stderr"], file=sys.stderr, flush=True)
name = os.environ.get("FAKE_SUITE_NAME", "suite")
if behavior.get("summary", True):
    print("%s_test.gd: %d checks, %d failures" % (
        name, behavior.get("checks", 1), behavior.get("failures", 0)), flush=True)
sys.stdout.flush()
sys.stderr.flush()
raise SystemExit(int(behavior.get("exit_code", 0)))
"""

_FAKE_IMPORT_CODE = """
import json, os, sys, time
behavior = json.loads(os.environ.get("FAKE_IMPORT", "{}"))
for line in behavior.get("lines", []):
    print(line, flush=True)
if behavior.get("stderr"):
    print(behavior["stderr"], file=sys.stderr, flush=True)
time.sleep(float(behavior.get("sleep", 0)))
raise SystemExit(int(behavior.get("exit_code", 0)))
"""

IMPORT_DONE_LINES = [
    "[  0% ] first_scan_filesystem | Started (scan)",
    "[ DONE ] first_scan_filesystem",
    "[ 50% ] reimport | Started (reimport)",
    "[ DONE ] reimport",
    "[100% ] loading_editor_layout | Started (layout)",
    "[ DONE ] loading_editor_layout",
]


class FakeGitRunner:
    def __init__(self, status_text="", diff_bytes=b"", status_sequence=None,
                 head=HEAD_SHA, head_result=None, status_result=None,
                 z_status_bytes=b"", fail_z_status=False):
        self.status_text = status_text
        self.diff_bytes = diff_bytes
        self.status_sequence = list(status_sequence or [])
        self.head = head
        self.head_result = head_result
        self.status_result = status_result
        self.z_status_bytes = z_status_bytes
        self.fail_z_status = fail_z_status
        self.calls = []

    def __call__(self, args):
        args = list(args)
        self.calls.append(args)
        if "-z" in args:
            if self.fail_z_status:
                return runner.GitResult(False, b"", "status failed", 1,
                                        "git-failed")
            return runner.GitResult(True, self.z_status_bytes)
        if args == ["rev-parse", "HEAD"]:
            if self.head_result is not None:
                return self.head_result
            return runner.GitResult(True, (self.head + "\n").encode())
        if "status" in args:
            if self.status_result is not None:
                return self.status_result
            text = (self.status_sequence.pop(0) if self.status_sequence
                    else self.status_text)
            return runner.GitResult(True, text.encode("utf-8"))
        if "diff" in args:
            return runner.GitResult(True, self.diff_bytes)
        return runner.GitResult(False, b"", "unexpected", 1, "git-failed")


class FakeBackend:
    """Real subprocesses running python fakes; no Godot, no supervisor."""

    def __init__(self, behaviors=None, cleanup_ok=True, terminate_ok=True,
                 on_launch=None, import_behavior=None, import_hook=None,
                 forced_names=(), unreadable_logs=(),
                 interrupt_on_launch=None, interrupt_on_import=False,
                 import_allowance=0):
        self.import_startup_allowance = import_allowance
        self.behaviors = behaviors or {}
        self.cleanup_ok = cleanup_ok
        self.terminate_ok = terminate_ok
        self.on_launch = on_launch
        self.import_behavior = import_behavior or {"lines": IMPORT_DONE_LINES}
        self.import_hook = import_hook
        self.forced_names = set(forced_names)
        self.unreadable_logs = set(unreadable_logs)
        self.interrupt_on_launch = interrupt_on_launch
        self.interrupt_on_import = interrupt_on_import
        self.launches = []
        self.import_launches = 0
        self.terminated = False

    def _spawn(self, code, env, out_path, err_path, label=None):
        out_file = open(out_path, "wb")
        err_file = open(err_path, "wb")
        proc = subprocess.Popen([sys.executable, "-c", code], env=env,
                                stdout=out_file, stderr=err_file)
        handle = runner.ExecHandle(kind="fake", popen=proc, pid=proc.pid,
                                   out_path=out_path, err_path=err_path,
                                   files=[out_file, err_file])
        handle.fake_name = label
        return handle

    def launch_suite(self, godot, root, log_dir, name, smoke, env, timeout):
        self.launches.append({"name": name, "smoke": smoke,
                              "timeout": timeout, "env": dict(env)})
        if self.on_launch is not None:
            self.on_launch(name, root, env)
        if self.interrupt_on_launch == name:
            self._deliver_interrupt()
        behavior = dict(self.behaviors.get(name, {}))
        child_env = dict(env)
        child_env["FAKE_BEHAVIOR"] = json.dumps(behavior)
        child_env["FAKE_SUITE_NAME"] = name
        return self._spawn(_FAKE_SUITE_CODE, child_env,
                           log_dir / (name + ".out"), log_dir / (name + ".err"),
                           label=name)

    def launch_import(self, godot, root, log_dir, env, timeout):
        self.import_launches += 1
        if self.import_hook is not None:
            self.import_hook(root)
        if self.interrupt_on_import:
            self._deliver_interrupt()
        child_env = dict(env)
        child_env["FAKE_IMPORT"] = json.dumps(self.import_behavior)
        handle = self._spawn(_FAKE_IMPORT_CODE, child_env,
                             log_dir / "import.out", log_dir / "import.err",
                             label="import")
        handle.import_mode = True
        return handle

    @staticmethod
    def _deliver_interrupt():
        # Real signal delivery on POSIX. On Windows os.kill(SIGINT) to
        # self kills the process even with a Python handler installed
        # (console Ctrl+C is the real delivery path there), so invoke
        # the installed handler directly to simulate delivery.
        if os.name == "posix":
            os.kill(os.getpid(), signal.SIGINT)
        else:
            runner._signal_handler(signal.SIGINT, None)

    def was_forced(self, handle):
        return getattr(handle, "fake_name", None) in self.forced_names

    def poll(self, handle):
        return handle.popen.poll() is not None

    def wait_exit(self, handle, timeout):
        try:
            handle.popen.wait(timeout=max(timeout, 0.0))
            return True
        except subprocess.TimeoutExpired:
            return False

    def exit_code(self, handle):
        return handle.popen.returncode

    def update_tracking(self, handle, final=False):
        return True

    def terminate(self, handle, grace=2.0, verify=5.0):
        self.terminated = True
        if not self.terminate_ok:
            return False
        try:
            handle.popen.kill()
        except OSError:
            pass
        self.wait_exit(handle, verify)
        return True

    def cleanup_after_exit(self, handle):
        return self.cleanup_ok and self.poll(handle)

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
        if handle.popen.poll() is None:  # hygiene for failed-stop fakes
            handle.popen.kill()
            handle.popen.wait()
        if getattr(handle, "fake_name", None) in self.unreadable_logs:
            try:
                handle.err_path.unlink()
            except OSError:
                pass

    def import_result(self, handle):
        return None


def make_project(root: Path, *, dev_enabled: bool = True) -> Path:
    root.mkdir(parents=True, exist_ok=True)
    (root / "project.godot").write_text(
        "config_version=5\n\n[application]\n\n"
        "config/name=\"Vl\u00e1\u010dky\"\n"
        "config/use_custom_user_dir=false\n"
        "config/custom_user_dir_name=\"Vl\u00e1\u010dky\"\n"
        + ("config/use_custom_user_dir.editor=true\n"
           "config/custom_user_dir_name.editor=\"Vl\u00e1\u010dky-dev\"\n"
           if dev_enabled else "")
        + "config/features=PackedStringArray(\"4.7\", \"GL Compatibility\")\n",
        encoding="utf-8")
    (root / "main.tscn").write_text("[gd_scene format=3]\n", encoding="utf-8")
    tests = root / "tests"
    tests.mkdir()
    for name in ("zoom", "loading", "advanced_play", "world_store"):
        (tests / ("%s_test.gd" % name)).write_text("extends RefCounted\n",
                                                   encoding="utf-8")
        (tests / ("%s_test.gd.uid" % name)).write_text("uid://fake\n",
                                                       encoding="utf-8")
    (root / "pic.png").write_bytes(b"\x89PNG")
    (root / "pic.png.import").write_text(
        "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n"
        "[deps]\n\nsource_file=\"res://pic.png\"\n\n[params]\n\n"
        "dest_files=[\"res://.godot/imported/pic.png-abc.ctex\"]\n",
        encoding="utf-8")
    cache = root / ".godot" / "imported"
    cache.mkdir(parents=True)
    (cache / "pic.png-abc.ctex").write_bytes(b"cache")
    return root


class RunnerFixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="vlacky-runner-test-")
        self.addCleanup(self._tmp.cleanup)
        self.base = Path(self._tmp.name)
        self.root = make_project(self.base / "repo")
        self.appdata = self.base / "appdata"
        real = self.appdata / "Godot" / "app_userdata" / "Vl\u00e1\u010dky"
        real.mkdir(parents=True)
        (real / "world.json").write_text('{"real": true}', encoding="utf-8")
        dev = self.appdata / "Vl\u00e1\u010dky-dev"
        dev.mkdir(parents=True)
        (dev / "world.json").write_text('{"dev": true}', encoding="utf-8")
        self.godot = self.base / "Godot_console.exe"
        self.godot.write_bytes(b"fake-godot")
        self.logs_parent = self.base / "logs"
        self.logs_parent.mkdir()

    def environ(self, **extra):
        env = {"PATH": "", "APPDATA": str(self.appdata),
               "GODOT_CONSOLE": str(self.godot)}
        env.update(extra)
        return env

    def run_runner(self, *, behaviors=None, backend=None, git=None,
                   environ=None, suites=("zoom",), profile="Quick", jobs=1,
                   timeout_seconds=0, scanner=None, platform_name="win32"):
        backend = backend or FakeBackend(behaviors=behaviors)
        git = git or FakeGitRunner()
        out = io.StringIO()
        err = io.StringIO()
        scanner = scanner or (lambda root, pid: runner.ConflictScan(True, "", []))
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = runner.run_tests(
                self.root, profile=profile,
                suites=list(suites) if suites is not None else None,
                jobs=jobs, timeout_seconds=timeout_seconds,
                environ=environ or self.environ(), platform_name=platform_name,
                which=lambda cmd: "git" if cmd == "git" else None,
                user_reader=lambda: "", backend=backend, git_runner=git,
                conflict_scanner=scanner,
                godot_version_func=lambda godot: "4.7.2.stable.official.test",
                log_dir_parent=self.logs_parent)
        report = None
        reports = sorted(self.logs_parent.glob("vlacky-tests-*/results.json"))
        if reports:
            report = json.loads(reports[-1].read_text(encoding="utf-8"))
        return code, out.getvalue(), err.getvalue(), backend, report


class ParityTests(unittest.TestCase):
    """run.ps1 stays the source of truth until parity is proven."""

    @classmethod
    def setUpClass(cls):
        cls.run_ps1 = (REPO_ROOT / "tests" / "run.ps1").read_text(
            encoding="utf-8", errors="replace")

    def test_profiles_match_run_ps1(self):
        for name, expected in runner.PROFILES.items():
            match = re.search(r"(?m)^\s*%s\s*=\s*@\(([^)]*)\)" % re.escape(name),
                              self.run_ps1)
            self.assertIsNotNone(match, name)
            parsed = re.findall(r"'([^']+)'", match.group(1))
            self.assertEqual(parsed, expected, name)

    def test_suite_timeouts_match_run_ps1(self):
        block = re.search(r"\$suiteTimeouts\s*=\s*@\{(.*?)\n\}", self.run_ps1,
                          re.DOTALL)
        self.assertIsNotNone(block)
        parsed = {}
        for key, value in re.findall(r"'?([\w:]+)'?\s*=\s*(\d+)", block.group(1)):
            parsed[key] = int(value)
        self.assertEqual(parsed, runner.SUITE_TIMEOUTS)

    def test_default_timeout_matches_run_ps1(self):
        match = re.search(r"(?m)^\$defaultTimeout\s*=\s*(\d+)", self.run_ps1)
        self.assertIsNotNone(match)
        self.assertEqual(int(match.group(1)), runner.DEFAULT_SUITE_TIMEOUT)

    def test_known_suites_match_run_ps1_validate_set(self):
        match = re.search(
            r"\[ValidateSet\(([^)]*)\)\]\s*\n\s*\[string\[\]\]\$Suite",
            self.run_ps1)
        self.assertIsNotNone(match)
        parsed = re.findall(r"'([^']+)'", match.group(1))
        self.assertEqual(parsed, list(runner.KNOWN_SUITES))

    def test_get_suite_timeout(self):
        self.assertEqual(runner.get_suite_timeout("zoom", False), 30)
        self.assertEqual(runner.get_suite_timeout("advanced_play", True), 30)
        self.assertEqual(runner.get_suite_timeout("advanced_play", False), 150)
        self.assertEqual(runner.get_suite_timeout("building", False), 150)
        self.assertEqual(runner.get_suite_timeout("zoom", False, 7), 7)
        self.assertEqual(runner.get_suite_timeout("zoom", False, 0), 30)

    def test_get_suite_timeout_scaled(self):
        self.assertEqual(runner.get_suite_timeout("zoom", False, 0, 2.0), 60)
        self.assertEqual(
            runner.get_suite_timeout("advanced_play", False, 0, 2.5), 375)
        self.assertEqual(
            runner.get_suite_timeout("advanced_play", True, 0, 2.0), 60)
        self.assertEqual(runner.get_suite_timeout("view_cache", False, 0, 4), 360)
        # An explicit override stays absolute at any scale.
        self.assertEqual(runner.get_suite_timeout("zoom", False, 7, 4.0), 7)
        # Scale 1 is exactly the PowerShell table.
        for name in runner.KNOWN_SUITES:
            self.assertEqual(
                runner.get_suite_timeout(name, False, 0, 1.0),
                runner.SUITE_TIMEOUTS.get(name, runner.DEFAULT_SUITE_TIMEOUT))

    def test_get_suite_timeout_rejects_bad_scale(self):
        for scale in (0.5, 0, 10.5, float("nan"), float("inf"), "bogus", True):
            with self.subTest(scale=scale):
                with self.assertRaises(ValueError):
                    runner.get_suite_timeout("zoom", False, 0, scale)

    def test_default_godot_version_timeout_param(self):
        seen = {}

        def fake_run(argv, **kwargs):
            seen["timeout"] = kwargs.get("timeout")
            return subprocess.CompletedProcess(
                argv, 0, stdout=b"4.7.2.stable.official.test\n",
                stderr=b"")

        with mock.patch.object(runner.subprocess, "run", fake_run):
            self.assertEqual(
                runner.default_godot_version("godot", timeout=60),
                "4.7.2.stable.official.test")
        self.assertEqual(seen["timeout"], 60)
        with mock.patch.object(runner.subprocess, "run", fake_run):
            runner.default_godot_version("godot")
        self.assertEqual(seen["timeout"], 15)

    def test_scaled_import_timeout(self):
        self.assertEqual(runner.scaled_import_timeout(1.0), 90)
        self.assertEqual(runner.scaled_import_timeout(4.0), 360)
        self.assertEqual(runner.scaled_import_timeout(2.5), 225)

    def test_profile_list_format(self):
        text = runner.format_profile_list()
        self.assertIn("Quick: world_store, advanced_play, continuous_erasing, "
                      "building, world_input (advanced_play: smoke)\n", text)
        self.assertIn("Saving: world_store\n", text)


class ScanTests(RunnerFixture):
    def test_clean_project(self):
        scan = runner.scan_project(self.root)
        self.assertEqual(scan.missing_metadata, [])
        self.assertEqual(scan.bom_files, [])
        self.assertEqual([p.name for p in scan.import_files], ["pic.png.import"])

    def test_missing_uid_and_import_metadata(self):
        (self.root / "tests" / "zoom_test.gd.uid").unlink()
        (self.root / "pic.png.import").unlink()
        scan = runner.scan_project(self.root)
        self.assertEqual(scan.missing_metadata,
                         ["pic.png.import", "tests/zoom_test.gd.uid"])

    def test_uppercase_asset_extension_needs_import(self):
        (self.root / "PHOTO.PNG").write_bytes(b"x")
        scan = runner.scan_project(self.root)
        self.assertIn("PHOTO.PNG.import", scan.missing_metadata)

    def test_bom_files_detected(self):
        (self.root / "tests" / "bad.gd").write_bytes(
            b"\xef\xbb\xbfextends RefCounted\n")
        (self.root / "tests" / "bad.gd.uid").write_text("uid://x\n",
                                                        encoding="utf-8")
        (self.root / "notes.md").write_bytes(b"\xef\xbb\xbf# hi\n")
        scan = runner.scan_project(self.root)
        self.assertEqual(scan.bom_files, ["notes.md", "tests/bad.gd"])

    def test_gdignore_and_dot_dirs_are_skipped(self):
        ignored = self.root / "ignored"
        ignored.mkdir()
        (ignored / ".gdignore").write_text("", encoding="utf-8")
        (ignored / "bad.gd").write_bytes(b"\xef\xbb\xbfextends RefCounted\n")
        hidden = self.root / ".hidden"
        hidden.mkdir()
        (hidden / "bad.gd").write_text("extends RefCounted\n", encoding="utf-8")
        scan = runner.scan_project(self.root)
        self.assertEqual(scan.missing_metadata, [])
        self.assertEqual(scan.bom_files, [])


class ImportCacheTests(RunnerFixture):
    def test_complete_cache_has_no_missing(self):
        paths = runner.scan_project(self.root).import_files
        self.assertEqual(runner.get_missing_import_cache(paths, self.root), [])
        self.assertFalse(runner.import_required(self.root, paths))

    def test_missing_dest_and_missing_imported_dir(self):
        (self.root / ".godot" / "imported" / "pic.png-abc.ctex").unlink()
        paths = runner.scan_project(self.root).import_files
        self.assertEqual(runner.get_missing_import_cache(paths, self.root),
                         [".godot/imported/pic.png-abc.ctex"])
        self.assertTrue(runner.import_required(self.root, paths))
        (self.root / ".godot" / "imported").rmdir()
        self.assertTrue(runner.import_required(self.root, paths))

    def test_multiline_dest_files_and_keep_importer(self):
        multi = self.root / "multi.png"
        multi.write_bytes(b"x")
        (self.root / "multi.png.import").write_text(
            "importer=\"texture\"\ndest_files=[\n"
            "\"res://.godot/imported/a.ctex\",\n"
            "\"res://.godot/imported/b.ctex\"\n]\n", encoding="utf-8")
        keep = self.root / "kept.bin"
        keep.write_bytes(b"x")
        (self.root / "kept.bin.import").write_text(
            "importer=\"keep\"\ntype=\"File\"\n", encoding="utf-8")
        paths = runner.scan_project(self.root).import_files
        self.assertEqual(runner.get_missing_import_cache(paths, self.root),
                         [".godot/imported/a.ctex", ".godot/imported/b.ctex"])
        keep.unlink()
        missing = runner.get_missing_import_cache(paths, self.root)
        self.assertIn("kept.bin.import (missing kept source)", missing)

    def test_no_dest_files_reported(self):
        (self.root / "pic.png.import").write_text("importer=\"texture\"\n",
                                                  encoding="utf-8")
        paths = runner.scan_project(self.root).import_files
        self.assertEqual(runner.get_missing_import_cache(paths, self.root),
                         ["pic.png.import (no readable dest_files)"])

    def test_fingerprint_stable_then_changes(self):
        paths = runner.scan_project(self.root).import_files
        first = runner.get_import_cache_fingerprint(paths, self.root)
        self.assertEqual(first,
                         runner.get_import_cache_fingerprint(paths, self.root))
        dest = self.root / ".godot" / "imported" / "pic.png-abc.ctex"
        dest.write_bytes(b"cache-but-longer")
        self.assertNotEqual(
            first, runner.get_import_cache_fingerprint(paths, self.root))


class PhaseAndDecisionTests(unittest.TestCase):
    COMPLETE = "\n".join(IMPORT_DONE_LINES) + "\n"

    def test_phase_complete(self):
        phase = runner.get_import_phase_state(self.COMPLETE)
        self.assertTrue(phase.complete)
        self.assertTrue(phase.layout_done)
        self.assertTrue(phase.reimport_done)
        self.assertEqual(phase.unfinished, [])

    def test_phase_unfinished_and_repeated_phase(self):
        text = ("[  0% ] reimport | Started one\n[ DONE ] reimport\n"
                "[ 50% ] reimport | Started again\n")
        phase = runner.get_import_phase_state(text)
        self.assertFalse(phase.complete)
        self.assertEqual(phase.unfinished, ["reimport"])
        self.assertFalse(phase.layout_done)

    def test_decision_precedence(self):
        cases = [
            (dict(output="ERROR: boom\n", missing=["x"], tree=False,
                  stable=False, exit_code=3, timed_out=False), "import-errors"),
            (dict(output=self.COMPLETE, missing=["x"], tree=False,
                  stable=False, exit_code=3, timed_out=False), "missing-cache"),
            (dict(output=self.COMPLETE, missing=[], tree=False,
                  stable=False, exit_code=3, timed_out=False),
             "process-tree-alive"),
            (dict(output="", missing=[], tree=True, stable=False,
                  exit_code=3, timed_out=False), "unstable-cache"),
            (dict(output="", missing=[], tree=True, stable=True,
                  exit_code=3, timed_out=False), "incomplete-output"),
            (dict(output=self.COMPLETE, missing=[], tree=True, stable=True,
                  exit_code=3, timed_out=False), "exit-code"),
            (dict(output=self.COMPLETE, missing=[], tree=True, stable=True,
                  exit_code=3, timed_out=True), "recovered-shutdown-hang"),
            (dict(output=self.COMPLETE, missing=[], tree=True, stable=True,
                  exit_code=0, timed_out=False), "completed"),
            (dict(output=self.COMPLETE, missing=[], tree=True, stable=True,
                  exit_code=None, timed_out=False), "exit-code"),
        ]
        for kwargs, reason in cases:
            with self.subTest(reason=reason):
                result = runner.decide_import(
                    kwargs["exit_code"], kwargs["timed_out"], kwargs["output"],
                    kwargs["missing"], kwargs["stable"], kwargs["tree"])
                self.assertEqual(result.reason, reason)
                self.assertEqual(result.accepted,
                                 reason in ("completed",
                                            "recovered-shutdown-hang"))

    def test_error_lines_filter_root_cert_and_strip_ansi(self):
        text = ("\x1b[31mERROR: broken\x1b[0m\n"
                "  SCRIPT ERROR: bad script\n"
                "ERROR: Failed to read the root certificate store.\n"
                "regular output\n")
        self.assertEqual(runner.get_engine_error_lines(text),
                         ["ERROR: broken", "  SCRIPT ERROR: bad script"])


class ProvenanceTests(RunnerFixture):
    def test_clean_tree_verified(self):
        prov = runner.get_source_provenance(self.root, FakeGitRunner())
        self.assertEqual(prov.status, "verified")
        self.assertEqual(prov.commit, HEAD_SHA)
        self.assertFalse(prov.dirty)
        self.assertIsNone(prov.diff_hash)
        self.assertIsNone(prov.reason)

    def test_git_unavailable(self):
        git = runner.make_default_git_runner(
            self.root, lambda cmd: None)
        prov = runner.get_source_provenance(self.root, git)
        self.assertEqual(prov.status, "unverified")
        self.assertEqual(prov.reason,
                         "git unavailable: git executable not found on PATH")
        self.assertIsNone(prov.commit)

    def test_head_failure_reason(self):
        git = FakeGitRunner(head_result=runner.GitResult(
            False, b"", "fatal: ambiguous", 128, "git-failed"))
        prov = runner.get_source_provenance(self.root, git)
        self.assertEqual(
            prov.reason,
            "commit unavailable (git rev-parse HEAD failed, exit 128): "
            "fatal: ambiguous")

    def test_status_failure_reason_keeps_commit(self):
        git = FakeGitRunner(status_result=runner.GitResult(
            False, b"", "index locked", 1, "git-failed"))
        prov = runner.get_source_provenance(self.root, git)
        self.assertEqual(prov.commit, HEAD_SHA)
        self.assertEqual(
            prov.reason,
            "worktree status unavailable (git status failed, exit 1): "
            "index locked")

    def test_dirty_diff_hash_wire_format(self):
        (self.root / "notes.txt").write_bytes(b"hello\n")
        status = " M tests/zoom_test.gd\n?? notes.txt\n"
        diff = b"diff --git a/x b/x\n"
        git = FakeGitRunner(status_text=status, diff_bytes=diff)
        prov = runner.get_source_provenance(self.root, git)
        expected = hashlib.sha256(
            b" M tests/zoom_test.gd\n?? notes.txt\n"
            b"--- diff --binary HEAD ---\n" + diff
            + b"\n--- untracked ---\nnotes.txt\x00hello\n\x00"
        ).hexdigest()[:12]
        self.assertEqual(prov.status, "verified")
        self.assertTrue(prov.dirty)
        self.assertEqual(prov.diff_hash, expected)

    def test_untracked_missing_file_fails_hash(self):
        git = FakeGitRunner(status_text="?? gone.txt\n", diff_bytes=b"")
        prov = runner.get_source_provenance(self.root, git)
        self.assertEqual(prov.status, "unverified")
        self.assertIn("untracked file 'gone.txt' is missing", prov.reason)

    def test_compare_and_after_run(self):
        start = runner.Provenance(commit=HEAD_SHA, dirty=False, status="verified")
        same = runner.Provenance(commit=HEAD_SHA, dirty=False, status="verified")
        self.assertEqual(runner.compare_source_provenance(start, same), (True, None))
        changed = runner.Provenance(commit=HEAD_SHA, dirty=True,
                                    diff_hash="abc123def456", status="verified")
        same_flag, reason = runner.compare_source_provenance(start, changed)
        self.assertFalse(same_flag)
        self.assertEqual(
            reason,
            "tree changed during run: HEAD %s dirty False diffhash none -> "
            "HEAD %s dirty True diffhash abc123def456" % (HEAD_SHA, HEAD_SHA))
        unverified = runner.Provenance(status="unverified", reason="no git")
        flag, reason2 = runner.compare_source_provenance(unverified, same)
        self.assertFalse(flag)
        self.assertEqual(reason2, "start provenance unverified: no git")


class WorldPathTests(RunnerFixture):
    def test_windows_paths(self):
        real = runner.real_user_world_path(self.root, self.environ(), "win32")
        dev = runner.dev_user_world_path(self.root, self.environ(), "win32")
        self.assertEqual(real, self.appdata / "Godot" / "app_userdata"
                         / "Vl\u00e1\u010dky" / "world.json")
        self.assertEqual(dev, self.appdata / "Vl\u00e1\u010dky-dev" / "world.json")

    def test_linux_paths_with_xdg(self):
        env = {"XDG_DATA_HOME": str(self.base / "xdg-data"),
               "HOME": str(self.base / "home")}
        real = runner.real_user_world_path(self.root, env, "linux")
        dev = runner.dev_user_world_path(self.root, env, "linux")
        self.assertEqual(real, self.base / "xdg-data" / "godot" / "app_userdata"
                         / "Vl\u00e1\u010dky" / "world.json")
        self.assertEqual(dev, self.base / "xdg-data"
                         / "Vl\u00e1\u010dky-dev" / "world.json")

    def test_linux_default_and_relative_xdg_fallback(self):
        env = {"HOME": str(self.base / "home")}
        dev = runner.dev_user_world_path(self.root, env, "linux")
        self.assertEqual(dev, self.base / "home" / ".local" / "share"
                         / "Vl\u00e1\u010dky-dev" / "world.json")
        env["XDG_DATA_HOME"] = "relative/path"
        dev2 = runner.dev_user_world_path(self.root, env, "linux")
        self.assertEqual(dev2, dev)

    def test_dev_disabled_and_missing_appdata(self):
        root2 = make_project(self.base / "repo2", dev_enabled=False)
        self.assertIsNone(runner.dev_user_world_path(root2, self.environ(),
                                                     "win32"))
        self.assertIsNone(runner.real_user_world_path(
            self.root, {"PATH": ""}, "win32"))
        self.assertIsNone(runner.dev_user_world_path(
            self.root, {"PATH": ""}, "darwin"))

    def test_compare_states(self):
        dev = self.appdata / "Vl\u00e1\u010dky-dev" / "world.json"
        before = runner.get_world_state(dev)
        changed, _detail = runner.compare_world_state(before, before)
        self.assertFalse(changed)
        dev.write_text('{"dev": false}', encoding="utf-8")
        after = runner.get_world_state(dev)
        changed, detail = runner.compare_world_state(before, after)
        self.assertTrue(changed)
        self.assertIn("content changed", detail)
        missing = runner.get_world_state(self.base / "nope.json")
        changed, detail = runner.compare_world_state(missing, before)
        self.assertTrue(changed)
        self.assertIn("existence changed", detail)
        changed, detail = runner.compare_world_state(None, before)
        self.assertTrue(changed)
        self.assertIn("snapshot unavailable", detail)


class ConflictMatcherTests(RunnerFixture):
    def processes(self):
        root_text = str(self.root)
        return [
            runner.ProcInfo(100, 50, "python.exe",
                            "python tools\\vlacky.py test --root " + root_text),
            runner.ProcInfo(50, 1, "Godot_console.exe",
                            "Godot_console.exe --path " + root_text),
            runner.ProcInfo(200, 999, "Godot_console.exe",
                            "Godot_console.exe --headless --path " + root_text),
            runner.ProcInfo(201, 999, "powershell.exe",
                            "powershell -File " + root_text + "/tests/run.ps1"),
            runner.ProcInfo(202, 999, "python.exe",
                            "python " + root_text + "/tools/vlacky.py test"),
            runner.ProcInfo(203, 999, "notepad.exe",
                            "notepad " + root_text + "/notes.txt"),
            runner.ProcInfo(204, 999, "Godot_console.exe",
                            "Godot_console.exe --path C:\\other\\repo"),
        ]

    def test_conflicts_and_exclusions(self):
        conflicts = runner.find_project_process_conflicts(
            self.root, self.processes(), current_pid=100)
        self.assertEqual([c.pid for c in conflicts], [200, 201, 202])

    def test_no_processes_no_conflicts(self):
        self.assertEqual(
            runner.find_project_process_conflicts(self.root, [], 100), [])

    def test_relative_invocations_resolved_against_cwd(self):
        root_text = str(self.root)
        processes = [
            runner.ProcInfo(300, 999, "python3",
                            "python3 tools/vlacky.py test --jobs 2",
                            cwd=root_text),
            runner.ProcInfo(301, 999, "godot",
                            "godot --headless --path . "
                            "--script res://tests/zoom_test.gd",
                            cwd=root_text),
            runner.ProcInfo(302, 999, "python3",
                            "python3 tools/vlacky.py test",
                            cwd=str(self.base / "elsewhere")),
            runner.ProcInfo(303, 999, "python3",
                            "python3 ../tools/vlacky.py test",
                            cwd=str(self.root / "tests")),
        ]
        conflicts = runner.find_project_process_conflicts(
            self.root, processes, current_pid=100)
        self.assertEqual([c.pid for c in conflicts], [300, 301, 303])


class GitStatusZTests(unittest.TestCase):
    def test_nul_records_renames_and_arrow_filenames(self):
        git = FakeGitRunner(z_status_bytes=(
            b"R  new.gd.uid\x00old -> name.gd.uid\x00"
            b"?? spaced -> name.txt\x00"
            b" M plain.txt\x00"))
        paths = runner.git_status_entry_paths(git)
        self.assertEqual(paths, {"new.gd.uid", "old -> name.gd.uid",
                                 "spaced -> name.txt", "plain.txt"})

    def test_z_status_failure_returns_none(self):
        git = FakeGitRunner(fail_z_status=True)
        self.assertIsNone(runner.git_status_entry_paths(git))


class PosixTrackingTests(unittest.TestCase):
    def make_backend(self, holder):
        return runner.PosixBackend(
            snapshotter=lambda: (holder["snap"],
                                 frozenset(holder.get("errors", ()))),
            ticks_per_second=100)

    def stat_entry(self, pid, ppid, start, pgrp=1000):
        return runner.ProcStat(pid=pid, parent_id=ppid, pgrp=pgrp,
                               starttime=start, state="R", comm="proc")

    def test_parse_proc_stat_with_parens_in_comm(self):
        fields = ["R", "42", "4242"] + ["0"] * 16 + ["987654", "0", "0"]
        text = "4242 (Godot (test) engine) " + " ".join(fields)
        entry = runner.parse_proc_stat(text)
        self.assertEqual(entry.comm, "Godot (test) engine")
        self.assertEqual(entry.parent_id, 42)
        self.assertEqual(entry.pgrp, 4242)
        self.assertEqual(entry.starttime, 987654)

    def test_tracking_adds_descendants_while_root_alive(self):
        holder = {"snap": {
            1000: self.stat_entry(1000, 1, 5000),
            1001: self.stat_entry(1001, 1000, 5010),
            1002: self.stat_entry(1002, 1001, 5020),
            1003: self.stat_entry(1003, 999, 5030),
        }}
        backend = self.make_backend(holder)
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=5000)
        self.assertTrue(backend.update_tracking(handle))
        self.assertEqual(sorted(handle.tracked), [1001, 1002])

    def test_recycled_tracked_parent_links_nothing(self):
        holder = {"snap": {
            1000: self.stat_entry(1000, 1, 5000),
            1001: self.stat_entry(1001, 999, 9999),
            1004: self.stat_entry(1004, 1001, 10000),
        }}
        backend = self.make_backend(holder)
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=5000)
        handle.tracked[1001] = runner.TrackedEntry(1001, 1000, 5010)
        self.assertTrue(backend.update_tracking(handle))
        self.assertEqual(sorted(handle.tracked), [1001])

    def test_root_dead_child_after_exit_not_tracked(self):
        holder = {"snap": {
            1001: self.stat_entry(1001, 1000, 5500),
            1002: self.stat_entry(1002, 1000, 6100),
        }}
        backend = self.make_backend(holder)
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=5000, root_exit_tick=6000)
        self.assertTrue(backend.update_tracking(handle, final=True))
        self.assertEqual(sorted(handle.tracked), [1001])

    def test_root_identity_mismatch_is_unverified(self):
        holder = {"snap": {1000: self.stat_entry(1000, 1, 4999)}}
        backend = self.make_backend(holder)
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=5000)
        self.assertFalse(backend.update_tracking(handle))
        self.assertEqual(handle.tracked, {})
        self.assertTrue(handle.tracking_gap)

    def test_unrelated_vanished_entries_are_not_a_gap(self):
        # Entries absent from the snapshot (the /proc ENOENT race) and
        # unreadable unrelated PIDs must not fail tracking.
        holder = {"snap": {
            1000: self.stat_entry(1000, 1, 5000),
            1001: self.stat_entry(1001, 1000, 5010),
        }, "errors": {5555, 6666}}
        backend = self.make_backend(holder)
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=5000)
        self.assertTrue(backend.update_tracking(handle))
        self.assertFalse(handle.tracking_gap)
        self.assertEqual(sorted(handle.tracked), [1001])

    def test_root_read_error_sets_gap_and_fails_cleanup_verdict(self):
        holder = {"snap": {}, "errors": {1000}}
        backend = self.make_backend(holder)
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=5000, root_exit_tick=6000,
                                   exit_status=0)
        self.assertFalse(backend.cleanup_after_exit(handle))
        self.assertTrue(handle.tracking_gap)

    def test_transient_gap_sticks_even_when_tree_later_looks_empty(self):
        holder = {"snap": {}, "errors": {1001}}
        backend = self.make_backend(holder)
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=5000, root_exit_tick=6000,
                                   exit_status=0)
        handle.tracked[1001] = runner.TrackedEntry(1001, 1000, 5010)
        self.assertFalse(backend.update_tracking(handle, final=True))
        self.assertTrue(handle.tracking_gap)
        holder["snap"] = {}
        holder["errors"] = set()
        self.assertFalse(backend.cleanup_after_exit(handle))

    def test_reaped_root_refuses_group_signal(self):
        holder = {"snap": {1001: self.stat_entry(1001, 1000, 5010)}}
        backend = self.make_backend(holder)
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=5000, root_exit_tick=6000,
                                   exit_status=0, reaped=True)
        handle.tracked[1001] = runner.TrackedEntry(1001, 1000, 5010)
        self.assertFalse(backend.terminate(handle, grace=0.05, verify=0.2))
        self.assertTrue(handle.identity_lost)

    def test_missing_root_identity_fails_verdict(self):
        holder = {"snap": {}}
        backend = self.make_backend(holder)
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=None, root_exit_tick=6000,
                                   exit_status=0)
        self.assertFalse(backend.cleanup_after_exit(handle))

    def test_verified_pidfd_open_rejects_recycled_pid(self):
        backend = self.make_backend({"snap": {}})
        backend._pidfd_opener = lambda pid: 424242
        backend._stat_reader = lambda pid: runner.ProcStat(
            pid, 1, pid, 9999, "R", "x")
        self.assertIsNone(backend._open_verified_pidfd(1001, 5010))
        backend._stat_reader = lambda pid: runner.ProcStat(
            pid, 1, pid, 5010, "R", "x")
        self.assertEqual(backend._open_verified_pidfd(1001, 5010), 424242)

    def _escaped_handle(self):
        handle = runner.ExecHandle(kind="posix", pid=1000, pgid=1000,
                                   root_start=5000, root_exit_tick=6000,
                                   exit_status=0)
        handle.tracked[1001] = runner.TrackedEntry(1001, 1000, 5010)
        handle.tracked_pidfds[1001] = 424242
        return handle

    def test_escaped_signal_without_pidfd_send_gaps_without_kill(self):
        snap = {1001: self.stat_entry(1001, 1000, 5010, pgrp=9999)}
        backend = self.make_backend({"snap": snap})
        backend._fd_exited = lambda fd: False
        backend._pidfd_send = None
        handle = self._escaped_handle()
        with mock.patch.object(runner.os, "kill") as kill_mock:
            backend._signal_tracked(handle, runner._SIGKILL, snap)
        kill_mock.assert_not_called()
        self.assertTrue(handle.tracking_gap)

    def test_escaped_signal_uses_pidfd_send_only(self):
        snap = {1001: self.stat_entry(1001, 1000, 5010, pgrp=9999)}
        backend = self.make_backend({"snap": snap})
        backend._fd_exited = lambda fd: False
        sent = []
        backend._pidfd_send = lambda fd, sig: sent.append((fd, sig))
        handle = self._escaped_handle()
        with mock.patch.object(runner.os, "kill") as kill_mock:
            backend._signal_tracked(handle, runner._SIGKILL, snap)
        kill_mock.assert_not_called()
        self.assertEqual(sent, [(424242, runner._SIGKILL)])
        self.assertFalse(handle.tracking_gap)


_FAKE_SUPERVISOR_CODE = """
import json, os, subprocess, sys, time
from pathlib import Path
args = sys.argv[1:]
def get(flag, default=""):
    return args[args.index(flag) + 1] if flag in args else default
mode = get("-Mode")
log_dir = Path(get("-LogDirectory") or ".")
result_path = Path(get("-ResultPath"))
def write_result(data):
    result_path.write_text(json.dumps(data), encoding="utf-8")
if mode == "ProcessScan":
    root = get("-ProjectRoot")
    write_result({"Verified": True, "Reason": "", "Processes": [
        {"ProcessId": 777, "ParentProcessId": 1, "Name": "Godot_console.exe",
         "CommandLine": "Godot_console.exe --headless --path " + root}]})
    raise SystemExit(0)
if mode == "Import":
    (log_dir / "import.out").write_text(
        "[ DONE ] loading_editor_layout\\n", encoding="utf-8")
    if not os.environ.get("FAKE_PS_SKIP_ERR"):
        (log_dir / "import.err").write_text("", encoding="utf-8")
    if os.environ.get("FAKE_PS_IMPORT_SLEEP"):
        control = Path(get("-ControlPath"))
        deadline = time.time() + 15
        while time.time() < deadline and not control.exists():
            time.sleep(0.05)
        write_result({"Accepted": False, "Cancelled": True,
                      "Reason": "cancelled", "TimedOut": True,
                      "ExitCode": None, "ErrorLines": [], "MissingCache": [],
                      "CacheStable": False, "ProcessTreeStopped": True,
                      "Phase": {"Complete": False, "LayoutDone": False,
                                "ReimportDone": False, "FirstScanDone": False,
                                "Unfinished": [], "Completed": []},
                      "OutputTail": []})
        raise SystemExit(1)
    write_result({"Accepted": True, "Reason": "completed", "TimedOut": False,
                  "ExitCode": 0, "ErrorLines": [], "MissingCache": [],
                  "CacheStable": True, "ProcessTreeStopped": True,
                  "Phase": {"Complete": True, "LayoutDone": True,
                            "ReimportDone": True, "FirstScanDone": True,
                            "Unfinished": [], "Completed": []},
                  "OutputTail": ["[ DONE ] loading_editor_layout"]})
    raise SystemExit(0)
name = get("-SuiteName")
(log_dir / (name + ".out")).write_text(
    "%s_test.gd: 2 checks, 0 failures\\n" % name, encoding="utf-8")
(log_dir / (name + ".err")).write_text("", encoding="utf-8")
print(json.dumps({"pid": 4242, "job_assigned": True}), flush=True)
if "sleep" in name:
    child = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(30)"])
    control = Path(get("-ControlPath"))
    deadline = time.time() + 30
    while time.time() < deadline:
        if control.exists():
            child.kill()
            child.wait()
            write_result({"pid": 4242, "job_assigned": True,
                          "tree_stopped": True, "forced": True,
                          "exit_code": None})
            raise SystemExit(124)
        time.sleep(0.05)
    child.kill()
    write_result({"pid": 4242, "job_assigned": True, "tree_stopped": True,
                  "forced": True, "exit_code": None})
    raise SystemExit(124)
write_result({"pid": 4242, "job_assigned": True, "tree_stopped": True,
              "forced": False, "exit_code": 0})
raise SystemExit(0)
"""


class WindowsBackendFakeTests(RunnerFixture):
    def setUp(self):
        super().setUp()
        self.fake_ps = self.base / "fake_supervisor.py"
        self.fake_ps.write_text(_FAKE_SUPERVISOR_CODE, encoding="utf-8")
        self.backend = runner.WindowsBackend(
            powershell_cmd=[sys.executable, str(self.fake_ps)],
            supervisor_path=runner.default_supervisor_path())
        self.log_dir = self.base / "win-logs"
        self.log_dir.mkdir()

    def test_suite_pass_and_cleanup(self):
        handle = self.backend.launch_suite(
            "godot", self.root, self.log_dir, "zoom", False,
            dict(os.environ), 30)
        self.assertTrue(self.backend.wait_exit(handle, 15))
        self.assertTrue(self.backend.cleanup_after_exit(handle))
        self.assertEqual(self.backend.exit_code(handle), 0)
        self.backend.close_files(handle)

    def test_terminate_via_control_file(self):
        handle = self.backend.launch_suite(
            "godot", self.root, self.log_dir, "sleepy", False,
            dict(os.environ), 60)
        self.assertTrue(self.backend.terminate(handle))
        self.assertTrue(self.backend.poll(handle))
        self.assertIsNone(self.backend.exit_code(handle))
        # The supervisor's forced disposition is authoritative.
        self.assertTrue(self.backend.was_forced(handle))
        self.backend.close_files(handle)

    def test_import_cancelled_via_real_control_file_exchange(self):
        env = dict(os.environ)
        env["FAKE_PS_IMPORT_SLEEP"] = "1"
        handle = self.backend.launch_import(
            "godot", self.root, self.log_dir, env, 90)
        self.assertTrue(self.backend.terminate(handle))
        self.assertTrue(self.backend.poll(handle))
        self.assertTrue(self.backend.cleanup_after_exit(handle))
        result = self.backend.import_result(handle)
        self.assertFalse(result.accepted)
        self.assertEqual(result.reason, "cancelled")
        self.backend.close_files(handle)

    def test_import_missing_stderr_is_log_unreadable(self):
        env = dict(os.environ)
        env["FAKE_PS_SKIP_ERR"] = "1"
        handle = self.backend.launch_import(
            "godot", self.root, self.log_dir, env, 90)
        self.assertTrue(self.backend.wait_exit(handle, 15))
        result = self.backend.import_result(handle)
        self.assertFalse(result.accepted)
        self.assertEqual(result.reason, "log-unreadable")
        self.backend.close_files(handle)

    def test_import_result_from_supervisor(self):
        handle = self.backend.launch_import(
            "godot", self.root, self.log_dir, dict(os.environ), 90)
        self.assertTrue(self.backend.wait_exit(handle, 15))
        # The import payload supplies ProcessTreeStopped (not
        # tree_stopped); cleanup must consume that spelling.
        self.assertTrue(self.backend.cleanup_after_exit(handle))
        result = self.backend.import_result(handle)
        self.assertIsNotNone(result)
        self.assertTrue(result.accepted)
        self.assertEqual(result.reason, "completed")
        self.backend.close_files(handle)

    def test_process_scan_conflict(self):
        verified, reason, conflicts = self.backend.scan_processes(
            self.root, current_pid=987654)
        self.assertTrue(verified, reason)
        self.assertEqual([c.pid for c in conflicts], [777])


class RunnerIntegrationTests(RunnerFixture):
    def test_two_suites_pass_results_schema_and_env(self):
        behaviors = {"zoom": {"checks": 3}, "loading": {"checks": 4}}
        code, out, _err, backend, report = self.run_runner(
            behaviors=behaviors, suites=("zoom", "loading"), jobs=2)
        self.assertEqual(code, 0, out)
        self.assertIsNotNone(report)
        self.assertEqual(report["Profile"], "selected")
        self.assertEqual(report["Jobs"], 2)
        self.assertEqual(report["Checks"], 7)
        self.assertEqual(report["FailedSuites"], 0)
        self.assertEqual(report["Commit"], HEAD_SHA)
        self.assertFalse(report["Dirty"])
        self.assertIsNone(report["DiffHash"])
        self.assertFalse(report["TreeChangedDuringRun"])
        self.assertEqual(report["ProvenanceStatus"], "verified")
        self.assertEqual(report["GodotVersion"],
                         "4.7.2.stable.official.test")
        self.assertEqual(report["TimeoutSeconds"], 0)
        self.assertTrue(report["StartedAt"].endswith("Z"))
        self.assertEqual({s["Name"] for s in report["Suites"]},
                         {"zoom", "loading"})
        for entry in report["Suites"]:
            self.assertTrue(entry["Passed"])
            self.assertEqual(entry["Mode"], "full")
            self.assertEqual(entry["ExitCode"], 0)
            self.assertFalse(entry["ScriptErrors"])
            self.assertFalse(entry["TimedOut"])
            self.assertIn("Timeout", entry)
            self.assertIn("StartOffsetSeconds", entry)
            self.assertIn("EndOffsetSeconds", entry)
            self.assertIn(entry["Worker"], (1, 2))
            self.assertIn(entry["Order"], (1, 2))
        for launch in backend.launches:
            env = launch["env"]
            self.assertEqual(env["VLACKY_CHECK_SUITE"], launch["name"])
            self.assertEqual(env["VLACKY_CHECK_MODE"], "full")
            self.assertEqual(env["VLACKY_CHECK_COMMIT"], HEAD_SHA)
            profiles = json.loads(env["VLACKY_CHECK_PROFILES"])
            self.assertEqual(profiles["Quick"], runner.PROFILES["Quick"])

    def test_timeout_scale_env_scales_defaults_and_is_recorded(self):
        code, out, _err, backend, report = self.run_runner(
            suites=("zoom", "view_cache"),
            environ=self.environ(VLACKY_TIMEOUT_SCALE="2"))
        self.assertEqual(code, 0, out)
        timeouts = {item["name"]: item["timeout"]
                    for item in backend.launches}
        self.assertEqual(timeouts, {"zoom": 60, "view_cache": 180})
        self.assertEqual(report["TimeoutScale"], 2.0)
        recorded = {entry["Name"]: entry["Timeout"]
                    for entry in report["Suites"]}
        self.assertEqual(recorded, {"zoom": 60, "view_cache": 180})

    def test_explicit_timeout_seconds_stays_absolute_under_scale(self):
        code, out, _err, backend, report = self.run_runner(
            suites=("zoom",), timeout_seconds=7,
            environ=self.environ(VLACKY_TIMEOUT_SCALE="4"))
        self.assertEqual(code, 0, out)
        self.assertEqual(backend.launches[0]["timeout"], 7)
        self.assertEqual(report["TimeoutScale"], 4.0)

    def test_invalid_timeout_scale_env_is_usage_error(self):
        for value in ("bogus", "0", "0.5", "11", "nan", "inf", ""):
            with self.subTest(value=value):
                code, _out, err, backend, report = self.run_runner(
                    suites=("zoom",),
                    environ=self.environ(VLACKY_TIMEOUT_SCALE=value))
                self.assertEqual(code, 2)
                self.assertIn("invalid VLACKY_TIMEOUT_SCALE", err)
                self.assertEqual(backend.launches, [])
                self.assertIsNone(report)

    def test_timeout_scale_kwarg_wins_over_env(self):
        backend = FakeBackend()
        code, out, _err, backend, report = self.run_runner(
            backend=backend, suites=("zoom",),
            environ=self.environ(VLACKY_TIMEOUT_SCALE="bogus"))
        self.assertEqual(code, 2)
        # Direct kwarg: run_runner has no scale knob, so go through
        # run_tests itself with the same fixture wiring.
        out_buf = io.StringIO()
        err_buf = io.StringIO()
        backend2 = FakeBackend()
        with contextlib.redirect_stdout(out_buf), \
                contextlib.redirect_stderr(err_buf):
            code = runner.run_tests(
                self.root, suites=["zoom"], jobs=1,
                timeout_scale=3.0,
                environ=self.environ(VLACKY_TIMEOUT_SCALE="bogus"),
                platform_name="win32",
                which=lambda cmd: "git" if cmd == "git" else None,
                user_reader=lambda: "", backend=backend2,
                git_runner=FakeGitRunner(),
                conflict_scanner=lambda root, pid: runner.ConflictScan(
                    True, "", []),
                godot_version_func=lambda godot: "4.7.2.stable.official.test",
                log_dir_parent=self.logs_parent)
        self.assertEqual(code, 0, out_buf.getvalue() + err_buf.getvalue())
        self.assertEqual(backend2.launches[0]["timeout"], 90)

    def test_default_version_probe_timeout_scales_with_env(self):
        timeouts = []

        def fake_run(argv, **kwargs):
            timeouts.append(kwargs.get("timeout"))
            return subprocess.CompletedProcess(
                argv, 0, stdout=b"4.7.2.stable.official.test\n",
                stderr=b"")

        backend = FakeBackend()
        out_buf = io.StringIO()
        err_buf = io.StringIO()
        with mock.patch.object(runner.subprocess, "run", fake_run):
            with contextlib.redirect_stdout(out_buf), \
                    contextlib.redirect_stderr(err_buf):
                code = runner.run_tests(
                    self.root, suites=["zoom"], jobs=1,
                    environ=self.environ(VLACKY_TIMEOUT_SCALE="4"),
                    platform_name="win32",
                    which=lambda cmd: "git" if cmd == "git" else None,
                    user_reader=lambda: "", backend=backend,
                    git_runner=FakeGitRunner(),
                    conflict_scanner=lambda root, pid: runner.ConflictScan(
                        True, "", []),
                    godot_version_func=None,
                    log_dir_parent=self.logs_parent)
        self.assertEqual(code, 0, out_buf.getvalue() + err_buf.getvalue())
        self.assertEqual(timeouts, [60])

    def test_quick_profile_runs_advanced_play_as_smoke(self):
        code, out, _err, backend, report = self.run_runner(
            suites=None, profile="Quick", jobs=3)
        self.assertEqual(code, 0, out)
        self.assertEqual(report["Profile"], "Quick")
        smoke = [entry for entry in report["Suites"]
                 if entry["Name"] == "advanced_play"][0]
        self.assertEqual(smoke["Mode"], "smoke")
        self.assertEqual(smoke["Timeout"], 30)
        launch = [item for item in backend.launches
                  if item["name"] == "advanced_play"][0]
        self.assertTrue(launch["smoke"])
        self.assertEqual(launch["env"]["VLACKY_CHECK_MODE"], "smoke")

    def test_suite_selection_is_deduplicated(self):
        code, out, _err, backend, report = self.run_runner(
            suites=("zoom", "zoom"))
        self.assertEqual(code, 0, out)
        self.assertEqual(len(backend.launches), 1)
        self.assertEqual(len(report["Suites"]), 1)

    def test_failure_summary_and_exit_1(self):
        behaviors = {"loading": {
            "checks": 5, "failures": 1, "exit_code": 1,
            "errors": [["ERROR: boom happened", "loading_test.gd:42"]]}}
        code, out, _err, _backend, report = self.run_runner(
            behaviors=behaviors, suites=("loading",))
        self.assertEqual(code, 1)
        self.assertEqual(report["FailedSuites"], 1)
        self.assertIn("ERROR: boom happened", out)
        self.assertIn("at: loading_test.gd:42", out)
        self.assertIn("error lines (1 unique, at most 40 shown)", out)
        self.assertIn("last 25 lines", out)

    def test_script_error_alone_fails_suite(self):
        behaviors = {"zoom": {
            "checks": 2, "failures": 0,
            "errors": [["SCRIPT ERROR: parse died", "zoom_test.gd:7"]]}}
        code, _out, _err, _backend, report = self.run_runner(
            behaviors=behaviors, suites=("zoom",))
        self.assertEqual(code, 1)
        self.assertTrue(report["Suites"][0]["ScriptErrors"])
        self.assertFalse(report["Suites"][0]["Passed"])

    def test_timeout_marks_suite_failed(self):
        behaviors = {"zoom": {"sleep": 30}}
        code, out, _err, _backend, report = self.run_runner(
            behaviors=behaviors, suites=("zoom",), timeout_seconds=1)
        self.assertEqual(code, 1)
        entry = report["Suites"][0]
        self.assertTrue(entry["TimedOut"])
        self.assertFalse(entry["Passed"])
        self.assertEqual(entry["Timeout"], 1)
        self.assertIn("Timed out after 1 seconds", out)

    def test_cleanup_failure_fails_passing_suite(self):
        backend = FakeBackend(cleanup_ok=False)
        code, out, _err, _backend, report = self.run_runner(backend=backend)
        self.assertEqual(code, 1)
        self.assertFalse(report["Suites"][0]["Passed"])
        self.assertIn("failed to stop or verify process tree", out)

    def test_tree_stop_failure_after_timeout(self):
        backend = FakeBackend(behaviors={"zoom": {"sleep": 30}},
                              terminate_ok=False)
        code, out, _err, _backend, report = self.run_runner(
            backend=backend, timeout_seconds=1)
        self.assertEqual(code, 1)
        self.assertIn("after timeout (3 attempts)", out)
        self.assertTrue(report["Suites"][0]["TimedOut"])
        self.assertFalse(report["Suites"][0]["Passed"])

    def test_supervisor_forced_disposition_fails_passing_suite(self):
        # Godot exits 0 with a passing summary, but the supervisor
        # reports it forced the stop: TimedOut must win.
        backend = FakeBackend(forced_names={"zoom"})
        code, out, _err, _backend, report = self.run_runner(backend=backend)
        self.assertEqual(code, 1)
        self.assertTrue(report["Suites"][0]["TimedOut"])
        self.assertFalse(report["Suites"][0]["Passed"])
        self.assertIn("Timed out after 30 seconds", out)

    def test_supervisor_forced_other_reason_still_fails_passing_suite(self):
        # The forced veto is unconditional: a supervisor stop with a
        # non-timeout reason, exit 0 and a passing summary still
        # fails; the reason only classifies the stop (not a timeout).
        class ReasonBackend(FakeBackend):
            def was_forced(self, handle):
                return True

            def _load_result(self, handle):
                return {"forced": True,
                        "forced_reason": "supervisor-error",
                        "exit_code": 0, "tree_stopped": True}

        code, out, _err, _backend, report = self.run_runner(
            backend=ReasonBackend())
        self.assertEqual(code, 1)
        self.assertFalse(report["Suites"][0]["Passed"])
        self.assertFalse(report["Suites"][0]["TimedOut"])
        self.assertIn("Supervisor forced the stop (supervisor-error)",
                      out)

    def test_unreadable_stderr_fails_passing_suite(self):
        backend = FakeBackend(unreadable_logs={"zoom"})
        code, out, _err, _backend, report = self.run_runner(backend=backend)
        self.assertEqual(code, 1)
        self.assertFalse(report["Suites"][0]["Passed"])
        self.assertIn("could not read suite log", out)

    def test_linux_children_get_run_dir_temp_variables(self):
        env = {"PATH": "", "HOME": str(self.base / "home"),
               "GODOT_CONSOLE": str(self.godot)}
        code, out, _err, backend, report = self.run_runner(
            environ=env, platform_name="linux")
        self.assertEqual(code, 0, out)
        self.assertEqual(len(backend.launches), 1)
        child_env = backend.launches[0]["env"]
        for var in ("TEMP", "TMP", "TMPDIR"):
            value = child_env[var]
            self.assertTrue(Path(value).is_absolute(), var)
            self.assertTrue(Path(value).is_dir(), var)
            self.assertEqual(Path(value).name, "tmp", var)
        self.assertEqual(child_env["TEMP"], child_env["TMPDIR"])

    def test_relative_tmpdir_log_dir_resolved_absolute_with_different_root(self):
        # Python 3.9-11 mkdtemp returns a relative path for a relative
        # TMPDIR; children run with cwd=root, so the run dir must be
        # resolved absolute before the child env is built from it.
        # Simulate the old mkdtemp by returning a relative path, with
        # the process cwd outside the project root (--root elsewhere).
        rel_parent = self.base / "rel-tmp"
        rel_parent.mkdir()
        captured = {}

        class CapturingBackend(FakeBackend):
            def launch_suite(self, godot, root, log_dir, name, smoke, env,
                             timeout):
                captured["log_dir"] = log_dir
                captured["env"] = dict(env)
                return super().launch_suite(godot, root, log_dir, name,
                                            smoke, env, timeout)

        real_mkdtemp = tempfile.mkdtemp

        def relative_mkdtemp(*args, **kwargs):
            return os.path.relpath(real_mkdtemp(*args, **kwargs))

        env = self.environ(TMPDIR="rel-tmp")
        out = io.StringIO()
        err = io.StringIO()
        previous_cwd = os.getcwd()
        os.chdir(self.base)
        try:
            with mock.patch("tempfile.mkdtemp", side_effect=relative_mkdtemp):
                with contextlib.redirect_stdout(out), \
                        contextlib.redirect_stderr(err):
                    code = runner.run_tests(
                        self.root, profile="Quick", suites=["zoom"], jobs=1,
                        timeout_seconds=0, environ=env, platform_name="linux",
                        which=lambda cmd: "git" if cmd == "git" else None,
                        user_reader=lambda: "",
                        backend=CapturingBackend(),
                        git_runner=FakeGitRunner(),
                        conflict_scanner=(
                            lambda root, pid: runner.ConflictScan(True, "", [])),
                        godot_version_func=(
                            lambda godot: "4.7.2.stable.official.test"),
                        log_dir_parent=None)
        finally:
            os.chdir(previous_cwd)
        self.assertEqual(code, 0, out.getvalue() + err.getvalue())
        log_dir = Path(captured["log_dir"])
        self.assertTrue(log_dir.is_absolute(), str(log_dir))
        self.assertEqual(log_dir.parent, rel_parent.resolve())
        self.assertTrue(log_dir.is_dir())
        # Linux child env temp/xdg paths derive from log_dir: absolute too.
        for var in ("TEMP", "TMP", "TMPDIR", "XDG_DATA_HOME"):
            self.assertTrue(Path(captured["env"][var]).is_absolute(), var)
        self.assertTrue((log_dir / "results.json").is_file())

    def test_interrupt_during_suite_launch_still_cleans_up(self):
        backend = FakeBackend(behaviors={"zoom": {"sleep": 30}},
                              interrupt_on_launch="zoom")
        code, out, err, backend, report = self.run_runner(backend=backend)
        self.assertEqual(code, 130)
        self.assertTrue(backend.terminated)
        self.assertIsNone(report)
        self.assertIn("cleanup of running process trees was attempted",
                      err)


class RunnerGuardTests(RunnerFixture):
    def test_manifest_file_with_multiple_suites_is_usage_error(self):
        env = self.environ(VLACKY_CHECK_MANIFEST=str(self.base / "one.json"))
        code, out, _err, backend, report = self.run_runner(
            environ=env, suites=("zoom", "loading"))
        self.assertEqual(code, 2)
        self.assertIn("allowed for a single suite only", out)
        self.assertEqual(backend.launches, [])
        self.assertIsNone(report)

    def test_manifest_file_with_single_suite_runs(self):
        env = self.environ(VLACKY_CHECK_MANIFEST=str(self.base / "one.json"))
        code, out, _err, backend, _report = self.run_runner(
            environ=env, suites=("zoom",))
        self.assertEqual(code, 0, out)
        self.assertEqual(len(backend.launches), 1)

    def test_missing_metadata_preflight_stops_before_launch(self):
        (self.root / "tests" / "zoom_test.gd.uid").unlink()
        code, out, _err, backend, _report = self.run_runner()
        self.assertEqual(code, 1)
        self.assertIn("Missing Godot import metadata (1)", out)
        self.assertIn("tests/zoom_test.gd.uid", out)
        self.assertEqual(backend.launches, [])

    def test_bom_preflight_stops_before_launch(self):
        target = self.root / "tests" / "zoom_test.gd"
        target.write_bytes(b"\xef\xbb\xbf" + target.read_bytes())
        code, out, _err, backend, _report = self.run_runner()
        self.assertEqual(code, 1)
        self.assertIn("UTF-8 BOM found", out)
        self.assertEqual(backend.launches, [])

    def test_dev_world_change_marks_provenance_unverified(self):
        dev_world = (self.appdata / "Vl\u00e1\u010dky-dev" / "world.json")

        def tamper(name, root, env):
            dev_world.write_text('{"tampered": true}', encoding="utf-8")

        backend = FakeBackend(on_launch=tamper)
        code, out, _err, _backend, report = self.run_runner(backend=backend)
        self.assertEqual(code, 0, out)
        self.assertEqual(report["ProvenanceStatus"], "unverified")
        self.assertIn("development user://world.json changed during run",
                      report["ProvenanceReason"])

    def test_unavailable_world_guard_marks_unverified(self):
        env = {"PATH": "", "GODOT_CONSOLE": str(self.godot)}
        code, out, _err, _backend, report = self.run_runner(environ=env)
        self.assertEqual(code, 0, out)
        self.assertEqual(report["ProvenanceStatus"], "unverified")
        self.assertIn("real user://world.json guard unavailable",
                      report["ProvenanceReason"])
        self.assertIn("development user://world.json guard unavailable",
                      report["ProvenanceReason"])

    def test_tree_changed_during_run(self):
        git = FakeGitRunner(
            status_sequence=["", " M tests/zoom_test.gd\n"],
            diff_bytes=b"diff --git a/tests/zoom_test.gd b/tests/zoom_test.gd\n")
        code, out, _err, _backend, report = self.run_runner(git=git)
        self.assertEqual(code, 0, out)
        self.assertTrue(report["TreeChangedDuringRun"])
        self.assertEqual(report["ProvenanceStatus"], "unverified")
        self.assertIn("tree changed during run", report["ProvenanceReason"])

    def test_process_conflict_is_warning_only(self):
        scanner = lambda root, pid: runner.ConflictScan(  # noqa: E731
            True, "", [runner.Conflict(4242, "Godot_console.exe", "cmd")])
        code, out, _err, backend, _report = self.run_runner(scanner=scanner)
        self.assertEqual(code, 0, out)
        self.assertIn("Preflight warning: other Godot/test/tool", out)
        self.assertIn("PID 4242 Godot_console.exe", out)
        self.assertEqual(len(backend.launches), 1)

    def test_unverified_process_scan_is_warning_only(self):
        scanner = lambda root, pid: runner.ConflictScan(  # noqa: E731
            False, "process scan unavailable: CIM denied", [])
        code, out, _err, _backend, report = self.run_runner(scanner=scanner)
        self.assertEqual(code, 0, out)
        self.assertIn("Preflight warning: process scan unavailable", out)
        # Documented policy: warning AND unverified provenance.
        self.assertEqual(report["ProvenanceStatus"], "unverified")
        self.assertIn("process scan unavailable: CIM denied",
                      report["ProvenanceReason"])


class RunnerImportTests(RunnerFixture):
    def break_cache(self):
        dest = self.root / ".godot" / "imported" / "pic.png-abc.ctex"
        dest.unlink()
        return dest

    def test_import_accepted_then_suite_runs(self):
        dest = self.break_cache()

        def recreate(root):
            dest.write_bytes(b"cache")

        backend = FakeBackend(import_hook=recreate)
        code, out, _err, backend, report = self.run_runner(backend=backend)
        self.assertEqual(code, 0, out)
        self.assertEqual(backend.import_launches, 1)
        self.assertEqual(len(backend.launches), 1)
        self.assertIn("running --import once", out)

    def test_timeout_scale_env_scales_import_limit(self):
        dest = self.break_cache()

        def recreate(root):
            dest.write_bytes(b"cache")

        class RecordingBackend(FakeBackend):
            def __init__(self, **kwargs):
                super().__init__(**kwargs)
                self.import_timeouts = []

            def launch_import(self, godot, root, log_dir, env, timeout):
                self.import_timeouts.append(timeout)
                return super().launch_import(godot, root, log_dir, env,
                                             timeout)

        backend = RecordingBackend(import_hook=recreate)
        code, out, _err, backend, _report = self.run_runner(
            backend=backend,
            environ=self.environ(VLACKY_TIMEOUT_SCALE="3"))
        self.assertEqual(code, 0, out)
        self.assertEqual(backend.import_timeouts, [270])

    def test_import_errors_reject_before_suites(self):
        self.break_cache()
        backend = FakeBackend(import_behavior={
            "lines": IMPORT_DONE_LINES + ["ERROR: import exploded"],
            "exit_code": 1})
        code, out, _err, backend, report = self.run_runner(backend=backend)
        self.assertEqual(code, 1)
        self.assertIn("Godot --import failed (1 error lines", out)
        self.assertIn("ERROR: import exploded", out)
        self.assertEqual(backend.launches, [])
        self.assertIsNone(report)

    def test_import_unreadable_stderr_rejected(self):
        dest = self.break_cache()

        def recreate(root):
            dest.write_bytes(b"cache")

        backend = FakeBackend(import_hook=recreate,
                              unreadable_logs={"import"})
        code, out, _err, backend, _report = self.run_runner(backend=backend)
        self.assertEqual(code, 1)
        self.assertIn("log-unreadable", out)
        self.assertEqual(backend.launches, [])

    def test_import_gate_unavailable_marks_provenance_unverified(self):
        dest = self.break_cache()

        def recreate(root):
            dest.write_bytes(b"cache")

        backend = FakeBackend(import_hook=recreate)
        git = FakeGitRunner(fail_z_status=True)
        code, out, _err, _backend, report = self.run_runner(
            backend=backend, git=git)
        self.assertEqual(code, 0, out)
        self.assertIn("post-import metadata check unavailable", out)
        self.assertEqual(report["ProvenanceStatus"], "unverified")
        self.assertIn("post-import metadata check unavailable",
                      report["ProvenanceReason"])

    def test_rejected_import_still_reports_save_guard(self):
        self.break_cache()
        dev_world = (self.appdata / "Vl\u00e1\u010dky-dev" / "world.json")

        def tamper(root):
            dev_world.write_text('{"tampered": true}', encoding="utf-8")

        backend = FakeBackend(
            import_behavior={"lines": IMPORT_DONE_LINES + ["ERROR: nope"],
                             "exit_code": 1},
            import_hook=tamper)
        code, out, _err, _backend, _report = self.run_runner(backend=backend)
        self.assertEqual(code, 1)
        self.assertIn("Godot --import failed", out)
        self.assertIn("development user://world.json guard:", out)

    def test_interrupt_during_import_launch_still_cleans_up(self):
        self.break_cache()
        backend = FakeBackend(interrupt_on_import=True)
        code, _out, err, backend, report = self.run_runner(backend=backend)
        self.assertEqual(code, 130)
        self.assertTrue(backend.terminated)
        self.assertEqual(backend.launches, [])

    def test_import_watchdog_uses_backend_startup_allowance(self):
        # Supervisor-owned deadline: with an allowance, a slow import
        # finishing after the engine timeout is not pre-empted by a
        # Python-side control request.
        dest = self.break_cache()

        def recreate(root):
            dest.write_bytes(b"cache")

        backend = FakeBackend(
            import_behavior={"lines": IMPORT_DONE_LINES, "sleep": 2.5},
            import_hook=recreate, import_allowance=5)
        log_dir = self.base / "import-watchdog-logs"
        log_dir.mkdir()
        paths = runner.scan_project(self.root).import_files
        result = runner.run_import(backend, "godot", self.root, log_dir,
                                   paths, self.environ(), timeout_seconds=1)
        self.assertTrue(result.accepted, result.reason)
        self.assertEqual(result.reason, "completed")
        self.assertFalse(result.timed_out)
        self.assertFalse(backend.terminated)

    def test_import_timeout_with_complete_cache_is_accepted(self):
        dest = self.break_cache()

        def recreate(root):
            dest.write_bytes(b"cache")

        backend = FakeBackend(
            import_behavior={"lines": IMPORT_DONE_LINES, "sleep": 30},
            import_hook=recreate)
        env = dict(self.environ())
        log_dir = self.base / "import-logs"
        log_dir.mkdir()
        paths = runner.scan_project(self.root).import_files
        result = runner.run_import(backend, "godot", self.root, log_dir,
                                   paths, env, timeout_seconds=1)
        self.assertTrue(result.accepted, result.reason)
        self.assertTrue(result.timed_out)
        self.assertEqual(result.reason, "recovered-shutdown-hang")


class CliTests(RunnerFixture):
    def invoke(self, argv, environ=None, backend=None):
        out = io.StringIO()
        err = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = vlacky.main(
                argv, environ=environ or self.environ(), platform_name="win32",
                which=lambda cmd: "git" if cmd == "git" else None,
                user_reader=lambda: "",
                runner_backend=backend or FakeBackend(),
                runner_git_runner=FakeGitRunner(),
                runner_conflict_scanner=(
                    lambda root, pid: runner.ConflictScan(True, "", [])),
                runner_godot_version_func=lambda godot: "4.7.2.test")
        return code, out.getvalue()

    def test_list_command(self):
        code, out = self.invoke(["test", "--list"])
        self.assertEqual(code, 0)
        self.assertIn("Quick: world_store", out)
        self.assertIn("Full: play_traffic", out)

    def test_suite_via_cli(self):
        code, out = self.invoke(
            ["test", "--root", str(self.root), "--suite", "zoom,loading",
             "--jobs", "2"])
        self.assertEqual(code, 0, out)
        self.assertIn("Running 2 suites (selected, 2 workers)", out)

    def test_timeout_scale_option_wins_over_env(self):
        backend = FakeBackend()
        code, out = self.invoke(
            ["test", "--root", str(self.root), "--suite", "zoom",
             "--timeout-scale", "4"],
            environ=self.environ(VLACKY_TIMEOUT_SCALE="2"), backend=backend)
        self.assertEqual(code, 0, out)
        self.assertEqual(backend.launches[0]["timeout"], 120)

    def test_timeout_scale_option_wins_over_invalid_env(self):
        backend = FakeBackend()
        code, out = self.invoke(
            ["test", "--root", str(self.root), "--suite", "zoom",
             "--timeout-scale", "2"],
            environ=self.environ(VLACKY_TIMEOUT_SCALE="bogus"),
            backend=backend)
        self.assertEqual(code, 0, out)
        self.assertEqual(backend.launches[0]["timeout"], 60)

    def test_invalid_timeout_scale_env_exits_2(self):
        for argv in (["test", "--suite", "zoom"], ["test", "--list"]):
            with self.subTest(argv=argv):
                with contextlib.redirect_stderr(io.StringIO()):
                    with self.assertRaises(SystemExit) as caught:
                        vlacky.main(
                            argv,
                            environ=self.environ(VLACKY_TIMEOUT_SCALE="11"))
                self.assertEqual(caught.exception.code, 2)

    def test_invalid_timeout_scale_option_exits_2(self):
        for value in ("0", "0.9", "11", "abc", "nan", "inf", ""):
            with self.subTest(value=value):
                with contextlib.redirect_stderr(io.StringIO()):
                    with self.assertRaises(SystemExit) as caught:
                        vlacky.main(
                            ["test", "--suite", "zoom",
                             "--timeout-scale", value],
                            environ=self.environ())
                self.assertEqual(caught.exception.code, 2)

    def test_usage_errors_exit_2(self):
        for argv in (["test", "--suite", "bogus"],
                     ["test", "--jobs", "9"],
                     ["test", "--jobs", "0"],
                     ["test", "--timeout-seconds", "601"],
                     ["test", "--timeout-seconds", "-1"],
                     ["test", "--profile", "Bogus"],
                     ["test", "--bogus"]):
            with self.subTest(argv=argv):
                with contextlib.redirect_stderr(io.StringIO()):
                    with self.assertRaises(SystemExit) as caught:
                        vlacky.main(argv, environ=self.environ())
                self.assertEqual(caught.exception.code, 2)

    def test_help_lists_test_command(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            with self.assertRaises(SystemExit) as caught:
                vlacky.main(["test", "--help"])
        self.assertEqual(caught.exception.code, 0)
        self.assertIn("--profile", out.getvalue())
        self.assertIn("--suite", out.getvalue())

    def test_doctor_still_works(self):
        code, out = self.invoke(["doctor", "--root", str(self.root)])
        # The fixture project is doctor-clean except the fake Godot binary
        # format; what matters here is that dispatch still reaches doctor.
        self.assertIn("Vlacky doctor", out)
        self.assertIn(code, (0, 1))


@unittest.skipUnless(os.name == "posix" and hasattr(os, "waitid"),
                     "real POSIX process-tree tests (run on Linux/WSL)")
class PosixRealBackendTests(RunnerFixture):
    """Real owned-process checks for the Linux backend.

    Skipped on Windows; the lead runs these natively on Linux. The
    fake Godot spawns a sleeping child (in the group, or escaped into
    its own session) and records its PID.
    """

    FAKE_GODOT = """#!/usr/bin/env python3
import os, subprocess, sys, time
mode = os.environ.get("FAKE_CHILD_MODE", "group")
child = subprocess.Popen(
    [sys.executable, "-c", "import time; time.sleep(60)"],
    start_new_session=(mode == "escaped"))
with open(os.environ["CHILD_PID_FILE"], "w") as handle:
    handle.write(str(child.pid))
print(child.pid, flush=True)
time.sleep(60)
"""

    def make_fake_godot(self):
        script = self.base / "fake_godot.py"
        script.write_text(self.FAKE_GODOT, encoding="utf-8")
        script.chmod(0o755)
        return script

    @staticmethod
    def pid_dead(pid):
        try:
            text = Path("/proc/%d/stat" % pid).read_text(
                encoding="utf-8", errors="replace")
        except (FileNotFoundError, OSError):
            return True
        state = text[text.rindex(")") + 2:].split()[0]
        return state == "Z"

    def wait_child_pid(self, pid_file):
        for _ in range(100):
            if pid_file.is_file() and pid_file.read_text().strip():
                return int(pid_file.read_text().strip())
            time.sleep(0.05)
        self.fail("fake Godot did not report its child pid")

    def launch(self, backend, mode):
        pid_file = self.base / ("child-%s.pid" % mode)
        env = dict(os.environ)
        env["CHILD_PID_FILE"] = str(pid_file)
        env["FAKE_CHILD_MODE"] = mode
        log_dir = self.base / ("logs-" + mode)
        log_dir.mkdir(exist_ok=True)
        handle = backend.launch_suite(str(self.make_fake_godot()), self.root,
                                      log_dir, "zoom", False, env, 60)
        return handle, self.wait_child_pid(pid_file)

    def test_terminate_kills_group_child_and_keeps_root_anchored(self):
        backend = runner.PosixBackend()
        handle, child_pid = self.launch(backend, "group")
        backend.update_tracking(handle)
        self.assertIn(child_pid, handle.tracked)
        self.assertTrue(backend.terminate(handle, grace=1.0, verify=5.0))
        self.assertTrue(self.pid_dead(child_pid))
        self.assertFalse(handle.reaped)  # unreaped anchor until close
        backend.close_files(handle)
        self.assertTrue(handle.reaped)

    def test_terminate_kills_escaped_child_via_tracking(self):
        backend = runner.PosixBackend()
        handle, child_pid = self.launch(backend, "escaped")
        backend.update_tracking(handle)
        self.assertIn(child_pid, handle.tracked)
        self.assertTrue(backend.terminate(handle, grace=1.0, verify=5.0))
        self.assertTrue(self.pid_dead(child_pid))
        backend.close_files(handle)

    def test_run_tests_timeout_kills_escaped_child(self):
        pid_file = self.base / "child-runner.pid"
        env = {"PATH": os.environ.get("PATH", ""),
               "HOME": str(self.base / "home"),
               "CHILD_PID_FILE": str(pid_file),
               "FAKE_CHILD_MODE": "escaped"}
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = runner.run_tests(
                self.root, suites=["zoom"], jobs=1, timeout_seconds=2,
                godot_override=str(self.make_fake_godot()), environ=env,
                platform_name="linux",
                which=lambda cmd: "git" if cmd == "git" else None,
                user_reader=lambda: "", backend=runner.PosixBackend(),
                git_runner=FakeGitRunner(),
                conflict_scanner=lambda root, pid: runner.ConflictScan(
                    True, "", []),
                godot_version_func=lambda godot: "4.7.2.test",
                log_dir_parent=self.logs_parent)
        self.assertEqual(code, 1)
        self.assertIn("Timed out after 2 seconds", out.getvalue())
        child_pid = self.wait_child_pid(pid_file)
        for _ in range(100):
            if self.pid_dead(child_pid):
                break
            time.sleep(0.05)
        self.assertTrue(self.pid_dead(child_pid))


@unittest.skipUnless(sys.platform == "win32", "real Windows process scan")
class RealWindowsScanTests(unittest.TestCase):
    def test_scan_does_not_report_its_own_scanner(self):
        root = Path(__file__).resolve().parent.parent
        backend = runner.make_default_backend("win32", shutil.which)
        verified, reason, conflicts = backend.scan_processes(root, os.getpid())
        self.assertTrue(verified, reason)
        own = [c.command_line for c in conflicts
               if "ProcessScan" in c.command_line]
        self.assertEqual(own, [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
