#!/usr/bin/env python3
"""Offline tests for the Stage C Python commands (tools/vlacky.py
simulate-building / simulate-play / performance-probe / capture).

No real Godot, git repository or PowerShell is needed: the Godot job
is replaced by a small python fake driven through the fake backend,
git by a canned runner, and every fixture lives in a temporary
directory. Run from the repository root:

    python tools/test_vlacky_stagec.py
"""
from __future__ import annotations

import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import vlacky  # noqa: E402
import vlacky_runner as runner  # noqa: E402

HEAD_SHA = "0123456789abcdef0123456789abcdef01234567"

_FAKE_GODOT_CODE = """
import json, os, sys, time
behavior = json.loads(os.environ.get("FAKE_STAGE_C", "{}"))
argv = json.loads(os.environ.get("FAKE_ARGV", "[]"))
def opt(prefix):
    for a in argv:
        if a.startswith(prefix):
            return a[len(prefix):]
    return ""
time.sleep(float(behavior.get("sleep", 0)))
out_dir = opt("--output=")
if behavior.get("stderr_lines"):
    for line in behavior["stderr_lines"]:
        print(line, file=sys.stderr, flush=True)
if behavior.get("script_error"):
    print("SCRIPT ERROR: fake engine error", file=sys.stderr, flush=True)
if out_dir and behavior.get("write_report", True):
    with open(os.path.join(out_dir, "report.json"), "w",
              encoding="utf-8") as fh:
        fh.write(json.dumps({"fake": True}))
shots_out = opt("--out=")
if shots_out and behavior.get("write_pngs", True):
    kinds = opt("--kinds=").split(",")
    seeds = opt("--seeds=").split(",") or ["1"]
    shots = opt("--shots=").split(",")
    tag = opt("--tag=")
    skip = set(behavior.get("missing_pngs", []))
    for kind in kinds:
        for seed in seeds:
            base = "%s-%s" % (kind, seed) + ("-" + tag if tag else "")
            for shot in shots:
                name = "%s-%s.png" % (base, shot)
                if name in skip:
                    continue
                with open(os.path.join(shots_out, name), "wb") as fh:
                    fh.write(b"\\x89PNG\\r\\n\\x1a\\n")
for line in behavior.get("stdout_lines", []):
    print(line, flush=True)
summary = behavior.get("summary")
if summary == "building":
    print("Building simulation: %d checks, %d failures"
          % (behavior.get("checks", 1), behavior.get("failures", 0)),
          flush=True)
elif summary == "play":
    print("Play simulation: %d checks, %d failures"
          % (behavior.get("checks", 1), behavior.get("failures", 0)),
          flush=True)
if behavior.get("probe_done"):
    print("PROBE_DONE", flush=True)
sys.stdout.flush()
sys.stderr.flush()
raise SystemExit(int(behavior.get("exit_code", 0)))
"""

_FAKE_IMPORT_CODE = """
import sys
for line in ["[  0% ] first_scan_filesystem | Started (scan)",
             "[ DONE ] first_scan_filesystem",
             "[ 50% ] reimport | Started (reimport)",
             "[ DONE ] reimport",
             "[100% ] loading_editor_layout | Started (layout)",
             "[ DONE ] loading_editor_layout"]:
    print(line, flush=True)
raise SystemExit(0)
"""


class FakeGitRunner:
    def __init__(self, show_source=None):
        self.show_source = show_source
        self.calls = []

    def __call__(self, args):
        args = list(args)
        self.calls.append(args)
        if "-z" in args:
            return runner.GitResult(True, b"")
        if args == ["rev-parse", "HEAD"]:
            return runner.GitResult(True, (HEAD_SHA + "\n").encode())
        if "status" in args:
            return runner.GitResult(True, b"")
        if "diff" in args:
            return runner.GitResult(True, b"")
        if args and args[0] == "show":
            if self.show_source is None:
                return runner.GitResult(False, b"", "no such ref", 128,
                                        "git-failed")
            return runner.GitResult(True,
                                    self.show_source.encode("utf-8"))
        return runner.GitResult(False, b"", "unexpected", 1, "git-failed")


class FakeBackend:
    """Real subprocesses running the python fake Godot; no supervisor."""

    def __init__(self, behavior=None, on_launch=None):
        self.behavior = behavior or {}
        self.on_launch = on_launch
        self.command_launches = []
        self.import_launches = 0
        self.terminated = False

    def _spawn(self, code, env, out_path, err_path):
        out_file = open(out_path, "wb")
        err_file = open(err_path, "wb")
        proc = subprocess.Popen([sys.executable, "-c", code], env=env,
                                stdout=out_file, stderr=err_file)
        return runner.ExecHandle(kind="fake", popen=proc, pid=proc.pid,
                                 out_path=out_path, err_path=err_path,
                                 files=[out_file, err_file])

    def launch_command(self, argv, cwd, env, out_path, err_path,
                       timeout_seconds=0, spec_dir=None, base_name="run"):
        self.command_launches.append({
            "argv": list(argv), "cwd": cwd, "env": dict(env),
            "timeout": timeout_seconds})
        if self.on_launch is not None:
            self.on_launch(list(argv), dict(env))
        child_env = dict(env)
        child_env["FAKE_STAGE_C"] = json.dumps(self.behavior)
        child_env["FAKE_ARGV"] = json.dumps(list(argv))
        return self._spawn(_FAKE_GODOT_CODE, child_env, out_path, err_path)

    def launch_import(self, godot, root, log_dir, env, timeout):
        self.import_launches += 1
        return self._spawn(_FAKE_IMPORT_CODE, dict(env),
                           log_dir / "import.out", log_dir / "import.err")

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

    def was_forced(self, handle):
        return False

    def update_tracking(self, handle, final=False):
        return True

    def terminate(self, handle, grace=2.0, verify=5.0):
        self.terminated = True
        try:
            handle.popen.kill()
        except OSError:
            pass
        self.wait_exit(handle, verify)
        return True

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

    def import_result(self, handle):
        return None


def make_project(root: Path) -> Path:
    root.mkdir(parents=True, exist_ok=True)
    (root / "project.godot").write_text(
        "config_version=5\n\n[application]\n\n"
        "config/name=\"Vl\u00e1\u010dky\"\n"
        "config/use_custom_user_dir=false\n"
        "config/custom_user_dir_name=\"Vl\u00e1\u010dky\"\n"
        "config/use_custom_user_dir.editor=true\n"
        "config/custom_user_dir_name.editor=\"Vl\u00e1\u010dky-dev\"\n"
        "config/features=PackedStringArray(\"4.7\", \"GL Compatibility\")\n",
        encoding="utf-8")
    (root / "main.tscn").write_text("[gd_scene format=3]\n", encoding="utf-8")
    (root / "tests").mkdir()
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


class StageCFixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="vlacky-stagec-test-")
        self.addCleanup(self._tmp.cleanup)
        self.base = Path(self._tmp.name)
        self.root = make_project(self.base / "repo")
        self.appdata = self.base / "appdata"
        real = self.appdata / "Godot" / "app_userdata" / "Vl\u00e1\u010dky"
        real.mkdir(parents=True)
        (real / "world.json").write_text('{"real": true}', encoding="utf-8")
        self.dev_dir = self.appdata / "Vl\u00e1\u010dky-dev"
        self.dev_dir.mkdir(parents=True)
        (self.dev_dir / "world.json").write_text('{"dev": true}',
                                                 encoding="utf-8")
        self.godot = self.base / "Godot_console.exe"
        self.godot.write_bytes(b"fake-godot")
        self.logs_parent = self.base / "logs"
        self.logs_parent.mkdir()
        self.xvfb_available = True

    def which(self, cmd):
        if cmd == "git":
            return "git"
        if cmd == "xvfb-run" and self.xvfb_available:
            return "/usr/bin/xvfb-run"
        return None

    def environ_win(self, **extra):
        env = {"PATH": "", "APPDATA": str(self.appdata),
               "GODOT_CONSOLE": str(self.godot)}
        env.update(extra)
        return env

    def environ_linux(self, **extra):
        env = {"PATH": "", "HOME": str(self.base / "home"),
               "XDG_DATA_HOME": str(self.base / "real-data"),
               "GODOT_CONSOLE": str(self.godot)}
        env.update(extra)
        return env

    def latest_result(self):
        reports = sorted(self.logs_parent.glob("*/result.json"),
                         key=lambda p: p.stat().st_mtime)
        if not reports:
            return None, None
        path = reports[-1]
        return json.loads(path.read_text(encoding="utf-8")), path.parent

    def run_quiet(self, func, **kwargs):
        out = io.StringIO()
        err = io.StringIO()
        with contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            code = func(**kwargs)
        result, log_dir = self.latest_result()
        return code, out.getvalue(), err.getvalue(), result, log_dir

    def common(self, backend, git=None, platform_name="win32", env=None):
        return {
            "environ": env if env is not None else self.environ_win(),
            "platform_name": platform_name,
            "which": self.which,
            "user_reader": lambda: "",
            "backend": backend,
            "git_runner": git if git is not None else FakeGitRunner(),
            "conflict_scanner": (
                lambda root, pid: runner.ConflictScan(True, "", [])),
            "godot_version_func": (
                lambda godot: "4.7.2.stable.official.test"),
            "log_dir_parent": self.logs_parent,
        }

    def run_building(self, backend, git=None, **kwargs):
        kwargs.update(self.common(backend, git=git,
                                  platform_name=kwargs.pop(
                                      "platform_name", "win32"),
                                  env=kwargs.pop("environ", None)))
        return self.run_quiet(
            lambda **kw: runner.run_simulate_building(self.root, **kw),
            **kwargs)

    def run_play(self, backend, git=None, **kwargs):
        kwargs.update(self.common(backend, git=git,
                                  platform_name=kwargs.pop(
                                      "platform_name", "win32"),
                                  env=kwargs.pop("environ", None)))
        return self.run_quiet(
            lambda **kw: runner.run_simulate_play(self.root, **kw), **kwargs)

    def run_probe(self, backend, git=None, **kwargs):
        kwargs.update(self.common(backend, git=git,
                                  platform_name=kwargs.pop(
                                      "platform_name", "win32"),
                                  env=kwargs.pop("environ", None)))
        return self.run_quiet(
            lambda **kw: runner.run_performance_probe(self.root, **kw),
            **kwargs)

    def run_capture(self, backend, git=None, **kwargs):
        kwargs.update(self.common(backend, git=git,
                                  platform_name=kwargs.pop(
                                      "platform_name", "win32"),
                                  env=kwargs.pop("environ", None)))
        return self.run_quiet(
            lambda **kw: runner.run_capture(self.root, **kw), **kwargs)


class BuildingTests(StageCFixture):
    def test_pass_records_argv_and_result(self):
        backend = FakeBackend({"summary": "building", "checks": 10,
                               "failures": 0})
        code, out, _err, result, log_dir = self.run_building(
            backend, seeds=(42,), steps=12)
        self.assertEqual(code, 0, out)
        self.assertEqual(len(backend.command_launches), 1)
        argv = backend.command_launches[0]["argv"]
        self.assertIn("--headless", argv)
        self.assertIn(runner.BUILDING_SCRIPT, argv)
        self.assertIn("--seeds=42", argv)
        self.assertIn("--steps=12", argv)
        self.assertIn("--output=" + str(log_dir), argv)
        self.assertIn("--revision=" + HEAD_SHA, argv)
        self.assertTrue(Path(log_dir).is_absolute())
        self.assertTrue(result["passed"])
        self.assertEqual(result["summary"], {"checks": 10, "failures": 0})
        self.assertEqual(result["provenance"]["Commit"], HEAD_SHA)
        self.assertEqual(result["provenance"]["Status"], "verified")
        self.assertEqual(result["tool"], "simulate-building")

    def test_findings_are_failure_never_success(self):
        backend = FakeBackend({"summary": "building", "checks": 10,
                               "failures": 2, "exit_code": 1})
        code, out, _err, result, _log = self.run_building(backend)
        self.assertEqual(code, 1)
        self.assertFalse(result["passed"])
        self.assertIn("2 building simulation failure(s)",
                      result["reasons"])

    def test_engine_error_fails(self):
        backend = FakeBackend({"summary": "building", "checks": 1,
                               "failures": 0, "script_error": True})
        code, out, _err, result, _log = self.run_building(backend)
        self.assertEqual(code, 1, out)
        self.assertTrue(result["engine_errors"])
        self.assertTrue(any("engine error" in r
                            for r in result["reasons"]))

    def test_missing_report_fails(self):
        backend = FakeBackend({"summary": "building", "checks": 1,
                               "write_report": False})
        code, out, _err, result, _log = self.run_building(backend)
        self.assertEqual(code, 1)
        self.assertIn("missing report.json in output directory",
                      result["reasons"])

    def test_missing_summary_fails(self):
        backend = FakeBackend({})
        code, out, _err, result, _log = self.run_building(backend)
        self.assertEqual(code, 1)
        self.assertTrue(any("summary" in r for r in result["reasons"]))

    def test_profile_roads_uses_profiled_script(self):
        backend = FakeBackend({"summary": "building"})
        code, out, _err, _result, _log = self.run_building(
            backend, profile_roads=True)
        self.assertEqual(code, 0, out)
        argv = backend.command_launches[0]["argv"]
        self.assertIn(runner.PROFILED_BUILDING_SCRIPT, argv)

    def test_render_is_windowed(self):
        backend = FakeBackend({"summary": "building"})
        code, out, _err, _result, _log = self.run_building(
            backend, render=True)
        self.assertEqual(code, 0, out)
        argv = backend.command_launches[0]["argv"]
        self.assertNotIn("--headless", argv)

    def test_missing_replay_is_usage_error_without_launch(self):
        backend = FakeBackend({"summary": "building"})
        code, out, err, result, _log = self.run_building(
            backend, replay=str(self.base / "nope.json"))
        self.assertEqual(code, 2)
        self.assertIn("replay file not found", err)
        self.assertEqual(backend.command_launches, [])
        self.assertIsNone(result)


class PlayTests(StageCFixture):
    def test_presets_watch_and_kinds(self):
        backend = FakeBackend({"summary": "play", "checks": 5})
        code, out, _err, result, _log = self.run_play(
            backend, profile="presets", watch_seconds=30,
            preset_kinds=("village", "town"))
        self.assertEqual(code, 0, out)
        argv = backend.command_launches[0]["argv"]
        self.assertIn("--profile=presets", argv)
        self.assertIn("--watch-seconds=30", argv)
        self.assertIn("--preset-kinds=village,town", argv)
        self.assertEqual(result["params"]["profile"], "presets")

    def test_watch_requires_presets(self):
        backend = FakeBackend({"summary": "play"})
        code, out, err, _result, _log = self.run_play(
            backend, profile="town", watch_seconds=10)
        self.assertEqual(code, 2)
        self.assertIn("presets", err)
        self.assertEqual(backend.command_launches, [])

    def test_replay_profile_adopted(self):
        replay = self.base / "replay.json"
        replay.write_text(json.dumps({"profile": "generated",
                                      "seed": 5}), encoding="utf-8")
        backend = FakeBackend({"summary": "play"})
        code, out, _err, result, _log = self.run_play(
            backend, replay=str(replay))
        self.assertEqual(code, 0, out)
        argv = backend.command_launches[0]["argv"]
        self.assertIn("--profile=generated", argv)
        self.assertIn("--replay=" + str(replay.resolve()), argv)

    def test_replay_profile_mismatch_is_usage_error(self):
        replay = self.base / "replay.json"
        replay.write_text(json.dumps({"profile": "generated"}),
                          encoding="utf-8")
        backend = FakeBackend({"summary": "play"})
        code, out, err, _result, _log = self.run_play(
            backend, profile="town", replay=str(replay))
        self.assertEqual(code, 2)
        self.assertIn("recorded with profile generated", err)
        self.assertEqual(backend.command_launches, [])

    def test_play_findings_fail(self):
        backend = FakeBackend({"summary": "play", "checks": 3,
                               "failures": 1, "exit_code": 1})
        code, out, _err, result, _log = self.run_play(backend)
        self.assertEqual(code, 1)
        self.assertIn("1 play simulation failure(s)", result["reasons"])


class ProbeTests(StageCFixture):
    def test_pass_windowed(self):
        backend = FakeBackend({"probe_done": True})
        code, out, _err, result, _log = self.run_probe(backend)
        self.assertEqual(code, 0, out)
        argv = backend.command_launches[0]["argv"]
        self.assertNotIn("--headless", argv)
        self.assertIn(runner.PERFORMANCE_PROBE_SCRIPT, argv)
        self.assertTrue(result["passed"])

    def test_missing_probe_done_fails(self):
        backend = FakeBackend({"probe_done": False})
        code, out, _err, result, _log = self.run_probe(backend)
        self.assertEqual(code, 1)
        self.assertTrue(any("PROBE_DONE" in r for r in result["reasons"]))

    def test_baseline_ref_writes_landscape_file(self):
        git = FakeGitRunner(show_source="extends Node\n# baseline-tree\n")
        backend = FakeBackend({"probe_done": True})
        code, out, _err, result, log_dir = self.run_probe(
            backend, git=git, baseline_ref="abc123")
        self.assertEqual(code, 0, out)
        self.assertIn(["show", "abc123:scripts/landscape.gd"], git.calls)
        baseline = Path(log_dir) / "baseline_landscape.gd"
        text = baseline.read_text(encoding="utf-8")
        self.assertIn("# baseline-tree", text)
        self.assertIn("func invalidate_clearance()", text)
        argv = backend.command_launches[0]["argv"]
        self.assertIn("--landscape-script=" + str(baseline), argv)
        self.assertEqual(result["outputs"]["baseline_landscape"],
                         str(baseline))

    def test_baseline_ref_with_existing_method_gets_no_second_definition(
            self):
        # A current ref (e.g. HEAD) already defines
        # invalidate_clearance(); appending the shim again would
        # write a script with two definitions.
        git = FakeGitRunner(show_source=(
            "extends Node\n\nfunc invalidate_clearance() -> void:\n"
            "\tqueue_redraw()\n"))
        backend = FakeBackend({"probe_done": True})
        code, out, _err, _result, log_dir = self.run_probe(
            backend, git=git, baseline_ref="HEAD")
        self.assertEqual(code, 0, out)
        text = (Path(log_dir) / "baseline_landscape.gd").read_text(
            encoding="utf-8")
        self.assertEqual(text.count("func invalidate_clearance"), 1)

    def test_baseline_ref_unreadable_fails(self):
        git = FakeGitRunner(show_source=None)
        backend = FakeBackend({"probe_done": True})
        code, out, err, _result, _log = self.run_probe(
            backend, git=git, baseline_ref="missing00")
        self.assertEqual(code, 1)
        self.assertIn("cannot read baseline landscape", err)
        self.assertEqual(backend.command_launches, [])


class CaptureTests(StageCFixture):
    def test_pass_writes_pngs_and_gallery(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []',
            'village 2: 12 ms, variant 0, failed [], discarded []'
            ', refused []']})
        code, out, _err, result, log_dir = self.run_capture(
            backend, kinds=("village",), seeds=(1, 2), shots=("map", "over"))
        self.assertEqual(code, 0, out)
        argv = backend.command_launches[0]["argv"]
        self.assertNotIn("--headless", argv)
        self.assertIn(runner.WORLD_PRESETS_CAPTURE_SCRIPT, argv)
        self.assertEqual(result["outputs"]["png_count"], 4)
        gallery = Path(result["outputs"]["gallery"])
        self.assertTrue(gallery.is_file())
        html_text = gallery.read_text(encoding="utf-8")
        for name in ("village-1-map.png", "village-1-over.png",
                     "village-2-map.png", "village-2-over.png"):
            self.assertIn(name, html_text)
            self.assertIn("shots/" + name, html_text)
            self.assertTrue((Path(log_dir) / "shots" / name).is_file())

    def test_missing_png_fails_but_gallery_lists_it(self):
        backend = FakeBackend({
            "missing_pngs": ["village-1-over.png"],
            "stdout_lines": [
                'village 1: 12 ms, variant 0, failed [], discarded []'
                ', refused []']})
        code, out, _err, result, _log = self.run_capture(
            backend, kinds=("village",), seeds=(1,), shots=("map", "over"))
        self.assertEqual(code, 1)
        self.assertEqual(result["outputs"]["missing"],
                         ["village-1-over.png"])
        self.assertTrue(any("missing capture" in r
                            for r in result["reasons"]))
        gallery = Path(result["outputs"]["gallery"])
        self.assertIn("Missing captures",
                      gallery.read_text(encoding="utf-8"))

    def test_season_phase_tag_live_args(self):
        backend = FakeBackend({"stdout_lines": [
            'town 3: 12 ms, variant 0, failed [], discarded []'
            ', refused []',
            '  live 2 s: longest wait 1.0, longest walk 2, issues {  }, '
            'walks []']})
        code, out, _err, result, _log = self.run_capture(
            backend, kinds=("town",), seeds=(3,), shots=("map",),
            season="winter", phase="evening", tag="winter", live=2.5)
        self.assertEqual(code, 0, out)
        argv = backend.command_launches[0]["argv"]
        self.assertIn("--season=winter", argv)
        self.assertIn("--phase=evening", argv)
        self.assertIn("--tag=winter", argv)
        self.assertIn("--live=2.5", argv)
        self.assertEqual(result["outputs"]["png_count"], 1)

    def test_preset_build_failure_fails_despite_pngs(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed ["house at (3, 4)"]'
            ', discarded [], refused []']})
        code, out, _err, result, _log = self.run_capture(
            backend, kinds=("village",), seeds=(1,), shots=("map",))
        self.assertEqual(code, 1)
        self.assertEqual(result["outputs"]["png_count"], 1)
        self.assertTrue(any("preset build failed for village seed 1" in r
                            for r in result["reasons"]))

    def test_discarded_variant_notes_do_not_fail(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 1, failed []'
            ', discarded ["pond"], refused ["tree (1, 2)"]',
            '  live 5 s: longest wait 1.0, longest walk 2, issues {  }, '
            'walks []']})
        code, out, _err, result, _log = self.run_capture(
            backend, kinds=("village",), seeds=(1,), shots=("map",),
            live=5)
        self.assertEqual(code, 0, out)

    def test_live_findings_fail_despite_pngs(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []',
            '  live 5 s: longest wait 9.0, longest walk 2, '
            'issues {"car_stalled car 3": 4.0}, walks []']})
        code, out, _err, result, _log = self.run_capture(
            backend, kinds=("village",), seeds=(1,), shots=("map",),
            live=5)
        self.assertEqual(code, 1)
        self.assertTrue(any("live capture findings" in r
                            for r in result["reasons"]))

    def test_live_requested_without_live_output_fails(self):
        # --live was requested but the capture printed no parseable
        # live line: never a pass on missing or malformed output.
        for lines in (
                ['village 1: 12 ms, variant 0, failed [], discarded []'
                 ', refused []'],
                ['  live 5 s: longest wait 1.0, longest walk 2, '
                 'issues {']):
            backend = FakeBackend({"stdout_lines": lines})
            code, out, _err, result, _log = self.run_capture(
                backend, kinds=("village",), seeds=(1,), shots=("map",),
                live=5)
            self.assertEqual(code, 1, lines)
            self.assertTrue(any("missing live-watch output" in r
                                for r in result["reasons"]), lines)

    def test_missing_build_result_for_a_world_fails(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []']})
        code, out, _err, result, _log = self.run_capture(
            backend, kinds=("village", "town"), seeds=(1,),
            shots=("map",))
        self.assertEqual(code, 1)
        self.assertTrue(any("missing capture build result(s): town 1"
                            in r for r in result["reasons"]))

    def test_live_result_count_must_cover_every_world(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []',
            'town 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []',
            '  live 5 s: longest wait 1.0, longest walk 2, '
            'issues {  }, walks []']})
        code, out, _err, result, _log = self.run_capture(
            backend, kinds=("village", "town"), seeds=(1,),
            shots=("map",), live=5)
        self.assertEqual(code, 1)
        self.assertTrue(any("missing live-watch output for village 1"
                            in r for r in result["reasons"]))

    def test_duplicate_live_row_does_not_cover_missing_world(self):
        # Live rows carry no identity: two rows after the town build
        # must not stand in for the missing village live result.
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []',
            'town 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []',
            '  live 5 s: longest wait 1.0, longest walk 2, '
            'issues {  }, walks []',
            '  live 5 s: longest wait 1.0, longest walk 2, '
            'issues {  }, walks []']})
        code, out, _err, result, _log = self.run_capture(
            backend, kinds=("village", "town"), seeds=(1,),
            shots=("map",), live=5)
        self.assertEqual(code, 1)
        self.assertTrue(any("missing live-watch output for village 1"
                            in r for r in result["reasons"]))
        self.assertTrue(any("duplicate live-watch output for town 1"
                            in r for r in result["reasons"]))

    def test_duplicate_build_row_fails(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []',
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []']})
        code, out, _err, result, _log = self.run_capture(
            backend, kinds=("village", "town"), seeds=(1,),
            shots=("map",))
        self.assertEqual(code, 1)
        self.assertTrue(any("missing capture build result(s): town 1"
                            in r for r in result["reasons"]))
        self.assertTrue(any("duplicate capture build result(s): "
                            "village 1" in r for r in result["reasons"]))

    def test_live_tick_boundary_forwarded_at_full_precision(self):
        # 0.03333334 is just above one 1/30 s tick and must reach
        # Godot unshortened (%.6g would forward 0.0333333, below the
        # tick); 0.0333333 is below the tick and stays a usage error.
        lines = [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []',
            '  live 0 s: longest wait 1.0, longest walk 2, '
            'issues {  }, walks []']
        backend = FakeBackend({"stdout_lines": lines})
        code, out, _err, _result, _log = self.run_capture(
            backend, kinds=("village",), shots=("map",),
            live=0.03333334)
        self.assertEqual(code, 0, out)
        self.assertIn("--live=0.03333334",
                      backend.command_launches[0]["argv"])
        backend = FakeBackend({"stdout_lines": lines})
        code, out, err, _result, _log = self.run_capture(
            backend, kinds=("village",), shots=("map",), live=0.0333333)
        self.assertEqual(code, 2)
        self.assertIn("below one simulation tick", err)
        self.assertEqual(backend.command_launches, [])

    def test_sub_tick_live_is_usage_error_without_launch(self):
        backend = FakeBackend({})
        code, out, err, _result, _log = self.run_capture(
            backend, kinds=("village",), shots=("map",), live=0.01)
        self.assertEqual(code, 2)
        self.assertIn("below one simulation tick", err)
        self.assertEqual(backend.command_launches, [])

    def test_bad_tag_is_usage_error_without_launch(self):
        backend = FakeBackend({})
        code, out, err, _result, _log = self.run_capture(
            backend, tag="../escape")
        self.assertEqual(code, 2)
        self.assertIn("capture tag", err)
        self.assertEqual(backend.command_launches, [])


class WindowAndGuardTests(StageCFixture):
    def test_xvfb_prefix_without_display_on_linux(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []']})
        code, out, _err, _result, _log = self.run_capture(
            backend, kinds=("village",), shots=("map",),
            platform_name="linux", environ=self.environ_linux())
        self.assertEqual(code, 0, out)
        argv = backend.command_launches[0]["argv"]
        self.assertEqual(argv[0], "/usr/bin/xvfb-run")
        self.assertEqual(argv[1], "-a")
        self.assertIn(str(self.godot), argv)

    def test_missing_xvfb_without_display_fails_before_launch(self):
        self.xvfb_available = False
        backend = FakeBackend({})
        code, out, err, _result, _log = self.run_capture(
            backend, kinds=("village",), shots=("map",),
            platform_name="linux", environ=self.environ_linux())
        self.assertEqual(code, 1)
        self.assertIn("xvfb-run", err)
        self.assertEqual(backend.command_launches, [])

    def test_display_session_runs_directly_on_linux(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []']})
        env = self.environ_linux(DISPLAY=":0")
        code, out, _err, _result, _log = self.run_capture(
            backend, kinds=("village",), shots=("map",),
            platform_name="linux", environ=env)
        self.assertEqual(code, 0, out)
        argv = backend.command_launches[0]["argv"]
        self.assertEqual(argv[0], str(self.godot))

    def test_timeout_fails_and_terminates(self):
        backend = FakeBackend({"summary": "building", "sleep": 30})
        code, out, _err, result, _log = self.run_building(
            backend, timeout_seconds=1)
        self.assertEqual(code, 1)
        self.assertTrue(result["timed_out"])
        self.assertTrue(any("timed out" in r for r in result["reasons"]))
        self.assertTrue(backend.terminated)

    def test_unkillable_process_fails_bounded_after_three_attempts(self):
        # Every verified stop attempt fails and the process stays
        # alive: the job must still finish (bounded), hard-kill only
        # its own handle, and report the unverified tree as failure
        # instead of polling forever after the third attempt.
        class UnkillableBackend(FakeBackend):
            def __init__(self, *args, **kwargs):
                super().__init__(*args, **kwargs)
                self.terminate_calls = 0
                self.handle = None

            def launch_command(self, *args, **kwargs):
                self.handle = super().launch_command(*args, **kwargs)
                return self.handle

            def terminate(self, handle, grace=2.0, verify=5.0):
                self.terminate_calls += 1
                return False

        backend = UnkillableBackend({"summary": "building", "sleep": 30})
        code, out, _err, result, _log = self.run_building(
            backend, timeout_seconds=1)
        self.assertEqual(code, 1)
        self.assertTrue(result["timed_out"])
        self.assertTrue(result["stop_failed"])
        self.assertFalse(result["tree_stopped"])
        self.assertEqual(backend.terminate_calls, 3)
        self.assertTrue(any("termination failed after 3 attempts" in r
                            for r in result["reasons"]))
        self.assertIsNotNone(backend.handle.popen.poll())

    def test_windows_stage_c_temp_is_per_run_absolute(self):
        # Inherited TEMP may be empty or relative on Windows; Stage C
        # children (e.g. the extended probe's disposable save) must
        # get the absolute per-run temp dir instead.
        backend = FakeBackend({"summary": "building"})
        env = self.environ_win(TEMP="relative-temp", TMP="",
                               TMPDIR="also-relative")
        code, out, _err, result, log_dir = self.run_building(
            backend, environ=env)
        self.assertEqual(code, 0, out)
        child_env = backend.command_launches[0]["env"]
        for var in ("TEMP", "TMP", "TMPDIR"):
            value = Path(child_env[var])
            self.assertTrue(value.is_absolute(), var)
            self.assertEqual(value, Path(log_dir) / "tmp", var)
            self.assertTrue(value.is_dir(), var)

    def test_engine_error_stop_is_not_labelled_timeout(self):
        class ForcedBackend(FakeBackend):
            def __init__(self, reason, *args, **kwargs):
                super().__init__(*args, **kwargs)
                self.reason = reason

            def was_forced(self, handle):
                return True

            def _load_result(self, handle):
                return {"forced": True, "forced_reason": self.reason,
                        "tree_stopped": True}

        engine_backend = ForcedBackend(
            "engine-error", {"summary": "building", "checks": 1})
        code, out, _err, result, _log = self.run_building(engine_backend)
        self.assertEqual(code, 1)
        self.assertTrue(result["forced"])
        self.assertFalse(result["timed_out"])
        self.assertEqual(result["forced_reason"], "engine-error")
        timeout_backend = ForcedBackend(
            "timeout", {"summary": "building", "checks": 1})
        code, out, _err, result, _log = self.run_building(timeout_backend)
        self.assertEqual(code, 1)
        self.assertTrue(result["timed_out"])
        self.assertEqual(result["forced_reason"], "timeout")

    def test_world_guard_change_fails(self):
        def mutate(argv, env):
            (self.dev_dir / "world.json").write_text('{"dev": "changed"}',
                                                     encoding="utf-8")
        backend = FakeBackend({"summary": "building"}, on_launch=mutate)
        code, out, _err, result, _log = self.run_building(backend)
        self.assertEqual(code, 1)
        self.assertTrue(any("user://world.json changed" in r
                            for r in result["reasons"]))

    def test_relative_tmpdir_log_dir_absolute_with_different_root(self):
        rel_parent = self.base / "rel-tmp"
        rel_parent.mkdir()
        real_mkdtemp = tempfile.mkdtemp

        def relative_mkdtemp(*args, **kwargs):
            return os.path.relpath(real_mkdtemp(*args, **kwargs))

        backend = FakeBackend({"summary": "building"})
        env = self.environ_linux(TMPDIR="rel-tmp")
        out = io.StringIO()
        err = io.StringIO()
        previous_cwd = os.getcwd()
        os.chdir(self.base)
        try:
            with mock.patch("tempfile.mkdtemp",
                            side_effect=relative_mkdtemp):
                with contextlib.redirect_stdout(out), \
                        contextlib.redirect_stderr(err):
                    code = runner.run_simulate_building(
                        self.root, seeds=(42,), steps=12, environ=env,
                        platform_name="linux", which=self.which,
                        user_reader=lambda: "", backend=backend,
                        git_runner=FakeGitRunner(),
                        conflict_scanner=(
                            lambda root, pid: runner.ConflictScan(
                                True, "", [])),
                        godot_version_func=(
                            lambda godot: "4.7.2.stable.official.test"),
                        log_dir_parent=None)
        finally:
            os.chdir(previous_cwd)
        self.assertEqual(code, 0, out.getvalue() + err.getvalue())
        # The run went to the relative TMPDIR under cwd; read it there.
        candidates = sorted(rel_parent.glob("vlacky-building-*/result.json"))
        self.assertTrue(candidates)
        result = json.loads(candidates[-1].read_text(encoding="utf-8"))
        self.assertTrue(Path(result["log_dir"]).is_absolute())
        self.assertEqual(Path(result["log_dir"]).parent,
                         rel_parent.resolve())
        child_env = backend.command_launches[0]["env"]
        for var in ("TEMP", "TMPDIR", "XDG_DATA_HOME"):
            self.assertTrue(Path(child_env[var]).is_absolute(), var)


class WindowsSpecTests(StageCFixture):
    def test_launch_command_writes_script_spec(self):
        fake_ps = self.base / "fake_supervisor.py"
        fake_ps.write_text(
            "import json, sys\n"
            "args = sys.argv[1:]\n"
            "def val(flag):\n"
            "    return args[args.index(flag) + 1] if flag in args else ''\n"
            "spec = json.loads(open(val('-SpecPath'), "
            "encoding='utf-8').read())\n"
            "open(spec['RedirectStandardOutput'], 'w').close()\n"
            "open(spec['RedirectStandardError'], 'w').close()\n"
            "ok = val('-Mode') == 'Script'\n"
            "result = {'pid': 4242, 'job_assigned': False,\n"
            "          'tree_stopped': True, 'forced': False,\n"
            "          'exit_code': 0 if ok else 9}\n"
            "open(val('-ResultPath'), 'w', encoding='utf-8')"
            ".write(json.dumps(result))\n"
            "print(json.dumps({'pid': 4242}))\n"
            "raise SystemExit(0 if ok else 3)\n",
            encoding="utf-8")
        backend = runner.WindowsBackend(
            powershell_cmd=[sys.executable, str(fake_ps)])
        run_dir = self.base / "run"
        run_dir.mkdir()
        out_path = run_dir / "stdout.log"
        err_path = run_dir / "stderr.log"
        handle = backend.launch_command(
            [str(self.godot), "--path", str(self.root), "--",
             "--output=" + str(run_dir)],
            self.root, dict(os.environ), out_path, err_path,
            timeout_seconds=5, spec_dir=run_dir, base_name="run")
        self.assertTrue(backend.wait_exit(handle, 10))
        spec = json.loads((run_dir / "run.spec.json").read_text(
            encoding="utf-8"))
        self.assertEqual(spec["FilePath"], str(self.godot))
        self.assertEqual(spec["ArgumentList"][0], "--path")
        self.assertEqual(spec["TimeoutSeconds"], 5)
        self.assertEqual(spec["RedirectStandardOutput"], str(out_path))
        self.assertEqual(backend.exit_code(handle), 0)
        self.assertFalse(backend.was_forced(handle))
        self.assertTrue(backend.cleanup_after_exit(handle))
        backend.close_files(handle)

    def test_supervisor_records_assignment_before_stop_statically(self):
        # Stop-TrackedProcess clears JobAssigned, so both result
        # payloads (Script and Suite) must snapshot it beforehand and
        # carry the actual forced_reason, never a bare forced flag.
        text = runner.default_supervisor_path().read_text(
            encoding="utf-8")
        self.assertEqual(
            text.count("$jobAssigned = [bool]$tracked.JobAssigned"), 2)
        self.assertEqual(text.count("job_assigned = $jobAssigned"), 2)
        self.assertEqual(text.count("forced_reason = $forcedReason"), 2)
        self.assertEqual(
            text.count("forced_reason = 'supervisor-error'"), 2)

    def test_forced_reason_read_from_supervisor_result(self):
        fake_ps = self.base / "fake_supervisor_forced.py"
        fake_ps.write_text(
            "import json, sys\n"
            "args = sys.argv[1:]\n"
            "def val(flag):\n"
            "    return args[args.index(flag) + 1] if flag in args else ''\n"
            "spec = json.loads(open(val('-SpecPath'), "
            "encoding='utf-8').read())\n"
            "open(spec['RedirectStandardOutput'], 'w').close()\n"
            "open(spec['RedirectStandardError'], 'w').close()\n"
            "result = {'pid': 4242, 'job_assigned': True,\n"
            "          'tree_stopped': True, 'forced': True,\n"
            "          'forced_reason': 'engine-error',\n"
            "          'exit_code': 0}\n"
            "open(val('-ResultPath'), 'w', encoding='utf-8')"
            ".write(json.dumps(result))\n"
            "raise SystemExit(124)\n",
            encoding="utf-8")
        backend = runner.WindowsBackend(
            powershell_cmd=[sys.executable, str(fake_ps)])
        run_dir = self.base / "run-forced"
        run_dir.mkdir()
        handle = backend.launch_command(
            [str(self.godot), "--path", str(self.root)],
            self.root, dict(os.environ), run_dir / "stdout.log",
            run_dir / "stderr.log", timeout_seconds=5, spec_dir=run_dir,
            base_name="run")
        self.assertTrue(backend.wait_exit(handle, 10))
        self.assertTrue(backend.was_forced(handle))
        self.assertEqual(
            runner._supervisor_forced_reason(backend, handle),
            "engine-error")
        backend.close_files(handle)


class TimeoutScaleTests(StageCFixture):
    def test_building_default_scaled_by_env(self):
        backend = FakeBackend({"summary": "building", "checks": 2,
                               "failures": 0})
        code, out, _err, result, _log = self.run_building(
            backend, seeds=(42,), steps=12,
            environ=self.environ_win(VLACKY_TIMEOUT_SCALE="2"))
        self.assertEqual(code, 0, out)
        self.assertEqual(backend.command_launches[0]["timeout"], 240)
        self.assertEqual(result["params"]["timeout_scale"], 2.0)

    def test_play_explicit_timeout_stays_absolute(self):
        backend = FakeBackend({"summary": "play", "checks": 5,
                               "failures": 0})
        code, out, _err, _result, _log = self.run_play(
            backend, timeout_seconds=9,
            environ=self.environ_win(VLACKY_TIMEOUT_SCALE="4"))
        self.assertEqual(code, 0, out)
        self.assertEqual(backend.command_launches[0]["timeout"], 9)

    def test_probe_kwarg_scale_wins_over_env(self):
        backend = FakeBackend({"probe_done": True})
        code, out, _err, _result, _log = self.run_probe(
            backend, timeout_scale=3.0,
            environ=self.environ_win(VLACKY_TIMEOUT_SCALE="2"))
        self.assertEqual(code, 0, out)
        self.assertEqual(backend.command_launches[0]["timeout"], 540)

    def test_capture_default_scaled_by_env(self):
        backend = FakeBackend({"stdout_lines": [
            'village 1: 12 ms, variant 0, failed [], discarded []'
            ', refused []']})
        code, out, _err, _result, _log = self.run_capture(
            backend, kinds=("village",), seeds=(1,), shots=("map", "over"),
            environ=self.environ_win(VLACKY_TIMEOUT_SCALE="2"))
        self.assertEqual(code, 0, out)
        self.assertEqual(backend.command_launches[0]["timeout"], 600)

    def test_invalid_scale_env_is_usage_error(self):
        backend = FakeBackend({"summary": "building"})
        code, _out, err, _result, _log = self.run_building(
            backend, environ=self.environ_win(VLACKY_TIMEOUT_SCALE="bogus"))
        self.assertEqual(code, 2)
        self.assertIn("invalid VLACKY_TIMEOUT_SCALE", err)
        self.assertEqual(backend.command_launches, [])

    def test_stage_c_default_version_probe_scales(self):
        import subprocess as _sp
        timeouts = []

        def fake_run(argv, **kwargs):
            timeouts.append(kwargs.get("timeout"))
            return _sp.CompletedProcess(
                argv, 0, stdout=b"4.7.2.stable.official.test\n",
                stderr=b"")

        backend = FakeBackend({"summary": "building", "checks": 2,
                               "failures": 0})
        with unittest.mock.patch.object(runner.subprocess, "run", fake_run):
            code, out, _err, _result, _log = self.run_quiet(
                lambda **kw: runner.run_simulate_building(self.root, **kw),
                seeds=(42,), steps=12, timeout_scale=4.0,
                environ=self.environ_win(), platform_name="win32",
                which=self.which, user_reader=lambda: "",
                backend=backend, git_runner=FakeGitRunner(),
                conflict_scanner=(
                    lambda root, pid: runner.ConflictScan(True, "", [])),
                godot_version_func=None,
                log_dir_parent=self.logs_parent)
        self.assertEqual(code, 0, out)
        self.assertIn(60, timeouts)

    def test_stage_c_timeout_helper(self):
        self.assertEqual(runner._stage_c_timeout(None, 120, 2.0), 240)
        self.assertEqual(runner._stage_c_timeout(9, 120, 2.0), 9)
        with self.assertRaises(runner.RunnerError):
            runner._stage_c_timeout(0, 120, 1.0)


class CliTests(StageCFixture):
    def test_help_exits_zero(self):
        for command in ("simulate-building", "simulate-play",
                        "performance-probe", "capture"):
            with self.assertRaises(SystemExit) as caught:
                with contextlib.redirect_stdout(io.StringIO()):
                    vlacky.main([command, "--help"])
            self.assertEqual(caught.exception.code, 0, command)

    def test_bad_profile_choice_exits_two(self):
        with self.assertRaises(SystemExit) as caught:
            with contextlib.redirect_stderr(io.StringIO()):
                vlacky.main(["simulate-play", "--profile", "bogus"])
        self.assertEqual(caught.exception.code, 2)

    def test_main_dispatch_missing_replay_returns_two(self):
        backend = FakeBackend({"summary": "building"})
        out = io.StringIO()
        err = io.StringIO()
        with contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            code = vlacky.main(
                ["simulate-building", "--root", str(self.root),
                 "--replay", str(self.base / "nope.json")],
                environ=self.environ_win(), platform_name="win32",
                which=self.which, runner_backend=backend,
                runner_git_runner=FakeGitRunner(),
                runner_conflict_scanner=(
                    lambda root, pid: runner.ConflictScan(True, "", [])),
                runner_godot_version_func=(
                    lambda godot: "4.7.2.stable.official.test"))
        self.assertEqual(code, 2)
        self.assertIn("replay file not found", err.getvalue())
        self.assertEqual(backend.command_launches, [])


if __name__ == "__main__":
    unittest.main()
