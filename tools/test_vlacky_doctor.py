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
import subprocess
import sys
import tempfile
import unittest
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

    def __call__(self, argv, timeout):
        argv = list(argv)
        self.calls.append(argv)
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


class SafetyTests(DoctorFixture):
    def _snapshot(self):
        snapshot = {}
        for path in sorted(self.root.rglob("*")):
            if path.is_file():
                snapshot[str(path.relative_to(self.root))] = hashlib.sha256(
                    path.read_bytes()).hexdigest()
        return snapshot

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


if __name__ == "__main__":
    unittest.main(verbosity=2)
