#!/usr/bin/env python3
"""Vlacky developer tools (Python 3 standard library only).

Stage A provides one read-only subcommand:

    python tools/vlacky.py doctor [--root PATH] [--godot PATH] [--json] [--strict]

It checks the local environment for developing and testing Vlacky on
Windows and on native Linux / WSL2: Python, Git and the checkout, the
project files, and a native Godot build matching the CI pin. Display and
export-template checks are optional warnings, never hard failures (unless
--strict is given), because headless tests need neither.

Doctor never mutates anything: it runs no `git fetch`, no Godot --import
and writes no files. Exit codes: 0 = no FAIL check (WARN allowed unless
--strict), 1 = a FAIL check (or a WARN with --strict), 2 = usage error.

Stage B adds an opt-in test runner (the PowerShell runner in
tests/run.ps1 remains the default):

    python tools/vlacky.py test [--profile NAME] [--suite NAME,...]
                                [--jobs 1..4] [--timeout-seconds S] [--list]

The shared orchestration lives in tools/vlacky_runner.py; on Windows a
narrow PowerShell supervisor (tools/win32-test-supervisor.ps1) owns the
Win32 process-tree helpers. See docs/dev/linux-wsl.md and
docs/dev/testing.md.

Stage C adds opt-in one-shot jobs on the same backend and preflight
(the PowerShell scripts stay the default on Windows):

    python tools/vlacky.py simulate-building [--seeds N,...] [--steps N]
                                [--replay FILE] [--render] [--self-test]
                                [--profile-roads] [--timeout-seconds S]
    python tools/vlacky.py simulate-play [--profile NAME] [--seeds N,...]
                                [--steps N] [--watch-seconds S]
                                [--preset-kinds K,...] [--replay FILE]
                                [--self-test] [--windowed] [--xvfb MODE]
    python tools/vlacky.py performance-probe [--baseline-ref REF]
                                [--extended] [--headless] [--xvfb MODE]
    python tools/vlacky.py capture [--kinds K,...] [--seeds N,...]
                                [--shots S,...] [--season NAME]
                                [--phase NAME] [--tag TAG] [--live SECONDS]

`performance-probe` and `capture` run in a real window (WSLg/desktop
directly, otherwise through the external xvfb-run); `--xvfb` is
auto|always|never. Exit codes: 0 = pass (no findings), 1 = findings,
engine/timeout/environment failure or missing output, 2 = usage
error, 130 = interrupted (cleanup attempted, no result file).

Stage D1 adds the shared Python Android build tooling (implementation
in tools/vlacky_android.py; the PowerShell scripts stay the default):

    python tools/vlacky.py doctor --android [--jdk PATH] [--sdk PATH]
    python tools/vlacky.py build --platform android [--variant NAME] ...
    python tools/vlacky.py templates --platform android [--archive TPZ]

`doctor --android` is read-only and never invokes adb. `build` never
invokes adb either (installing/measuring is Stage D2). The crash,
shadow and upload probes and -WriteGradleVerification stay
PowerShell-only.

Stage D2 adds the shared Python device tooling (implementation in
tools/vlacky_device.py; the PowerShell scripts stay the default):

    python tools/vlacky.py device --device ID [--adb-server HOST:PORT|windows]
    python tools/vlacky.py install --device ID --apk APK [...]
    python tools/vlacky.py benchmark --device ID --kind performance|view3d
        --keep-installed [...]

These commands hold the per-device ADB lock (via
tools/adb-lock-holder.ps1 on Windows/WSL, a local fcntl lock on native
Linux) and use only the SDK adb from Stage D1 resolution. Exit codes:
0 = success, 1 = failure, 2 = usage error, 130 = interrupted (the app
is force-stopped while the lock is held).
"""
from __future__ import annotations

import argparse
import json
import math
import os
import platform
import re
import shutil
import stat
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, List, Mapping, Optional, Sequence, Tuple

sys.dont_write_bytecode = True

# Keep in sync with GODOT_VERSION in .github/workflows/tests.yml and
# .github/workflows/build.yml; the matching SHA-512 pins live there too.
EXPECTED_GODOT_VERSION: Tuple[int, int, int] = (4, 7, 2)
EXPECTED_GODOT_VERSION_STR = "4.7.2"
MIN_PYTHON: Tuple[int, int] = (3, 9)
COMMAND_TIMEOUT_SECONDS = 15

# Wall-clock limits for work done on this CPU (test suites, the import,
# simulations, the Android build's Godot/Gradle calls) are multiplied by
# a timeout scale so the same tools stay usable on a much slower CPU
# (for example a rented VPS core). The scale comes from --timeout-scale
# when given, else the VLACKY_TIMEOUT_SCALE environment variable, else
# 1. An explicit --timeout-seconds always stays absolute, and limits
# that measure a phone, lock ages, grace periods or performance
# thresholds are never scaled.
TIMEOUT_SCALE_ENV = "VLACKY_TIMEOUT_SCALE"
TIMEOUT_SCALE_MIN = 1.0
TIMEOUT_SCALE_MAX = 10.0
TIMEOUT_SCALE_DEFAULT = 1.0


def parse_timeout_scale(value, source: str = TIMEOUT_SCALE_ENV) -> float:
    """Validate one timeout-scale value; raise ValueError when invalid.

    Accepts a finite number between 1 and 10 (strings are stripped
    first). Anything else -- empty, non-numeric, NaN, infinity, out of
    range, a bool -- is invalid and must surface as a usage error,
    never be silently ignored.
    """
    if isinstance(value, bool):
        raise ValueError(
            "invalid %s %r: must be a finite number between 1 and 10"
            % (source, value))
    if isinstance(value, str):
        text = value.strip()
        if not text:
            raise ValueError(
                "invalid %s %r: must be a finite number between 1 and 10"
                % (source, value))
        try:
            parsed = float(text)
        except ValueError:
            raise ValueError(
                "invalid %s %r: must be a finite number between 1 and 10"
                % (source, value))
    elif isinstance(value, (int, float)):
        parsed = float(value)
    else:
        raise ValueError(
            "invalid %s %r: must be a finite number between 1 and 10"
            % (source, value))
    if not math.isfinite(parsed) \
            or not TIMEOUT_SCALE_MIN <= parsed <= TIMEOUT_SCALE_MAX:
        raise ValueError(
            "invalid %s %r: must be a finite number between 1 and 10"
            % (source, value))
    return parsed


def resolve_timeout_scale(cli_value=None,
                          environ: Optional[Mapping[str, str]] = None) -> float:
    """Effective timeout scale: the CLI option wins over the environment.

    When a CLI value is present the environment variable is not read
    at all. An invalid value from either source raises ValueError.
    """
    if cli_value is not None:
        return parse_timeout_scale(cli_value, "--timeout-scale")
    env = os.environ if environ is None else environ
    raw = env.get(TIMEOUT_SCALE_ENV)
    if raw is None:
        return TIMEOUT_SCALE_DEFAULT
    return parse_timeout_scale(raw)


def scaled_timeout_seconds(base_seconds: int, scale: float) -> int:
    """``base_seconds`` multiplied by a validated scale (1 keeps base)."""
    return int(round(base_seconds * scale))

STATUS_PASS = "PASS"
STATUS_WARN = "WARN"
STATUS_FAIL = "FAIL"

# (exit code, stdout, stderr); exit code None means timeout or spawn error.
RunResult = Tuple[Optional[int], str, str]
RunCommand = Callable[[Sequence[str], float], RunResult]
WhichCommand = Callable[[str], Optional[str]]

_VERSION_LINE_RE = re.compile(r"^(\d+)\.(\d+)\.(\d+)\.stable\b")
_FEATURES_RE = re.compile(r"config/features\s*=\s*PackedStringArray\(([^)]*)\)")
_FEATURE_TOKEN_RE = re.compile(r'"(\d+\.\d+)"')


@dataclass(frozen=True)
class Check:
    name: str
    status: str
    detail: str


@dataclass
class DoctorResult:
    root: Path
    platform_name: str
    python_version: str
    godot_path: Optional[str]
    godot_source: Optional[str]
    checks: List[Check] = field(default_factory=list)

    @property
    def failed(self) -> List[Check]:
        return [c for c in self.checks if c.status == STATUS_FAIL]

    @property
    def warnings(self) -> List[Check]:
        return [c for c in self.checks if c.status == STATUS_WARN]


def _decode(data: bytes) -> str:
    return data.decode("utf-8", errors="replace")


def default_run_command(argv: Sequence[str], timeout: float) -> RunResult:
    # Doctor probes (git/godot --version) never need signing secrets.
    env = {name: value for name, value in os.environ.items()
           if not name.startswith("VLACKY_ANDROID_KEYSTORE_")
           and not name.startswith("GODOT_ANDROID_KEYSTORE_RELEASE_")}
    try:
        proc = subprocess.run(
            list(argv),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=timeout,
            env=env,
        )
    except subprocess.TimeoutExpired:
        return None, "", "timed out after %gs" % timeout
    except OSError as exc:
        return None, "", str(exc)
    return proc.returncode, _decode(proc.stdout), _decode(proc.stderr)


def make_which(environ: Mapping[str, str]) -> WhichCommand:
    path_value = environ.get("PATH") or None

    def _which(cmd: str) -> Optional[str]:
        return shutil.which(cmd, path=path_value)

    return _which


def _registry_user_godot_console() -> str:
    """User-scope GODOT_CONSOLE on Windows (mirrors tests/run.ps1)."""
    if sys.platform != "win32":
        return ""
    try:
        import winreg
    except ImportError:
        return ""
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as key:
            value, _kind = winreg.QueryValueEx(key, "GODOT_CONSOLE")
        return str(value or "")
    except OSError:
        return ""


def _first_line(text: str) -> str:
    for line in text.splitlines():
        stripped = line.strip()
        if stripped:
            return stripped
    return ""


def _parse_godot_version(text: str) -> Tuple[Optional[Tuple[int, int, int]], str]:
    """First non-empty line and its x.y.z triple when it is a stable build."""
    line = _first_line(text)
    match = _VERSION_LINE_RE.match(line)
    if not match:
        return None, line
    return (int(match.group(1)), int(match.group(2)), int(match.group(3))), line


def _read_magic(path: Path) -> bytes:
    try:
        with open(path, "rb") as handle:
            return handle.read(4)
    except OSError:
        return b""


def resolve_godot(
    override: Optional[str],
    environ: Mapping[str, str],
    platform_name: str,
    which: WhichCommand,
    user_reader: Callable[[], str],
) -> Tuple[str, str]:
    """Mirror the engine resolution of tests/run.ps1 and AGENTS.md."""
    if override:
        return override, "--godot"
    env_value = (environ.get("GODOT_CONSOLE") or "").strip()
    if env_value:
        return env_value, "GODOT_CONSOLE"
    if platform_name == "win32":
        user_value = (user_reader() or "").strip()
        if user_value:
            return user_value, "user GODOT_CONSOLE (Windows)"
    for cmd in ("godot", "godot4"):
        found = which(cmd)
        if found:
            return found, "PATH"
    return "", ""


def _is_windows_drive_mount(path) -> bool:
    """True for a WSL Windows-drive path (/mnt/<letter>/... at the
    filesystem root of the resolved target). Native Linux volumes such
    as /mnt/data, and unrelated mnt/<letter> components deeper in a
    native path, do not match."""
    normalized = str(path).replace("\\", "/")
    return re.match(r"/mnt/[A-Za-z](/|$)", normalized) is not None


def _godot_native_check(
    godot_path: str, source: str, platform_name: str
) -> Check:
    """Path/native-binary check for the resolved Godot executable."""
    is_linux = platform_name.startswith("linux")
    is_windows = platform_name == "win32"
    failures: List[str] = []
    warnings: List[str] = []
    path = Path(godot_path).expanduser()
    try:
        resolved = path.resolve()
    except (OSError, RuntimeError):
        resolved = path
    lowered = godot_path.lower()
    resolved_lowered = resolved.name.lower()
    if is_linux and (
        lowered.endswith((".exe", ".bat", ".cmd", ".com"))
        or resolved_lowered.endswith((".exe", ".bat", ".cmd", ".com"))
    ):
        failures.append(
            "Windows executable %r cannot run natively on Linux; download the "
            "Linux build (see docs/dev/linux-wsl.md) and point GODOT_CONSOLE at it"
            % godot_path
        )
    if is_linux and (_is_windows_drive_mount(path) or _is_windows_drive_mount(resolved)):
        failures.append(
            "%r resolves under a Windows drive mount (/mnt/<letter>/...); use "
            "a native Linux Godot inside the Linux filesystem "
            "(see docs/dev/linux-wsl.md)" % godot_path
        )
    if not resolved.is_file():
        failures.append(
            "Godot executable not found: %s (via %s); pass --godot <path> or set "
            "GODOT_CONSOLE to the native %s build"
            % (godot_path, source, EXPECTED_GODOT_VERSION_STR)
        )
    else:
        magic = _read_magic(resolved)
        if is_linux:
            if magic[:4] == b"\x7fELF":
                pass  # Native ELF confirmed (required on Linux).
            elif magic[:2] == b"MZ":
                failures.append(
                    "%r is a Windows PE binary, not a native Linux build; download "
                    "the Linux archive (see docs/dev/linux-wsl.md)" % godot_path
                )
            else:
                failures.append(
                    "%r is not a native Linux ELF binary; download the Linux "
                    "build (see docs/dev/linux-wsl.md) and point GODOT_CONSOLE "
                    "at it" % godot_path
                )
        elif is_windows and magic[:4] == b"\x7fELF":
            failures.append(
                "%r is a Linux ELF binary, not a native Windows build; use the "
                "Windows Godot build" % godot_path
            )
        elif magic[:2] == b"MZ" and is_windows:
            pass  # Native PE confirmed.
        elif magic:
            warnings.append("could not confirm the native binary format of %r" % godot_path)
        if is_linux and not os.access(resolved, os.X_OK):
            failures.append("%r is not executable; run: chmod +x %r" % (godot_path, godot_path))
    if is_windows and not failures and "console" not in resolved.name.lower():
        warnings.append(
            "prefer the *_console.exe build for headless and test runs "
            "(the editor exe can detach from the terminal)"
        )
    detail_parts = failures or warnings
    if failures:
        return Check("godot", STATUS_FAIL, "; ".join(detail_parts))
    if warnings:
        return Check("godot", STATUS_WARN, "; ".join(detail_parts))
    return Check(
        "godot",
        STATUS_PASS,
        "native Godot at %s (via %s)" % (godot_path, source),
    )


def _python_check(version_info: Sequence[int]) -> Check:
    version = tuple(int(part) for part in version_info[:3])
    text = ".".join(str(part) for part in version)
    if version[:2] >= MIN_PYTHON:
        return Check("python", STATUS_PASS, "Python %s" % text)
    return Check(
        "python",
        STATUS_FAIL,
        "Python %s is too old; doctor needs Python >= %d.%d "
        "(install a current python3 and re-run)"
        % (text, MIN_PYTHON[0], MIN_PYTHON[1]),
    )


def _git_checks(
    root: Path, which: WhichCommand, run_cmd: RunCommand,
    timeout_seconds: float = COMMAND_TIMEOUT_SECONDS
) -> Tuple[List[Check], bool]:
    """Git binary, repository and worktree checks. Returns (checks, repo_ok)."""
    git_path = which("git")
    if not git_path:
        return [
            Check(
                "git",
                STATUS_FAIL,
                "git not found in PATH; install Git (https://git-scm.com) "
                "and re-run doctor",
            )
        ], False
    code, out, err = run_cmd([git_path, "--version"], timeout_seconds)
    if code != 0:
        detail = _first_line(err) or ("exit %s" % code)
        return [
            Check("git", STATUS_FAIL, "git --version failed: %s" % detail)
        ], False
    checks = [Check("git", STATUS_PASS, _first_line(out) or "git available")]

    code, out, err = run_cmd(
        [git_path, "-C", str(root), "rev-parse", "--show-toplevel"],
        timeout_seconds,
    )
    if code != 0:
        detail = _first_line(err) or ("exit %s" % code)
        checks.append(
            Check(
                "git-repo",
                STATUS_FAIL,
                "%s is not inside a git repository (%s); clone Vlacky or "
                "pass --root <checkout>" % (root, detail),
            )
        )
        return checks, False
    toplevel = _first_line(out) or str(root)
    code, out, err = run_cmd(
        [git_path, "-C", str(root), "rev-parse", "HEAD"], timeout_seconds
    )
    head = _first_line(out)
    if code != 0 or not re.fullmatch(r"[0-9a-fA-F]{40}", head):
        detail = _first_line(err) or ("exit %s" % code)
        checks.append(
            Check(
                "git-repo",
                STATUS_FAIL,
                "cannot resolve HEAD in %s (%s); the checkout has no commit yet"
                % (toplevel, detail),
            )
        )
        return checks, False
    checks.append(
        Check("git-repo", STATUS_PASS, "HEAD %s at %s" % (head[:12], toplevel))
    )

    code, out, err = run_cmd(
        [git_path, "--no-optional-locks", "-C", str(root), "status", "--porcelain"],
        timeout_seconds,
    )
    if code != 0:
        detail = _first_line(err) or ("exit %s" % code)
        checks.append(
            Check("worktree", STATUS_FAIL, "git status failed: %s" % detail)
        )
        return checks, True
    entries = [line for line in out.splitlines() if line.strip()]
    if entries:
        checks.append(
            Check(
                "worktree",
                STATUS_WARN,
                "dirty worktree: %d changed/untracked entr%s; doctor is "
                "read-only, so checks continue (the test runner records "
                "the dirty state and a diff hash in its provenance)"
                % (len(entries), "y" if len(entries) == 1 else "ies"),
            )
        )
    else:
        checks.append(Check("worktree", STATUS_PASS, "clean worktree"))
    return checks, True


def _project_check(root: Path) -> Check:
    project_file = root / "project.godot"
    failures: List[str] = []
    warnings: List[str] = []
    expected_feature = "%d.%d" % EXPECTED_GODOT_VERSION[:2]
    if not project_file.is_file():
        failures.append(
            "missing project.godot in %s; run doctor inside the Vlacky "
            "clone or pass --root <checkout>" % root
        )
    else:
        try:
            text = project_file.read_text(encoding="utf-8", errors="replace")
        except OSError as exc:
            failures.append("cannot read project.godot: %s" % exc)
            text = ""
        match = _FEATURES_RE.search(text)
        if not match:
            warnings.append("no config/features line found in project.godot")
        else:
            tokens = _FEATURE_TOKEN_RE.findall(match.group(1))
            if expected_feature not in tokens:
                warnings.append(
                    "project.godot features %s do not include %s "
                    "(expected Godot %s)"
                    % (", ".join(tokens) or "none", expected_feature,
                       EXPECTED_GODOT_VERSION_STR)
                )
    if not (root / "main.tscn").is_file():
        failures.append(
            "missing main.tscn in %s; the checkout is incomplete "
            "(re-clone or git restore)" % root
        )
    if failures:
        return Check("project", STATUS_FAIL, "; ".join(failures))
    if warnings:
        return Check("project", STATUS_WARN, "; ".join(warnings))
    return Check(
        "project",
        STATUS_PASS,
        "project.godot (features %s) and main.tscn present" % expected_feature,
    )


def _godot_version_check(godot_path: str, run_cmd: RunCommand,
                         timeout_seconds: float = COMMAND_TIMEOUT_SECONDS) -> Check:
    code, out, err = run_cmd([godot_path, "--version"], timeout_seconds)
    text = out if _first_line(out) else err
    version, raw_line = _parse_godot_version(text)
    if code != 0:
        detail = _first_line(err) or ("exit %s" % code)
        return Check(
            "godot-version",
            STATUS_FAIL,
            "Godot --version failed for %s: %s; check that the path is the "
            "native Godot %s console build" % (godot_path, detail,
                                              EXPECTED_GODOT_VERSION_STR),
        )
    if version is None:
        return Check(
            "godot-version",
            STATUS_FAIL,
            "cannot parse Godot version from %r (expected %s.stable...); "
            "use the official stable build"
            % (raw_line or "empty --version output", EXPECTED_GODOT_VERSION_STR),
        )
    if version != EXPECTED_GODOT_VERSION:
        return Check(
            "godot-version",
            STATUS_FAIL,
            "expected Godot %s (CI pin in .github/workflows/tests.yml and "
            "build.yml), got %s from %s; install the pinned build and "
            "update GODOT_CONSOLE"
            % (EXPECTED_GODOT_VERSION_STR, raw_line, godot_path),
        )
    return Check("godot-version", STATUS_PASS, raw_line)


def _display_check(environ: Mapping[str, str], platform_name: str) -> Check:
    if platform_name == "win32":
        return Check(
            "display", STATUS_PASS, "Windows desktop session; no display check needed"
        )
    if platform_name.startswith("linux"):
        if environ.get("DISPLAY") or environ.get("WAYLAND_DISPLAY"):
            return Check("display", STATUS_PASS, "display session detected")
        return Check(
            "display",
            STATUS_WARN,
            "no DISPLAY or WAYLAND_DISPLAY set: headless tests still run, "
            "windowed runs need a display or xvfb-run",
        )
    return Check("display", STATUS_WARN, "display is not checked on this platform")


def _template_marker_status(marker: Path) -> Tuple[str, str]:
    """Presence of one export-template marker without raising on fs errors.

    Returns ("present", ""), ("missing", "") or ("error", message). A
    marker removed between checks is "missing"; any other filesystem
    error is reported so the optional export check degrades to WARN
    instead of aborting the whole doctor run.
    """
    try:
        result = marker.stat()
    except FileNotFoundError:
        return "missing", ""
    except OSError as exc:
        return "error", str(exc)
    present = stat.S_ISREG(result.st_mode) and result.st_size > 0
    return ("present", "") if present else ("missing", "")


def _export_check(
    root: Path, environ: Mapping[str, str], platform_name: str
) -> Check:
    """Optional export readiness: presets in the checkout plus templates."""
    warnings: List[str] = []
    if not (root / "export_presets.cfg").is_file():
        warnings.append("export_presets.cfg is missing (exports unavailable)")
    version_dir = "%s.stable" % EXPECTED_GODOT_VERSION_STR
    if platform_name == "win32":
        appdata = environ.get("APPDATA") or ""
        if not appdata:
            warnings.append(
                "APPDATA is not set, so export templates cannot be located"
            )
        else:
            templates = Path(appdata) / "Godot" / "export_templates" / version_dir
            marker = templates / "windows_release_x86_64.exe"
            status, detail = _template_marker_status(marker)
            if status == "error":
                warnings.append(
                    "cannot check export templates in %s (%s); required "
                    "only for exports" % (templates, detail)
                )
            elif status != "present":
                warnings.append(
                    "export templates not found in %s; required only for "
                    "exports, run tools/export-templates.ps1 once" % templates
                )
    elif platform_name.startswith("linux"):
        xdg_data = environ.get("XDG_DATA_HOME") or str(
            Path.home() / ".local" / "share"
        )
        templates = Path(xdg_data) / "godot" / "export_templates" / version_dir
        marker = templates / "linux_release.x86_64"
        status, detail = _template_marker_status(marker)
        if status == "error":
            warnings.append(
                "cannot check export templates in %s (%s); required "
                "only for exports" % (templates, detail)
            )
        elif status != "present":
            warnings.append(
                "export templates not found in %s; required only for "
                "exports, install the verified archive as described in "
                "docs/dev/linux-wsl.md" % templates
            )
    else:
        warnings.append("export templates are only checked on Windows and Linux")
    if warnings:
        return Check("export", STATUS_WARN, "; ".join(warnings))
    return Check(
        "export",
        STATUS_PASS,
        "export_presets.cfg and Godot %s export templates present"
        % EXPECTED_GODOT_VERSION_STR,
    )


def _import_cache_check(root: Path) -> Check:
    imported = root / ".godot" / "imported"
    try:
        present = imported.is_dir() and any(imported.iterdir())
    except OSError:
        present = False
    if present:
        return Check("import-cache", STATUS_PASS, ".godot/imported cache present")
    return Check(
        "import-cache",
        STATUS_WARN,
        ".godot/imported is missing or empty; the first import or test run "
        "creates it (doctor itself never imports)",
    )


def run_doctor(
    root: Path,
    godot_override: Optional[str] = None,
    environ: Optional[Mapping[str, str]] = None,
    platform_name: Optional[str] = None,
    which: Optional[WhichCommand] = None,
    run_cmd: Optional[RunCommand] = None,
    user_reader: Optional[Callable[[], str]] = None,
    version_info: Optional[Sequence[int]] = None,
    android: bool = False,
    jdk_override: Optional[str] = None,
    sdk_override: Optional[str] = None,
    timeout_scale: Optional[float] = None,
) -> DoctorResult:
    """Collect all doctor checks without mutating the machine or checkout.

    ``timeout_scale`` (else VLACKY_TIMEOUT_SCALE, else 1) multiplies
    only the per-command timeouts of the git/Godot --version probes;
    an invalid scale raises ValueError.
    """
    environ = os.environ if environ is None else environ
    scale = resolve_timeout_scale(timeout_scale, environ)
    command_timeout = scaled_timeout_seconds(COMMAND_TIMEOUT_SECONDS, scale)
    platform_name = sys.platform if platform_name is None else platform_name
    which = make_which(environ) if which is None else which
    run_cmd = default_run_command if run_cmd is None else run_cmd
    if user_reader is None:
        user_reader = _registry_user_godot_console if platform_name == "win32" else (lambda: "")
    if version_info is None:
        version_info = sys.version_info[:3]

    result = DoctorResult(
        root=root,
        platform_name=platform_name,
        python_version=platform.python_version(),
        godot_path=None,
        godot_source=None,
    )
    result.checks.append(_python_check(version_info))
    git_checks, _repo_ok = _git_checks(root, which, run_cmd, command_timeout)
    result.checks.extend(git_checks)
    result.checks.append(_project_check(root))

    godot_path, source = resolve_godot(
        godot_override, environ, platform_name, which, user_reader
    )
    if not godot_path:
        result.checks.append(
            Check(
                "godot",
                STATUS_FAIL,
                "Godot not found: no --godot argument, GODOT_CONSOLE is not "
                "set and neither godot nor godot4 is in PATH; install the "
                "native Godot %s build and set GODOT_CONSOLE to it "
                "(see README / docs/dev/linux-wsl.md)"
                % EXPECTED_GODOT_VERSION_STR,
            )
        )
    else:
        # Inspect and execute exactly one file: absolutize first, so a
        # relative value such as "godot" can never be read from one place
        # (./godot) and run from another (PATH lookup).
        try:
            resolved_godot = str(Path(godot_path).expanduser().resolve())
        except (OSError, RuntimeError) as exc:
            result.godot_path = godot_path
            result.godot_source = source
            result.checks.append(
                Check(
                    "godot",
                    STATUS_FAIL,
                    "cannot resolve Godot path %r: %s; fix the symlink or "
                    "point --godot/GODOT_CONSOLE at the real executable"
                    % (godot_path, exc),
                )
            )
        else:
            godot_path = resolved_godot
            result.godot_path = godot_path
            result.godot_source = source
            godot_check = _godot_native_check(godot_path, source, platform_name)
            result.checks.append(godot_check)
            if godot_check.status != STATUS_FAIL:
                result.checks.append(
                    _godot_version_check(godot_path, run_cmd, command_timeout))

    result.checks.append(_display_check(environ, platform_name))
    if platform_name.startswith("linux"):
        if which("xvfb-run"):
            result.checks.append(
                Check("xvfb", STATUS_PASS, "xvfb-run available for windowed smoke runs")
            )
        else:
            result.checks.append(
                Check(
                    "xvfb",
                    STATUS_WARN,
                    "xvfb-run not found; needed only for windowed smoke runs "
                    "without a display (install xvfb and xauth, see "
                    "docs/dev/linux-wsl.md)",
                )
            )
    result.checks.append(_export_check(root, environ, platform_name))
    result.checks.append(_import_cache_check(root))
    if android:
        # Stage D1: file-existence checks only. This never runs adb (or
        # javac): a different adb would kill a running SDK adb server.
        import vlacky_android

        result.checks.extend(vlacky_android.android_doctor_checks(
            environ, platform_name, jdk_override=jdk_override,
            sdk_override=sdk_override,
            godot_version=EXPECTED_GODOT_VERSION_STR))
    return result


def exit_code(result: DoctorResult, strict: bool = False) -> int:
    if result.failed:
        return 1
    if strict and result.warnings:
        return 1
    return 0


def format_text(result: DoctorResult, strict: bool = False) -> str:
    lines = ["Vlacky doctor (read-only) - root: %s" % result.root]
    for check in result.checks:
        lines.append("[%s] %s: %s" % (check.status, check.name, check.detail))
    total = len(result.checks)
    if result.failed:
        lines.append(
            "Doctor: FAIL (%d failed, %d warnings, %d checks). Fix the FAIL "
            "items above and re-run: python tools/vlacky.py doctor"
            % (len(result.failed), len(result.warnings), total)
        )
    elif strict and result.warnings:
        lines.append(
            "Doctor: FAIL with --strict (%d warnings treated as failures, "
            "%d checks)" % (len(result.warnings), total)
        )
    else:
        lines.append(
            "Doctor: PASS (%d checks, %d warning(s))"
            % (total, len(result.warnings))
        )
    return "\n".join(lines) + "\n"


def format_json(result: DoctorResult, strict: bool = False) -> str:
    data = {
        "tool": "vlacky doctor",
        "platform": result.platform_name,
        "python": result.python_version,
        "root": str(result.root),
        "expected_godot": EXPECTED_GODOT_VERSION_STR,
        "godot": result.godot_path,
        "godot_source": result.godot_source,
        "strict": bool(strict),
        "result": "fail" if exit_code(result, strict) else "pass",
        "checks": [
            {"name": c.name, "status": c.status, "detail": c.detail}
            for c in result.checks
        ],
    }
    return json.dumps(data, ensure_ascii=False, indent=2) + "\n"


def _suite_list_type(value: str) -> List[str]:
    import vlacky_runner

    names = [part.strip() for part in value.split(",") if part.strip()]
    if not names:
        raise argparse.ArgumentTypeError(
            "suite selection is empty (known: %s)"
            % ", ".join(vlacky_runner.KNOWN_SUITES))
    for name in names:
        if name not in vlacky_runner.KNOWN_SUITES:
            raise argparse.ArgumentTypeError(
                "unknown suite %r (known: %s)"
                % (name, ", ".join(vlacky_runner.KNOWN_SUITES)))
    return names


def _timeout_scale_type(value: str) -> float:
    try:
        return parse_timeout_scale(value, "--timeout-scale")
    except ValueError as exc:
        raise argparse.ArgumentTypeError(str(exc))


def _timeout_seconds_type(value: str) -> int:
    try:
        parsed = int(value)
    except ValueError:
        raise argparse.ArgumentTypeError("invalid integer: %r" % value)
    if not 0 <= parsed <= 600:
        raise argparse.ArgumentTypeError(
            "timeout seconds must be between 0 and 600 (got %d)" % parsed)
    return parsed


def _int_list_type(value: str) -> List[int]:
    parts = [part.strip() for part in value.split(",") if part.strip()]
    if not parts:
        raise argparse.ArgumentTypeError("integer list is empty")
    result: List[int] = []
    for part in parts:
        try:
            result.append(int(part, 10))
        except ValueError:
            raise argparse.ArgumentTypeError("invalid integer: %r" % part)
    return result


def _ranged_int_type(name: str, low: int, high: int):
    def convert(value: str) -> int:
        try:
            parsed = int(value)
        except ValueError:
            raise argparse.ArgumentTypeError("invalid integer: %r" % value)
        if not low <= parsed <= high:
            raise argparse.ArgumentTypeError(
                "%s must be between %d and %d (got %d)"
                % (name, low, high, parsed))
        return parsed

    return convert


def _choice_list_type(name: str, allowed: Sequence[str]):
    def convert(value: str) -> List[str]:
        parts = [part.strip() for part in value.split(",") if part.strip()]
        if not parts:
            raise argparse.ArgumentTypeError("%s list is empty" % name)
        for part in parts:
            if part not in allowed:
                raise argparse.ArgumentTypeError(
                    "unknown %s %r (known: %s)"
                    % (name, part, ", ".join(allowed)))
        result: List[str] = []
        for part in parts:
            if part not in result:
                result.append(part)
        return result

    return convert


def _picture_factor_type(value: str) -> float:
    try:
        parsed = float(value)
    except ValueError:
        raise argparse.ArgumentTypeError("invalid number: %r" % value)
    if not 0 <= parsed <= 4:
        raise argparse.ArgumentTypeError(
            "picture factor must be between 0 and 4 (got %s)" % value)
    return parsed


def _baseline_ref_type(value: str) -> str:
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._/-]*", value):
        raise argparse.ArgumentTypeError(
            "invalid baseline ref %r (letters, digits, '.', '_', "
            "'-' and '/' only)" % value)
    return value


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="vlacky.py",
        description="Vlacky developer tools: the read-only 'doctor' "
        "environment check, the opt-in 'test' runner (Stage B; the "
        "PowerShell runner in tests/run.ps1 remains the default) and "
        "the opt-in Stage C jobs (simulate-building, simulate-play, "
        "performance-probe, capture).",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)
    doctor = subparsers.add_parser(
        "doctor", help="check Git, project, native Godot and optional display/export"
    )
    doctor.add_argument(
        "--root",
        default=None,
        help="project root (default: the repository containing tools/)",
    )
    doctor.add_argument(
        "--godot",
        default=None,
        help="Godot executable path (overrides GODOT_CONSOLE and PATH)",
    )
    doctor.add_argument("--json", action="store_true", help="print JSON instead of text")
    doctor.add_argument(
        "--strict",
        action="store_true",
        help="treat warnings as failures (exit 1)",
    )
    doctor.add_argument(
        "--android",
        action="store_true",
        help="also check the Android build prerequisites (JDK 17, "
        "Android SDK/platform/build-tools, Android templates); "
        "read-only, never invokes adb, missing prerequisites FAIL",
    )
    doctor.add_argument(
        "--jdk",
        default=None,
        help="JDK 17 root for --android (wins over JAVA_HOME/discovery)",
    )
    doctor.add_argument(
        "--sdk",
        default=None,
        help="Android SDK root for --android (wins over "
        "ANDROID_HOME/ANDROID_SDK_ROOT/discovery)",
    )

    def add_timeout_scale(job_parser) -> None:
        job_parser.add_argument(
            "--timeout-scale", type=_timeout_scale_type, default=None,
            metavar="N",
            help="multiply the default wall-clock limits for work on "
            "this CPU (per-suite/import limits, simulation/probe/"
            "capture defaults, the Android build guard) by N, a finite "
            "number from 1 to 10; wins over the VLACKY_TIMEOUT_SCALE "
            "environment variable (default: env value, else 1). An "
            "explicit --timeout-seconds stays absolute; phone-side "
            "device/benchmark limits are not scaled")

    add_timeout_scale(doctor)
    import vlacky_android
    import vlacky_runner

    test = subparsers.add_parser(
        "test",
        help="run Godot test suites (opt-in Stage B runner; tests/run.ps1 "
        "remains the default)",
    )
    test.add_argument(
        "--root",
        default=None,
        help="project root (default: the repository containing tools/)",
    )
    test.add_argument(
        "--godot",
        default=None,
        help="Godot executable path (overrides GODOT_CONSOLE and PATH)",
    )
    test.add_argument(
        "--profile",
        default="Quick",
        choices=list(vlacky_runner.PROFILES),
        help="test profile (default: Quick)",
    )
    test.add_argument(
        "--suite",
        action="append",
        type=_suite_list_type,
        default=None,
        metavar="NAME[,NAME...]",
        help="custom suite selection instead of a profile (repeatable)",
    )
    test.add_argument(
        "--jobs",
        type=int,
        choices=(1, 2, 3, 4),
        default=3,
        help="parallel workers, 1-4 (default: 3)",
    )
    test.add_argument(
        "--timeout-seconds",
        type=_timeout_seconds_type,
        default=0,
        metavar="S",
        help="override all suite limits; 0 = per-suite defaults",
    )
    test.add_argument(
        "--list",
        action="store_true",
        help="print profiles and their suites, then exit",
    )
    add_timeout_scale(test)

    def add_common(job_parser, xvfb_relevant: bool = True) -> None:
        job_parser.add_argument(
            "--root", default=None,
            help="project root (default: the repository containing tools/)")
        job_parser.add_argument(
            "--godot", default=None,
            help="Godot executable path (overrides GODOT_CONSOLE and PATH)")
        if xvfb_relevant:
            job_parser.add_argument(
                "--xvfb", choices=("auto", "always", "never"),
                default="auto",
                help="virtual display for windowed runs on Linux: auto "
                "(display if present, else xvfb-run), always, or never")

    building = subparsers.add_parser(
        "simulate-building",
        help="exploratory building simulation (opt-in Stage C; "
        "tools/simulate_building.ps1 remains the default)")
    add_common(building, xvfb_relevant=False)
    building.add_argument(
        "--seeds", type=_int_list_type, default=None, metavar="N[,N...]",
        help="comma-separated seeds (default: 731,2026,42)")
    building.add_argument(
        "--steps", type=_ranged_int_type("steps", 2, 1000), default=60,
        help="random operations per seed, 2-1000 (default: 60)")
    building.add_argument(
        "--replay", default=None, help="replay JSON file to play back")
    building.add_argument(
        "--render", action="store_true",
        help="run in a real window instead of headless")
    building.add_argument("--self-test", action="store_true",
                          help="verify the simulation harness itself")
    building.add_argument(
        "--profile-roads", action="store_true",
        help="also record per-operation road timings (road-profile.json)")
    building.add_argument(
        "--xvfb", choices=("auto", "always", "never"), default="auto",
        help="virtual display for --render on Linux without a display")
    building.add_argument(
        "--timeout-seconds", type=_ranged_int_type("timeout", 1, 1800),
        default=None, metavar="S",
        help="wall-clock limit (default: 120, scaled unless given)")
    add_timeout_scale(building)

    play = subparsers.add_parser(
        "simulate-play",
        help="exploratory live-play simulation (opt-in Stage C; "
        "tools/simulate_play.ps1 remains the default)")
    add_common(play, xvfb_relevant=False)
    play.add_argument(
        "--seeds", type=_int_list_type, default=None, metavar="N[,N...]",
        help="comma-separated seeds (default: 101,2026,731)")
    play.add_argument(
        "--steps", type=_ranged_int_type("steps", 2, 500), default=30,
        help="random operations per seed, 2-500 (default: 30)")
    play.add_argument(
        "--profile", choices=list(vlacky_runner.PLAY_PROFILES),
        default=None,
        help="play profile (default: town, or the replay's profile)")
    play.add_argument(
        "--watch-seconds", type=_ranged_int_type("watch seconds", 0, 3600),
        default=0, metavar="S",
        help="presets only: pure watch of game-time seconds (default: 0)")
    play.add_argument(
        "--preset-kinds",
        type=_choice_list_type("preset kind", vlacky_runner.PRESET_KINDS),
        default=None, metavar="K[,K...]",
        help="presets only: finished worlds per seed (default: all three)")
    play.add_argument(
        "--replay", default=None, help="replay JSON file to play back")
    play.add_argument("--self-test", action="store_true",
                      help="verify the simulation harness itself")
    play.add_argument(
        "--windowed", action="store_true",
        help="run in a real window instead of headless")
    play.add_argument(
        "--xvfb", choices=("auto", "always", "never"), default="auto",
        help="virtual display for --windowed on Linux without a display")
    play.add_argument(
        "--timeout-seconds", type=_ranged_int_type("timeout", 1, 1800),
        default=None, metavar="S",
        help="wall-clock limit (default: 180, scaled unless given)")
    add_timeout_scale(play)

    probe = subparsers.add_parser(
        "performance-probe",
        help="real-PC CPU/performance probe (opt-in Stage C; "
        "tools/performance_probe.ps1 remains the default)")
    add_common(probe)
    probe.add_argument(
        "--baseline-ref", type=_baseline_ref_type, default=None,
        metavar="REF",
        help="grade this ref's landscape.gd against the current tree")
    probe.add_argument(
        "--extended", action="store_true",
        help="also probe play, saving, building previews and navigation")
    probe.add_argument(
        "--headless", action="store_true",
        help="run headless (diagnostic only; timings are not frame times)")
    probe.add_argument(
        "--timeout-seconds", type=_ranged_int_type("timeout", 1, 1800),
        default=None, metavar="S",
        help="wall-clock limit (default: 180, scaled unless given)")
    add_timeout_scale(probe)

    capture = subparsers.add_parser(
        "capture",
        help="PNG captures of the finished worlds in a real window, "
        "plus a local HTML gallery (opt-in Stage C)")
    add_common(capture)
    capture.add_argument(
        "--kinds",
        type=_choice_list_type("capture kind",
                               vlacky_runner.CAPTURE_KINDS),
        default=None, metavar="K[,K...]",
        help="finished worlds (default: village,town,waterside)")
    capture.add_argument(
        "--seeds", type=_int_list_type, default=None, metavar="N[,N...]",
        help="world seeds per kind (default: 1)")
    capture.add_argument(
        "--shots",
        type=_choice_list_type("capture shot", vlacky_runner.CAPTURE_SHOTS),
        default=None, metavar="S[,S...]",
        help="shots per world: map, open, street, over "
        "(default: map,over)")
    capture.add_argument(
        "--season", choices=list(vlacky_runner.CAPTURE_SEASONS),
        default=None, help="season for the pictures")
    capture.add_argument(
        "--phase", choices=list(vlacky_runner.CAPTURE_PHASES),
        default=None, help="day phase for the pictures")
    capture.add_argument(
        "--tag", default=None,
        help="filename tag, e.g. winter (letters, digits, '.', '_', '-')")
    capture.add_argument(
        "--live", type=float, default=0.0, metavar="SECONDS",
        help="let every world live this many game-time seconds first")
    capture.add_argument(
        "--timeout-seconds", type=_ranged_int_type("timeout", 1, 1800),
        default=None, metavar="S",
        help="wall-clock limit (default: 300, scaled unless given)")
    add_timeout_scale(capture)

    build = subparsers.add_parser(
        "build",
        help="build an Android APK (opt-in Stage D1; tools/android.ps1 "
        "remains the default and stays untouched)")
    build.add_argument("--platform", required=True, choices=("android",),
                       help="target platform (only android is ported)")
    build.add_argument("--root", default=None,
                       help="project root (default: repository with tools/)")
    build.add_argument("--godot", default=None,
                       help="Godot executable path (overrides "
                       "GODOT_CONSOLE and PATH)")
    build.add_argument("--jdk", default=None,
                       help="JDK 17 root (overrides JAVA_HOME/discovery)")
    build.add_argument("--sdk", default=None,
                       help="Android SDK root (overrides "
                       "ANDROID_HOME/ANDROID_SDK_ROOT/discovery)")
    build.add_argument("--variant", choices=list(vlacky_android.VARIANTS),
                       default="game",
                       help="APK variant (default: game; the crash, "
                       "shadow and upload probes stay PowerShell-only)")
    build.add_argument("--signing", choices=list(
        vlacky_android.SIGNING_MODES), default="debug",
        help="debug (default), unsigned release, or keystore release "
        "(keystore path/alias and exactly one password source only from "
        "VLACKY_ANDROID_KEYSTORE_* environment variables)")
    build.add_argument("--architecture",
                       choices=list(vlacky_android.ARCHITECTURES),
                       default="arm64", help="CPU architecture")
    build.add_argument("--rendering-method",
                       choices=list(vlacky_android.RENDERING_METHODS),
                       default="", help="renderer baked into this build only")
    build.add_argument("--picture-factor",
                       type=_picture_factor_type, default=0.0, metavar="N",
                       help="fixed picture factor 0-4 for the build "
                       "(0 = project default)")
    build.add_argument("--walk-mode", choices=list(
        vlacky_android.WALK_MODES), default="",
        help="walk-probe only: baked walk variant")
    build.add_argument("--walk-limit", choices=list(
        vlacky_android.WALK_LIMITS), default="",
        help="walk-probe only: baked animated-character limit")
    build.add_argument("--version", default=None,
                       help="version x.y.z (default: updates/release.json)")
    build.add_argument("--output", default=None,
                       help="APK output path (default: a fresh temp path)")
    build.add_argument("--timeout-seconds",
                       type=_ranged_int_type("timeout", 1, 86400),
                       default=None,
                       metavar="S",
                       help="per-Godot-call guard in seconds "
                       "(default: 1200, the PowerShell 20-minute guard, "
                       "scaled unless given)")
    add_timeout_scale(build)

    templates = subparsers.add_parser(
        "templates",
        help="install the Android export templates from the pinned "
        "official archive (opt-in Stage D1)")
    templates.add_argument("--platform", choices=("android",),
                           default="android",
                           help="template set (only android is ported)")
    templates.add_argument("--archive", default=None,
                           help="local .tpz archive to install instead of "
                           "downloading (still SHA-512 verified first)")
    templates.add_argument("--godot", default=None,
                           help="Godot executable used only to resolve the "
                           "templates version (default: GODOT_CONSOLE/PATH)")
    add_timeout_scale(templates)

    import vlacky_device

    device_parser = subparsers.add_parser(
        "device",
        help="read-only Android device identity and installed benchmark "
        "evidence (Stage D2; takes the device lock)")
    device_parser.add_argument("--device", required=True,
                               help="adb serial or ip:port (always required)")
    device_parser.add_argument("--adb-server", default=None,
                               metavar="HOST:PORT|windows",
                               help="remote adb server, passed explicitly "
                               "with -H/-P (version-checked before use); "
                               "windows: from WSL, the one on Windows")
    device_parser.add_argument("--godot", default=None,
                               help="Godot executable path for tool resolution")
    device_parser.add_argument("--jdk", default=None,
                               help="JDK 17 root for tool resolution")
    device_parser.add_argument("--sdk", default=None,
                               help="Android SDK root (its adb is the only "
                               "adb used)")

    install = subparsers.add_parser(
        "install",
        help="install a benchmark-package APK in place with a signing-"
        "certificate guard (Stage D2; the real game stays in "
        "tools/install-android.ps1)")
    install.add_argument("--device", required=True,
                         help="adb serial or ip:port (always required)")
    install.add_argument("--apk", required=True,
                         help="benchmark APK (package cz.vlacky.hra.benchmark)")
    install.add_argument("--adb-server", default=None,
                         metavar="HOST:PORT|windows",
                         help="remote adb server, passed explicitly with "
                         "-H/-P (version-checked before use); "
                         "windows: from WSL, the one on Windows")
    install.add_argument("--godot", default=None,
                         help="Godot executable path for tool resolution")
    install.add_argument("--jdk", default=None,
                         help="JDK 17 root for tool resolution")
    install.add_argument("--sdk", default=None,
                         help="Android SDK root (its adb/aapt/apksigner)")

    benchmark = subparsers.add_parser(
        "benchmark",
        help="run an Android benchmark on a locked device (Stage D2; "
        "ports performance_android.ps1 and experiment-3d-android.ps1)")
    benchmark.add_argument("--device", required=True,
                           help="adb serial or ip:port (always required)")
    benchmark.add_argument("--kind", required=True,
                           choices=("performance", "view3d"),
                           help="benchmark kind")
    benchmark.add_argument("--keep-installed", action="store_true",
                           help="required explicit flag: the benchmark "
                           "package stays installed (never uninstalled)")
    benchmark.add_argument("--apk", default=None,
                           help="benchmark APK to install/use (default: "
                           "build through Stage D1)")
    benchmark.add_argument("--reuse-installed", action="store_true",
                           help="view3d only: reuse the exact installed "
                           "APK hash, or install the supplied APK in place")
    benchmark.add_argument("--timeout-seconds", type=int, default=None,
                           metavar="S",
                           help="performance: 30-300 (default 180); "
                           "view3d: 30-900 (default per profile); "
                           "measured on the phone, never scaled")
    add_timeout_scale(benchmark)
    benchmark.add_argument("--expected-cases",
                           type=_ranged_int_type("expected cases", 1, 100),
                           default=None, metavar="N",
                           help="performance only, for an APK with another "
                           "probe scene: check only this number of cases "
                           "(default: exactly the cases and metrics of "
                           "tools/performance_scene.gd)")
    benchmark.add_argument("--signing",
                           choices=list(vlacky_android.SIGNING_MODES),
                           default="debug",
                           help="signing for the built APK (default debug)")
    benchmark.add_argument("--rendering-method",
                           choices=list(vlacky_android.RENDERING_METHODS),
                           default="", help="renderer baked into a built APK")
    benchmark.add_argument("--picture-factor", type=_picture_factor_type,
                           default=0.0, metavar="N",
                           help="fixed picture factor 0-4 for a built APK")
    benchmark.add_argument("--profile", action="append", default=[],
                           metavar="NAME",
                           help="view3d only, repeatable or comma-separated: "
                           "gameplay, drive_preset, preset_build, "
                           "train_signals, drive_lift, drive_wash, "
                           "hitch_gameplay (other profiles stay "
                           "PowerShell-only)")
    benchmark.add_argument("--fixture",
                           choices=list(vlacky_device.VIEW3D_FIXTURES),
                           default="demo", help="view3d only: world fixture")
    benchmark.add_argument("--measure-seconds", type=float, default=0.0,
                           metavar="S",
                           help="hitch_gameplay/gameplay: measure seconds")
    benchmark.add_argument("--hitch-threshold", type=float, default=0.0,
                           metavar="MS",
                           help="hitch_gameplay: hitch threshold in ms")
    benchmark.add_argument("--hitch-views",
                           choices=("near", "cab", "both", "map", "overview"),
                           default="both",
                           help="hitch_gameplay: views to record "
                                "(overview: finished worlds only)")
    benchmark.add_argument("--hitch-no-probes", action="store_true",
                           help="hitch_gameplay: probe-free recorder")
    benchmark.add_argument("--hitch-walk-limit",
                           choices=list(vlacky_android.WALK_LIMITS),
                           default="", help="hitch_gameplay: walk limit")
    benchmark.add_argument("--hitch-shadows", choices=("on", "off"),
                           default="",
                           help="hitch_gameplay: shadows on/off")
    benchmark.add_argument("--hitch-traffic-off", action="store_true",
                           help="hitch_gameplay: pause traffic")
    benchmark.add_argument("--hitch-viewport-scale", type=float, default=1.0,
                           metavar="F",
                           help="hitch_gameplay: viewport scale below 1")
    benchmark.add_argument("--adb-server", default=None,
                           metavar="HOST:PORT|windows",
                           help="remote adb server, passed explicitly with "
                           "-H/-P (version-checked before use); "
                           "windows: from WSL, the one on Windows")
    benchmark.add_argument("--root", default=None,
                           help="project root (default: repository with tools/)")
    benchmark.add_argument("--godot", default=None,
                           help="Godot executable path for tool resolution")
    benchmark.add_argument("--jdk", default=None,
                           help="JDK 17 root for tool resolution")
    benchmark.add_argument("--sdk", default=None,
                           help="Android SDK root (its adb/aapt/apksigner)")
    return parser


def main(
    argv: Optional[Sequence[str]] = None,
    *,
    environ: Optional[Mapping[str, str]] = None,
    platform_name: Optional[str] = None,
    which: Optional[WhichCommand] = None,
    run_cmd: Optional[RunCommand] = None,
    user_reader: Optional[Callable[[], str]] = None,
    version_info: Optional[Sequence[int]] = None,
    runner_backend=None,
    runner_git_runner=None,
    runner_conflict_scanner=None,
    runner_godot_version_func=None,
    android_backend=None,
    android_git_runner=None,
    android_version_runner=None,
    android_fetcher=None,
    device_adb_override=None,
    device_lock_backend="auto",
    device_lock_temp_root=None,
    device_tool_runner=None,
    device_sleep=None,
    device_monotonic=None,
    device_server_checker=None,
) -> int:
    parser = build_parser()
    args = parser.parse_args(list(argv) if argv is not None else None)

    def resolved_scale() -> float:
        # CLI option wins over VLACKY_TIMEOUT_SCALE; an invalid value
        # from either source is a usage error (exit 2), never ignored.
        try:
            return resolve_timeout_scale(
                getattr(args, "timeout_scale", None),
                os.environ if environ is None else environ)
        except ValueError as exc:
            parser.error(str(exc))
            raise AssertionError("unreachable")  # parser.error exits
    if getattr(args, "root", None):
        root = Path(args.root).expanduser().resolve()
    else:
        root = Path(__file__).resolve().parent.parent
    if args.command == "test":
        import vlacky_runner

        scale = resolved_scale()
        if args.list:
            sys.stdout.write(vlacky_runner.format_profile_list())
            return 0
        suites: Optional[List[str]] = None
        if args.suite:
            suites = [name for group in args.suite for name in group]
        return vlacky_runner.run_tests(
            root,
            profile=args.profile,
            suites=suites,
            jobs=args.jobs,
            timeout_seconds=args.timeout_seconds,
            timeout_scale=scale,
            godot_override=args.godot,
            environ=environ,
            platform_name=platform_name,
            which=which,
            user_reader=user_reader,
            backend=runner_backend,
            git_runner=runner_git_runner,
            conflict_scanner=runner_conflict_scanner,
            godot_version_func=runner_godot_version_func,
        )
    if args.command in ("simulate-building", "simulate-play",
                        "performance-probe", "capture"):
        import vlacky_runner

        common = dict(
            godot_override=args.godot, environ=environ,
            platform_name=platform_name, which=which,
            user_reader=user_reader, backend=runner_backend,
            git_runner=runner_git_runner,
            conflict_scanner=runner_conflict_scanner,
            godot_version_func=runner_godot_version_func,
            timeout_scale=resolved_scale())
        if args.command == "simulate-building":
            return vlacky_runner.run_simulate_building(
                root, seeds=args.seeds, steps=args.steps,
                replay=args.replay, render=args.render,
                self_test=args.self_test, profile_roads=args.profile_roads,
                timeout_seconds=args.timeout_seconds, xvfb=args.xvfb,
                **common)
        if args.command == "simulate-play":
            return vlacky_runner.run_simulate_play(
                root, seeds=args.seeds, steps=args.steps,
                profile=args.profile, watch_seconds=args.watch_seconds,
                preset_kinds=args.preset_kinds or (),
                replay=args.replay, self_test=args.self_test,
                windowed=args.windowed, xvfb=args.xvfb,
                timeout_seconds=args.timeout_seconds, **common)
        if args.command == "performance-probe":
            return vlacky_runner.run_performance_probe(
                root, baseline_ref=args.baseline_ref,
                extended=args.extended, headless=args.headless,
                timeout_seconds=args.timeout_seconds, xvfb=args.xvfb,
                **common)
        return vlacky_runner.run_capture(
            root, kinds=args.kinds, seeds=args.seeds, shots=args.shots,
            season=args.season or "", phase=args.phase or "",
            tag=args.tag or "", live=args.live,
            timeout_seconds=args.timeout_seconds, xvfb=args.xvfb, **common)
    if args.command == "build":
        import vlacky_android

        return vlacky_android.run_android_build(
            root, variant=args.variant, signing=args.signing,
            architecture=args.architecture,
            rendering_method=args.rendering_method,
            picture_factor=args.picture_factor, walk_mode=args.walk_mode,
            walk_limit=args.walk_limit, version=args.version,
            output=args.output, godot_override=args.godot,
            jdk_override=args.jdk, sdk_override=args.sdk,
            timeout_seconds=args.timeout_seconds,
            timeout_scale=resolved_scale(), environ=environ,
            platform_name=platform_name, which=which,
            user_reader=user_reader, version_runner=android_version_runner,
            backend=android_backend, git_runner=android_git_runner,
            fetcher=android_fetcher)
    if args.command == "templates":
        import vlacky_android

        return vlacky_android.run_templates(
            archive=args.archive, godot_override=args.godot,
            timeout_scale=resolved_scale(),
            environ=environ, platform_name=platform_name, which=which,
            user_reader=user_reader, version_runner=android_version_runner,
            fetcher=android_fetcher)
    if args.command in ("device", "install", "benchmark"):
        import vlacky_device

        common = dict(
            device=args.device, server=args.adb_server,
            godot_override=args.godot, jdk_override=args.jdk,
            sdk_override=args.sdk, environ=environ,
            platform_name=platform_name, which=which,
            user_reader=user_reader, version_runner=android_version_runner,
            adb_override=device_adb_override,
            lock_backend=device_lock_backend,
            lock_temp_root=device_lock_temp_root,
            server_checker=device_server_checker,
            retry_delay=0.0 if device_sleep is not None else 0.7)
        if args.command == "device":
            return vlacky_device.run_device(**common)
        if args.command == "install":
            return vlacky_device.run_install(
                apk=args.apk, tool_runner=device_tool_runner, **common)
        profiles = []
        for item in args.profile or []:
            profiles.extend(p for p in str(item).split(",") if p)
        hitch = vlacky_device.HitchOptions(
            measure_seconds=args.measure_seconds,
            hitch_threshold=args.hitch_threshold,
            hitch_views=args.hitch_views,
            hitch_no_probes=args.hitch_no_probes,
            hitch_walk_limit=args.hitch_walk_limit,
            hitch_shadows=args.hitch_shadows,
            hitch_traffic_off=args.hitch_traffic_off,
            hitch_viewport_scale=args.hitch_viewport_scale)
        return vlacky_device.run_benchmark(
            root=root, kind=args.kind, keep_installed=args.keep_installed,
            apk=args.apk, reuse_installed=args.reuse_installed,
            timeout_seconds=args.timeout_seconds,
            timeout_scale=resolved_scale(),
            expected_cases=args.expected_cases, signing=args.signing,
            rendering_method=args.rendering_method,
            picture_factor=args.picture_factor,
            profiles=tuple(profiles) if profiles else ("gameplay",),
            fixture=args.fixture, hitch=hitch, backend=android_backend,
            git_runner=android_git_runner, fetcher=android_fetcher,
            tool_runner=device_tool_runner,
            sleep=device_sleep or vlacky_device.time.sleep,
            monotonic=device_monotonic or vlacky_device.time.monotonic,
            **common)
    if args.command != "doctor":  # pragma: no cover - argparse enforces this
        parser.error("unknown command %r" % args.command)
    result = run_doctor(
        root,
        godot_override=args.godot,
        environ=environ,
        platform_name=platform_name,
        which=which,
        run_cmd=run_cmd,
        user_reader=user_reader,
        version_info=version_info,
        android=args.android,
        jdk_override=args.jdk,
        sdk_override=args.sdk,
        timeout_scale=resolved_scale(),
    )
    if args.json:
        sys.stdout.write(format_json(result, strict=args.strict))
    else:
        sys.stdout.write(format_text(result, strict=args.strict))
    return exit_code(result, strict=args.strict)


if __name__ == "__main__":
    raise SystemExit(main())
