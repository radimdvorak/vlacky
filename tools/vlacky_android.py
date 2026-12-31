#!/usr/bin/env python3
"""Shared Python Android build tooling (opt-in, standard library only).

Stage D1 ports the build half of the PowerShell Android tooling so one
implementation works on Windows, native Linux and WSL2. The PowerShell
scripts stay the default and stay byte-identical:
``tools/android.ps1``, ``tools/android-common.ps1`` (tool resolution),
``tools/build-android-plugin.ps1``, ``tools/sentry-sdk.ps1`` and
``tools/export-templates.ps1`` are the sources of truth mirrored here.

Commands (wired in ``tools/vlacky.py``):

    python tools/vlacky.py doctor --android [--jdk PATH] [--sdk PATH]
    python tools/vlacky.py build --platform android [--variant NAME]
        [--signing debug|unsigned|keystore] [--architecture arm64|x86_64]
        [--rendering-method METHOD] [--picture-factor N]
        [--walk-mode MODE] [--walk-limit N] [--version x.y.z]
        [--output PATH] [--godot PATH] [--jdk PATH] [--sdk PATH]
        [--root PATH] [--timeout-seconds S]
    python tools/vlacky.py templates --platform android [--archive TPZ]
        [--godot PATH]

``doctor --android`` is read-only and never invokes adb (it only checks
that ``platform-tools/adb`` exists). The build never invokes adb either:
installing/measuring on a device is Stage D2, not implemented here.

Deliberately PowerShell-only (not ported): the crash, shadow and upload
probes and ``-WriteGradleVerification`` (``tools/gradle-verification.ps1``
regenerates the pinned Gradle checksums on Windows).

Signing secrets: with ``--signing keystore`` the keystore path, alias and
password are read only from the environment variables
``VLACKY_ANDROID_KEYSTORE_PATH``, ``VLACKY_ANDROID_KEYSTORE_ALIAS`` and
exactly one of ``VLACKY_ANDROID_KEYSTORE_PASSWORD`` (the password itself)
or ``VLACKY_ANDROID_KEYSTORE_PASSWORD_FILE`` (a path this tool reads; only
a trailing CR/LF is stripped from the file content). There is no default
or implicit location: without the explicit variables, ``keystore`` is a
usage error. On POSIX a keystore or password file readable by group or
others, or not owned by the current user, is refused. The secrets are
never accepted from argv, never logged and never put in results; they are
stripped from every child environment except the Godot export call,
which receives them as the ``GODOT_ANDROID_KEYSTORE_RELEASE_*`` variables
Godot reads. This module never reads, copies or looks for the real
keystore or password on its own, and never looks into the production
signing directory used by the PowerShell scripts
(``%LOCALAPPDATA%\\Vlacky\\signing``); the ``keystore`` path is whatever
the caller put in the environment variable. The update-feed private key
from that directory is not needed for APK signing and must not be copied
to where these variables point.

Exit codes: 0 = success, 1 = build/environment failure, 2 = usage error,
130 = interrupted (owned process trees are stopped first).
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import secrets
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import zipfile
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable, List, Mapping, Optional, Sequence, Tuple
from urllib import request as _urlrequest

sys.dont_write_bytecode = True

import vlacky  # noqa: E402
import vlacky_runner as runner  # noqa: E402

EXIT_PASS = 0
EXIT_FAIL = 1
EXIT_USAGE = 2
EXIT_INTERRUPTED = 130

DEFAULT_GODOT_TIMEOUT_SECONDS = 1200

APK_BUILD_RECORD_FORMAT = "vlacky-apk-build-record/1"
ANDROID_PACKAGE = "cz.vlacky.hra"
BENCHMARK_PACKAGE = "cz.vlacky.hra.benchmark"

VARIANTS: Tuple[str, ...] = (
    "game", "performance-probe", "view3d-probe", "walk-probe",
    "game-benchmark")
SIGNING_MODES: Tuple[str, ...] = ("debug", "unsigned", "keystore")
# Measurement probes always export the release engine template,
# whatever key signs the APK afterwards (fix item 18): debug-template
# timings are not comparable with the PowerShell -Release builds.
PROBE_VARIANTS: Tuple[str, ...] = (
    "performance-probe", "view3d-probe", "walk-probe")
DEBUG_KEYSTORE_ALIAS = "androiddebugkey"
DEBUG_KEYSTORE_PASSWORD = "android"
WALK_MODES: Tuple[str, ...] = (
    "shader", "rigid", "a7", "a7r", "a7s", "a7x", "a7l", "joint", "jointr",
    "scale", "closeup", "a7wish", "a7wish_live", "a7res", "a7res80",
    "a7sync", "a7final")
WALK_LIMITS: Tuple[str, ...] = ("0", "8", "16", "32")
RENDERING_METHODS: Tuple[str, ...] = (
    "gl_compatibility", "mobile", "forward_plus")
RENDERING_FEATURES = {
    "gl_compatibility": "GL Compatibility",
    "mobile": "Mobile",
    "forward_plus": "Forward Plus",
}
ARCHITECTURES: Tuple[str, ...] = ("arm64", "x86_64")

# Signing environment variables (the only accepted source; see module
# docstring). The Godot-side names are what the engine reads for a
# release export.
KEYSTORE_PATH_ENV = "VLACKY_ANDROID_KEYSTORE_PATH"
KEYSTORE_ALIAS_ENV = "VLACKY_ANDROID_KEYSTORE_ALIAS"
KEYSTORE_PASSWORD_ENV = "VLACKY_ANDROID_KEYSTORE_PASSWORD"
KEYSTORE_PASSWORD_FILE_ENV = "VLACKY_ANDROID_KEYSTORE_PASSWORD_FILE"
SIGNING_ENV_VARS: Tuple[str, ...] = (
    KEYSTORE_PATH_ENV, KEYSTORE_ALIAS_ENV, KEYSTORE_PASSWORD_ENV,
    KEYSTORE_PASSWORD_FILE_ENV,
    "GODOT_ANDROID_KEYSTORE_RELEASE_PATH",
    "GODOT_ANDROID_KEYSTORE_RELEASE_USER",
    "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD")

# Download pins. Sentry and the templates keep the PowerShell/workflow
# pins. The godot-lib AAR pin was derived from the AAR already cached by
# tools/build-android-plugin.ps1 on the development machine (the
# PowerShell script itself downloads it unpinned via `gh`); it is a pin
# against that cache, not an independently verified upstream hash.
SENTRY_SDK_VERSION = "2.5.0"
SENTRY_SDK_SHA256 = (
    "32e11abe7adbc180a4dd849ae4345fc15514ca7d5404f6a20433021aecb22beb")
SENTRY_SDK_URL = (
    "https://github.com/getsentry/sentry-godot/releases/download/"
    "2.5.0/sentry-godot-2.5.0%2B96bfb46.zip")
GODOT_LIB_SHA256 = {
    # Verified by the lead against the SHA-256 digest GitHub publishes
    # for the official Godot 4.7.2 godot-lib release asset.
    "4.7.2": "8791eecfe7c96a4de2d188a0bccfe9b83b92589a5a6825847473416a990e8629",
}
# Keep in sync with GODOT_TEMPLATES_SHA512 in .github/workflows/build.yml
# (guarded by a test that fails on drift).
GODOT_TEMPLATES_SHA512 = {
    "4.7.2": (
        "ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f4"
        "0980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079"),
}
ANDROID_TEMPLATE_FILES: Tuple[str, ...] = (
    "android_source.zip", "android_debug.apk", "android_release.apk")

_SINGLE_THREAD_IMPORT = "\n[editor]\n\nimport/use_multiple_threads=false\n"

_VERSION_RE = re.compile(
    r"^(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})$")
_GODOT_STABLE_RE = re.compile(r"^(\d+\.\d+\.\d+)\.stable\b")
_STAGE_NAME_RE = re.compile(r"^vlacky-export-[a-f0-9]{32}$")
_PORTABLE_NAME_RE = re.compile(
    r"^vlacky-godot-\d+\.\d+\.\d+(?:-[a-f0-9]{32})?$")


class AndroidError(Exception):
    """Build/environment failure (exit 1 unless exit_code says otherwise)."""

    def __init__(self, message: str, exit_code: int = EXIT_FAIL) -> None:
        super().__init__(message)
        self.exit_code = exit_code


class AndroidUsageError(AndroidError):
    def __init__(self, message: str) -> None:
        super().__init__(message, exit_code=EXIT_USAGE)


class _Interrupted(Exception):
    pass


def get_release_code(version: str) -> int:
    """Port of Get-ReleaseCode (tools/android-common.ps1)."""
    match = _VERSION_RE.match(version or "")
    if not match:
        raise AndroidUsageError(
            "version must be x.y.z; each part 0-999 without leading zeros "
            "(got %r)" % (version,))
    code = (int(match.group(1)) * 1000000 + int(match.group(2)) * 1000
            + int(match.group(3)))
    if code <= 1:
        raise AndroidUsageError(
            "use a version of at least 0.0.2 (the original debug APK had "
            "code 1)")
    return code


def validate_build_options(*, variant: str, signing: str,
                           architecture: str, rendering_method: str,
                           picture_factor: float, walk_mode: str,
                           walk_limit: str) -> None:
    """Mirror the android.ps1 combination rules for the ported variants.

    PowerShell expresses release builds with ``-Release`` plus the
    ``-Unsigned`` switch; here ``signing`` carries only the signing
    key. The export build type is decided separately by
    :func:`export_build_type` (item 18): probes always export the
    release template, game-benchmark the debug template, game a
    debug export for debug signing and release otherwise. The
    crash/shadow/upload probes stay PowerShell-only, so their
    mutual-exclusion rules have no Python counterpart.
    """
    if variant not in VARIANTS:
        raise AndroidUsageError("unknown variant %r (known: %s)"
                                % (variant, ", ".join(VARIANTS)))
    if signing not in SIGNING_MODES:
        raise AndroidUsageError("unknown signing mode %r (known: %s)"
                                % (signing, ", ".join(SIGNING_MODES)))
    if architecture not in ARCHITECTURES:
        raise AndroidUsageError("unknown architecture %r (known: %s)"
                                % (architecture, ", ".join(ARCHITECTURES)))
    if rendering_method and rendering_method not in RENDERING_METHODS:
        raise AndroidUsageError(
            "unknown rendering method %r (known: %s)"
            % (rendering_method, ", ".join(RENDERING_METHODS)))
    if not 0 <= picture_factor <= 4:
        raise AndroidUsageError(
            "picture factor must be between 0 and 4 (got %r)"
            % (picture_factor,))
    if walk_mode and walk_mode not in WALK_MODES:
        raise AndroidUsageError("unknown walk mode %r (known: %s)"
                                % (walk_mode, ", ".join(WALK_MODES)))
    if walk_limit and walk_limit not in WALK_LIMITS:
        raise AndroidUsageError("unknown walk limit %r (known: %s)"
                                % (walk_limit, ", ".join(WALK_LIMITS)))
    release = signing in ("unsigned", "keystore")
    if variant == "game-benchmark" and release:
        raise AndroidUsageError(
            "game-benchmark is a debug package; combine it with "
            "--signing debug (it signs with the debug key so a seeded "
            "test world can be copied in with run-as)")
    if signing == "unsigned" and variant != "game":
        raise AndroidUsageError(
            "unsigned is only for a standalone release APK; use it with "
            "the game variant and no probe")
    if variant != "walk-probe" and (walk_mode or walk_limit):
        raise AndroidUsageError(
            "--walk-mode/--walk-limit only apply to --variant walk-probe")


# --- Paths, platform names and tool discovery ------------------------------
# Discovery mirrors Resolve-AndroidTools (tools/android-common.ps1) with
# Linux equivalents. It only stats files: doctor never runs javac or adb.


def temp_root(environ: Mapping[str, str]) -> Path:
    for name in ("TMPDIR", "TEMP", "TMP"):
        value = (environ.get(name) or "").strip()
        if value:
            return Path(value).expanduser().resolve()
    return Path(tempfile.gettempdir()).resolve()


def _exe_name(stem: str, platform_name: str) -> str:
    return stem + (".exe" if platform_name == "win32" else "")


def _join_exe(directory: Path, stem: str, platform_name: str) -> Path:
    return directory / _exe_name(stem, platform_name)


def templates_dir(environ: Mapping[str, str], platform_name: str,
                  version: str) -> Path:
    """Export-templates directory for one Godot x.y.z version."""
    version_dir = "%s.stable" % version
    if platform_name == "win32":
        appdata = environ.get("APPDATA") or ""
        base = Path(appdata) if appdata else Path.home() / "AppData" / "Roaming"
        return base / "Godot" / "export_templates" / version_dir
    return (runner.xdg_data_home(environ) / "godot" / "export_templates"
            / version_dir)


def download_cache_dir(environ: Mapping[str, str],
                       platform_name: str) -> Path:
    """Per-user download cache root (fix A: never under shared /tmp).

    Windows: ``%LOCALAPPDATA%\\Vlacky\\cache``; elsewhere
    ``${XDG_CACHE_HOME:-~/.cache}/vlacky``. The directory itself is
    created owner-only (0700) and is the only directory whose
    ownership/symlink state is checked before use.
    """
    if platform_name == "win32":
        local = environ.get("LOCALAPPDATA") or ""
        base = Path(local) if local else \
            Path(environ.get("HOME") or Path.home()) / "AppData" / "Local"
        return base / "Vlacky" / "cache"
    xdg = (environ.get("XDG_CACHE_HOME") or "").strip()
    if xdg:
        base = Path(xdg).expanduser()
    else:
        base = Path(environ.get("HOME") or Path.home()) / ".cache"
    return base / "vlacky"


def debug_keystore_path(environ: Mapping[str, str],
                        platform_name: str) -> Path:
    """Godot's per-platform debug keystore (created only when missing)."""
    if platform_name == "win32":
        appdata = environ.get("APPDATA") or ""
        base = Path(appdata) if appdata else Path.home() / "AppData" / "Roaming"
        return base / "Godot" / "keystores" / "debug.keystore"
    return (runner.xdg_data_home(environ) / "godot" / "keystores"
            / "debug.keystore")


def machine_config_path(environ: Mapping[str, str],
                        platform_name: str) -> Optional[Path]:
    """%LOCALAPPDATA%\\Vlacky\\android-tools.json (Windows only, as in PS)."""
    if platform_name != "win32":
        return None
    local = environ.get("LOCALAPPDATA") or ""
    if not local:
        return None
    return Path(local) / "Vlacky" / "android-tools.json"


def _read_machine_config(environ: Mapping[str, str],
                         platform_name: str) -> dict:
    path = machine_config_path(environ, platform_name)
    if path is None:
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def _is_windows_drive_mount(path) -> bool:
    normalized = str(path).replace("\\", "/")
    return re.match(r"/mnt/[A-Za-z](/|$)", normalized) is not None


def _valid_jdk(candidate: str, platform_name: str) -> bool:
    if not candidate:
        return False
    root = Path(candidate).expanduser()
    if platform_name.startswith("linux") and _is_windows_drive_mount(root):
        return False
    if not _join_exe(root / "bin", "javac", platform_name).is_file():
        return False
    try:
        release = (root / "release").read_text(encoding="utf-8",
                                               errors="replace")
    except OSError:
        return False
    return re.search(r"(?m)^JAVA_VERSION=\"17\.", release) is not None


def _jdk_candidates(explicit: Optional[str], environ: Mapping[str, str],
                    platform_name: str, machine: Mapping[str, str]) -> List[str]:
    candidates: List[str] = []
    if explicit:
        candidates.append(explicit)
    candidates.append(environ.get("JAVA_HOME") or "")
    # The saved config only fills an unset slot, as in Resolve-AndroidTools.
    if not explicit and not environ.get("JAVA_HOME"):
        saved = machine.get("Jdk")
        if saved:
            candidates.append(str(saved))
    if platform_name == "win32":
        local = environ.get("LOCALAPPDATA") or ""
        if local:
            candidates.append(str(Path(local) / "Vlacky" / "tools" / "jdk-17"))
        program_files = environ.get("ProgramFiles") or r"C:\Program Files"
        for parent_name in ("Eclipse Adoptium", "Microsoft", "Java"):
            parent = Path(program_files) / parent_name
            try:
                children = sorted(p for p in parent.iterdir() if p.is_dir())
            except OSError:
                continue
            candidates.extend(
                str(p) for p in children if "17" in p.name)
    elif platform_name.startswith("linux"):
        jvm = Path("/usr/lib/jvm")
        try:
            children = sorted(p for p in jvm.iterdir() if p.is_dir())
        except OSError:
            children = []
        candidates.extend(str(p) for p in children if "17" in p.name)
    return candidates


def find_jdk(explicit: Optional[str], environ: Mapping[str, str],
             platform_name: str,
             machine: Optional[Mapping[str, str]] = None) -> Optional[str]:
    """First valid JDK 17 in Resolve-AndroidTools order, or None."""
    if machine is None:
        machine = _read_machine_config(environ, platform_name)
    for candidate in _jdk_candidates(explicit, environ, platform_name,
                                     machine):
        if _valid_jdk(candidate, platform_name):
            return str(Path(candidate).expanduser())
    return None


def _valid_sdk(candidate: str, platform_name: str) -> bool:
    if not candidate:
        return False
    root = Path(candidate).expanduser()
    # A Windows SDK under /mnt/<letter>/ cannot drive a native Linux
    # build; it is rejected, never silently used.
    if platform_name.startswith("linux") and _is_windows_drive_mount(root):
        return False
    return _join_exe(root / "platform-tools", "adb",
                     platform_name).is_file()


def _sdk_candidates(explicit: Optional[str], environ: Mapping[str, str],
                    platform_name: str,
                    machine: Mapping[str, str]) -> List[str]:
    candidates: List[str] = []
    if explicit:
        candidates.append(explicit)
    candidates.append(environ.get("ANDROID_HOME") or "")
    candidates.append(environ.get("ANDROID_SDK_ROOT") or "")
    if (not explicit and not environ.get("ANDROID_HOME")
            and not environ.get("ANDROID_SDK_ROOT")):
        saved = machine.get("Sdk")
        if saved:
            candidates.append(str(saved))
    if platform_name == "win32":
        local = environ.get("LOCALAPPDATA") or ""
        if local:
            candidates.append(str(Path(local) / "Android" / "Sdk"))
        else:
            candidates.append(
                str(Path.home() / "AppData" / "Local" / "Android" / "Sdk"))
    elif platform_name.startswith("linux"):
        home = environ.get("HOME") or str(Path.home())
        candidates.append(str(Path(home) / "Android" / "Sdk"))
    return candidates


def find_sdk(explicit: Optional[str], environ: Mapping[str, str],
             platform_name: str,
             machine: Optional[Mapping[str, str]] = None) -> Optional[str]:
    """First SDK root with platform-tools/adb in discovery order.

    A PATH adb is never considered: only the SDK's own adb counts.
    """
    if machine is None:
        machine = _read_machine_config(environ, platform_name)
    for candidate in _sdk_candidates(explicit, environ, platform_name,
                                     machine):
        if _valid_sdk(candidate, platform_name):
            return str(Path(candidate).expanduser())
    return None


def find_platform(sdk: str) -> Optional[Path]:
    """Highest platforms/android-NN directory, or None."""
    platforms = Path(sdk) / "platforms"
    best: Optional[Tuple[int, Path]] = None
    try:
        children = list(platforms.iterdir())
    except OSError:
        return None
    for child in children:
        match = re.fullmatch(r"android-(\d+)", child.name)
        if match and child.is_dir():
            number = int(match.group(1))
            if best is None or number > best[0]:
                best = (number, child)
    return best[1] if best else None


def _build_tools_name_key(name: str) -> Optional[Tuple[int, ...]]:
    parts = name.split(".")
    if not parts or not all(part.isdigit() for part in parts):
        return None
    return tuple(int(part) for part in parts)


def _has_tool_file(directory: Path, stem: str, platform_name: str) -> bool:
    # Windows build-tools ship apksigner.bat/aapt.exe, Linux ships the
    # bare names; accept any of the three shapes.
    for suffix in ("", ".exe", ".bat"):
        if (directory / (stem + suffix)).is_file():
            return True
    return False


def find_build_tools(sdk: str, platform_name: str) -> Optional[Path]:
    """Highest build-tools directory holding apksigner and aapt."""
    root = Path(sdk) / "build-tools"
    best: Optional[Tuple[Tuple[int, ...], Path]] = None
    try:
        children = list(root.iterdir())
    except OSError:
        return None
    for child in children:
        key = _build_tools_name_key(child.name)
        if key is None or not child.is_dir():
            continue
        if not (_has_tool_file(child, "apksigner", platform_name)
                and _has_tool_file(child, "aapt", platform_name)):
            continue
        if best is None or key > best[0]:
            best = (key, child)
    return best[1] if best else None


def apksigner_argv(tools: "AndroidTools", platform_name: str) -> List[str]:
    """Exact apksigner invocation, resolved at tool discovery.

    Preference: ``java -jar <build-tools>/lib/apksigner.jar`` with the
    JDK 17 java binary (works identically on every platform — in
    particular it needs no ``apksigner.bat``), then the platform-native
    ``apksigner``/``apksigner.bat``/``apksigner.exe`` file.
    """
    jar = Path(tools.build_tools) / "lib" / "apksigner.jar"
    if jar.is_file():
        java = _join_exe(Path(tools.jdk) / "bin", "java", platform_name)
        return [str(java), "-jar", str(jar)]
    build_tools = Path(tools.build_tools)
    for suffix in ("", ".exe", ".bat"):
        candidate = build_tools / ("apksigner" + suffix)
        if candidate.is_file():
            return [str(candidate)]
    raise AndroidError(
        "apksigner not found in build-tools %s (expected lib/apksigner.jar "
        "or apksigner[.bat])" % tools.build_tools)


def zipalign_path(tools: "AndroidTools", platform_name: str) -> Path:
    build_tools = Path(tools.build_tools)
    for suffix in ("", ".exe"):
        candidate = build_tools / ("zipalign" + suffix)
        if candidate.is_file():
            return candidate
    raise AndroidError(
        "zipalign not found in build-tools %s (needed to align the "
        "unsigned export before keystore signing)" % tools.build_tools)


@dataclass(frozen=True)
class AndroidTools:
    godot: str
    version: str  # x.y.z of the stable Godot build
    godot_version_text: str  # full first --version line
    jdk: str
    sdk: str
    platform: Path  # platforms/android-NN (holds android.jar)
    build_tools: Path
    adb: Path
    templates: Path


# (exit code, stdout, stderr); exit code None means timeout/spawn error.
VersionRunner = Callable[[str], Tuple[Optional[int], str, str]]


def sanitized_environ(environ: Mapping[str, str]) -> dict:
    """Environment without signing secrets, for every subprocess that
    does not explicitly need them (git, --version probes, Godot, tools).
    Only the apksigner signing step receives a password, in its own
    child environment. Delegates to the one shared scrubber
    (``runner.scrubbed_environ``, fix round 2 item 3)."""
    return runner.scrubbed_environ(environ)


def default_version_runner(godot: str,
                           timeout: float = 15) -> Tuple[Optional[int], str, str]:
    try:
        proc = subprocess.run([godot, "--version"], stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, timeout=timeout,
                              env=sanitized_environ(os.environ))
    except (OSError, subprocess.TimeoutExpired) as exc:
        return None, "", str(exc)
    return (proc.returncode,
            proc.stdout.decode("utf-8", errors="replace"),
            proc.stderr.decode("utf-8", errors="replace"))


def _godot_candidates(explicit: Optional[str], environ: Mapping[str, str],
                      platform_name: str, which: vlacky.WhichCommand,
                      user_reader: Callable[[], str],
                      machine: Mapping[str, str]) -> List[str]:
    # Resolve-AndroidTools order: explicit, process env, User env, saved
    # machine config, then PATH godot/godot4.
    candidates: List[str] = []
    if explicit:
        candidates.append(explicit)
    env_value = (environ.get("GODOT_CONSOLE") or "").strip()
    if env_value:
        candidates.append(env_value)
    if platform_name == "win32":
        user_value = (user_reader() or "").strip()
        if user_value:
            candidates.append(user_value)
    saved = machine.get("Godot")
    if saved:
        candidates.append(str(saved))
    for cmd in ("godot", "godot4"):
        found = which(cmd)
        if found:
            candidates.append(found)
    return candidates


def resolve_android_tools(
        godot_override: Optional[str] = None,
        jdk_override: Optional[str] = None,
        sdk_override: Optional[str] = None,
        *,
        environ: Optional[Mapping[str, str]] = None,
        platform_name: Optional[str] = None,
        which: Optional[vlacky.WhichCommand] = None,
        user_reader: Optional[Callable[[], str]] = None,
        version_runner: Optional[VersionRunner] = None,
        timeout_scale: float = 1.0) -> AndroidTools:
    """Port of Resolve-AndroidTools; raises AndroidError on any gap.

    ``timeout_scale`` multiplies only the default Godot --version
    probe timeout (an injected version_runner keeps its own).
    """
    environ = os.environ if environ is None else environ
    platform_name = sys.platform if platform_name is None else platform_name
    which = vlacky.make_which(environ) if which is None else which
    if user_reader is None:
        user_reader = (vlacky._registry_user_godot_console
                       if platform_name == "win32" else (lambda: ""))
    if version_runner is None:
        probe_timeout = vlacky.scaled_timeout_seconds(
            15, vlacky.parse_timeout_scale(timeout_scale, "--timeout-scale"))
        version_runner = lambda godot_path: default_version_runner(
            godot_path, timeout=probe_timeout)  # noqa: E731
    machine = _read_machine_config(environ, platform_name)

    godot = ""
    for candidate in _godot_candidates(godot_override, environ,
                                       platform_name, which, user_reader,
                                       machine):
        if candidate:
            godot = candidate
            break
    if not godot:
        raise AndroidError(
            "Godot not found: pass --godot, set GODOT_CONSOLE, save it in "
            "the machine config, or put godot/godot4 in PATH")
    expanded = Path(godot).expanduser()
    if not expanded.is_absolute() and which(godot) and not expanded.is_file():
        godot = which(godot)
    try:
        godot_path = str(Path(godot).expanduser().resolve())
    except (OSError, RuntimeError) as exc:
        raise AndroidError("cannot resolve Godot path %r: %s" % (godot, exc))
    code, out, _err = version_runner(godot_path)
    version_text = ""
    for line in out.splitlines():
        if line.strip():
            version_text = line.strip()
            break
    if code != 0:
        raise AndroidError("Godot --version failed for %s (exit %s)"
                           % (godot_path, code))
    match = _GODOT_STABLE_RE.match(version_text)
    if not match:
        raise AndroidError(
            "Android builds require a stable Godot x.y.z (got %r from %s)"
            % (version_text or "empty --version output", godot_path))
    version = match.group(1)

    jdk = find_jdk(jdk_override, environ, platform_name, machine)
    if not jdk:
        raise AndroidError(
            "JDK 17 not found (bin/javac plus a release file with "
            "JAVA_VERSION=\"17.\"); pass --jdk, set JAVA_HOME, or install "
            "a JDK 17")
    sdk = find_sdk(sdk_override, environ, platform_name, machine)
    if not sdk:
        raise AndroidError(
            "Android SDK not found (a root with platform-tools/adb); "
            "pass --sdk or set ANDROID_HOME")
    platform = find_platform(sdk)
    build_tools = find_build_tools(sdk, platform_name)
    if platform is None or build_tools is None:
        raise AndroidError(
            "Android SDK %s lacks a platforms/android-NN directory or a "
            "build-tools directory with apksigner and aapt" % sdk)
    tools = AndroidTools(
        godot=godot_path, version=version, godot_version_text=version_text,
        jdk=jdk, sdk=sdk, platform=platform, build_tools=build_tools,
        adb=_join_exe(Path(sdk) / "platform-tools", "adb", platform_name),
        templates=templates_dir(environ, platform_name, version))
    apksigner_argv(tools, platform_name)  # resolve the exact tool now
    return tools


def android_doctor_checks(
        environ: Mapping[str, str], platform_name: str,
        jdk_override: Optional[str] = None,
        sdk_override: Optional[str] = None,
        godot_version: Optional[str] = None) -> List[vlacky.Check]:
    """doctor --android checks (file existence only; adb is never run)."""
    version = godot_version or vlacky.EXPECTED_GODOT_VERSION_STR
    machine = _read_machine_config(environ, platform_name)
    checks: List[vlacky.Check] = []

    jdk = find_jdk(jdk_override, environ, platform_name, machine)
    if jdk:
        checks.append(vlacky.Check(
            "android-jdk", vlacky.STATUS_PASS, "JDK 17 at %s" % jdk))
    else:
        checks.append(vlacky.Check(
            "android-jdk", vlacky.STATUS_FAIL,
            "JDK 17 not found (bin/javac plus a release file with "
            "JAVA_VERSION=\"17.\"); pass --jdk, set JAVA_HOME, or install "
            "a JDK 17 (see docs/dev/linux-wsl.md)"))

    sdk = find_sdk(sdk_override, environ, platform_name, machine)
    if not sdk:
        hint = "pass --sdk or set ANDROID_HOME"
        if platform_name.startswith("linux"):
            hint += ("; a Windows SDK under /mnt/<letter>/ is rejected - "
                     "use a native Linux SDK (~/Android/Sdk)")
        checks.append(vlacky.Check(
            "android-sdk", vlacky.STATUS_FAIL,
            "Android SDK not found (no root with platform-tools/adb); "
            + hint))
        checks.append(vlacky.Check(
            "android-platform", vlacky.STATUS_FAIL,
            "no SDK root, so no platforms/android-NN can be checked"))
        checks.append(vlacky.Check(
            "android-build-tools", vlacky.STATUS_FAIL,
            "no SDK root, so no build-tools can be checked"))
    else:
        adb = _join_exe(Path(sdk) / "platform-tools", "adb", platform_name)
        checks.append(vlacky.Check(
            "android-sdk", vlacky.STATUS_PASS,
            "Android SDK at %s (adb at %s; existence only, never run)"
            % (sdk, adb)))
        platform = find_platform(sdk)
        if platform is not None:
            checks.append(vlacky.Check(
                "android-platform", vlacky.STATUS_PASS,
                "highest platform %s" % platform))
        else:
            checks.append(vlacky.Check(
                "android-platform", vlacky.STATUS_FAIL,
                "no platforms/android-NN directory under %s" % sdk))
        build_tools = find_build_tools(sdk, platform_name)
        if build_tools is not None:
            checks.append(vlacky.Check(
                "android-build-tools", vlacky.STATUS_PASS,
                "highest build-tools %s (apksigner and aapt present)"
                % build_tools))
        else:
            checks.append(vlacky.Check(
                "android-build-tools", vlacky.STATUS_FAIL,
                "no build-tools directory with apksigner and aapt under %s"
                % sdk))

    templates = templates_dir(environ, platform_name, version)
    missing = [name for name in ANDROID_TEMPLATE_FILES
               if not (templates / name).is_file()]
    if missing:
        checks.append(vlacky.Check(
            "android-templates", vlacky.STATUS_FAIL,
            "Android templates missing in %s: %s; install them with "
            "'python tools/vlacky.py templates --platform android'"
            % (templates, ", ".join(missing))))
    else:
        checks.append(vlacky.Check(
            "android-templates", vlacky.STATUS_PASS,
            "Android templates present in %s" % templates))
    return checks


# --- Hashing, downloads and safe zip extraction ----------------------------

Fetcher = Callable[[str, Path], None]


def _default_fetcher(url: str, dest: Path) -> None:
    request = _urlrequest.Request(
        url, headers={"User-Agent": "vlacky-android-tools"})
    with _urlrequest.urlopen(request, timeout=300) as response:
        with open(dest, "wb") as handle:
            shutil.copyfileobj(response, handle, length=1024 * 1024)


def file_digest(path: Path, algorithm: str = "sha256") -> str:
    digest = hashlib.new(algorithm)
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _assert_safe_cache_dir(cache_root: Path) -> None:
    """Refuse a symlinked or foreign-owned cache directory on POSIX.

    Only the per-user cache directory itself is checked (fix A);
    its parents are the user's own home/profile directories.
    """
    if os.name != "posix":
        return
    getuid = getattr(os, "getuid", None)
    try:
        info = os.lstat(cache_root)
    except OSError:
        return
    if stat.S_ISLNK(info.st_mode):
        raise AndroidError(
            "refusing download cache in a symlinked directory: %s"
            % cache_root)
    if getuid is not None and info.st_uid != getuid():
        raise AndroidError(
            "refusing download cache in a directory owned by "
            "another user: %s" % cache_root)


def fetch_verified(url: str, cache_path: Path, algorithm: str,
                   expected_hex: str, fetcher: Optional[Fetcher] = None,
                   label: str = "download",
                   temp_root: Optional[Path] = None,
                   cache_root: Optional[Path] = None) -> Path:
    """Return a private verified copy, downloading atomically if needed.

    The cache lives in the per-user cache directory (see
    :func:`download_cache_dir`), created owner-only; on POSIX that
    directory itself must not be a symlink or foreign-owned. A
    cached file is re-verified on every use (as the PowerShell
    Sentry script does). The returned path is a private copy made
    in the same single pass that hashes the verified source handle,
    so consumers never reopen the cache file after verification;
    the caller deletes the copy. A download lands in a unique
    partial file, is verified there, and only then published over
    the cache path with os.replace.
    """
    fetcher = _default_fetcher if fetcher is None else fetcher
    expected = expected_hex.lower()
    cache_path = Path(cache_path)
    temp_root = Path(temp_root) if temp_root is not None \
        else cache_path.parent
    cache_root = Path(cache_root) if cache_root is not None \
        else cache_path.parent
    _assert_safe_cache_dir(cache_root)
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    _make_owner_only(cache_root)
    _make_owner_only(cache_path.parent)
    private = Path(temp_root) / ("vlacky-verified-" + secrets.token_hex(16))
    digest = hashlib.new(algorithm)
    partial: Optional[Path] = None

    def copy_verified(source: Path) -> None:
        with open(source, "rb") as handle, \
                open(private, "xb") as out:
            if os.name == "posix":
                try:
                    os.fchmod(out.fileno(), 0o600)
                except OSError:
                    pass
            for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(chunk)
                out.write(chunk)

    try:
        if cache_path.is_file():
            copy_verified(cache_path)
            if digest.hexdigest() != expected:
                raise AndroidError(
                    "%s: cached file %s does not match the pinned %s; "
                    "delete it and retry"
                    % (label, cache_path, algorithm.upper()))
            return private
        partial = cache_path.with_name(
            "%s.part-%s" % (cache_path.name, secrets.token_hex(8)))
        try:
            fetcher(url, partial)
        except AndroidError:
            raise
        except Exception as exc:
            raise AndroidError("%s: download failed: %s" % (label, exc))
        copy_verified(partial)
        actual = digest.hexdigest()
        if actual != expected:
            raise AndroidError(
                "%s: %s mismatch (expected %s, got %s); refusing the "
                "download" % (label, algorithm.upper(), expected, actual))
        os.replace(partial, cache_path)
        partial = None
        return private
    except BaseException:
        try:
            private.unlink()
        except OSError:
            pass
        raise
    finally:
        if partial is not None:
            try:
                partial.unlink()
            except OSError:
                pass


def _safe_member_target(dest_root: Path, name: str) -> Path:
    if not name or name.startswith("/") or name.startswith("\\"):
        raise AndroidError("unsafe zip entry name: %r" % (name,))
    if re.match(r"^[A-Za-z]:", name):
        raise AndroidError("unsafe zip entry name: %r" % (name,))
    parts = name.replace("\\", "/").split("/")
    if ".." in parts:
        raise AndroidError(
            "zip entry escapes its destination: %r" % (name,))
    target = dest_root.joinpath(*parts)
    resolved_root = dest_root.resolve()
    resolved_target = target.resolve()
    if resolved_target != resolved_root and resolved_root not in \
            resolved_target.parents:
        raise AndroidError("zip entry escapes its destination: %r" % (name,))
    return target


def safe_extract_zip(archive: Path, dest: Path,
                     restore_modes: bool = False) -> List[str]:
    """Extract a zip, rejecting traversal, absolute names and symlinks.

    With restore_modes, unix modes from the archive are applied (masked
    to permission bits): Python's zipfile drops them, which would leave
    the extracted ``gradlew`` without its executable bit.
    """
    dest.mkdir(parents=True, exist_ok=True)
    extracted: List[str] = []
    with zipfile.ZipFile(archive) as zf:
        for info in zf.infolist():
            target = _safe_member_target(dest, info.filename)
            mode = (info.external_attr >> 16) & 0xFFFF
            if mode and (mode & 0o170000) == 0o120000:
                raise AndroidError(
                    "zip entry is a symlink, refusing to extract: %r"
                    % (info.filename,))
            if info.is_dir() or info.filename.endswith("/"):
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with zf.open(info) as source, open(target, "wb") as out:
                shutil.copyfileobj(source, out, length=1024 * 1024)
            if restore_modes and info.create_system == 3 and mode:
                try:
                    os.chmod(target, mode & 0o777)
                except OSError:
                    pass
            extracted.append(info.filename)
    return extracted


def _write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    # open() instead of Path.write_text(newline=...): the newline
    # parameter needs Python 3.10, the declared floor is 3.9.
    with open(path, "w", encoding="utf-8", newline="") as handle:
        handle.write(text)


# --- Guarded stage cleanup and the APK build sidecar -----------------------


def _make_owner_only(directory: Path) -> None:
    if os.name == "posix":
        try:
            os.chmod(directory, 0o700)
        except OSError:
            pass


def make_export_stage(temp: Path) -> Path:
    """Create vlacky-export-<32 hex> under temp (the PS stage shape)."""
    for _ in range(100):
        candidate = temp / ("vlacky-export-" + secrets.token_hex(16))
        try:
            candidate.mkdir(parents=True)
            _make_owner_only(candidate)
            return candidate
        except FileExistsError:
            continue
    raise AndroidError("could not create a unique export stage directory")


def remove_export_stage(path: Path, temp: Path,
                        warn: Optional[Callable[[str], None]] = None
                        ) -> bool:
    """Remove a build stage, refusing any unexpected path (PS guard).

    The resolved path must sit directly under the resolved temp root and
    its name must match ``vlacky-export-<32 hex>``. A removal failure
    after a verified APK is a warning, not a failed build.
    """
    warn = warn or (lambda message: print("Warning: " + message))
    resolved = Path(path).resolve()
    root = Path(temp).resolve()
    if resolved.parent != root or not _STAGE_NAME_RE.match(resolved.name):
        raise AndroidError(
            "refusing to remove unexpected export stage path: %s" % path)
    if not resolved.exists():
        return True
    try:
        shutil.rmtree(resolved)
        return True
    except OSError:
        warn("temporary export stage is still in use by another process; "
             "the build is finished. The folder remains: %s" % resolved)
        return False


def _remove_portable(path: Path, temp: Path) -> bool:
    resolved = Path(path).resolve()
    root = Path(temp).resolve()
    if resolved.parent != root or not _PORTABLE_NAME_RE.match(resolved.name):
        raise AndroidError(
            "refusing to remove unexpected portable editor path: %s" % path)
    if not resolved.exists():
        return True
    try:
        shutil.rmtree(resolved)
        return True
    except OSError:
        print("Warning: portable editor directory remains: %s" % resolved)
        return False


_ATTEMPT_NAME_RE = re.compile(r"^vlacky-attempt-[a-f0-9]{32}$")


def _remove_attempt_dir(path: Path, temp: Path) -> bool:
    resolved = Path(path).resolve()
    root = Path(temp).resolve()
    if resolved.parent != root or not _ATTEMPT_NAME_RE.match(resolved.name):
        print("Warning: refusing to remove unexpected attempt path: %s"
              % path)
        return False
    if not resolved.exists():
        return True
    try:
        shutil.rmtree(resolved)
        return True
    except OSError:
        print("Warning: attempt directory remains: %s" % resolved)
        return False


def apk_build_record_path(apk: Path) -> Path:
    return Path(str(apk) + ".build.json")


def write_apk_build_record(apk: Path, source: Optional[runner.Provenance],
                           godot_version_text: str) -> dict:
    """Port of Write-ApkBuildRecord (tools/provenance-common.ps1).

    Same schema, key names and value types, so the PowerShell
    Get-ApkBuildProvenance accepts the sidecar unchanged.
    """
    apk = Path(apk)
    if not apk.is_file():
        raise AndroidError("cannot write APK build record: APK file not "
                           "found: %s" % apk)
    sha = file_digest(apk, "sha256")
    status = "verified"
    reason: Optional[str] = None
    commit: Optional[str] = None
    dirty: Optional[bool] = None
    diff_hash: Optional[str] = None
    godot: Optional[str] = None
    if source is None:
        status, reason = "unverified", "source provenance unavailable at build time"
    elif source.status != "verified":
        status = "unverified"
        reason = source.reason or "source provenance unverified at build time"
    elif not source.commit or not re.fullmatch(r"[0-9a-fA-F]{40}",
                                                source.commit):
        status, reason = "unverified", "build source commit is missing or invalid"
    elif source.dirty and not (source.diff_hash
                               and re.fullmatch(r"[0-9a-f]{12}",
                                                source.diff_hash)):
        status, reason = "unverified", "dirty build source has no valid DiffHash"
    else:
        commit = source.commit.lower()
        dirty = bool(source.dirty)
        diff_hash = source.diff_hash or None
    text = (godot_version_text or "").strip()
    if not text:
        if status == "verified":
            status, reason = "unverified", "Godot version unavailable at build time"
    else:
        godot = text
    built_at = datetime.now(timezone.utc).strftime(
        "%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"
    record = {
        "Format": APK_BUILD_RECORD_FORMAT,
        "Status": status,
        "Reason": reason,
        "ApkSha256": sha,
        "SourceCommit": commit,
        "SourceDirty": dirty,
        "SourceDiffHash": diff_hash,
        "GodotVersion": godot,
        "BuiltAt": built_at,
    }
    path = apk_build_record_path(apk)
    partial = path.with_name("%s.%s.tmp" % (path.name, secrets.token_hex(8)))
    try:
        _write_text(partial, json.dumps(record, ensure_ascii=False, indent=2) + "\n")
        os.replace(partial, path)
    finally:
        try:
            if partial.exists():
                partial.unlink()
        except OSError:
            pass
    return {"Path": str(path), "Status": status, "Reason": reason,
            "ApkSha256": sha}


# --- Preset and project edits ----------------------------------------------
# Identical in effect to the android.ps1 edits, except that every silent
# string Replace that could leave the result unchanged fails loudly
# instead: a benchmark APK must never carry the game package name, a
# probe must never keep the game main scene, and an unsigned build must
# never keep package/signed=true.


def _replace_required(text: str, old: str, new: str, what: str) -> str:
    if old not in text:
        raise AndroidError(
            "export preset/project edit failed: %s not found (expected "
            "%r); the staged file does not match the shape tools/"
            "android.ps1 edits" % (what, old))
    return text.replace(old, new)


def _replace_regex_required(text: str, pattern: str, replacement: str,
                            what: str) -> str:
    new_text, count = re.subn(pattern, replacement, text)
    if count == 0:
        raise AndroidError(
            "export preset/project edit failed: %s not found (pattern "
            "%r); the staged file does not match the shape tools/"
            "android.ps1 edits" % (what, pattern))
    return new_text


_PRESET_HEADER_RE = re.compile(r"(?m)^\[([^\]]+)\][ \t]*$")


def _android_preset_spans(text: str) -> Tuple[Tuple[int, int], Tuple[int, int]]:
    """((preset block span), (options content span)) for the Android preset.

    ``runnable=`` lives in the [preset.N] block; the keystore lines
    belong in [preset.N.options].
    """
    headers = list(_PRESET_HEADER_RE.finditer(text))
    for index, header in enumerate(headers):
        match = re.fullmatch(r"preset\.(\d+)", header.group(1))
        if not match:
            continue
        block_end = headers[index + 1].start() \
            if index + 1 < len(headers) else len(text)
        if 'name="Android"' not in text[header.start():block_end]:
            continue
        wanted = "preset.%s.options" % match.group(1)
        for inner, options_header in enumerate(headers):
            if options_header.group(1) == wanted:
                end = headers[inner + 1].start() \
                    if inner + 1 < len(headers) else len(text)
                return ((header.start(), options_header.start()),
                        (options_header.end(), end))
        break
    raise AndroidError(
        "export preset edit failed: the Android preset options section "
        "was not found in export_presets.cfg")


def apply_preset_edits(text: str, *, version: str, version_code: int,
                       signing: str, architecture: str, variant: str,
                       debug_keystore: Path) -> str:
    """Preset edits of android.ps1 lines 122-180 (ported variants only).

    Two deliberate differences: the Android preset gets
    ``runnable=false`` (headless editor runs must not start an adb
    server during import), the debug keystore lines land in the Android
    preset's own options section instead of at end of file (the
    PowerShell append has the same latent EOF bug; it stays there), and
    ``keystore`` signing also forces ``package/signed=false`` because
    the keystore signing happens in a separate apksigner step (the
    password must never reach Godot/Gradle argv).
    """
    text = _replace_regex_required(
        text, r"version/code=\d+", "version/code=%d" % version_code,
        "version/code")
    text = _replace_regex_required(
        text, r'version/name="[^"]*"', 'version/name="%s"' % version,
        "version/name")
    if signing in ("unsigned", "keystore") or \
            (variant in PROBE_VARIANTS and signing == "debug"):
        # Unsigned export: probes signed with the debug key are also
        # signed in the separate apksigner step (item 18), never by
        # Godot/Gradle.
        text = _replace_required(
            text, "package/signed=true", "package/signed=false",
            "package/signed=true")
    if architecture == "x86_64":
        text = _replace_required(
            text, "architectures/arm64-v8a=true",
            "architectures/arm64-v8a=false", "architectures/arm64-v8a=true")
        text = _replace_required(
            text, "architectures/x86_64=false", "architectures/x86_64=true",
            "architectures/x86_64=false")
    else:
        text = _replace_required(
            text, "architectures/arm64-v8a=true", "architectures/arm64-v8a=true",
            "architectures/arm64-v8a=true")
        if "architectures/x86_64=false" not in text:
            raise AndroidError(
                "export preset edit failed: architectures/x86_64=false "
                "not found for the arm64 variant")
    keystore_posix = str(debug_keystore).replace("\\", "/")
    (block_start, block_end), (span_start, span_end) = \
        _android_preset_spans(text)
    block = text[block_start:block_end]
    if "runnable=true" in block:
        block = block.replace("runnable=true", "runnable=false", 1)
    elif "runnable=false" not in block:
        raise AndroidError(
            "export preset edit failed: runnable= not found in the "
            "Android preset block")
    text = text[:block_start] + block + text[block_end:]
    # The block edit cannot move the options header (same length swap),
    # but recompute the span to stay obviously correct.
    _block, (span_start, span_end) = _android_preset_spans(text)
    section = text[span_start:span_end]
    if not section.endswith("\n"):
        section += "\n"
    section += ('keystore/debug="%s"\nkeystore/debug_user="androiddebugkey"\n'
                'keystore/debug_password="android"\n' % keystore_posix)
    text = text[:span_start] + section + text[span_end:]

    if variant in ("performance-probe", "view3d-probe", "walk-probe"):
        if variant != "performance-probe":
            text = _replace_regex_required(
                text, r", experiments/\*", "",
                "the experiments/* export exclusion (the probe scene "
                "lives under experiments/)")
        text = _replace_required(
            text, 'package/unique_name="%s"' % ANDROID_PACKAGE,
            'package/unique_name="%s"' % BENCHMARK_PACKAGE,
            "package/unique_name (benchmark package)")
        text = _replace_required(
            text, 'package/name="Vl\u00e1\u010dky"',
            'package/name="Vl\u00e1\u010dky \u2013 m\u011b\u0159en\u00ed"',
            "package/name")
    if variant == "game-benchmark":
        text = _replace_required(
            text, 'package/unique_name="%s"' % ANDROID_PACKAGE,
            'package/unique_name="%s"' % BENCHMARK_PACKAGE,
            "package/unique_name (benchmark package)")
        text = _replace_required(
            text, 'package/name="Vl\u00e1\u010dky"',
            'package/name="Vl\u00e1\u010dky \u2013 m\u011b\u0159en\u00ed"',
            "package/name")
        text = _replace_required(
            text, 'package/unique_name="%s"' % BENCHMARK_PACKAGE,
            'package/unique_name="%s"\npackage/debuggable=true'
            % BENCHMARK_PACKAGE,
            "package/unique_name (debuggable flag)")
    return text


def _format_picture_factor(value: float) -> str:
    return "%g" % value


def apply_project_edits(text: str, *, version: str, variant: str,
                        rendering_method: str, walk_mode: str,
                        walk_limit: str, picture_factor: float) -> str:
    """project.godot edits of android.ps1 lines 169-211 (ported variants)."""
    if variant in ("game-benchmark", "performance-probe", "view3d-probe",
                    "walk-probe"):
        text = _replace_required(
            text,
            'enabled=PackedStringArray("res://addons/android_updates/plugin.cfg")',
            "enabled=PackedStringArray()",
            "the android_updates editor plugin enable line")
    if variant in ("performance-probe", "view3d-probe", "walk-probe"):
        text = _replace_required(
            text, 'run/main_scene="res://main.tscn"',
            'run/main_scene="res://performance_probe.tscn"',
            "run/main_scene (probe scene)")
    if rendering_method:
        feature = RENDERING_FEATURES[rendering_method]
        text = _replace_required(
            text, 'renderer/rendering_method="gl_compatibility"',
            'renderer/rendering_method="%s"' % rendering_method,
            "renderer/rendering_method")
        text = _replace_required(
            text, 'renderer/rendering_method.mobile="gl_compatibility"',
            'renderer/rendering_method.mobile="%s"' % rendering_method,
            "renderer/rendering_method.mobile")
        text = _replace_required(
            text, 'config/features=PackedStringArray("4.7", "GL Compatibility")',
            'config/features=PackedStringArray("4.7", "%s")' % feature,
            "config/features")
    if variant == "walk-probe" and walk_mode:
        text += '\n[experiment]\n\nwalk_mode="%s"\n' % walk_mode
    if variant == "walk-probe" and walk_limit:
        text += "\n[experiment]\n\nwalk_limit=%s\n" % walk_limit
    if picture_factor and picture_factor > 0:
        text += "\n[experiment]\n\npicture_factor=%s\n" % \
            _format_picture_factor(picture_factor)
    text = _replace_regex_required(
        text, r'config/version="[^"]*"', 'config/version="%s"' % version,
        "config/version")
    return text + _SINGLE_THREAD_IMPORT


# --- Stage file selection (mirrors android.ps1 lines 79-89) ----------------

_STAGE_SKIP_RE = re.compile(r"^(\.git/|tests/|tools/|work/)", re.IGNORECASE)
_STAGE_SKIP_SUFFIX_RE = re.compile(r"\.md$", re.IGNORECASE)


def select_stage_files(root: Path,
                       git_runner: runner.GitRunner) -> List[str]:
    """git ls-files plus untracked-not-ignored, minus the PS exclusions."""
    selected: List[str] = []
    seen = set()
    # -z: NUL-separated, unquoted names (non-ASCII filenames survive).
    for args in (["ls-files", "-z"],
                 ["ls-files", "--others", "--exclude-standard", "-z"]):
        result = git_runner(args)
        if not result.ok:
            raise AndroidError(
                "cannot list project files (git %s failed, exit %s)%s"
                % (" ".join(args),
                   "" if result.code is None else result.code,
                   (": " + result.detail) if result.detail else ""))
        for raw in result.output.split(b"\x00"):
            relative = raw.decode("utf-8", errors="replace")
            if relative.endswith("\r"):
                relative = relative[:-1]
            if not relative or relative in seen:
                continue
            seen.add(relative)
            if _STAGE_SKIP_RE.match(relative) or \
                    _STAGE_SKIP_SUFFIX_RE.search(relative):
                continue
            selected.append(relative)
    return selected


def copy_stage_files(root: Path, stage: Path, relatives: Sequence[str]) -> None:
    """Copy staged files; the checkout is never modified.

    Nothing is skipped silently (fix D1-2): a listed file that has
    vanished, is not regular, or is a symlink resolving outside the
    checkout refuses the build in every signing mode (a symlinked
    keystore/password file inside the checkout must never be staged
    by following the link out).
    """
    root_resolved = Path(root).resolve()
    for relative in relatives:
        source = Path(root) / relative
        try:
            info = os.lstat(source)
        except OSError as exc:
            raise AndroidError(
                "cannot stage %s: it was listed by git but cannot be "
                "read anymore (%s)" % (relative, exc))
        if stat.S_ISLNK(info.st_mode):
            resolved = source.resolve()
            if resolved != root_resolved and \
                    root_resolved not in resolved.parents:
                raise AndroidError(
                    "refusing to stage symlink %s: it resolves "
                    "outside the checkout (%s)" % (relative, resolved))
            if not resolved.is_file():
                raise AndroidError(
                    "refusing to stage symlink %s: its target is not "
                    "a regular file" % relative)
        elif not stat.S_ISREG(info.st_mode):
            raise AndroidError(
                "refusing to stage non-regular file: %s" % relative)
        destination = Path(stage) / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, destination)
        try:
            shutil.copystat(source, destination)
        except OSError:
            pass


# --- Checked tool execution over the shared runner backend -----------------
# Port of Invoke-Checked (tools/android-common.ps1): non-Godot tools run
# once with no limit and the exit code decides; Godot calls get the
# 20-minute guard (timeout_seconds) with one repeat when they time out or
# crash with an NTSTATUS/signal code, the tree is verified stopped, and
# the engine log holds no error lines. The process trees themselves are
# owned by the runner backend (POSIX sessions/pidfds, the Windows
# supervisor), never by ad-hoc Popen handling here. Step arguments are
# never printed: a signing step's arguments must not reach a log.


def _log_file_errors(log_path: Optional[Path]) -> Tuple[bool, bool]:
    """(has_errors, readable) for a Godot --log-file, PS rule plus strict read."""
    if log_path is None:
        return False, True
    text, ok = runner.read_log_text_strict(Path(log_path), attempts=5,
                                           delay=0.02)
    if not ok:
        return True, False
    return bool(runner.get_engine_error_lines(text)), True


def _is_crash_code(exit_code: Optional[int], platform_name: str) -> bool:
    if exit_code is None:
        return False
    # NTSTATUS 0xC0000000-0xCFFFFFFF as a signed 32-bit code (Windows).
    if -1073741824 <= exit_code < -805306368:
        return True
    # POSIX: subprocess reports death by signal as a negative code.
    return platform_name != "win32" and exit_code < 0


@dataclass
class _StepOutcome:
    exit_code: Optional[int] = None
    timed_out: bool = False
    crashed: bool = False
    tree_stopped: bool = True
    log_errors: bool = False
    log_readable: bool = True
    seconds: float = 0.0


def _run_backend_step(backend, argv: Sequence[str], cwd: Path,
                      env: Mapping[str, str], log_dir: Path, step: str,
                      base_name: str, timeout_seconds: int,
                      log_file: Optional[Path],
                      platform_name: str,
                      attempts: Optional[int] = None) -> _StepOutcome:
    """One backend run with the Invoke-Checked guard for Godot calls.

    Godot calls (log_file given) run up to two attempts: a timeout or a
    crash repeats once under the same conditions - verified tree stop
    and no engine-log errors on the crashed attempt. Other tools run
    once with no timeout. An interruption stops the owned tree and
    raises _Interrupted.
    """
    guarded = log_file is not None
    attempts = attempts if attempts is not None else (2 if guarded else 1)
    attempts = max(1, attempts)
    outcome = _StepOutcome()
    started_all = time.monotonic()
    interrupted = False
    for attempt in range(1, attempts + 1):
        out_path = log_dir / (base_name + ".out")
        err_path = log_dir / (base_name + ".err")
        handle = None
        started = time.monotonic()
        outcome = _StepOutcome()
        print("[%s] START %s attempt=%d/%d"
              % (datetime.now().astimezone().strftime(
                  "%Y-%m-%dT%H:%M:%S.%f%z"), step, attempt, attempts))
        try:
            with runner._deferred_interruptions():
                handle = backend.launch_command(
                    list(argv), cwd, env, out_path, err_path,
                    timeout_seconds=timeout_seconds if guarded else 0,
                    spec_dir=log_dir, base_name=base_name)
            runner._raise_if_interrupt_pending()
            backend.update_tracking(handle)
            last_track = time.monotonic()
            while not backend.poll(handle):
                if guarded and timeout_seconds > 0 and \
                        time.monotonic() - started > timeout_seconds:
                    outcome.timed_out = True
                    break
                if time.monotonic() - last_track >= \
                        runner.TRACK_INTERVAL_SECONDS:
                    backend.update_tracking(handle)
                    last_track = time.monotonic()
                if backend.wait_exit(handle, runner.POLL_SECONDS):
                    break
                if backend.poll(handle):
                    break
            if outcome.timed_out:
                stopped = False
                for _try in range(3):
                    if backend.terminate(handle):
                        stopped = True
                        break
                    if backend.poll(handle):
                        break
                backend.wait_exit(handle, runner.CLEANUP_VERIFY_SECONDS)
                outcome.tree_stopped = stopped
                outcome.exit_code = backend.exit_code(handle) \
                    if backend.poll(handle) else None
            else:
                if not backend.poll(handle):
                    outcome.tree_stopped = backend.terminate(handle)
                    backend.wait_exit(handle,
                                      runner.CLEANUP_VERIFY_SECONDS)
                else:
                    outcome.tree_stopped = \
                        backend.cleanup_after_exit(handle)
                if backend.poll(handle):
                    outcome.exit_code = backend.exit_code(handle)
                    was_forced = getattr(backend, "was_forced", None)
                    if was_forced is not None and was_forced(handle):
                        outcome.timed_out = True
        except (_Interrupted, runner._Interrupted, KeyboardInterrupt):
            interrupted = True
        finally:
            if handle is not None:
                try:
                    if not backend.poll(handle):
                        stopped = backend.terminate(handle)
                        backend.wait_exit(
                            handle, runner.CLEANUP_VERIFY_SECONDS)
                        outcome.tree_stopped = bool(stopped)
                    else:
                        outcome.tree_stopped = \
                            backend.cleanup_after_exit(handle)
                except Exception:
                    outcome.tree_stopped = False
                try:
                    backend.close_files(handle)
                except Exception:
                    pass
        outcome.seconds = time.monotonic() - started
        if interrupted:
            raise _Interrupted()
        if guarded:
            errors, readable = _log_file_errors(log_file)
            outcome.log_errors = errors
            outcome.log_readable = readable
            crashed = (not outcome.timed_out
                       and _is_crash_code(outcome.exit_code, platform_name))
            outcome.crashed = crashed
            repeat = attempt < attempts and outcome.tree_stopped and (
                outcome.timed_out
                or (crashed and readable and not errors))
            print("[%s] %s step=%s attempt=%d/%d exit=%s elapsed=%.3fs"
                  % (datetime.now().astimezone().strftime(
                      "%Y-%m-%dT%H:%M:%S.%f%z"),
                     "RETRY" if repeat else
                     ("TIMEOUT" if outcome.timed_out else "FAILED"
                      if outcome.exit_code not in (0, None) else "DONE"),
                     step, attempt, attempts, outcome.exit_code,
                     outcome.seconds))
            if repeat:
                if crashed:
                    print("Warning: %s crashed (exit %s); repeating it "
                          "(attempt %d of %d)."
                          % (step, outcome.exit_code, attempt + 1, attempts))
                else:
                    print("Warning: %s did not exit within %d seconds; "
                          "repeating it (attempt %d of %d)."
                          % (step, timeout_seconds, attempt + 1, attempts))
                continue
            return outcome
        print("[%s] %s step=%s attempt=%d/%d exit=%s elapsed=%.3fs"
              % (datetime.now().astimezone().strftime(
                  "%Y-%m-%dT%H:%M:%S.%f%z"),
                 "DONE" if outcome.exit_code == 0 else "FAILED",
                 step, attempt, attempts, outcome.exit_code,
                 outcome.seconds))
        return outcome
    outcome.seconds = time.monotonic() - started_all
    return outcome


def _checked(backend, argv: Sequence[str], cwd: Path,
             env: Mapping[str, str], log_dir: Path, step: str,
             base_name: str, timeout_seconds: int,
             log_file: Optional[Path], platform_name: str,
             attempts: Optional[int] = None) -> None:
    outcome = _run_backend_step(backend, argv, cwd, env, log_dir, step,
                                base_name, timeout_seconds, log_file,
                                platform_name, attempts=attempts)
    tool = Path(argv[0]).name if argv else step
    error = _outcome_error(outcome, step, tool, timeout_seconds, log_dir,
                           log_file)
    if error is not None:
        raise error


def _outcome_error(outcome: _StepOutcome, step: str, tool: str,
                   timeout_seconds: int, log_dir: Path,
                   log_file: Optional[Path]) -> Optional[AndroidError]:
    if outcome.timed_out:
        return AndroidError(
            "%s did not exit within %d seconds (its process tree was "
            "stopped); see logs in %s" % (step, timeout_seconds, log_dir))
    if outcome.exit_code != 0:
        return AndroidError(
            "%s failed: tool %s exited with %s; see logs in %s"
            % (step, tool, outcome.exit_code, log_dir))
    if log_file is not None and not outcome.log_readable:
        return AndroidError(
            "%s failed: the engine log %s could not be read strictly; "
            "refusing to treat it as error-free" % (step, log_file))
    if log_file is not None and outcome.log_errors:
        return AndroidError(
            "%s failed: the engine log holds error lines (exit 0 is not "
            "enough); see %s" % (step, log_file))
    if not outcome.tree_stopped:
        return AndroidError(
            "%s failed: the process tree could not be confirmed stopped"
            % step)
    return None


def _is_repeatable_outcome(outcome: _StepOutcome) -> bool:
    if not outcome.tree_stopped:
        return False
    if outcome.timed_out:
        return True
    return bool(outcome.crashed and outcome.log_readable
                and not outcome.log_errors)


def _pid_is_zombie(pid: int) -> bool:
    """True for an unreaped zombie (dead, awaiting its parent)."""
    if os.name != "posix":
        return False
    try:
        text = Path("/proc/%d/stat" % pid).read_text(
            encoding="utf-8", errors="replace")
    except OSError:
        return False
    # comm may contain spaces/parentheses; state follows the last ')'.
    close = text.rfind(")")
    if close < 0:
        return False
    fields = text[close + 2:].split()
    return bool(fields) and fields[0] == "Z"


def _proc_in_stage(command: str, cwd: str, marker: str,
                   marker_lower: str) -> bool:
    """Item 5: only this export's stage counts, by cmdline or cwd."""
    if marker and marker in command:
        return True
    if marker_lower and marker_lower in command.lower():
        return True
    if cwd:
        normalized = cwd.replace("\\", "/").lower()
        return normalized == marker_lower or \
            normalized.startswith(marker_lower + "/")
    return False


def _surviving_gradle_pids(stage: Path, platform_name: str, backend
                           ) -> List[int]:
    """PIDs of Gradle processes still referencing THIS export stage.

    ``org.gradle.daemon=false`` still forks a single-use daemon that
    can outlive the Godot process and escape tree tracking; a survivor
    is a failed cleanup, not a detail. Zombies are not survivors.
    """
    marker = str(stage)
    marker_lower = marker.replace("\\", "/").lower()
    pids: List[int] = []
    scanner = getattr(backend, "scan_processes", None)
    if callable(scanner):
        try:
            result = scanner(stage, os.getpid())
            processes = result[2] if isinstance(result, tuple) else []
        except Exception:
            processes = []
        for proc in processes or []:
            pid = getattr(proc, "pid", None)
            if not pid or int(pid) == os.getpid():
                continue
            if _pid_is_zombie(int(pid)):
                continue
            command = str(getattr(proc, "command_line", "") or "")
            cwd = str(getattr(proc, "cwd", "") or "")
            if _proc_in_stage(command, cwd, marker, marker_lower):
                pids.append(int(pid))
        return pids
    if platform_name.startswith("linux"):
        proc_root = Path("/proc")
        try:
            entries = [p for p in proc_root.iterdir() if p.name.isdigit()]
        except OSError:
            return pids
        for entry in entries:
            pid = int(entry.name)
            if pid == os.getpid() or _pid_is_zombie(pid):
                continue
            try:
                command = (entry / "cmdline").read_bytes() \
                    .replace(b"\x00", b" ").decode("utf-8", errors="replace")
            except OSError:
                continue
            try:
                cwd = os.readlink(entry / "cwd")
            except OSError:
                cwd = ""
            if _proc_in_stage(command, cwd, marker, marker_lower):
                pids.append(pid)
    return pids


def _kill_pids(pids: Sequence[int], platform_name: str) -> None:
    # Mechanism follows the host OS (tests simulate platform_name).
    if os.name == "nt":
        for pid in pids:
            try:
                subprocess.run(["taskkill", "/PID", str(pid), "/F"],
                               stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, timeout=30,
                               env=sanitized_environ(os.environ))
            except (OSError, subprocess.TimeoutExpired):
                pass
        return
    import signal as _signal
    for pid in pids:
        try:
            os.kill(pid, _signal.SIGTERM)
        except OSError:
            continue
    deadline = time.monotonic() + 3
    remaining = [p for p in pids if _pid_alive(p)]
    while remaining and time.monotonic() < deadline:
        time.sleep(0.05)
        remaining = [p for p in pids if _pid_alive(p)]
    for pid in remaining:
        try:
            os.kill(pid, _signal.SIGKILL)
        except OSError:
            pass


def _pid_alive(pid: int) -> bool:
    if _pid_is_zombie(pid):
        return False
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    except (OSError, ValueError):
        return False


def check_no_gradle_survivors(stage: Path, platform_name: str,
                              backend) -> None:
    pids = _surviving_gradle_pids(stage, platform_name, backend)
    if not pids:
        return
    print("Warning: Gradle process(es) %s survived the Godot run and "
          "reference the export stage; stopping them." % pids)
    _kill_pids(pids, platform_name)
    remaining = _surviving_gradle_pids(stage, platform_name, backend)
    if remaining:
        raise AndroidError(
            "surviving Gradle process(es) %s reference the export stage "
            "(%s); treating the cleanup as failed" % (remaining, stage))


def _assert_apk_has_no_desktop_sentry_libs(apk: Path) -> None:
    """Desktop Sentry libraries are staged for the editor only; they
    must never end up inside the exported APK."""
    if not zipfile.is_zipfile(apk):
        return
    with zipfile.ZipFile(apk) as zf:
        bad = [name for name in zf.namelist()
               if "/bin/linux/" in name or "/bin/windows/" in name]
    if bad:
        raise AndroidError(
            "exported APK contains desktop Sentry libraries (%s); they "
            "belong to the editor import only" % ", ".join(sorted(bad)))


def _checked_godot(backend, argv, cwd, env, log_dir, step, base_name,
                   timeout_seconds, log_file, platform_name, stage,
                   attempts=None) -> None:
    primary: Optional[BaseException] = None
    try:
        _checked(backend, argv, cwd, env, log_dir, step, base_name,
                 timeout_seconds, log_file, platform_name,
                 attempts=attempts)
    except BaseException as exc:
        primary = exc
    check_no_gradle_survivors(stage, platform_name, backend)
    if primary is not None:
        raise primary


class _OsFileLock:
    """Exclusive OS lock on a persistent lock file (fix D1-4).

    ``fcntl.flock`` on POSIX, ``msvcrt.locking`` on Windows. No PID
    records, no stale takeover: the kernel releases the lock when
    the holder dies, and the lock file itself is never deleted.
    """

    def __init__(self, lock_path, platform_name: str,
                 timeout: float = 600.0) -> None:
        self.lock_path = Path(lock_path)
        self.platform_name = platform_name
        self.timeout = timeout
        self._handle = None

    def acquire(self) -> "_OsFileLock":
        self.lock_path.parent.mkdir(parents=True, exist_ok=True)
        handle = open(self.lock_path, "a+")
        deadline = time.monotonic() + self.timeout
        while True:
            try:
                # Mechanism follows the host OS (tests simulate a
                # foreign platform_name on the same host).
                if os.name == "nt":
                    import msvcrt
                    handle.seek(0)
                    msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(handle.fileno(),
                                fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.monotonic() >= deadline:
                    handle.close()
                    raise AndroidError(
                        "timed out waiting for the lock %s (another "
                        "build holds it)" % self.lock_path)
                time.sleep(0.05)
        self._handle = handle
        return self

    def release(self) -> None:
        handle, self._handle = self._handle, None
        if handle is None:
            return
        try:
            if os.name == "nt":
                import msvcrt
                handle.seek(0)
                msvcrt.locking(handle.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                import fcntl
                fcntl.flock(handle.fileno(), fcntl.LOCK_UN)
        except (OSError, ImportError):
            pass
        try:
            handle.close()
        except OSError:
            pass

    def __enter__(self) -> "_OsFileLock":
        return self.acquire()

    def __exit__(self, exc_type, exc, tb) -> bool:
        self.release()
        return False


class _OutputLock:
    """Per-output publish lock (<apk>.lock, persistent OS lock).

    Held only around the publish+sidecar phase: the export itself
    writes to a private attempt path, so concurrent builds to the
    same output cannot corrupt each other's files, and the final
    rename is atomic under the lock.
    """

    def __init__(self, final: Path, platform_name: str) -> None:
        self.final = Path(final)
        self.lock_path = self.final.with_name(self.final.name + ".lock")
        self.platform_name = platform_name
        self._lock = _OsFileLock(self.lock_path, platform_name)

    def acquire(self, timeout: float = 600.0) -> None:
        self._lock.timeout = timeout
        self._lock.acquire()

    def release(self) -> None:
        self._lock.release()


def _tool_in_build_tools(tools: AndroidTools, stem: str,
                         platform_name: str) -> Path:
    build_tools = Path(tools.build_tools)
    for suffix in ("", ".exe", ".bat"):
        candidate = build_tools / (stem + suffix)
        if candidate.is_file():
            return candidate
    raise AndroidError(
        "%s not found in build-tools %s" % (stem, tools.build_tools))


def _expected_package(variant: str) -> str:
    if variant in ("performance-probe", "view3d-probe", "walk-probe",
                   "game-benchmark"):
        return BENCHMARK_PACKAGE
    return ANDROID_PACKAGE


def export_build_type(variant: str, signing: str) -> str:
    """Engine-template build type ("release"/"debug"), item 18.

    Independent of the signing key: measurement probes always use
    the release template, game-benchmark always the debug template
    (as in PowerShell), and game follows its signing mode.
    """
    if variant in PROBE_VARIANTS:
        return "release"
    if variant == "game-benchmark":
        return "debug"
    return "debug" if signing == "debug" else "release"


def _needs_separate_signing(variant: str, signing: str) -> bool:
    """True when apksigner signs after the export (items 1 and 18)."""
    return signing == "keystore" or \
        (variant in PROBE_VARIANTS and signing == "debug")


_DEBUG_TEMPLATE_MARKERS = ("libgodot.android.debug", "libsentry.android.debug")
_RELEASE_TEMPLATE_MARKERS = ("libgodot.android.release",
                             "libsentry.android.release")


def apk_build_type(apk) -> str:
    """Detect the engine-template build type from APK zip entries.

    Returns "debug", "release" or "unknown" (no template markers, or
    not a zip). Debug library names are the reliable signal: the
    debug template ships libsentry.android.debug / debug libgodot.
    """
    try:
        with zipfile.ZipFile(Path(apk)) as zf:
            names = [n.replace("\\", "/").lower() for n in zf.namelist()]
    except (OSError, zipfile.BadZipFile):
        return "unknown"
    if any(marker in name for marker in _DEBUG_TEMPLATE_MARKERS
           for name in names):
        return "debug"
    if any(marker in name for marker in _RELEASE_TEMPLATE_MARKERS
           for name in names):
        return "release"
    return "unknown"


def _run_direct(argv, cwd, env, log_dir: Path, base_name: str, step: str,
                timeout: float = 300, allow_nonzero: bool = False) -> int:
    """Run a short signer tool directly (fix D1-1).

    On Windows the supervisor process would otherwise carry the
    signing password in its own environment; these tools are short,
    so they run as plain timed subprocesses instead. Output lands
    in the same per-step log files the backend path writes.
    """
    out_path = Path(log_dir) / (base_name + ".out")
    err_path = Path(log_dir) / (base_name + ".err")
    try:
        proc = subprocess.run([str(a) for a in argv], cwd=str(cwd),
                              env=dict(env), stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, timeout=timeout)
        code, out, err = proc.returncode, proc.stdout, proc.stderr
        timed_out = False
    except subprocess.TimeoutExpired as exc:
        code, timed_out = None, True
        out, err = exc.output or b"", exc.stderr or b""
    except OSError as exc:
        raise AndroidError("%s could not start: %s" % (step, exc))
    try:
        out_path.write_bytes(out or b"")
        err_path.write_bytes(err or b"")
    except OSError:
        pass
    if timed_out:
        raise AndroidError(
            "%s timed out after %ss (logs in %s)"
            % (step, timeout, log_dir))
    if code != 0 and not allow_nonzero:
        raise AndroidError(
            "%s failed (exit %s); see %s and %s"
            % (step, code, out_path, err_path))
    return int(code or 0)


def _signer_checked(backend, direct: bool, argv, cwd, env, log_dir: Path,
                    step: str, base_name: str, platform_name: str,
                    timeout: float = 300) -> int:
    if direct:
        return _run_direct(argv, cwd, env, log_dir, base_name, step,
                           timeout=timeout)
    _checked(backend, argv, cwd, env, log_dir, step, base_name, 0, None,
             platform_name)
    return 0


def _zipalign_and_sign(unsigned_apk: Path, attempt_dir: Path, *,
                       tools: AndroidTools, platform_name: str,
                       signing_values: dict, backend, env: Mapping[str, str],
                       log_dir: Path, stage: Path,
                       direct: bool = False, tool_timeout: float = 300) -> Path:
    """Align + sign the unsigned export in its own step (item 1).

    The keystore password exists only in the signer/keytool child
    environment (``env:`` references in argv, never the value itself);
    Godot and Gradle never see credentials.
    """
    zipalign = zipalign_path(tools, platform_name)
    aligned = attempt_dir / "aligned.apk"
    _signer_checked(backend, direct,
             [str(zipalign), "-f", "-p", "4",
              str(unsigned_apk), str(aligned)],
             stage, env, log_dir, "zipalign", "zipalign", platform_name,
             timeout=tool_timeout)
    _signer_checked(backend, direct,
             [str(zipalign), "-c", "-p", "4", str(aligned)],
             stage, env, log_dir, "zipalign verify", "zipalign-verify",
             platform_name, timeout=tool_timeout)
    signer_env = dict(env)
    signer_env["VLACKY_SIGNER_KS_PASS"] = signing_values["password"]
    signer_env["VLACKY_SIGNER_KEY_PASS"] = signing_values["password"]
    signed = attempt_dir / "signed.apk"
    _signer_checked(backend, direct,
             apksigner_argv(tools, platform_name) + [
                 "sign", "--ks", signing_values["path"],
                 "--ks-key-alias", signing_values["alias"],
                 "--ks-pass", "env:VLACKY_SIGNER_KS_PASS",
                 "--key-pass", "env:VLACKY_SIGNER_KEY_PASS",
                 "--out", str(signed), str(aligned)],
             stage, signer_env, log_dir, "apksigner sign",
             "apksigner-sign", platform_name, timeout=tool_timeout)
    cert_file = attempt_dir / "signer-cert.der"
    keytool = _join_exe(Path(tools.jdk) / "bin", "keytool", platform_name)
    _signer_checked(backend, direct,
             [str(keytool), "-exportcert", "-keystore",
              signing_values["path"], "-alias", signing_values["alias"],
              # keytool reads "-storepass env:X" as a LITERAL password
              # "env:X" (fix D1-1); the colon form is the env lookup.
              "-storepass:env", "VLACKY_SIGNER_KS_PASS",
              "-file", str(cert_file)],
             stage, signer_env, log_dir, "keytool exportcert",
             "keytool-cert", platform_name, timeout=tool_timeout)
    if not cert_file.is_file() or cert_file.stat().st_size == 0:
        raise AndroidError(
            "keytool did not export the signing certificate; refusing "
            "to trust the signed APK unverified")
    expected_digest = file_digest(cert_file, "sha256").lower()
    _signer_checked(backend, direct,
             apksigner_argv(tools, platform_name)
             + ["verify", "--print-certs", str(signed)],
             stage, env, log_dir, "apksigner verify certs",
             "apksigner-certs", platform_name, timeout=tool_timeout)
    certs_log = log_dir / "apksigner-certs.out"
    text, ok = runner.read_log_text_strict(certs_log, attempts=5,
                                           delay=0.02)
    digests = set()
    if ok:
        digests = {d.lower() for d in re.findall(
            r"certificate SHA-256 digest:\s*([0-9a-fA-F]{64})", text)}
    if expected_digest not in digests:
        raise AndroidError(
            "the signed APK is not signed by the expected keystore "
            "certificate (expected SHA-256 %s, apksigner reports %s); "
            "refusing to publish it"
            % (expected_digest,
               ", ".join(sorted(digests)) or "no certificate"))
    return signed


def _validate_attempt_apk(apk: Path, *, expected_package: str,
                          version: str, version_code: int,
                          architecture: str, signing: str,
                          tools: AndroidTools, platform_name: str,
                          backend, env: Mapping[str, str], log_dir: Path,
                          stage: Path, direct: bool = False,
                          tool_timeout: float = 300) -> None:
    """Package, version, ABI and signing checks on the attempt file."""
    aapt = _tool_in_build_tools(tools, "aapt", platform_name)
    _checked(backend, [str(aapt), "dump", "badging", str(apk)],
             stage, env, log_dir, "aapt badging", "aapt-badging", 0, None,
             platform_name)
    text, ok = runner.read_log_text_strict(log_dir / "aapt-badging.out",
                                           attempts=5, delay=0.02)
    match = re.search(
        r"package: name='([^']+)' versionCode='([^']*)' "
        r"versionName='([^']*)'", text if ok else "")
    if not match:
        raise AndroidError(
            "attempt APK badging could not be parsed; refusing to "
            "publish it (see logs in %s)" % log_dir)
    package, code_text, name_text = match.groups()
    if package != expected_package or \
            code_text != str(version_code) or name_text != version:
        raise AndroidError(
            "attempt APK identity mismatch: package=%s versionCode=%s "
            "versionName=%s (expected package=%s versionCode=%d "
            "versionName=%s); refusing to publish"
            % (package, code_text, name_text, expected_package,
               version_code, version))
    if not zipfile.is_zipfile(apk):
        raise AndroidError("attempt APK %s is not a zip archive" % apk)
    with zipfile.ZipFile(apk) as zf:
        abis = {name.split("/")[1] for name in zf.namelist()
                if name.startswith("lib/") and name.count("/") >= 2}
    expected_abi = "arm64-v8a" if architecture == "arm64" else "x86_64"
    if expected_abi not in abis:
        raise AndroidError(
            "attempt APK lacks the %s ABI (contains: %s); refusing to "
            "publish" % (expected_abi, ", ".join(sorted(abis)) or "none"))
    if signing == "unsigned":
        if direct:
            code = _run_direct(
                apksigner_argv(tools, platform_name)
                + ["verify", str(apk)],
                stage, env, log_dir, "apksigner-unsigned",
                "apksigner unsigned check", timeout=tool_timeout,
                allow_nonzero=True)
        else:
            outcome = _run_backend_step(
                backend, apksigner_argv(tools, platform_name)
                + ["verify", str(apk)],
                stage, env, log_dir, "apksigner unsigned check",
                "apksigner-unsigned", 0, None, platform_name, attempts=1)
            code = outcome.exit_code
        if code == 0:
            raise AndroidError(
                "unsigned attempt APK unexpectedly verifies as signed; "
                "refusing to publish it as unsigned")
    elif signing == "debug":
        _signer_checked(backend, direct, apksigner_argv(tools, platform_name)
                 + ["verify", "--verbose", str(apk)],
                 stage, env, log_dir, "apksigner verify", "apksigner",
                 platform_name, timeout=tool_timeout)
    # keystore: certificate already verified in _zipalign_and_sign.


# --- Portable editor, Android plugin and Sentry SDK ------------------------


def prepare_portable_editor(tools: AndroidTools, temp: Path) -> Tuple[Path, Path]:
    """Per-run portable editor copy; returns (portable_dir, godot_exe).

    The PowerShell script shares one ``vlacky-godot-<version>``
    directory across concurrent builds and copies into it in place.
    Here every build gets its own ``vlacky-godot-<version>-<32 hex>``
    directory, so two concurrent builds can neither corrupt the shared
    copies nor overwrite each other's editor settings. The directory is
    removed (guarded) after the build.
    """
    portable = temp / ("vlacky-godot-%s-%s"
                       % (tools.version, secrets.token_hex(16)))
    portable.mkdir(parents=True)
    _make_owner_only(portable)
    editor_data = portable / "editor_data"
    templates = editor_data / "export_templates" / ("%s.stable" % tools.version)
    templates.mkdir(parents=True)
    _write_text(portable / "_sc_", "")
    engine = Path(tools.godot)
    candidates = [engine]
    if engine.name.endswith("_console.exe"):
        sibling = engine.with_name(engine.name[: -len("_console.exe")] + ".exe")
        if sibling.is_file():
            candidates.append(sibling)
    for candidate in candidates:
        shutil.copyfile(candidate, portable / candidate.name)
        try:
            shutil.copystat(candidate, portable / candidate.name)
        except OSError:
            pass
    for name in ANDROID_TEMPLATE_FILES:
        shutil.copyfile(tools.templates / name, templates / name)
    minor = ".".join(tools.version.split(".")[:2])
    settings = ('[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
                'export/android/java_sdk_path = "%s"\n'
                'export/android/android_sdk_path = "%s"\n'
                'export/android/shutdown_adb_on_exit = false\n'
                % (tools.jdk.replace("\\", "/"), tools.sdk.replace("\\", "/")))
    _write_text(editor_data / ("editor_settings-%s.tres" % minor), settings)
    return portable, portable / engine.name


def build_android_plugin(tools: AndroidTools, destination: Path, *,
                         backend, env: Mapping[str, str], log_dir: Path,
                         temp: Path, platform_name: str,
                         fetcher: Optional[Fetcher] = None,
                         tools_dir: Optional[Path] = None,
                         environ: Optional[Mapping[str, str]] = None) -> None:
    """Port of tools/build-android-plugin.ps1 (updates.aar)."""
    tools_dir = Path(__file__).resolve().parent if tools_dir is None \
        else Path(tools_dir)
    pin = GODOT_LIB_SHA256.get(tools.version)
    if pin is None:
        raise AndroidError(
            "no pinned SHA-256 for godot-lib %s; refusing an unpinned "
            "download (add a verified pin to GODOT_LIB_SHA256 in "
            "tools/vlacky_android.py first)" % tools.version)
    cache = download_cache_dir(environ or os.environ, platform_name)
    aar_name = "godot-lib.%s.stable.template_release.aar" % tools.version
    aar = fetch_verified(
        "https://github.com/godotengine/godot-builds/releases/download/"
        "%s-stable/%s" % (tools.version, aar_name),
        cache / aar_name, "sha256", pin, fetcher=fetcher,
        label="godot-lib AAR", temp_root=temp, cache_root=cache)
    work = temp / ("vlacky-plugin-" + secrets.token_hex(16))
    try:
        (work / "classes").mkdir(parents=True)
        (work / "aar").mkdir(parents=True)
        with zipfile.ZipFile(aar) as zf:
            try:
                info = zf.getinfo("classes.jar")
            except KeyError:
                raise AndroidError(
                    "godot-lib AAR %s has no classes.jar entry" % aar_name)
            target = _safe_member_target(work, "godot.jar")
            with zf.open(info) as source, open(target, "wb") as out:
                shutil.copyfileobj(source, out)
        plugin_dir = tools_dir / "android-plugin"
        sources = sorted(str(p) for p in plugin_dir.glob("*.java"))
        if not sources:
            raise AndroidError("no Android plugin sources in %s" % plugin_dir)
        classpath = os.pathsep.join([str(tools.platform / "android.jar"),
                                     str(work / "godot.jar")])
        jdk_bin = Path(tools.jdk) / "bin"
        _checked(backend,
                 [_join_exe(jdk_bin, "javac", platform_name).__str__(),
                  "-encoding", "UTF-8", "-source", "8", "-target", "8",
                  "-classpath", classpath, "-d", str(work / "classes")]
                 + sources,
                 work, env, log_dir, "Android plugin javac", "plugin-javac",
                 0, None, platform_name)
        _checked(backend,
                 [_join_exe(jdk_bin, "jar", platform_name).__str__(),
                  "cf", str(work / "aar" / "classes.jar"),
                  "-C", str(work / "classes"), "."],
                 work, env, log_dir, "Android plugin jar", "plugin-jar",
                 0, None, platform_name)
        shutil.copyfile(plugin_dir / "AndroidManifest.xml",
                        work / "aar" / "AndroidManifest.xml")
        destination = Path(destination)
        destination.parent.mkdir(parents=True, exist_ok=True)
        partial = destination.with_name(
            destination.name + ".part-" + secrets.token_hex(8))
        try:
            with zipfile.ZipFile(partial, "w", zipfile.ZIP_DEFLATED) as zf:
                for entry in sorted((work / "aar").iterdir()):
                    if entry.is_file():
                        zf.write(entry, entry.name)
            os.replace(partial, destination)
        finally:
            try:
                if partial.exists():
                    partial.unlink()
            except OSError:
                pass
    finally:
        shutil.rmtree(work, ignore_errors=True)
        try:
            aar.unlink()
        except OSError:
            pass


def prepare_sentry_sdk(destination: Path, *, dsn: str, temp: Path,
                       fetcher: Optional[Fetcher] = None,
                       platform_name: Optional[str] = None,
                       environ: Optional[Mapping[str, str]] = None) -> None:
    """Port of tools/sentry-sdk.ps1 (pinned SHA-256, verified cache).

    Also stages the Linux editor library when the archive carries it:
    a Linux/WSL import loads ``bin/linux/x86_64`` and fails without it
    (the PowerShell script only ever ran the import on Windows). The
    desktop libraries never belong in the APK; the build asserts that
    on the exported APK's contents.
    """
    platform_name = sys.platform if platform_name is None else platform_name
    destination = Path(destination).resolve()
    cache_root = download_cache_dir(environ or os.environ, platform_name)
    cache = cache_root / "sentry" / SENTRY_SDK_VERSION
    archive = fetch_verified(SENTRY_SDK_URL, cache / "sdk.zip", "sha256",
                             SENTRY_SDK_SHA256, fetcher=fetcher,
                             label="Sentry SDK", temp_root=temp,
                             cache_root=cache_root)
    unpacked = temp / ("vlacky-sentry-" + secrets.token_hex(16))
    try:
        safe_extract_zip(archive, unpacked)
        source = unpacked / "addons" / "sentry"
        if not source.is_dir():
            raise AndroidError("Sentry SDK archive has no addons/sentry tree")
        target = destination / "addons" / "sentry"
        (target / "bin" / "windows").mkdir(parents=True, exist_ok=True)
        for name in ("sentry.gdextension", "LICENSE.md"):
            shutil.copyfile(source / name, target / name)
        for src_rel, dst_rel in ((Path("bin/windows/x86_64"), Path("bin/windows")),
                                 (Path("bin/android"), Path("bin"))):
            src = source / src_rel
            if not src.is_dir():
                raise AndroidError("Sentry SDK archive is missing %s" % src_rel)
            shutil.copytree(src, target / dst_rel / src.name, dirs_exist_ok=True)
        linux_src = source / "bin" / "linux" / "x86_64"
        if linux_src.is_dir():
            shutil.copytree(linux_src,
                            target / "bin" / "linux" / "x86_64",
                            dirs_exist_ok=True)
        elif platform_name.startswith("linux"):
            raise AndroidError(
                "Sentry SDK archive is missing bin/linux/x86_64 (the "
                "Linux editor import would fail to load the library)")
        license_dir = destination / "diagnostics"
        license_dir.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / "LICENSE.md",
                        license_dir / "Sentry-LICENSE.txt")
    finally:
        shutil.rmtree(unpacked, ignore_errors=True)
        try:
            archive.unlink()
        except (OSError, UnboundLocalError):
            pass
    if dsn:
        if not re.fullmatch(
                r"https://[A-Za-z0-9]+@[A-Za-z0-9.-]+(?::[0-9]+)?/[0-9]+",
                dsn):
            raise AndroidError(
                "pass an HTTPS Sentry project DSN, not an access token")
        _write_text(destination / "diagnostics" / "sentry.json",
                    json.dumps({"dsn": dsn}, ensure_ascii=False, indent=2) + "\n")


# --- Android templates installation ----------------------------------------


def _templates_complete(directory: Path) -> bool:
    for name in ANDROID_TEMPLATE_FILES:
        path = Path(directory) / name
        try:
            if not path.is_file() or path.stat().st_size == 0:
                return False
        except OSError:
            return False
    return True


def install_templates_from_archive(archive: Path, destination: Path) -> Path:
    """Install the three Android templates from a .tpz archive atomically.

    Entries are extracted into a staging sibling and only published
    once all three templates are present and non-empty. A valid
    existing installation is never overwritten by a partial one: if the
    destination already holds all three files it is left untouched.
    """
    archive = Path(archive)
    destination = Path(destination)
    if _templates_complete(destination):
        return destination
    staging = destination.with_name(
        destination.name + ".tmp-" + secrets.token_hex(8))
    try:
        with zipfile.ZipFile(archive) as zf:
            for name in ANDROID_TEMPLATE_FILES:
                member = "templates/" + name
                target = _safe_member_target(staging, name)
                try:
                    info = zf.getinfo(member)
                except KeyError:
                    raise AndroidError(
                        "template archive %s is missing %s"
                        % (archive.name, member))
                target.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(info) as source, open(target, "wb") as out:
                    shutil.copyfileobj(source, out, length=1024 * 1024)
        if not _templates_complete(staging):
            raise AndroidError(
                "extracted templates in %s are incomplete; refusing to "
                "publish them" % staging)
        # Publish per file: the version directory also holds other
        # platforms' templates (e.g. the desktop ones), which must
        # survive an Android templates install untouched.
        destination.mkdir(parents=True, exist_ok=True)
        for name in ANDROID_TEMPLATE_FILES:
            os.replace(staging / name, destination / name)
    finally:
        if staging.exists():
            shutil.rmtree(staging, ignore_errors=True)
    return destination


def run_templates(*, archive: Optional[str] = None,
                  godot_override: Optional[str] = None,
                  timeout_scale=None,
                  version_override: Optional[str] = None,
                  environ: Optional[Mapping[str, str]] = None,
                  platform_name: Optional[str] = None,
                  which: Optional[vlacky.WhichCommand] = None,
                  user_reader: Optional[Callable[[], str]] = None,
                  version_runner: Optional[VersionRunner] = None,
                  fetcher: Optional[Fetcher] = None) -> int:
    """`templates --platform android`: pinned archive, atomic install.

    ``timeout_scale`` (else VLACKY_TIMEOUT_SCALE, else 1) multiplies
    only the default Godot --version probe timeout; the download
    itself is a network wait and is not scaled.
    """
    environ = os.environ if environ is None else environ
    platform_name = sys.platform if platform_name is None else platform_name
    try:
        scale = vlacky.resolve_timeout_scale(timeout_scale, environ)
    except ValueError as exc:
        raise AndroidUsageError(str(exc))
    environ = runner.scrubbed_environ(environ)  # one scrubbed env (D1-3)
    which = vlacky.make_which(environ) if which is None else which
    if user_reader is None:
        user_reader = (vlacky._registry_user_godot_console
                       if platform_name == "win32" else (lambda: ""))
    if version_runner is None:
        probe_timeout = vlacky.scaled_timeout_seconds(15, scale)
        version_runner = lambda godot_path: default_version_runner(
            godot_path, timeout=probe_timeout)  # noqa: E731
    try:
        if version_override:
            version = version_override
        else:
            godot_path, _source = vlacky.resolve_godot(
                godot_override, environ, platform_name, which, user_reader)
            if not godot_path:
                raise AndroidUsageError(
                    "Godot not found: pass --godot or set GODOT_CONSOLE "
                    "so the templates version can be resolved")
            expanded = Path(godot_path).expanduser()
            if expanded.is_absolute() or expanded.is_file():
                resolved = str(expanded.resolve())
            elif which(godot_path):
                resolved = which(godot_path)
            else:
                resolved = godot_path
            code, out, _err = version_runner(resolved)
            text = ""
            for line in out.splitlines():
                if line.strip():
                    text = line.strip()
                    break
            match = _GODOT_STABLE_RE.match(text) if code == 0 else None
            if not match:
                raise AndroidError(
                    "cannot resolve a stable Godot x.y.z version from "
                    "%s --version (exit %s)" % (resolved, code))
            version = match.group(1)
        if not _VERSION_RE.match(version):
            raise AndroidUsageError("invalid Godot version %r" % (version,))
        pin = GODOT_TEMPLATES_SHA512.get(version)
        if pin is None:
            raise AndroidError(
                "no pinned SHA-512 for Godot %s export templates "
                "(GODOT_TEMPLATES_SHA512 in .github/workflows/build.yml); "
                "refusing an unpinned archive" % version)
        temp = temp_root(environ)
        if archive:
            archive_path = Path(archive).expanduser().resolve()
            if not archive_path.is_file():
                raise AndroidUsageError(
                    "template archive not found: %s" % archive_path)
            actual = file_digest(archive_path, "sha512")
            if actual.lower() != pin.lower():
                raise AndroidError(
                    "export templates: SHA-512 mismatch for %s "
                    "(expected %s, got %s); refusing to extract"
                    % (archive_path, pin, actual))
        else:
            name = "Godot_v%s-stable_export_templates.tpz" % version
            cache_root = download_cache_dir(environ, platform_name)
            archive_path = fetch_verified(
                "https://github.com/godotengine/godot-builds/releases/"
                "download/%s-stable/%s" % (version, name),
                cache_root / name, "sha512", pin,
                fetcher=fetcher, label="export templates", temp_root=temp,
                cache_root=cache_root)
        destination = templates_dir(environ, platform_name, version)
        try:
            install_templates_from_archive(archive_path, destination)
        finally:
            # Downloaded archives are private verified copies; a
            # caller-supplied --archive stays the caller's file.
            if not archive:
                try:
                    archive_path.unlink()
                except OSError:
                    pass
        print("Android export templates (%s): %s" % (version, destination))
        return EXIT_PASS
    except (_Interrupted, runner._Interrupted, KeyboardInterrupt):
        return EXIT_INTERRUPTED
    except AndroidError as exc:
        print("Error: %s" % (exc,), file=sys.stderr)
        return exc.exit_code


# --- The build itself -------------------------------------------------------


def _child_env(environ: Mapping[str, str], tools: AndroidTools,
               extra_signing: Optional[Mapping[str, str]] = None) -> dict:
    """Child environment: signing secrets stripped unless explicitly given."""
    env = dict(environ)
    for name in SIGNING_ENV_VARS:
        env.pop(name, None)
    env["JAVA_HOME"] = tools.jdk
    env["ANDROID_HOME"] = tools.sdk
    env["ANDROID_SDK_ROOT"] = tools.sdk
    if extra_signing:
        env.update(extra_signing)
    return env


def _check_secret_file_permissions(path_text: str, env_name: str,
                                   platform_name: str,
                                   stat_result=None) -> Path:
    """Validate a keystore/password file before the tool reads or uses it.

    On POSIX the file must be a regular file owned by the current user
    and must not be readable by group or others. Error messages name the
    environment variable only, never the path or any file content.
    """
    path = Path(path_text).expanduser()
    try:
        result = stat_result if stat_result is not None else os.stat(path)
    except OSError as exc:
        raise AndroidError(
            "the file named by %s cannot be stat'ed (%s); check that the "
            "explicit %s path exists" % (env_name, exc.strerror or exc,
                                         env_name))
    if not stat.S_ISREG(result.st_mode):
        raise AndroidError(
            "the file named by %s is not a regular file" % env_name)
    if platform_name.startswith("linux") or platform_name == "darwin":
        getuid = getattr(os, "getuid", None)
        if getuid is not None and result.st_uid != getuid():
            raise AndroidError(
                "refusing the file named by %s: it is not owned by the "
                "current user" % env_name)
        if result.st_mode & 0o077:
            raise AndroidError(
                "refusing the file named by %s: it is readable by group "
                "or others; restrict it to the owner only (chmod 600)"
                % env_name)
    return path


def _read_password_file(path_text: str, platform_name: str) -> str:
    path = _check_secret_file_permissions(
        path_text, KEYSTORE_PASSWORD_FILE_ENV, platform_name)
    try:
        raw = path.read_bytes()
    except OSError as exc:
        raise AndroidError(
            "the password file named by %s cannot be read (%s)"
            % (KEYSTORE_PASSWORD_FILE_ENV, exc.strerror or exc))
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        raise AndroidError(
            "the password file named by %s is not valid UTF-8"
            % KEYSTORE_PASSWORD_FILE_ENV)
    # Strip only a trailing CR/LF (one CRLF pair, or one CR or LF).
    if text.endswith("\r\n"):
        text = text[:-2]
    elif text.endswith("\n") or text.endswith("\r"):
        text = text[:-1]
    return text


def _signing_env(environ: Mapping[str, str], platform_name: str) -> dict:
    """Map VLACKY_ANDROID_KEYSTORE_* to the names Godot reads (export only).

    Exactly one password source may be set: the password itself or a
    password file path. Missing or conflicting variables are a usage
    error; there is no default location. The keystore file itself is
    validated (POSIX ownership/permissions) but not read here.
    """
    path = environ.get(KEYSTORE_PATH_ENV) or ""
    alias = environ.get(KEYSTORE_ALIAS_ENV) or ""
    password = environ.get(KEYSTORE_PASSWORD_ENV) or ""
    password_file = environ.get(KEYSTORE_PASSWORD_FILE_ENV) or ""
    missing = []
    if not path:
        missing.append(KEYSTORE_PATH_ENV)
    if not alias:
        missing.append(KEYSTORE_ALIAS_ENV)
    if not password and not password_file:
        missing.append("%s or %s" % (KEYSTORE_PASSWORD_ENV,
                                     KEYSTORE_PASSWORD_FILE_ENV))
    if missing:
        raise AndroidUsageError(
            "--signing keystore needs %s set in the environment (never "
            "pass a keystore password on the command line); there is no "
            "default keystore location" % ", ".join(missing))
    if password and password_file:
        raise AndroidUsageError(
            "set exactly one of %s and %s, not both"
            % (KEYSTORE_PASSWORD_ENV, KEYSTORE_PASSWORD_FILE_ENV))
    _check_secret_file_permissions(path, KEYSTORE_PATH_ENV, platform_name)
    if password_file:
        password = _read_password_file(password_file, platform_name)
        if not password:
            raise AndroidError(
                "the password file named by %s is empty after stripping "
                "the trailing CR/LF" % KEYSTORE_PASSWORD_FILE_ENV)
    return {
        "GODOT_ANDROID_KEYSTORE_RELEASE_PATH": path,
        "GODOT_ANDROID_KEYSTORE_RELEASE_USER": alias,
        "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD": password,
    }


def _validate_signing_inputs(root: Path, environ: Mapping[str, str],
                             signing: str, platform_name: str
                             ) -> Optional[dict]:
    """Resolve + validate keystore inputs before any staging happens.

    A keystore or password file inside the checkout would be copied
    into the export stage by the normal file selection, so it is
    refused up front (the error names the variable, never the path).
    The inside-checkout refusal applies in EVERY signing mode
    whenever the path variables are set (fix D1-2); only the full
    keystore validation is keystore-only. Returns the validated
    signing values for later steps, or None.
    """
    root_resolved = Path(root).resolve()
    if signing != "keystore":
        for env_name in (KEYSTORE_PATH_ENV, KEYSTORE_PASSWORD_FILE_ENV):
            raw = environ.get(env_name) or ""
            if not raw:
                continue
            try:
                resolved = Path(raw).expanduser().resolve()
            except (OSError, RuntimeError) as exc:
                raise AndroidError(
                    "cannot resolve the file named by %s: %s"
                    % (env_name, exc))
            if resolved == root_resolved or \
                    root_resolved in resolved.parents:
                raise AndroidError(
                    "the file named by %s lies inside the checkout "
                    "(%s); the stage file selection would copy it "
                    "into the export. Move the signing file outside "
                    "the project and point %s at the new location."
                    % (env_name, root_resolved, env_name))
        return None
    values = _signing_env(environ, platform_name)
    candidates = [
        (KEYSTORE_PATH_ENV,
         values["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"]),
        (KEYSTORE_PASSWORD_FILE_ENV,
         environ.get(KEYSTORE_PASSWORD_FILE_ENV) or ""),
    ]
    for env_name, raw in candidates:
        if not raw:
            continue
        try:
            resolved = Path(raw).expanduser().resolve()
        except (OSError, RuntimeError) as exc:
            raise AndroidError(
                "cannot resolve the file named by %s: %s" % (env_name, exc))
        if resolved == root_resolved or \
                root_resolved in resolved.parents:
            raise AndroidError(
                "the file named by %s lies inside the checkout (%s); the "
                "stage file selection would copy it into the export. "
                "Move the signing file outside the project and point "
                "%s at the new location." % (env_name, root_resolved,
                                             env_name))
    return {
        "path": values["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"],
        "alias": values["GODOT_ANDROID_KEYSTORE_RELEASE_USER"],
        "password": values["GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD"],
    }


def _ensure_debug_keystore(tools: AndroidTools, *, backend,
                           env: Mapping[str, str], log_dir: Path,
                           temp: Path, environ: Mapping[str, str],
                           platform_name: str) -> Path:
    """Create the debug keystore only when missing; never overwrite it.

    Item 17 + fix D1-4: two builds (even parallel ones) must produce
    the same debug certificate. Creation is serialized by a
    persistent OS lock file next to the keystore; under the lock,
    generate into a temp sibling and ``os.replace`` it into place
    only when the keystore is still missing (the existing file
    always wins, byte for byte). No PID records, no hard links.
    """
    keystore = debug_keystore_path(environ, platform_name)
    if keystore.is_file():
        return keystore
    keystore.parent.mkdir(parents=True, exist_ok=True)
    keytool = _join_exe(Path(tools.jdk) / "bin", "keytool", platform_name)
    lock = _OsFileLock(keystore.with_name(keystore.name + ".lock"),
                       platform_name)
    lock.acquire()
    tmp_keystore = keystore.parent / (
        ".debug.keystore.tmp-" + secrets.token_hex(8))
    try:
        if keystore.is_file():
            return keystore
        _checked(backend,
                 [str(keytool), "-genkeypair", "-keystore",
                  str(tmp_keystore),
                  "-alias", DEBUG_KEYSTORE_ALIAS, "-keyalg", "RSA",
                  "-keysize", "2048", "-validity", "10000", "-storepass",
                  DEBUG_KEYSTORE_PASSWORD, "-keypass",
                  DEBUG_KEYSTORE_PASSWORD, "-dname",
                  "CN=Android Debug,O=Android,C=US"],
                 temp, env, log_dir, "debug keystore", "keytool", 0, None,
                 platform_name)
        if not keystore.is_file():
            os.replace(tmp_keystore, keystore)
    finally:
        try:
            tmp_keystore.unlink()
        except OSError:
            pass
        lock.release()
    return keystore


def _write_machine_config(tools: AndroidTools, environ: Mapping[str, str],
                          platform_name: str) -> None:
    path = machine_config_path(environ, platform_name)
    if path is None:
        return
    try:
        _write_text(path, json.dumps(
            {"Godot": tools.godot, "Jdk": tools.jdk, "Sdk": tools.sdk},
            ensure_ascii=False, indent=2) + "\n")
    except OSError as exc:
        # The verified APK and its sidecar already exist; a failed cache
        # note must not turn the finished build into a failure.
        print("Warning: could not save the machine tool config: %s" % exc)


def run_android_build(
        root: Path, *,
        variant: str = "game",
        signing: str = "debug",
        architecture: str = "arm64",
        rendering_method: str = "",
        picture_factor: float = 0.0,
        walk_mode: str = "",
        walk_limit: str = "",
        version: Optional[str] = None,
        output: Optional[str] = None,
        godot_override: Optional[str] = None,
        jdk_override: Optional[str] = None,
        sdk_override: Optional[str] = None,
        timeout_seconds=None,
        timeout_scale=None,
        environ: Optional[Mapping[str, str]] = None,
        platform_name: Optional[str] = None,
        which: Optional[vlacky.WhichCommand] = None,
        user_reader: Optional[Callable[[], str]] = None,
        version_runner: Optional[VersionRunner] = None,
        backend=None,
        git_runner: Optional[runner.GitRunner] = None,
        fetcher: Optional[Fetcher] = None,
        announce: bool = True) -> int:
    """`build --platform android`: port of tools/android.ps1 (build half).

    Never invokes adb and never installs anything. Returns an exit code;
    secrets are never printed or put in any result.
    """
    environ = os.environ if environ is None else environ
    platform_name = sys.platform if platform_name is None else platform_name
    which = vlacky.make_which(environ) if which is None else which
    root = Path(root)
    stage: Optional[Path] = None
    portable: Optional[Path] = None
    log_dir: Optional[Path] = None
    output_lock: Optional[_OutputLock] = None
    attempt_dirs: List[Path] = []
    completed = False
    # SIGINT and SIGTERM both go through the runner's verified cleanup
    # (owned trees stopped, then exit 130).
    restore_signals = runner._install_signal_handlers()
    try:
        validate_build_options(
            variant=variant, signing=signing, architecture=architecture,
            rendering_method=rendering_method,
            picture_factor=picture_factor, walk_mode=walk_mode,
            walk_limit=walk_limit)
        # Timeout scale (CLI wins over VLACKY_TIMEOUT_SCALE, else 1):
        # without an explicit --timeout-seconds the per-Godot-call
        # guard (the Godot export, hence Gradle) and the short direct
        # signer-tool timeout scale with it; an explicit value stays
        # absolute. Network fetches and lock waits are not scaled.
        try:
            scale = vlacky.resolve_timeout_scale(timeout_scale, environ)
        except ValueError as exc:
            raise AndroidUsageError(str(exc))
        if timeout_seconds is None:
            timeout_seconds = vlacky.scaled_timeout_seconds(
                DEFAULT_GODOT_TIMEOUT_SECONDS, scale)
        elif timeout_seconds <= 0:
            raise AndroidUsageError("timeout-seconds must be positive")
        signer_timeout = vlacky.scaled_timeout_seconds(300, scale)
        # One scrubbed environment for every child (fix D1-3), created
        # once here. Signing inputs are extracted from the raw
        # environment first (validation only, no subprocess), then
        # every child below - git, tools, Godot, holder - sees only
        # the scrubbed copy.
        signing_values = _validate_signing_inputs(root, environ, signing,
                                                  platform_name)
        environ = runner.scrubbed_environ(environ)
        # Short signer tools run directly (not through the Windows
        # supervisor) so the password never sits in the supervisor's
        # environment (fix D1-1). Fake backends in tests keep the
        # supervisor path.
        signer_direct = backend is None
        if backend is None:
            backend = runner.make_default_backend(platform_name, which)
        if isinstance(backend, runner.WindowsBackend) \
                and not backend.available:
            raise AndroidError(
                "Windows Python runner unavailable: PowerShell "
                "(powershell.exe or pwsh) and "
                "tools/win32-test-supervisor.ps1 are required for the "
                "Win32 process-tree supervisor.")
        if git_runner is None:
            git_runner = runner.make_default_git_runner(
                root, which, env=environ)
        # Provenance snapshot before the first input is read (the stage
        # is then a copy of exactly this source state). Signing inputs
        # were already resolved and validated above, before staging.
        provenance_start = runner.get_source_provenance(root, git_runner)
        tools = resolve_android_tools(
            godot_override, jdk_override, sdk_override, environ=environ,
            platform_name=platform_name, which=which,
            user_reader=user_reader, version_runner=version_runner,
            timeout_scale=scale)
        if announce:
            print("Godot %s.stable, JDK 17, SDK %s"
                  % (tools.version, tools.sdk))
        missing_templates = [name for name in ANDROID_TEMPLATE_FILES
                             if not (tools.templates / name).is_file()]
        if missing_templates:
            raise AndroidError(
                "Android export templates missing in %s: %s; install "
                "them with 'python tools/vlacky.py templates --platform "
                "android'" % (tools.templates, ", ".join(missing_templates)))
        metadata_path = root / "updates" / "release.json"
        try:
            metadata = json.loads(
                metadata_path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            raise AndroidError(
                "cannot read %s: %s" % (metadata_path, exc))
        if not isinstance(metadata, dict):
            raise AndroidError("%s is not a JSON object" % metadata_path)
        if not version:
            version = str(metadata.get("version") or "")
        version_code = get_release_code(version)

        temp = temp_root(environ)
        temp.mkdir(parents=True, exist_ok=True)
        portable, portable_godot = prepare_portable_editor(tools, temp)
        log_dir = Path(tempfile.mkdtemp(
            prefix="vlacky-android-build-", dir=str(temp))).resolve()
        child_env = _child_env(environ, tools)
        engine_log = log_dir / "export.log"

        stage = make_export_stage(temp)
        copy_stage_files(root, stage, select_stage_files(root, git_runner))
        android_dir = stage / "android"
        android_dir.mkdir(parents=True, exist_ok=True)
        safe_extract_zip(tools.templates / "android_source.zip",
                         android_dir / "build", restore_modes=True)
        _write_text(android_dir / ".build_version",
                    "%s.stable" % tools.version)
        _write_text(android_dir / ".gdignore", "")
        gradle_properties = android_dir / "build" / "gradle.properties"
        if not gradle_properties.is_file():
            raise AndroidError("android_source.zip has no gradle.properties")
        gradle_text = gradle_properties.read_text(
            encoding="utf-8", errors="replace")
        _write_text(gradle_properties,
                    gradle_text + "\norg.gradle.daemon=false\n"
                    "org.gradle.workers.max=2\n"
                    "org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8\n")
        distribution_sha = environ.get("GRADLE_DISTRIBUTION_SHA256") or ""
        if distribution_sha:
            wrapper = (android_dir / "build" / "gradle" / "wrapper"
                       / "gradle-wrapper.properties")
            if not wrapper.is_file():
                raise AndroidError(
                    "GRADLE_DISTRIBUTION_SHA256 is set but %s is missing"
                    % wrapper)
            _write_text(wrapper, wrapper.read_text(
                encoding="utf-8", errors="replace")
                + "\ndistributionSha256Sum=%s\n" % distribution_sha)
        if signing == "unsigned":
            verification_source = (root / "tools"
                                   / "gradle-verification-metadata.xml")
            if not verification_source.is_file():
                raise AndroidError(
                    "pinned Gradle verification metadata missing: %s"
                    % verification_source)
            target = (android_dir / "build" / "gradle"
                      / "verification-metadata.xml")
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(verification_source, target)
        build_android_plugin(
            tools, stage / "addons" / "android_updates" / "bin" / "updates.aar",
            backend=backend, env=child_env, log_dir=log_dir, temp=temp,
            platform_name=platform_name, fetcher=fetcher,
            tools_dir=root / "tools", environ=environ)
        prepare_sentry_sdk(stage, dsn=environ.get("SENTRY_DSN") or "",
                           temp=temp, fetcher=fetcher,
                           platform_name=platform_name, environ=environ)

        debug_keystore = debug_keystore_path(environ, platform_name)
        preset_path = stage / "export_presets.cfg"
        if not preset_path.is_file():
            raise AndroidError("staged export_presets.cfg is missing")
        preset_text = preset_path.read_text(encoding="utf-8",
                                            errors="replace")
        preset_text = apply_preset_edits(
            preset_text, version=version, version_code=version_code,
            signing=signing, architecture=architecture, variant=variant,
            debug_keystore=debug_keystore)
        _write_text(preset_path, preset_text)

        tools_dir = root / "tools"
        if variant in ("performance-probe", "view3d-probe", "walk-probe"):
            shutil.copyfile(tools_dir / "performance_scene.gd",
                            stage / "performance_scene.gd")
            shutil.copyfile(tools_dir / "simulation_fixture.gd",
                            stage / "simulation_fixture.gd")
            probe_scene = ('[gd_scene load_steps=2 format=3]\n\n'
                           '[ext_resource type="Script" '
                           'path="res://performance_scene.gd" id="1"]\n\n'
                           '[node name="PerformanceProbe" type="Node"]\n'
                           'script = ExtResource("1")\n')
            _write_text(stage / "performance_probe.tscn", probe_scene)
            if variant == "view3d-probe":
                shutil.copyfile(root / "experiments" / "view3d"
                                / "tablet_entry.tscn",
                                stage / "performance_probe.tscn")
            if variant == "walk-probe":
                shutil.copyfile(root / "experiments" / "view3d"
                                / "walk_benchmark.tscn",
                                stage / "performance_probe.tscn")

        project_path = stage / "project.godot"
        if not project_path.is_file():
            raise AndroidError("staged project.godot is missing")
        project_text = project_path.read_text(encoding="utf-8",
                                              errors="replace")
        _write_text(project_path, apply_project_edits(
            project_text, version=version, variant=variant,
            rendering_method=rendering_method, walk_mode=walk_mode,
            walk_limit=walk_limit, picture_factor=picture_factor))
        if rendering_method and announce:
            print("Renderer in this build: %s" % rendering_method)
        if picture_factor and picture_factor > 0 and announce:
            print("Fixed picture factor: %s"
                  % _format_picture_factor(picture_factor))

        staged_metadata = dict(metadata)
        staged_metadata["version"] = version
        staged_metadata["version_code"] = version_code
        _write_text(stage / "updates" / "release.json",
                    json.dumps(staged_metadata, ensure_ascii=False,
                               indent=2) + "\n")

        if signing != "keystore":
            _ensure_debug_keystore(tools, backend=backend, env=child_env,
                                   log_dir=log_dir, temp=temp,
                                   environ=environ,
                                   platform_name=platform_name)

        if output:
            out_path = Path(output).expanduser().resolve()
        else:
            out_path = (temp / ("vlacky-android-" + secrets.token_hex(16))
                        / "vlacky.apk").resolve()
        out_path.parent.mkdir(parents=True, exist_ok=True)
        # Fix D1-4: the previous APK + sidecar pair stays in place
        # until a new validated attempt replaces it (APK first, then
        # the sidecar whose hash can then only mismatch an
        # interrupted publish, never form a wrong verified pair).
        output_lock = _OutputLock(out_path, platform_name)

        _checked_godot(backend,
                 [str(portable_godot), "--headless", "--path", str(stage),
                  "--editor", "--import", "--quit", "--log-file",
                  str(engine_log)],
                 stage, child_env, log_dir, "Android import", "import",
                 timeout_seconds, engine_log, platform_name, stage)
        build_type = export_build_type(variant, signing)
        export_mode = "--export-" + build_type
        # Each export attempt writes to a fresh private path; only a
        # validated attempt is ever published, atomically, under the
        # per-output lock. Godot/Gradle never see signing credentials:
        # keystore signing is the separate zipalign+apksigner step.
        candidate: Optional[Path] = None
        for attempt_number in (1, 2):
            attempt_dir = temp / ("vlacky-attempt-" + secrets.token_hex(16))
            attempt_dir.mkdir(parents=True)
            _make_owner_only(attempt_dir)
            attempt_dirs.append(attempt_dir)
            attempt_apk = attempt_dir / "attempt.apk"
            outcome = _run_backend_step(
                backend,
                [str(portable_godot), "--headless", "--path", str(stage),
                 "--log-file", str(engine_log), export_mode, "Android",
                 str(attempt_apk)],
                stage, child_env, log_dir, "Android export", "export",
                timeout_seconds, engine_log, platform_name, attempts=1)
            primary: Optional[BaseException] = None
            try:
                error = _outcome_error(outcome, "Android export", "godot",
                                       timeout_seconds, log_dir, engine_log)
                if error is not None:
                    raise error
            except BaseException as exc:
                primary = exc
            check_no_gradle_survivors(stage, platform_name, backend)
            if primary is not None:
                if attempt_number == 1 and \
                        _is_repeatable_outcome(outcome):
                    print("Warning: Android export %s (exit %s); "
                          "repeating it to a fresh attempt path."
                          % ("timed out" if outcome.timed_out else "crashed",
                             outcome.exit_code))
                    continue
                raise primary
            if not attempt_apk.is_file():
                raise AndroidError(
                    "export did not create the APK %s; engine log: %s"
                    % (attempt_apk, engine_log))
            _assert_apk_has_no_desktop_sentry_libs(attempt_apk)
            candidate = attempt_apk
            if _needs_separate_signing(variant, signing):
                values = signing_values
                if values is None:  # debug-signed probe (item 18)
                    values = {
                        "path": str(debug_keystore_path(
                            environ, platform_name)),
                        "alias": DEBUG_KEYSTORE_ALIAS,
                        "password": DEBUG_KEYSTORE_PASSWORD,
                    }
                candidate = _zipalign_and_sign(
                    attempt_apk, attempt_dir, tools=tools,
                    platform_name=platform_name,
                    signing_values=values, backend=backend,
                    env=child_env, log_dir=log_dir, stage=stage,
                    direct=signer_direct, tool_timeout=signer_timeout)
            _validate_attempt_apk(
                candidate, expected_package=_expected_package(variant),
                version=version, version_code=version_code,
                architecture=architecture, signing=signing, tools=tools,
                platform_name=platform_name, backend=backend,
                env=child_env, log_dir=log_dir, stage=stage,
                direct=signer_direct, tool_timeout=signer_timeout)
            break
        if candidate is None:
            raise AndroidError("export produced no validated APK")
        output_lock.acquire()
        try:
            partial_final = out_path.with_name(
                out_path.name + ".part-" + secrets.token_hex(8))
            try:
                shutil.copyfile(candidate, partial_final)
                os.replace(partial_final, out_path)
            finally:
                try:
                    if partial_final.exists():
                        partial_final.unlink()
                except OSError:
                    pass
            size_mb = out_path.stat().st_size / (1024 * 1024)
            print("APK: %s (%.1f MB), version %s, code %d, "
                  "build type: %s"
                  % (out_path, size_mb, version, version_code, build_type))
            effective = runner.get_source_provenance_after_run(
                provenance_start, root, git_runner)
            record = write_apk_build_record(out_path, effective,
                                            tools.godot_version_text)
            print("APK build record: %s (%s)"
                  % (record["Status"], Path(record["Path"]).name))
        finally:
            output_lock.release()
        completed = True
        _write_machine_config(tools, environ, platform_name)
        return EXIT_PASS
    except (_Interrupted, runner._Interrupted):
        # Item 5: the survivor check runs on interruption too; a
        # Gradle process that cannot be stopped is a failed cleanup
        # and dominates the interrupted exit.
        if stage is not None:
            try:
                check_no_gradle_survivors(stage, platform_name, backend)
            except AndroidError as exc:
                print("Error: %s" % (exc,), file=sys.stderr)
                return exc.exit_code
        print("Interrupted; owned process trees were stopped. "
              + ("Stage kept for inspection: %s" % stage if stage else ""),
              file=sys.stderr)
        return EXIT_INTERRUPTED
    except AndroidError as exc:
        print("Error: %s" % (exc,), file=sys.stderr)
        return exc.exit_code
    except KeyboardInterrupt:
        print("Interrupted; owned process trees were stopped.", file=sys.stderr)
        return EXIT_INTERRUPTED
    finally:
        restore_signals()
        if output_lock is not None:
            output_lock.release()
        for attempt_dir in attempt_dirs:
            _remove_attempt_dir(attempt_dir, temp_root(environ))
        if stage is not None and completed:
            try:
                remove_export_stage(stage, temp_root(environ))
            except AndroidError as exc:
                print("Warning: %s" % (exc,))
            except Exception as exc:  # cleanup must not fail a verified build
                print("Warning: could not remove the export stage: %s" % exc)
        elif stage is not None:
            print("Stage kept for inspection: %s" % stage)
        if portable is not None:
            try:
                _remove_portable(portable, temp_root(environ))
            except Exception as exc:
                print("Warning: %s" % (exc,))
        if log_dir is not None and completed:
            shutil.rmtree(log_dir, ignore_errors=True)
        elif log_dir is not None:
            print("Logs: %s" % log_dir)
