#!/usr/bin/env python3
"""Offline tests for the read-only doctor in tools/vlacky.py.

Everything runs against a temporary fixture project with a fake command
runner: no real git repository, Godot binary or network is needed, and no
test mutates the fixture. Run from the repository root:

    python tools/test_vlacky_doctor.py
"""
from __future__ import annotations

import contextlib
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import vlacky  # noqa: E402

HEAD_SHA = "009e5d91d0259e3f01f6f67ce614d00356093237"
GODOT_VERSION_LINE = "4.7.2.stable.official.ed1daf0bf"
ELF_MAGIC = b"\x7fELF\x02\x01\x01\x00" + b"\x00" * 24
PE_MAGIC = b"MZ\x90\x00" + b"\x00" * 28


class FakeRunner:
    """Records every command and answers git/Godot calls from canned tuples."""

    def __init__(self, *, git_version=(0, "git version 2.40.0\n", ""),
                 toplevel=None, head=(0, HEAD_SHA + "\n", ""),
                 status=(0, "", ""), godot_version=(0, GODOT_VERSION_LINE + "\n", "")):
        self.git_version = git_version
        self.toplevel = toplevel
        self.head = head
        self.status = status
        self.godot_version = godot_version
        self.calls = []
        self.timeouts = []

    def __call__(self, argv, timeout):
        argv = list(argv)
        self.calls.append(argv)
        self.timeouts.append(timeout)
        args = argv[1:]
        if Path(argv[0]).name.startswith("git"):
            if args == ["--version"]:
                return self.git_version
            if "--show-toplevel" in args:
                if self.toplevel is not None:
                    return self.toplevel
                root = argv[argv.index("-C") + 1]
                return 0, root + "\n", ""
            if "rev-parse" in args:
                return self.head
            if "status" in args:
                return self.status
        if "--version" in args:
            return self.godot_version
        return 1, "", "unexpected fake-runner argv: %r" % (argv,)


class FakeWhich:
    def __init__(self, mapping):
        self.mapping = dict(mapping)

    def __call__(self, cmd):
        return self.mapping.get(cmd)


def make_godot(directory: Path, name: str, magic: bytes, executable: bool = True) -> Path:
    path = directory / name
    path.write_bytes(magic)
    if os.name == "posix":
        path.chmod(0o755 if executable else 0o644)
    return path


def make_project(root: Path, *, features: str = "4.7", main_scene: bool = True,
                 presets: bool = True, imported: bool = True) -> Path:
    root.mkdir(parents=True, exist_ok=True)
    (root / "project.godot").write_text(
        '; Engine configuration file.\n\n[application]\n\n'
        'config/name="Vl\u00e1\u010dky"\n'
        'config/features=PackedStringArray("%s", "GL Compatibility")\n' % features,
        encoding="utf-8",
    )
    if main_scene:
        (root / "main.tscn").write_text('[gd_scene format=3]\n', encoding="utf-8")
    if presets:
        (root / "export_presets.cfg").write_text('[preset.0]\nname="Linux"\n',
                                                  encoding="utf-8")
    if imported:
        cache = root / ".godot" / "imported"
        cache.mkdir(parents=True, exist_ok=True)
        (cache / "probe.bin").write_bytes(b"cache")
    return root


def make_windows_templates(appdata: Path) -> Path:
    marker = appdata / "Godot" / "export_templates" / "4.7.2.stable" / "windows_release_x86_64.exe"
    marker.parent.mkdir(parents=True, exist_ok=True)
    marker.write_bytes(b"template")
    return marker


def make_linux_templates(xdg_data: Path) -> Path:
    marker = xdg_data / "godot" / "export_templates" / "4.7.2.stable" / "linux_release.x86_64"
    marker.parent.mkdir(parents=True, exist_ok=True)
    marker.write_bytes(b"template")
    return marker


def by_name(result, name):
    for check in result.checks:
        if check.name == name:
            return check
    raise AssertionError("no check named %r in %r" % (name, [c.name for c in result.checks]))


def has_check(result, name) -> bool:
    return any(c.name == name for c in result.checks)


class DoctorFixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="vlacky-doctor-test-")
        self.addCleanup(self._tmp.cleanup)
        self.base = Path(self._tmp.name)
        self.root = make_project(self.base / "repo")
        self.appdata = self.base / "appdata"
        make_windows_templates(self.appdata)
        self.godot = make_godot(
            self.base, "Godot_v4.7.2-stable_win64_console.exe", PE_MAGIC)

    def doctor(self, *, platform="win32", environ_extra=None, which_map=None,
               runner=None, user_reader=lambda: "", version_info=(3, 12, 0),
               godot_override=None):
        environ = {"PATH": ""}
        environ["APPDATA"] = str(self.appdata)
        if environ_extra:
            environ.update(environ_extra)
        if "GODOT_CONSOLE" not in environ and godot_override is None:
            environ["GODOT_CONSOLE"] = str(self.godot)
        mapping = {"git": "git"}
        if which_map:
            mapping.update(which_map)
        runner = FakeRunner() if runner is None else runner
        result = vlacky.run_doctor(
            self.root,
            godot_override=godot_override,
            environ=environ,
            platform_name=platform,
            which=FakeWhich(mapping),
            run_cmd=runner,
            user_reader=user_reader,
            version_info=version_info,
        )
        return result, runner

    def main_doctor(self, *extra_args, **kwargs):
        environ = kwargs.pop("environ", None)
        if environ is None:
            environ = {"PATH": "", "APPDATA": str(self.appdata),
                       "GODOT_CONSOLE": str(self.godot)}
        argv = ["doctor", "--root", str(self.root)] + list(extra_args)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            code = vlacky.main(
                argv,
                environ=environ,
                platform_name=kwargs.pop("platform_name", "win32"),
                which=FakeWhich({"git": "git"}),
                run_cmd=kwargs.pop("runner", FakeRunner()),
                user_reader=lambda: "",
                version_info=(3, 12, 0),
            )
        return code, buf.getvalue()


class PassTests(DoctorFixture):
    def test_all_pass_windows(self):
        result, _runner = self.doctor()
        self.assertEqual([c for c in result.checks if c.status != "PASS"], [])
        self.assertEqual(vlacky.exit_code(result), 0)
        self.assertEqual(by_name(result, "godot-version").detail, GODOT_VERSION_LINE)
        self.assertEqual(by_name(result, "git-repo").status, "PASS")
        self.assertIn(HEAD_SHA[:12], by_name(result, "git-repo").detail)

    def test_text_format(self):
        code, text = self.main_doctor()
        self.assertEqual(code, 0)
        self.assertIn("[PASS] godot-version: " + GODOT_VERSION_LINE, text)
        self.assertIn("Doctor: PASS", text)

    def test_json_output(self):
        code, text = self.main_doctor("--json")
        self.assertEqual(code, 0)
        data = json.loads(text)
        self.assertEqual(data["result"], "pass")
        self.assertEqual(data["expected_godot"], "4.7.2")
        self.assertEqual(data["platform"], "win32")
        names = [c["name"] for c in data["checks"]]
        self.assertIn("godot-version", names)
        self.assertTrue(all(c["status"] == "PASS" for c in data["checks"]))

    def test_godot_from_path(self):
        result, _runner = self.doctor(
            environ_extra={"GODOT_CONSOLE": ""},
            which_map={"godot": str(self.godot)},
        )
        self.assertEqual(result.godot_source, "PATH")
        self.assertEqual(by_name(result, "godot").status, "PASS")

    def test_godot_from_user_variable_windows(self):
        result, _runner = self.doctor(
            environ_extra={"GODOT_CONSOLE": ""},
            which_map={"godot": None, "godot4": None},
            user_reader=lambda: str(self.godot),
        )
        self.assertEqual(result.godot_source, "user GODOT_CONSOLE (Windows)")
        self.assertEqual(by_name(result, "godot-version").status, "PASS")

    def test_godot_override_wins_over_env(self):
        other = make_godot(self.base, "other_console.exe", PE_MAGIC)
        result, _runner = self.doctor(godot_override=str(other))
        self.assertEqual(result.godot_source, "--godot")
        self.assertEqual(result.godot_path, str(other))


class GitFailureTests(DoctorFixture):
    def test_missing_git_fails(self):
        result, _runner = self.doctor(which_map={"git": None})
        check = by_name(result, "git")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("install Git", check.detail)
        self.assertFalse(has_check(result, "git-repo"))
        self.assertEqual(vlacky.exit_code(result), 1)

    def test_git_version_failure(self):
        runner = FakeRunner(git_version=(1, "", "broken git"))
        result, _runner = self.doctor(runner=runner)
        self.assertEqual(by_name(result, "git").status, "FAIL")
        self.assertEqual(vlacky.exit_code(result), 1)

    def test_not_a_repository_fails(self):
        runner = FakeRunner(toplevel=(128, "", "fatal: not a git repository"))
        result, _runner = self.doctor(runner=runner)
        check = by_name(result, "git-repo")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("not inside a git repository", check.detail)
        self.assertEqual(vlacky.exit_code(result), 1)

    def test_unresolvable_head_fails(self):
        runner = FakeRunner(head=(128, "", "fatal: ambiguous HEAD"))
        result, _runner = self.doctor(runner=runner)
        self.assertEqual(by_name(result, "git-repo").status, "FAIL")

    def test_dirty_worktree_warns_strict_fails(self):
        runner = FakeRunner(status=(0, " M scripts/main.gd\n?? notes.txt\n", ""))
        result, _runner = self.doctor(runner=runner)
        check = by_name(result, "worktree")
        self.assertEqual(check.status, "WARN")
        self.assertIn("2 changed/untracked", check.detail)
        self.assertNotIn("unverified", check.detail)
        self.assertEqual(vlacky.exit_code(result), 0)
        self.assertEqual(vlacky.exit_code(result, strict=True), 1)
        code, text = self.main_doctor("--strict", runner=FakeRunner(
            status=(0, " M scripts/main.gd\n", "")))
        self.assertEqual(code, 1)
        self.assertIn("--strict", text)

    def test_old_python_fails(self):
        result, _runner = self.doctor(version_info=(3, 8, 5))
        check = by_name(result, "python")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("3.8.5", check.detail)
        self.assertEqual(vlacky.exit_code(result), 1)


class GodotFailureTests(DoctorFixture):
    def test_missing_godot_fails_actionably(self):
        result, _runner = self.doctor(
            environ_extra={"GODOT_CONSOLE": ""},
            which_map={"godot": None, "godot4": None},
        )
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("GODOT_CONSOLE", check.detail)
        self.assertIn("--godot", check.detail)
        self.assertFalse(has_check(result, "godot-version"))
        self.assertEqual(vlacky.exit_code(result), 1)

    def test_godot_path_not_found_fails(self):
        missing = str(self.base / "nope" / "Godot_console.exe")
        result, _runner = self.doctor(godot_override=missing)
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("not found", check.detail)
        self.assertFalse(has_check(result, "godot-version"))

    def test_version_mismatch_fails(self):
        runner = FakeRunner(godot_version=(0, "4.6.1.stable.official.abc\n", ""))
        result, _runner = self.doctor(runner=runner)
        check = by_name(result, "godot-version")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("expected Godot 4.7.2", check.detail)
        self.assertIn("4.6.1.stable.official.abc", check.detail)
        self.assertEqual(vlacky.exit_code(result), 1)

    def test_version_command_timeout_fails(self):
        runner = FakeRunner(godot_version=(None, "", "timed out after 15s"))
        result, _runner = self.doctor(runner=runner)
        check = by_name(result, "godot-version")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("timed out", check.detail)

    def test_unparsable_version_fails(self):
        runner = FakeRunner(godot_version=(0, "hello\n", ""))
        result, _runner = self.doctor(runner=runner)
        check = by_name(result, "godot-version")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("cannot parse", check.detail)

    def test_editor_exe_warns_on_windows(self):
        editor = make_godot(self.base, "Godot_v4.7.2-stable_win64.exe", PE_MAGIC)
        result, _runner = self.doctor(godot_override=str(editor))
        check = by_name(result, "godot")
        self.assertEqual(check.status, "WARN")
        self.assertIn("console", check.detail)
        self.assertEqual(vlacky.exit_code(result), 0)
        self.assertEqual(by_name(result, "godot-version").status, "PASS")

    def test_linux_elf_rejected_on_windows(self):
        elf = make_godot(self.base, "Godot_v4.7.2-stable_linux.x86_64_console.exe",
                         ELF_MAGIC)
        result, _runner = self.doctor(godot_override=str(elf))
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("Linux ELF", check.detail)


class NativeLinuxTests(DoctorFixture):
    def linux_godot(self, name="Godot_v4.7.2-stable_linux.x86_64", magic=ELF_MAGIC,
                    executable=True):
        return make_godot(self.base, name, magic, executable=executable)

    def test_windows_exe_rejected_on_linux(self):
        exe = make_godot(self.base, "Godot_v4.7.2-stable_win64_console.exe", PE_MAGIC)
        result, _runner = self.doctor(platform="linux", godot_override=str(exe))
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("Windows executable", check.detail)
        self.assertFalse(has_check(result, "godot-version"))

    @unittest.skipUnless(os.name == "posix", "Real /mnt/<letter> paths exist only on POSIX")
    def test_mnt_path_rejected_on_linux(self):
        result, _runner = self.doctor(
            platform="linux",
            environ_extra={"GODOT_CONSOLE": ""},
            which_map={"godot": "/mnt/c/Godot/godot.exe", "godot4": None},
        )
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("/mnt/", check.detail)

    def test_pe_binary_rejected_on_linux(self):
        exe = self.linux_godot(magic=PE_MAGIC)
        result, _runner = self.doctor(platform="linux", godot_override=str(exe))
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("Windows PE", check.detail)

    @unittest.skipUnless(os.name == "posix", "POSIX execute bits only")
    def test_non_executable_godot_fails_on_linux(self):
        exe = self.linux_godot(executable=False)
        result, _runner = self.doctor(platform="linux", godot_override=str(exe))
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("not executable", check.detail)

    def test_headless_display_and_missing_export_warn_only(self):
        exe = self.linux_godot()
        xdg = self.base / "xdg-data-empty"
        xdg.mkdir()
        result, _runner = self.doctor(
            platform="linux",
            godot_override=str(exe),
            environ_extra={"XDG_DATA_HOME": str(xdg), "DISPLAY": "",
                           "WAYLAND_DISPLAY": ""},
            which_map={"xvfb-run": None},
        )
        self.assertEqual(by_name(result, "display").status, "WARN")
        self.assertEqual(by_name(result, "xvfb").status, "WARN")
        self.assertEqual(by_name(result, "export").status, "WARN")
        self.assertEqual(vlacky.exit_code(result), 0)
        self.assertEqual(vlacky.exit_code(result, strict=True), 1)

    def test_display_and_linux_templates_pass(self):
        exe = self.linux_godot()
        xdg = self.base / "xdg-data"
        make_linux_templates(xdg)
        result, _runner = self.doctor(
            platform="linux",
            godot_override=str(exe),
            environ_extra={"XDG_DATA_HOME": str(xdg), "DISPLAY": ":99"},
            which_map={"xvfb-run": "/usr/bin/xvfb-run"},
        )
        self.assertEqual(by_name(result, "display").status, "PASS")
        self.assertEqual(by_name(result, "xvfb").status, "PASS")
        self.assertEqual(by_name(result, "export").status, "PASS")
        self.assertEqual(by_name(result, "godot-version").status, "PASS")
        self.assertEqual(vlacky.exit_code(result), 0)


class ProjectTests(DoctorFixture):
    def test_missing_project_godot_fails(self):
        self.root = self.base / "empty"
        self.root.mkdir()
        result, _runner = self.doctor()
        check = by_name(result, "project")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("missing project.godot", check.detail)
        self.assertEqual(vlacky.exit_code(result), 1)

    def test_wrong_feature_version_warns(self):
        make_project(self.root, features="4.6")
        result, _runner = self.doctor()
        check = by_name(result, "project")
        self.assertEqual(check.status, "WARN")
        self.assertIn("do not include 4.7", check.detail)
        self.assertEqual(vlacky.exit_code(result), 0)

    def test_missing_main_scene_fails(self):
        (self.root / "main.tscn").unlink()
        result, _runner = self.doctor()
        check = by_name(result, "project")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("missing main.tscn", check.detail)

    def test_missing_import_cache_warns(self):
        cache_file = self.root / ".godot" / "imported" / "probe.bin"
        cache_file.unlink()
        result, _runner = self.doctor()
        self.assertEqual(by_name(result, "import-cache").status, "WARN")
        self.assertEqual(vlacky.exit_code(result), 0)

    def test_missing_export_presets_warns_as_export(self):
        (self.root / "export_presets.cfg").unlink()
        result, _runner = self.doctor()
        check = by_name(result, "export")
        self.assertEqual(check.status, "WARN")
        self.assertIn("export_presets.cfg is missing", check.detail)


class TimeoutScaleTests(DoctorFixture):
    def test_parse_timeout_scale_valid(self):
        for value, expected in (("1", 1.0), ("2.5", 2.5), (" 4 ", 4.0),
                                ("10", 10.0), (3, 3.0), (1.5, 1.5)):
            with self.subTest(value=value):
                self.assertEqual(vlacky.parse_timeout_scale(value), expected)

    def test_parse_timeout_scale_invalid(self):
        for value in ("", " ", "abc", "0", "0.9", "10.5", "-2", "nan",
                      "inf", "-inf", "1e3", None, True, False, float("nan")):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    vlacky.parse_timeout_scale(value)

    def test_resolve_timeout_scale_precedence(self):
        env = {"VLACKY_TIMEOUT_SCALE": "2"}
        self.assertEqual(vlacky.resolve_timeout_scale(None, {}), 1.0)
        self.assertEqual(vlacky.resolve_timeout_scale(None, env), 2.0)
        self.assertEqual(vlacky.resolve_timeout_scale(4.0, env), 4.0)
        # The option wins: an invalid env value is not even read.
        bad = {"VLACKY_TIMEOUT_SCALE": "bogus"}
        self.assertEqual(vlacky.resolve_timeout_scale(2.0, bad), 2.0)
        with self.assertRaises(ValueError):
            vlacky.resolve_timeout_scale(None, bad)
        with self.assertRaises(ValueError):
            vlacky.resolve_timeout_scale("bogus", env)

    def test_doctor_command_timeouts_scale_with_env(self):
        _result, runner = self.doctor(
            environ_extra={"VLACKY_TIMEOUT_SCALE": "4"})
        self.assertTrue(runner.timeouts)
        self.assertEqual(set(runner.timeouts), {60})

    def test_doctor_command_timeouts_default_unchanged(self):
        _result, runner = self.doctor()
        self.assertEqual(set(runner.timeouts), {15})

    def test_doctor_invalid_scale_env_raises(self):
        with self.assertRaises(ValueError):
            self.doctor(environ_extra={"VLACKY_TIMEOUT_SCALE": "bogus"})

    def test_cli_invalid_scale_env_exits_2(self):
        environ = {"PATH": "", "APPDATA": str(self.appdata),
                   "GODOT_CONSOLE": str(self.godot),
                   "VLACKY_TIMEOUT_SCALE": "bogus"}
        with contextlib.redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit) as caught:
                self.main_doctor(environ=environ)
        self.assertEqual(caught.exception.code, 2)

    def test_cli_scale_option_wins_over_invalid_env(self):
        environ = {"PATH": "", "APPDATA": str(self.appdata),
                   "GODOT_CONSOLE": str(self.godot),
                   "VLACKY_TIMEOUT_SCALE": "bogus"}
        code, _out = self.main_doctor("--timeout-scale", "2",
                                      environ=environ)
        self.assertEqual(code, 0)


class SafetyTests(DoctorFixture):
    def _snapshot(self):
        snapshot = {}
        for path in sorted(self.root.rglob("*")):
            if path.is_file():
                snapshot[str(path.relative_to(self.root))] = hashlib.sha256(
                    path.read_bytes()).hexdigest()
        return snapshot

    def test_status_uses_no_optional_locks(self):
        _result, runner = self.doctor()
        status_calls = [call for call in runner.calls if "status" in call]
        self.assertEqual(len(status_calls), 1)
        self.assertEqual(status_calls[0][1], "--no-optional-locks")

    def test_doctor_runs_no_mutating_commands_and_writes_nothing(self):
        before = self._snapshot()
        runner = FakeRunner()
        code, _text = self.main_doctor(runner=runner)
        self.assertEqual(code, 0)
        banned = {"fetch", "checkout", "add", "commit", "push", "reset",
                  "clean", "pull", "import", "--import"}
        seen = [token for call in runner.calls for token in call]
        for token in banned:
            self.assertNotIn(token, seen)
        self.assertEqual(before, self._snapshot())

    def test_cli_help_and_usage_errors(self):
        script = str(Path(__file__).resolve().parent / "vlacky.py")
        help_run = subprocess.run(
            [sys.executable, script, "--help"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=60)
        self.assertEqual(help_run.returncode, 0)
        self.assertIn("doctor", help_run.stdout)
        for argv in ([], ["doctor", "--bogus"], ["frobnicate"]):
            bad = subprocess.run(
                [sys.executable, script] + argv,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=60)
            self.assertEqual(bad.returncode, 2, argv)


class DriveMountHelperTests(unittest.TestCase):
    def test_windows_drive_mounts(self):
        for path in ("/mnt/c/Godot/godot", "/mnt/d"):
            self.assertTrue(vlacky._is_windows_drive_mount(path), path)

    def test_native_mnt_volumes_and_other_paths(self):
        for path in ("/mnt/data/godot", "/mnt/cc/godot", "/mnt2/c/godot",
                     "/home/user/godot", "/opt/godot-4.7.2/godot",
                     "/home/user/mnt/c/godot", "C:\\mnt\\c\\godot"):
            self.assertFalse(vlacky._is_windows_drive_mount(path), path)


class LinuxNativeFormatTests(DoctorFixture):
    def test_unknown_format_rejected_on_linux(self):
        script = make_godot(
            self.base, "godot-launcher",
            b"#!/bin/sh\nexec godot-real \"$@\"\n")
        result, _runner = self.doctor(platform="linux", godot_override=str(script))
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("ELF", check.detail)
        self.assertFalse(has_check(result, "godot-version"))

    def test_native_mnt_volume_allowed_on_linux(self):
        data_dir = self.base / "mnt" / "data"
        data_dir.mkdir(parents=True)
        exe = make_godot(data_dir, "godot", ELF_MAGIC)
        result, _runner = self.doctor(platform="linux", godot_override=str(exe))
        check = by_name(result, "godot")
        self.assertNotEqual(check.status, "FAIL")
        self.assertNotIn("Windows drive mount", check.detail)

    def test_relative_override_inspects_and_runs_same_file(self):
        dir_a = self.base / "cwd-godot"
        dir_b = self.base / "path-godot"
        dir_a.mkdir()
        dir_b.mkdir()
        local = make_godot(dir_a, "godot", ELF_MAGIC)
        foreign = make_godot(dir_b, "godot", PE_MAGIC)
        old_cwd = os.getcwd()
        os.chdir(dir_a)
        self.addCleanup(os.chdir, old_cwd)
        result, runner = self.doctor(
            platform="linux",
            godot_override="godot",
            which_map={"godot": str(foreign)},
        )
        self.assertEqual(result.godot_path, str(local.resolve()))
        self.assertEqual(by_name(result, "godot").status, "PASS")
        probes = [call for call in runner.calls
                  if "--version" in call and not Path(call[0]).name.startswith("git")]
        self.assertEqual(len(probes), 1)
        self.assertEqual(probes[0][0], result.godot_path)

    @unittest.skipUnless(os.name == "posix", "POSIX symlinks")
    def test_symlink_target_is_inspected_on_linux(self):
        target = make_godot(self.base, "godot-real", PE_MAGIC)
        link = self.base / "godot-link"
        link.symlink_to(target)
        result, _runner = self.doctor(platform="linux", godot_override=str(link))
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        self.assertIn("Windows PE", check.detail)

    @unittest.skipUnless(os.name == "posix", "POSIX symlinks")
    def test_cyclic_godot_symlink_fails_without_crashing(self):
        link_a = self.base / "godot-a"
        link_b = self.base / "godot-b"
        link_a.symlink_to(link_b)
        link_b.symlink_to(link_a)
        result, _runner = self.doctor(platform="linux", godot_override=str(link_a))
        check = by_name(result, "godot")
        self.assertEqual(check.status, "FAIL")
        # Since Python 3.13 resolve() does not raise for a cycle; the path is
        # then reported as missing.
        self.assertRegex(check.detail, "cannot resolve|not found")
        data = json.loads(vlacky.format_json(result))
        self.assertEqual(data["result"], "fail")

    def test_export_marker_directory_is_not_present(self):
        marker = (self.appdata / "Godot" / "export_templates" / "4.7.2.stable"
                  / "windows_release_x86_64.exe")
        marker.unlink()
        marker.mkdir()
        result, _runner = self.doctor()
        check = by_name(result, "export")
        self.assertEqual(check.status, "WARN")
        self.assertIn("not found", check.detail)

    def test_export_marker_error_warns_instead_of_aborting(self):
        real_stat = Path.stat

        def flaky(self, *args, **kwargs):
            if self.name == "windows_release_x86_64.exe":
                raise PermissionError("denied by fixture")
            return real_stat(self, *args, **kwargs)

        with unittest.mock.patch.object(Path, "stat", flaky):
            result, _runner = self.doctor()
        check = by_name(result, "export")
        self.assertEqual(check.status, "WARN")
        self.assertIn("cannot check export templates", check.detail)
        self.assertIn("denied by fixture", check.detail)
        self.assertEqual(by_name(result, "godot-version").status, "PASS")


@unittest.skipUnless(shutil.which("git"), "git is not installed")
class RealGitIndexTests(DoctorFixture):
    def test_status_does_not_refresh_stale_index(self):
        git = shutil.which("git")
        repo = self.base / "realrepo"
        repo.mkdir()

        def git_run(*args):
            subprocess.run([git, "-C", str(repo)] + list(args), check=True,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)

        git_run("init", "-q")
        git_run("config", "user.email", "test@example.invalid")
        git_run("config", "user.name", "Test")
        (repo / "a.txt").write_text("hello\n", encoding="utf-8")
        make_project(repo)
        git_run("add", ".")
        git_run("commit", "-q", "-m", "init")
        index = repo / ".git" / "index"
        before = index.read_bytes()
        touched = repo / "a.txt"
        stat = touched.stat()
        os.utime(touched, (stat.st_atime, stat.st_mtime + 5))
        result = vlacky.run_doctor(
            repo,
            godot_override=str(self.godot),
            environ={"PATH": os.environ.get("PATH", ""),
                     "APPDATA": str(self.appdata)},
            platform_name="win32",
            which=FakeWhich({"git": git}),
            run_cmd=vlacky.default_run_command,
            user_reader=lambda: "",
            version_info=(3, 12, 0),
        )
        self.assertEqual(by_name(result, "worktree").status, "PASS")
        self.assertEqual(index.read_bytes(), before)
        # Sensitivity proof: plain status refreshes the same fixture.
        subprocess.run([git, "-C", str(repo), "status", "--porcelain"],
                       check=True, stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE)
        self.assertNotEqual(index.read_bytes(), before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
