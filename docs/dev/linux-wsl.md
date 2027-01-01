# Linux and WSL2 development

How to work on Vlacky from a native Linux environment (including WSL2 on
Windows). Stage A covers the environment check and selected headless test
suites only. Stage B adds an opt-in shared Python test runner
(`python3 tools/vlacky.py test ...`, implementation in
`tools/vlacky_runner.py`); the PowerShell runner (`tests/run.ps1`, see
[testing.md](testing.md) and [AGENTS.md](../../AGENTS.md)) remains the
default and is untouched. Stage C adds opt-in Python commands for the
exploratory simulations, the PC performance probe and PNG captures
(`simulate-building`, `simulate-play`, `performance-probe`, `capture`);
the PowerShell scripts stay the default on Windows and are untouched.
Stage D1 adds the shared Python Android build tooling (`doctor
--android`, `build --platform android`, `templates --platform android`,
implementation in `tools/vlacky_android.py`); the PowerShell Android
scripts stay the default and are untouched. Stage D2 adds the shared
Python device tooling (`device`, `install`, `benchmark`, implementation
in `tools/vlacky_device.py` plus `tools/adb-lock-holder.ps1`); the
PowerShell device scripts stay the default and are untouched. All
stages are documented at the end of this document.

## Principles

- Use a **native Linux Godot** and an **independent clone inside the Linux
  filesystem** (for example `~/git/vlacky`). Do not develop from the Windows
  checkout under `/mnt/c/...`: the Windows Godot `.exe` does not run
  natively, the mounted filesystem is slow and unreliable for the `.godot`
  import cache, and case sensitivity and file locks differ there.
- Doctor is **read-only**: it never fetches, imports or writes files. Fix
  every `FAIL` line it reports; `WARN` lines are optional display/export
  readiness and do not fail the check unless `--strict` is given.

## Prerequisites

On Ubuntu or Debian (versions may vary; the commands below are the proven
set from the CI Linux job):

```bash
sudo apt-get update
sudo apt-get install -y --no-install-recommends \
    git python3 unzip curl jq xvfb xauth libgl1-mesa-dri
```

`jq` is required by `tools/linux.sh` (the export build below); the
headless environment check and test suites do not need it.

## Check the WSL2 distro from PowerShell (Windows side)

Run these in Windows PowerShell before the Linux steps. The distro you
develop in must report version 2; a version 1 distro provides neither the
filesystem performance nor the paths this guide assumes.

```powershell
wsl --status
wsl --list --verbose    # VERSION column must be 2 for your distro
```

If the distro is version 1, convert it with `wsl --set-version <Distro> 2`
(or reinstall the distro) and re-check. Replace `Ubuntu` with your distro
name from `wsl --list --verbose`.

## Clone and check the environment

```bash
mkdir -p ~/git
git clone https://github.com/radimdvorak/vlacky.git ~/git/vlacky
cd ~/git/vlacky
python3 tools/vlacky.py doctor
```

Doctor checks, in order: Python, Git and the checkout (clean/dirty is only
a warning), `project.godot`/`main.tscn`, a native Godot whose `--version`
matches the CI pin, then optional display, `xvfb-run`, export templates
and the import cache. Exit codes: `0` no `FAIL`, `1` a `FAIL` (or any
`WARN` with `--strict`), `2` usage error. Machine-readable output is
available with `--json`; `--root <path>` and `--godot <path>` override
discovery (the path is also taken from `GODOT_CONSOLE`, then `PATH`).

## Install the pinned Godot (verified archive)

CI pins Godot **4.7.2-stable**. The Linux x86_64 archive and its SHA-512
come from `.github/workflows/build.yml` (`linux` job); update the version
and all hashes together in `tests.yml`, `build.yml`,
`tools/vlacky.py` (`EXPECTED_GODOT_VERSION`) and this document.

Paste the block as one piece. The archive is downloaded into a fresh
unique temp directory outside the repository, and the `&&` chain stops at
the first failure: a failed download or checksum (`sha512sum` prints
`FAILED`) means nothing is extracted, executed or exported — re-download
into a new temp directory instead of using that archive.

```bash
version=4.7.2
sha512=9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65
name="Godot_v${version}-stable_linux.x86_64"
download_dir=$(mktemp -d "${TMPDIR:-/tmp}/vlacky-godot-${version}-XXXXXXXX")
archive="$download_dir/$name.zip"
install_dir="$HOME/opt/godot-${version}"
test -d "$download_dir" && mkdir -p "$install_dir" && \
curl --fail --silent --show-error --location --retry 3 \
    --output "$archive" \
    "https://github.com/godotengine/godot/releases/download/${version}-stable/$name.zip" && \
printf '%s  %s\n' "$sha512" "$archive" | sha512sum --check && \
unzip -q -o "$archive" -d "$install_dir" && \
chmod +x "$install_dir/$name" && \
"$install_dir/$name" --version && \
export GODOT_CONSOLE="$install_dir/$name"
```

The `--version` line printed by the chain must start with `4.7.2.stable.`
The export lasts for the current shell only; to keep it across terminals,
add the same `export GODOT_CONSOLE="$HOME/opt/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64"`
line to `~/.bashrc` yourself. Then re-run
`python3 tools/vlacky.py doctor` from the clone; `godot` and
`godot-version` must be `PASS`. A mismatch is a hard failure on purpose:
test results from another engine version are not comparable.

From Windows PowerShell, once the clone and the pinned Godot are in
place, the same check runs inside the distro:

```powershell
wsl -d Ubuntu -- bash -lc 'cd ~/git/vlacky && python3 tools/vlacky.py doctor'
```

## First import and Python tool tests

```bash
cd ~/git/vlacky
"$GODOT_CONSOLE" --headless --path . --import
git status --short   # commit any generated .uid / .import files (AGENTS.md)
python3 tools/test_vlacky_doctor.py
python3 -m unittest discover -s tools/audit -p 'test_*.py'
python3 -m unittest discover -s tools/agent-metrics -p 'test_*.py'
```

The import must exit `0` and print no `SCRIPT ERROR:`/`ERROR:` lines other
than the tolerated root-certificate-store message (the same rule as CI).

## Isolated smoke and selected test suites

The opt-in Python runner (Stage B, below) runs profiles and selected
suites on Linux and Windows with the same preflight, import gate, logs
and `results.json` as `tests/run.ps1`:

```bash
python3 tools/vlacky.py test --list
python3 tools/vlacky.py test --suite zoom,track_connections,loading --jobs 1
python3 tools/vlacky.py test --profile Quick --jobs 3
```

The manual recipe below stays useful as a fallback and for single-suite
diagnostics without runner preflight. It invokes Godot directly; the
invocation mirrors `tests/run.ps1`
(`--headless --path . --log-file <log> --script res://tests/<suite>_test.gd`).
Always isolate `XDG_DATA_HOME`/`XDG_CONFIG_HOME`/`XDG_CACHE_HOME` in a
throwaway directory: suites run with persistence off, but the editor
binary still uses the development user directory and caches there instead
of in the real profile, and no `world.json` may appear.

```bash
smoke_dir=$(mktemp -d "${TMPDIR:-/tmp}/vlacky-wsl-smoke-XXXXXXXX") && \
mkdir -p "$smoke_dir/data" "$smoke_dir/config" "$smoke_dir/cache" "$smoke_dir/logs" && \
test -d "$smoke_dir/logs"
for suite in zoom track_connections loading; do
    timeout 300s env \
      XDG_DATA_HOME="$smoke_dir/data" XDG_CONFIG_HOME="$smoke_dir/config" \
      XDG_CACHE_HOME="$smoke_dir/cache" "$GODOT_CONSOLE" --headless --path . \
      --log-file "$smoke_dir/logs/$suite.log" \
      --script "res://tests/${suite}_test.gd" \
      >"$smoke_dir/logs/$suite.out" 2>"$smoke_dir/logs/$suite.err"
    echo "$suite exit=$?"
    grep -E ": [0-9]+ checks, [0-9]+ failures" "$smoke_dir/logs/$suite.out"
    grep -hE "SCRIPT ERROR:|^ERROR:" "$smoke_dir/logs/$suite.out" \
        "$smoke_dir/logs/$suite.err" \
        | grep -v "Failed to read the root certificate store" || true
done
find "$smoke_dir/data" -name world.json   # must print nothing
echo "smoke dir: $smoke_dir"
```

Expected: exit `0`, a `0 failures` summary per suite, and no error lines
after filtering. The selection (`zoom`, `track_connections`, `loading`)
is the set verified natively on Linux. Each suite is bounded by
`timeout 300s`: exit `124` means the bound killed it — inspect the log
and raise the bound only with a reason, mirroring the per-suite limits in
`tests/run.ps1`. Keep `$smoke_dir` for now: the windowed smoke and
export sections below reuse it, and cleanup is described after them.
Results worth keeping belong in `work/` as JSON, never only in temp.

Optional windowed smoke (needs the packages above; mirrors the smoke step
in `tools/linux.sh`, run it only inside the isolated XDG dirs):

```bash
XDG_DATA_HOME="$smoke_dir/data" XDG_CONFIG_HOME="$smoke_dir/config" \
XDG_CACHE_HOME="$smoke_dir/cache" LIBGL_ALWAYS_SOFTWARE=1 timeout 60s \
xvfb-run -a "$GODOT_CONSOLE" --path . --audio-driver Dummy --quit-after 120
find "$smoke_dir" -name world.json   # any save stays inside the smoke dir
```

**WSLg direct window (no Xvfb).** With WSLg (Windows 11, or WSL2 updated
with `wsl --update` on the Windows side), `DISPLAY` and
`WAYLAND_DISPLAY` are already set inside the distro, so the same smoke
runs directly without `xvfb-run -a`:

```bash
XDG_DATA_HOME="$smoke_dir/data" XDG_CONFIG_HOME="$smoke_dir/config" \
XDG_CACHE_HOME="$smoke_dir/cache" LIBGL_ALWAYS_SOFTWARE=1 timeout 60s \
"$GODOT_CONSOLE" --path . --audio-driver Dummy --quit-after 120
```

Doctor's `display` check distinguishes the modes: `PASS` means a session
(WSLg or a desktop) is present; `WARN` means headless — use the Xvfb form
above.

## Export templates (only for `tools/linux.sh`)

Doctor reports missing templates as `WARN`: headless tests do not need
them. For a Linux export build, install the verified templates exactly as
the CI `linux` job does (`.github/workflows/build.yml`):

As above, paste the block as one piece: the archive goes to a fresh
unique temp directory outside the repository and the `&&` chain extracts
nothing unless the checksum passes.

```bash
version=4.7.2
templates_sha512=ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079
name="Godot_v${version}-stable_export_templates.tpz"
download_dir=$(mktemp -d "${TMPDIR:-/tmp}/vlacky-godot-templates-${version}-XXXXXXXX")
archive="$download_dir/$name"
dest="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/${version}.stable"
test -d "$download_dir" && mkdir -p "$dest" && \
curl --fail --silent --show-error --location --retry 3 \
    --output "$archive" \
    "https://github.com/godotengine/godot-builds/releases/download/${version}-stable/$name" && \
printf '%s  %s\n' "$templates_sha512" "$archive" | sha512sum --check && \
unzip -jq "$archive" templates/linux_release.x86_64 templates/linux_debug.x86_64 -d "$dest"
```

Only after the chain succeeds, build and smoke the export (this also
needs `jq`, listed under Prerequisites):

```bash
bash tools/linux.sh 0.0.2 "$smoke_dir/Vlacky-0.0.2-linux-x86_64.tar.gz"
```

The build downloads the pinned Sentry SDK through `tools/sentry-sdk.sh` (cached per user in
`${TMPDIR:-/tmp}/vlacky-sentry-sdk-<uid>/`) and packages it with the public DSN from
`diagnostics/sentry.json`; `SENTRY_DSN` overrides it. Error reporting stays off in
the game until an adult turns it on. The smoke run needs the X11 client libraries
Godot loads at runtime (for example `libxcursor1`, `libxinerama1`, `libxi6`); a
minimal server may lack them.

The resulting package starts with `./Vlacky.sh`: a clean-environment
launcher (`tools/linux-launcher.sh` installed as `Vlacky.sh`, mode 0755)
that `exec`s `Vlacky.x86_64` through `env -i` and forwards only a strict
allowlist of desktop/runtime variables (paths, display/XDG, session bus,
audio, locale/time, graphics/loader; the exact list is in
[crash-reporting.md](../../work/crash-reporting.md#linux-package)).
The `linux.sh` smoke run above already goes through the launcher, and
`CTI-ME.txt` in the package tells players to use it.

Cleanup, once the smoke and export outputs are no longer needed: delete
`$smoke_dir` and the download temp directories created by the recipes
above (`vlacky-godot-*` and `vlacky-godot-templates-*` under
`${TMPDIR:-/tmp}`), for example
`rm -rf "$smoke_dir" "${TMPDIR:-/tmp}"/vlacky-godot-*`.

## Portability audit of current scripts

| Group | Runs today | Blocker on Linux | Stage B plan |
|---|---|---|---|
| `tools/vlacky.py doctor` | Windows + Linux | none (stdlib) | stays |
| `tools/vlacky.py test` (Stage B) | Windows + Linux | Windows needs `powershell.exe`/`pwsh` supervisor; POSIX needs `/proc` | opt-in; `tests/run.ps1` stays default |
| `tools/audit/*.py`, `tools/agent-metrics/*.py` | both (CI job on Ubuntu) | none known | keep |
| `tools/check-bench-docs.py`, `check-probe-pairing.py` | both (read-only) | none known | keep |
| `tools/linux.sh` | Linux (CI build job) | needs Godot, templates, Xvfb | keep; doctor checks prerequisites |
| `server/upload-worker` (Node) | both (CI job on Ubuntu) | none | unchanged |
| `tests/run.ps1`, `tests/godot-import.ps1` | Windows only | Win32 job objects, CIM/WMI, `%TEMP%` | default stays; core ported to the Python runner |
| `tools/preflight.ps1`, `provenance-common.ps1` | Windows only | CIM process scan, User env scope | provenance + conflict scan ported into the Python runner; the scripts themselves stay for benchmarks |
| `tools/*_probe.ps1`, `simulate_*.ps1`, captures | Windows only; Python equivalents (Stage C) | shared tracked-process helpers | Stage C opt-in commands below; the scripts stay the default |
| `tools/android*.ps1` (build half), `build-android-plugin.ps1`, `sentry-sdk.ps1` | Windows only; Python equivalent (Stage D1), `sentry-sdk.sh` for the Linux package | `adb.exe` paths in discovery, `%APPDATA%` templates | opt-in `build --platform android`; scripts stay the default |
| `install-android.ps1` (benchmark package), `performance_android.ps1`, `experiment-3d-android.ps1` (supported profiles), `adb-lock-common.ps1` | Windows only; Python equivalents (Stage D2) | device lock, `adb` | opt-in `device`/`install`/`benchmark`; scripts stay the default, one lock protocol via `adb-lock-holder.ps1` |
| `experiment-3d-android.ps1` (remaining profiles/options), `character-walk-android.ps1`, `character-variants-android.ps1` | Windows only | device lock, `adb` | stay PowerShell-only for now (see Stage D2 list) |
| `tools/windows*.ps1`, `release*.ps1` | Windows only | MSI, `makecab`, Windows Installer | stay Windows-hosted |
| `tools/export-templates.ps1` | Windows only; Python equivalent (Stage D1) | `%APPDATA%` destination | opt-in `templates --platform android`; doctor checks presence |

## Stage B: shared Python test runner (implemented, opt-in)

`python3 tools/vlacky.py test` (implementation:
`tools/vlacky_runner.py`) is the cross-platform port of the
`tests/run.ps1` core. `tests/run.ps1` stays the default and is
untouched; until parity is proven `tests/run.ps1` remains the single
source of truth for profile order and suite timeouts (a parity test in
`tools/test_vlacky_runner.py` parses `run.ps1` and fails on drift —
trust `run.ps1` over stale prose numbers elsewhere). Rollback at any
point is simply not using the Python runner.

```bash
python3 tools/vlacky.py test --list
python3 tools/vlacky.py test --profile Quick --jobs 3
python3 tools/vlacky.py test --suite zoom,track_connections --jobs 1
python3 tools/vlacky.py test --profile Full --jobs 4 --timeout-seconds 0
python3 tools/vlacky.py test --godot /path/to/godot --root ~/git/vlacky
```

Options mirror `tests/run.ps1`: `--profile` (default `Quick`),
`--suite NAME[,NAME...]` (repeatable, deduplicated), `--jobs 1..4`
(default 3), `--timeout-seconds 0..600` (`0` = per-suite defaults),
`--godot`, `--root`, `--list`. `--list` prints profiles and exits
without preflight, exactly like `-List`. Godot resolution is shared
with doctor (`--godot`, then `GODOT_CONSOLE` including the Windows
User-scope value, then `godot`/`godot4` in PATH). Exit codes: `0` all
suites passed, `1` a suite/preflight/import/environment failure, `2`
usage error (bad flags, the check-manifest single-suite file rule),
`130` interrupted (process trees cleaned up, no `results.json`).

- **Process trees.** POSIX: each suite/import runs in its own session
  (`start_new_session=True`); on timeout or interruption the group
  gets `SIGTERM`, a 2 s grace period, then `SIGKILL` to the process
  group (`os.killpg`), and the group plus tracked descendants are
  verified empty before continuing — the counterpart of the Win32 job
  object with `KILL_ON_JOB_CLOSE`. Identity stays anchored through
  cleanup: where available the root is probed with
  `waitid(WEXITED|WNOHANG|WNOWAIT)` and kept unreaped until the
  verdict, so its PID/PGID cannot be recycled underneath the final
  sweep (a group signal after reaping is refused and unverified);
  tracked descendants are signalled through pidfds opened when they
  were tracked and re-verified against the recorded start time after
  opening, using `signal.pidfd_send_signal` only — a Python without
  `os.pidfd_open` + `signal.pidfd_send_signal` cannot safely signal
  escaped descendants, so cleanup then fails verification instead of
  falling back to a numeric kill.
  Descendants are tracked by PID + start time (from
  `/proc/<pid>/stat` field 22) while the root runs. A tracking scan
  that loses evidence about the root or a tracked descendant sticks
  as a gap and fails the cleanup verdict, even if a later scan looks
  empty; unrelated `/proc` entries vanishing (the ENOENT race) or
  unreadable under hidepid do not. Known limit: after the root exits,
  only the tracked set can be verified (orphans are reparented), so
  polling while running is load-bearing, as with the Windows fallback
  path. Interruptions during a launch are deferred until the new
  handle is registered with its cleanup loop.
  Windows: one narrow PowerShell supervisor per suite/import
  (`tools/win32-test-supervisor.ps1`) owns the existing job-object and
  CIM tracking helpers from `tests/godot-import.ps1`; Python launches
  it and requests termination through a control file in the run
  directory (for imports, the optional `-ControlPath` hook in
  `Invoke-GodotImportCache` stops the tree through the same verified
  sweep and reports `Cancelled`). The supervisor owns the import
  engine deadline (its clock starts after PowerShell startup and the
  project scan); Python's own import clock is only a watchdog with a
  startup allowance, so a control request cannot pre-empt the
  supervisor's timeout recovery — cancellation stays reserved for
  interruption. The supervisor's forced disposition is authoritative:
  a suite it timed out fails as a timeout even if Godot exited 0 with
  a passing summary. The Windows runner therefore
  needs `powershell.exe` (or `pwsh`) in PATH; without it the runner
  refuses to start. If the supervisor itself is hard-killed, the job
  handle closes and the OS still terminates the tree, but the cleanup
  is reported unverified.
- **Imports and sidecars.** Same fixed preflight order as
  `tests/run.ps1`: missing `.uid`/`.import` metadata stops the run
  before any import; UTF-8-without-BOM check for `.gd`/`.md`/`.json`;
  import-cache completeness (`dest_files` vs `.godot/imported/`); a
  single `--import` accepted only with confirmed phases, no error
  lines (tolerating only the root-certificate message) and a complete,
  stable cache. After an accepted import, `git status` must show no
  new `.uid`/`.import` metadata, as in CI; both status snapshots
  (NUL-delimited `-z` records, so renames and filenames containing
  ` -> ` are told apart) are required — if either read fails, the
  gate is reported unverified in provenance instead of skipped.
  Suite and import logs are read strictly: a stream that still cannot
  be read after retries fails the suite/import rather than counting
  as empty (a readable empty stream stays valid). This applies on the
  Windows import path too, in both the PowerShell gate
  (`log-unreadable`) and the Python-side check of the delegated
  result.
- **Logs, results, parallelism.** One isolated run directory under
  `${TMPDIR:-/tmp}` (`vlacky-tests-<random>/`) with per-suite
  `.out`/`.err`/`.log`; a schema-compatible `results.json` (profile,
  jobs, seconds, checks, per-suite timeout/offset/worker/order, plus
  provenance); the same static LPT profile order and per-suite timeout
  table as `tests/run.ps1`, guarded by the parity test; `--jobs 1..4`
  queue semantics; `Quick` runs `advanced_play` in smoke mode;
  failure summary with up to 40 unique error lines and the last 25 log
  lines; the check-manifest environment contract
  (`VLACKY_CHECK_MANIFEST` single-suite file rule and the
  `VLACKY_CHECK_*` variables passed to suites).

**Timeout scale (slow CPUs).** Every Python command that runs Godot
or other tools on this CPU accepts `--timeout-scale N` and honors
the `VLACKY_TIMEOUT_SCALE` environment variable (the option wins; a
finite number from 1 to 10, default 1; an invalid value from either
source is a usage error, exit 2, never silently ignored). The scale
multiplies the default per-suite limits (with `--timeout-seconds 0`),
the import limit, the default limits of `simulate-building`,
`simulate-play`, `performance-probe` and `capture`, the Android
build's per-Godot-call guard and its short signer-tool timeout, and
the doctor `--version` probe timeouts. An explicit
`--timeout-seconds` always stays absolute. Not scaled: limits
measured on a phone (`benchmark`), lock ages and waits, process-tree
grace periods and cleanup windows, performance thresholds inside
suites, and network download timeouts. With scale 1 the behavior and
messages are unchanged; `results.json` records `TimeoutScale`. The
PowerShell runner (`tests/run.ps1`) has no scale and is unchanged.
This is what makes a slower rented VPS usable for development; see
[linux-server.md](linux-server.md).
- **Save protection and isolation.** Suites run with persistence off,
  as under `tests/run.ps1`; the runner additionally snapshots the real
  and development `user://world.json` before/after and marks
  provenance `unverified` on any change. The Linux paths were
  confirmed with an isolated Godot probe using the project settings
  (`OS.get_user_data_dir()` with the editor override for the
  development dir, and without it for the release dir):
  development is `$XDG_DATA_HOME/<custom_user_dir_name.editor>/`
  (here `Vláčky-dev/`) and release is
  `$XDG_DATA_HOME/godot/app_userdata/<config/name>/` (here
  `Vláčky/`), directly under the XDG data home — with
  `$XDG_DATA_HOME` unset or relative, `~/.local/share` is used.
  On Linux the runner also isolates the Godot children themselves:
  `XDG_DATA_HOME`/`XDG_CONFIG_HOME`/`XDG_CACHE_HOME` passed to Godot
  point at throwaway directories inside the run directory (the Stage
  A smoke recipe, automated), so a development run cannot write the
  real user dir at all; the snapshots above still read the real
  paths. `TEMP`/`TMP`/`TMPDIR` likewise point at an absolute `tmp/`
  directory inside the run directory, so fixtures never fall back to
  relative paths in the checkout when the shell leaves them unset;
  fixtures that also run by direct invocation use
  `OS.get_temp_dir()` instead of reading `TEMP` themselves (on
  Windows that resolves to the same `%TEMP%` behaviour as before).
  Windows keeps the `tests/run.ps1` behaviour (real development user
  dir + snapshot guard), for parity.
  Provenance (HEAD, dirty state, `DiffHash` including untracked
  content, tree-changed detection) is ported from
  `tools/provenance-common.ps1` with identical reasons and hash
  inputs; an unavailable guard or git read stays `unverified`.
  The guard comparison also runs on the import-rejection path (after
  engine cleanup), so a failing import cannot hide a save change —
  unlike the PowerShell flow, which returns before comparing.
- **Source locks.** The single-writer rule is preserved: the
  worktree process-conflict scan ports from CIM to `/proc/<pid>/stat`
  + `/proc/<pid>/cmdline` on Linux (the Windows scan reuses CIM via
  the supervisor) and unavailable reads stay a warning
  (`WARN` in output and `unverified` in provenance), never a silent
  pass. Relative invocations are resolved against the process
  working directory where one is available (`/proc/<pid>/cwd` on
  Linux; Windows/CIM has no cwd, so absolute paths only there), so
  a second `python3 tools/vlacky.py test` launched from the same
  checkout is caught. The matcher also treats `tools/*.py` runners
  as scripts, so two Python runners on one worktree conflict. The
  ADB device lock is out of
  scope for Stage B: neither test runner ever held it (it belongs to
  the Android measurement scripts, which stay PowerShell), so
  importing the runner changes nothing about device locking.
- **Known limitations.** (1) The POSIX group kill assumes suite
  descendants stay in the runner-created session; a descendant that
  calls `setsid` itself is covered only if it was tracked while the
  root was alive (the same class of limit as the Windows job
  assignment window). A foreign process that explicitly joins the
  group is counted as a member like any other. (2) Without
  `waitid(WNOWAIT)` support the POSIX backend falls back to
  `Popen.poll` reaping: root-exit times are then detection times
  (within one 20 ms poll) and any cleanup that needed the group
  after reaping is reported unverified. On Linux the anchored path
  is used. (3) On Windows the supervisor is launched with
  `-ExecutionPolicy Bypass` for that process only. (4) Symlinked
  project directories are walked with cycle protection; exotic
  setups may resolve relative paths differently from PowerShell.
- **Rollout status.** Step 1 (runner behind its own subcommand,
  `tests/run.ps1` untouched) is what landed here. Parity at
  `e4177c6e` is lead-validated: on Windows the PowerShell runner and
  the Python runner match exactly (`Full`: 23 390 checks, same suite
  counts and provenance fields); the Linux Python run differs only
  by the four Windows-junction checks (23 386) that cannot run on
  Linux. A **separate Linux CI job** next to the Windows job has
  since been added locally (`.github/workflows/tests-linux.yml`,
  `d18b2dc4`): `Quick` on push and pull requests, `Full` in the
  nightly run, a manual profile choice on workflow dispatch, and
  the offline Python unit tests in a `python-tools` job outside the
  release call chain. Its hosted GitHub run is **unverified yet**.
  Still open, handled by the lead: the hosted run, any failure A/B
  with `--jobs 1` (per [testing.md](testing.md)), XDG verification,
  and only then switching the commands in `AGENTS.md`/`README.md`.
  Until then the PowerShell runner stays the default on Windows and
  the Python runner remains opt-in there.

Unit tests (offline; fake suites/supervisor/git, no real Godot — plus
real owned-process POSIX tests that run only on Linux/WSL and are
skipped elsewhere):

```bash
python3 tools/test_vlacky_runner.py
python3 tools/test_vlacky_doctor.py
```

## Stage C: simulations, performance probe and captures (opt-in)

`python3 tools/vlacky.py` adds four one-shot commands on the Stage B
backend (`tools/vlacky_runner.py`): the exploratory building and
live-play simulations, the real-PC performance probe, and PNG
captures of the finished worlds with a local HTML gallery. The
PowerShell entry points (`tools/simulate_building.ps1`,
`tools/simulate_play.ps1`, `tools/performance_probe.ps1`) stay the
default on Windows and are untouched; `Story` keeps running through
`test --profile Story`. Exit codes: `0` pass (no findings), `1`
findings, engine error, timeout, unverified cleanup, unreadable log
or missing output, `2` usage error, `130` interrupted (cleanup
attempted, no result file). A finding is never reported as success.

```bash
python3 tools/vlacky.py simulate-building --seeds 731,2026,42 --steps 60
python3 tools/vlacky.py simulate-building --replay <file.json> --render
python3 tools/vlacky.py simulate-building --seeds 2026 --steps 60 --profile-roads
python3 tools/vlacky.py simulate-building --self-test
python3 tools/vlacky.py simulate-play --profile presets --watch-seconds 120
python3 tools/vlacky.py simulate-play --profile roads_stress --seeds 101 --steps 30
python3 tools/vlacky.py performance-probe
python3 tools/vlacky.py performance-probe --extended --baseline-ref <git-ref>
python3 tools/vlacky.py capture --kinds village,town --seeds 1 --shots map,over
```

- **Options mirror the scripts.** `simulate-building`: `--seeds`
  (default `731,2026,42`), `--steps` (60), `--replay`, `--render`,
  `--self-test`, `--profile-roads`. `simulate-play`: `--seeds`
  (default `101,2026,731`), `--steps` (30), `--profile`
  `town|roads_stress|generated|village|presets` (default `town`, or
  the replay's recorded profile; a mismatch is a usage error),
  `--watch-seconds` and `--preset-kinds` (presets only), `--replay`,
  `--self-test`, `--windowed`. `performance-probe`: `--baseline-ref`
  (grades that ref's `landscape.gd` against the current tree, like
  `-BaselineRef`), `--extended`, `--headless`. `capture`: `--kinds`,
  `--seeds` (default `1`), `--shots` (`map,open,street,over`;
  default `map,over`), `--season`, `--phase`, `--tag`, `--live`.
  All accept `--root`, `--godot`, `--timeout-seconds` and `--xvfb`.
- **Real window without a display.** Windowed runs (probe and
  capture always; simulations with `--render`/`--windowed`) run
  directly when `DISPLAY`/`WAYLAND_DISPLAY` is set (WSLg or a
  desktop). Without a display, `--xvfb auto` (default) and `always`
  run the command through the external `xvfb-run -a`; `--xvfb never`
  refuses instead. Missing both display and `xvfb-run` fails before
  Godot starts. On Windows the window is the desktop session.
- **Safety, as in Stage B.** Each run gets an isolated resolved
  run directory (`vlacky-building-`/`vlacky-play-`/`vlacky-probe-`/
  `vlacky-capture-<random>/` under `${TMPDIR:-/tmp}`) with
  `stdout.log`, `stderr.log`, `engine.log` and a `result.json`
  (params, summary when applicable, engine errors, provenance,
  world guards, outputs). Preflight is the shared one: conflict
  scan, missing-metadata/BOM stop, one-shot import gate. Linux
  children get isolated `XDG_*` and absolute `TEMP`/`TMP`/`TMPDIR`
  inside the run directory; the real and development
  `user://world.json` are snapshotted before/after and a change
  fails the run. Process trees use the Stage B backend (POSIX
  sessions/pidfds; on Windows the supervisor's `Script` mode over a
  JSON argv spec), with the same timeout and early engine-error
  stop as the PowerShell simulations. Simulations run with
  persistence off and never read a saved world; captures write only
  inside the run directory.
- **Outputs.** Simulations write their usual `report.json` (and
  replay/progress files) into the run directory; a missing
  `report.json` or summary line fails the run. The probe must print
  `PROBE_DONE`. Captures write PNGs to `<run>/shots/` (2D `map` and
  LOD 3D `over` by default, through
  `tools/world_presets_capture.gd`) and a self-contained
  `gallery.html` next to them (relative `shots/` images, no server,
  no external resources); every expected PNG must exist. Copy
  results worth keeping into `work/` as JSON per
  [testing.md](testing.md); screenshots stay in temp.
- **Known limits.** Headless probe timings are not frame times
  (the command warns). `--render`/`--windowed` simulations need a
  display or Xvfb as above. Windows still needs
  `powershell.exe`/`pwsh` for the supervisor, as in Stage B.

Unit tests (offline; fake Godot/backend/git, no real Godot):

```bash
python3 tools/test_vlacky_stagec.py
```

## Stage D1: shared Python Android build (opt-in)

`python3 tools/vlacky.py` adds three Android commands on the Stage B
backend (`tools/vlacky_android.py`): the environment check, the APK
build and the template installer. The PowerShell entry points
(`tools/android.ps1`, `tools/build-android-plugin.ps1`,
`tools/sentry-sdk.ps1`, `tools/export-templates.ps1`) stay the default
on Windows and are untouched. **None of these commands invokes `adb`**
(doctor only checks that the SDK's `platform-tools/adb` exists), and
none installs or measures on a device: that stays with the PowerShell
measurement scripts (Stage D2, not implemented). Exit codes: `0`
success, `1` build/environment failure, `2` usage error, `130`
interrupted (owned process trees stopped).

```bash
python3 tools/vlacky.py doctor --android
python3 tools/vlacky.py templates --platform android
python3 tools/vlacky.py build --platform android
python3 tools/vlacky.py build --platform android --variant walk-probe \
    --walk-mode a7r --walk-limit 16 --picture-factor 2
python3 tools/vlacky.py build --platform android --signing unsigned \
    --version 1.2.3 --output /tmp/vlacky.apk
```

- **Prerequisites.** A stable native Godot (as for doctor), a **JDK 17**
  (`bin/javac` plus a `release` file with `JAVA_VERSION="17.`; Ubuntu:
  `apt install openjdk-17-jdk`, found under `/usr/lib/jvm/*17*` or via
  `JAVA_HOME`) and an **Android SDK** (via `--sdk`, `ANDROID_HOME`,
  `ANDROID_SDK_ROOT` or `~/Android/Sdk` on Linux; on Windows the
  PowerShell discovery order including the saved machine config and
  `%LOCALAPPDATA%\Android\Sdk` is mirrored). Explicit `--jdk`/`--sdk`
  win. A PATH `adb` is never picked, and a Windows SDK under
  `/mnt/<letter>/` is rejected on Linux. Doctor `--android` reports
  each prerequisite as its own FAIL/PASS check (`android-jdk`,
  `android-sdk`, `android-platform` = highest `android-NN`,
  `android-build-tools` = highest build-tools with `apksigner` and
  `aapt`, `android-templates`); without `--android`, doctor output and
  exit codes are unchanged. A real SDK install (cmdline-tools,
  platform, build-tools) is done with Google's `sdkmanager` outside
  this tool; the tool only verifies the layout it needs.
- **Templates.** `templates --platform android` downloads the official
  `Godot_v<version>-stable_export_templates.tpz` over HTTPS (no `gh`
  needed), verifies the SHA-512 pinned as `GODOT_TEMPLATES_SHA512` in
  `.github/workflows/build.yml` **before** extraction, and publishes
  the three Android templates only once a staging copy is complete; a
  valid existing installation is never overwritten by a partial one.
  `--archive <tpz>` installs a local archive instead (still verified
  first). A Godot version without a pin is refused, never silently
  trusted. A drift test fails if the Python pin and the workflow pin
  separate.
- **Build.** `--variant game` (default), `performance-probe`,
  `view3d-probe`, `walk-probe` or `game-benchmark`, with `--walk-mode`,
  `--walk-limit`, `--architecture arm64|x86_64`, `--rendering-method`,
  `--picture-factor`, `--version` (default `updates/release.json`),
  `--output`, `--godot`, `--jdk`, `--sdk`, `--root` and
  `--timeout-seconds` (per-Godot-call guard, default 1200 s like the
  PowerShell 20-minute guard, with one repeat on timeout/crash under
  the PowerShell conditions). The combination rules mirror
  `android.ps1` (`unsigned` only for the standalone game release APK,
  `game-benchmark` only as a debug build, walk options only for
  `walk-probe`). The isolated stage in temp, the file selection
  (`git ls-files` plus untracked-not-ignored minus the PowerShell
  exclusions), the portable per-run editor copy
  (`shutdown_adb_on_exit = false`, your editor settings are never
  touched), single-thread import, Gradle properties and pin, dependency
  verification for `unsigned`, the engine-log error check even at exit
  0, pre-build removal of the old APK and sidecar, `apksigner verify`
  and the `<apk>.build.json` sidecar (same schema as
  `Get-ApkBuildProvenance` accepts) all match the PowerShell build. The
  checkout is never modified; the stage is kept on failure and removed
  (guarded) on success - a cleanup failure after a verified APK is a
  warning, not a failed build. Where PowerShell's silent string
  replaces could leave the package name, main scene or signing flag
  unchanged, the Python build fails loudly instead: a benchmark APK
  never carries `cz.vlacky.hra`. Linux specifics: `gradlew` gets its
  executable bit back after extraction, zip extraction rejects path
  traversal and symlinks, the classpath uses `:` and no `.bat`/`.exe`
  tool names are used. Downloads are pinned and published atomically:
  the Sentry SDK keeps its PowerShell SHA-256; the godot-lib AAR pin in
  `tools/vlacky_android.py` was derived from the already-cached file
  the PowerShell script downloaded unpinned (so it now refuses other
  Godot versions until a pin is added), and `gh` is not required.
  Deliberate deviations: the portable editor directory is per-run
  instead of the shared PowerShell one (concurrent builds cannot
  corrupt it; it is removed afterwards), the machine tool config is
  written on Windows only, and a few validation rules are stricter
  (walk options without `walk-probe`, architecture values in the
  preset) because they fail loudly instead of building the wrong APK.
- **Build type is independent of signing.** The measurement probes
  (`performance-probe`, `view3d-probe`, `walk-probe`) always export
  the **release** engine template (`--export-release`), whatever key
  signs the APK afterwards; debug-template timings are not
  comparable with the PowerShell `-Release` builds. `game-benchmark`
  stays a debug-template export, and `game` exports debug only with
  `--signing debug`. The build type is printed in the build output
  (`build type: release`) and recorded as `BuildType` in benchmark
  results (`Configuration`); the APK sidecar schema is unchanged.
  `benchmark` refuses a supplied APK that contains debug engine
  libraries (`libgodot.android.debug`, `libsentry.android.debug`).
- **Signing.** Default is `--signing debug` (the per-platform Godot
  debug keystore, created only if missing and never overwritten;
  creation is atomic, so parallel builds share one debug
  certificate).
  `--signing unsigned` produces the unsigned release APK with the
  pinned Gradle verification metadata. `--signing keystore` takes the
  keystore path, alias and password **only** from the environment:
  `VLACKY_ANDROID_KEYSTORE_PATH`, `VLACKY_ANDROID_KEYSTORE_ALIAS` and
  exactly one of `VLACKY_ANDROID_KEYSTORE_PASSWORD` or
  `VLACKY_ANDROID_KEYSTORE_PASSWORD_FILE` (a file this tool reads,
  stripping only a trailing CR/LF). There is no default location:
  without the explicit variables it is a usage error. On POSIX a
  keystore or password file readable by group/others or not owned by
  you (`chmod 600`) is refused. Secrets are never taken from argv,
  never logged, never in results, and are removed from every child
  environment. For `--signing keystore` (and for debug-signed
  probes) Godot exports unsigned and the APK is zipaligned and
  signed by the SDK `apksigner` in a separate step, the password
  passing only as an `env:` reference in that child's environment.
  The tool never reads,
  copies or looks for the real key or password by itself, and never
  looks into the Windows production signing directory
  (`%LOCALAPPDATA%\Vlacky\signing`); point the variables at your own
  copy instead. The update-feed private key in that directory is **not**
  needed for APK signing and must not be copied to the keystore
  location. Family Link limit: a debug-signed benchmark APK cannot
  update a benchmark package installed with the release key - the two
  signatures differ, and the tools must never uninstall the installed
  package to get around that (see
  [android-perf.md](android-perf.md#family-link-and-the-package)).
- **What stays in PowerShell.** The crash, shadow and upload probes,
  `-WriteGradleVerification` (`tools/gradle-verification.ps1`), and
  everything device-side (install, device lock, measurement) stay
  PowerShell-only. On Windows the Python build still needs
  `powershell.exe`/`pwsh` for the Stage B process-tree supervisor, as
  in Stage B/C. The real (non-fake) Android export was not run by the
  Stage D1 worker (the tablet was in use by another thread; no `adb`
  may run then) - the lead runs the real builds.

Unit tests (offline; fake JDK/SDK/Godot/tools/archives, no device, no
`adb`, no network):

```bash
python3 tools/test_vlacky_android.py
```

## Stage D2: device lock, install and Android benchmarks (opt-in)

`python3 tools/vlacky.py` adds three device commands
(`tools/vlacky_device.py`). The PowerShell scripts stay the default
and are untouched, except for two new helpers,
`tools/adb-lock-holder.ps1` and `tools/adb-bridge.ps1`. Verified on a
real Galaxy Tab A7 (Android 12) on 2026-12-31: `device`, `benchmark
--kind view3d --profile preset_build` from Windows (in-place install of
an APK built in WSL) and from WSL (`--reuse-installed`), `--kind
performance` from WSL with all 15 cases, and a lock held from WSL that
refused both Windows Python and the PowerShell scripts. With
`--adb-server windows` from WSL: `device` on a phone and the tablet, and
on the tablet both benchmarks above, each with an in-place install. On a
real Moto G73 (same day): `device` and `preset_build`, and a live
`gameplay` run on the village from Windows. Not verified: a direct WSL
connection to a wireless device (needs its own pairing) and the long
view3d profiles on the tablet.

```bash
python3 tools/vlacky.py device --device SERIAL
python3 tools/vlacky.py install --device SERIAL --apk benchmark.apk
python3 tools/vlacky.py benchmark --device 192.168.1.50:5555 \
    --kind performance --keep-installed [--apk APK]
python3 tools/vlacky.py benchmark --device SERIAL --kind view3d \
    --keep-installed --fixture regular --profile gameplay
python3 tools/vlacky.py benchmark --device SERIAL --kind view3d \
    --keep-installed --apk benchmark.apk --reuse-installed \
    --fixture stress --profile hitch_gameplay --hitch-traffic-off
```

- **Device lock (one protocol everywhere).** The lock still lives in
  `tools/adb-lock-common.ps1` (`%TEMP%\vlacky-adb-lock-<safe serial>`
  records with PID + start time + token; a live foreign lock refuses,
  a stale one is reclaimed only after the owner PID/start time is
  verified dead). Windows Python and WSL Python both run
  `tools/adb-lock-holder.ps1`, which dot-sources that file, acquires
  the lock(s), prints one JSON line, and holds until its stdin closes;
  the holder process is the recorded owner, so if Python dies the pipe
  closes and the lock is released, and if the holder dies mid-run the
  run fails instead of continuing unlocked. The holder does not receive
  the console's Ctrl+C, so the app can still be stopped under the lock.
  From WSL2 the holder is reached through `powershell.exe` interop with
  the script path converted by `wslpath -w` (and the reported lock paths
  by `wslpath -u`); without working interop,
  device commands refuse with a clear message. Native Linux uses a
  local lock with a record of the same keys (`fcntl` guard, PID +
  `/proc` start time in clock ticks).
  One physical device can appear as a USB serial and as `ip:port`:
  for a wireless device Python locks **both** the adb address and the
  hardware serial from `ro.serialno`, all-or-nothing, and refuses when
  the serial cannot be read. Other addresses of the same device
  (`adb devices -l` with the same product+model+device, or with no
  description) are passed to the holder, which refuses when any of them
  has a live lock, before acquiring and once more right after. The check
  is in the holder because only Windows can judge the PIDs of Windows
  locks. Two devices of the same model look like one here: a measurement
  on one then refuses a Python run on the other.
  Only `adb devices -l` and the `getprop ro.serialno` of a wireless
  device run before the lock is held. The lock is checked before and
  after every adb command and before results are written.
- **Same device after a reconnect.** After every wireless reconnect, and
  before results are written or the app is stopped, `ro.serialno` is read
  again. Another serial ends the run and nothing more is sent to that
  device; an unreadable serial means the command is not repeated.
- **Cleanup tells the truth.** The app is stopped at the end, also after
  a failure or Ctrl+C (exit 130; a second Ctrl+C waits for the cleanup),
  but never after a lost lock. "The benchmark app is stopped." is printed
  only after `pidof` confirmed it. A failed or unconfirmed stop, a lost
  lock or an unconfirmed release always gives a non-zero exit, even when
  the measurement itself succeeded.
- **ADB rules.** Only the SDK `adb` from D1 resolution is used (never a
  PATH adb, never `kill-server`/`start-server`, never `uninstall`,
  never `pm clear`; the tools refuse those commands outright). The
  game package `cz.vlacky.hra` is never touched by benchmark commands.
  `--device` is always required. `--adb-server HOST:PORT` is passed
  explicitly with `-H/-P` and never inherited from `ADB_SERVER_SOCKET`
  or `ANDROID_ADB_SERVER_*`. Before the first client call the
  effective endpoint (explicit server or the default local
  `127.0.0.1:5037`, on Linux also `[::1]:5037`, which the client tries
  next) is probed by speaking only the smart-socket
  `host:version` request over TCP — nothing is started or killed by
  the check, and a mismatch or unreadable reply refuses, because a
  mismatched client kills the server and drops other people's
  wireless connections. The probe repeats before each reconnect
  retry. On Windows the default endpoint's listening process must
  additionally be exactly the SDK `adb` executable. No server
  listening means the client may start its own.
  Retry semantics (3 attempts, wireless reconnect by address) mirror
  `Invoke-AdbRetry`; failures are formatted like `Format-AdbFailure`.
- **`--adb-server windows` (WSL only).** Uses the adb server that runs on
  Windows, so WSL can reach a device it does not see itself, without
  opening a network port. The command listens on a random port of
  127.0.0.1 inside WSL and relays every connection through
  `tools/adb-bridge.ps1` to `127.0.0.1:5037` on Windows. That script
  accepts only a connection whose server end is owned by the `adb.exe`
  of the Windows SDK (`ANDROID_HOME`, `ANDROID_SDK_ROOT`, then
  `%LOCALAPPDATA%\Android\Sdk`) and never starts a server; the client in
  WSL does not start one either, because it does so only for `localhost`.
  Only connections of the user who runs the command are relayed
  (`/proc/net/tcp`); others, or undeterminable ones, are closed. Another
  process of the same user is not kept out: it could reach the device
  anyway by starting the Windows `adb.exe` through WSL interop. A
  container with host networking and the same uid is not kept out either,
  although it has no interop; do not run an untrusted one meanwhile.
  The listener and all helper processes end with the command (after a
  SIGKILL during a blocked upload one interop process can stay). After the
  client finished sending, a server silent for 30 s is given up. Measured
  against a fake server: 130 MiB there and back in 1.4 s, but about 0.5 s
  for every connection (one PowerShell start), and an adb command opens
  about two. Commands are therefore slower; the measured frame times
  come from the app on the device.
- **`device`** prints the device parameters (`Get-AndroidDeviceParameters`
  port) and the installed benchmark evidence as JSON, under the lock.
- **`install`** installs only the benchmark package
  (`cz.vlacky.hra.benchmark`, verified from the APK badging) with
  `install --no-incremental -r`. `install` and `benchmark` share one
  path: the supplied APK is copied once into a private directory, and
  its hash, badging, certificate, the install and the SHA-256 of the
  installed APK all use that copy. The signing certificate
  (`apksigner verify --print-certs`) is compared with the installed one
  (pulled `base.apk`); on a mismatch or an unverifiable certificate it
  refuses **before** installing and nothing is uninstalled (see the
  Family Link note in
  [android-perf.md](android-perf.md#family-link-and-the-package)).
  A package that is not installed needs no comparison, but its absence
  must be confirmed: `pm path` exits 1 without a message both for a
  missing package and for some failures, so the complete
  `pm list packages` has to be readable and must not contain it.
  Installing the real game stays in `install-android.ps1`.
- **`benchmark`** ports `performance_android.ps1`
  (`--kind performance`, default timeout 180 s) and the supported part of `experiment-3d-android.ps1`
  (`--kind view3d`). `--keep-installed` is a required explicit flag
  (the benchmark stays installed; there is no uninstall path).
  `--apk` supplies the benchmark APK (badging + identity checked);
  without it the APK is built through D1 (`--signing` passed through,
  default `debug` — note a debug-signed build cannot update a
  release-signed installed benchmark, and the certificate guard
  refuses rather than uninstalling). `--reuse-installed` (view3d)
  follows the exact `Get-ApkReuseDecision` table of
  `tools/android-common.ps1`. Supported view3d profiles: `gameplay`,
  `drive_preset`, `preset_build`, `train_signals`, `drive_lift`,
  `drive_wash`, `hitch_gameplay` (all fixtures; per-profile timeouts
  300/600/840 s as in PowerShell, `--timeout-seconds` overrides), with
  `--measure-seconds`, `--hitch-threshold`, `--hitch-views` (its
  `overview` only for the finished worlds),
  `--hitch-no-probes`, `--hitch-walk-limit`, `--hitch-shadows`,
  `--hitch-traffic-off` and `--hitch-viewport-scale`. The request JSON,
  launch/confirm protocol, log polling, failure diagnostics, pulled
  hitch files, distance/liveness checks and result validation are
  ported. `results.json` carries the `vlacky-benchmark-provenance/1`
  object, schema-compatible with `Read-StoredProvenance` and
  `tools/preserve-measurement.ps1`.
  Deviations: the certificate guard runs before the benchmark install
  (PowerShell installs directly and lets adb fail), and device
  parameters are read after locking, not before.
- **Log boundary.** Android reuses PIDs, so lines of our PID may be older
  than our launch. The device time with a fraction (`date +%s.%N`) is
  taken just before the launch; `logcat -T` gets it, and every line is
  read with its epoch time and dropped when older, because `-T` itself
  returns one older line. (`-T` with digits only would mean a number of
  lines.) Without such a time, or when logcat prints another format, the
  run refuses. Lines are collected across polls, so a long run survives
  the ring buffer. For view3d, results and DONE count only after the app
  confirmed our request (`VIEW3D_REQUEST`). Errors are checked before
  completion. Android cuts a
  line at about 1 KB; cut result JSON is an error.
- **Complete results.** The expected cases of every profile are listed in
  `tools/vlacky_device.py`, not taken from the count the app reports; the
  tests compare the lists with the GDScript sources. For
  `--kind performance` the default is exactly the cases and metrics of
  `tools/performance_scene.gd`; `--expected-cases N` is for an APK with
  another probe scene and checks only the count, unique names and finite
  numbers. After a change of a scene's cases, update the list too.
- **Hitch files** (`hitch_gameplay`, `drive_lift`, `drive_wash`). Before
  the run, old `hitch-*.json` files are deleted by exact name and the
  deletion is verified (a pattern would be quoted for the device shell
  and delete nothing). The pulled files must belong to the cases of the
  results by the producer's own fields: `scenario` for `hitch_gameplay`,
  `case`, `order` and `mode` for the drive profiles. Files that cannot be
  deleted after the pull give a warning; the next run then refuses.
- **Accepted residual risks** (documented, not solved): another program
  may replace the adb server between our check and the next client call;
  an adb command already running when the holder dies is not stopped; the
  PowerShell scripts lock only the address they were given, so they can
  start on a device that Python holds under another name; the live cases
  of the performance scene report no driven distance, so standing
  vehicles are not noticed there.
- **Stays in PowerShell.** Everything else in
  `experiment-3d-android.ps1` (world files, sky options, people
  variants/reference/crowd, play mode, scenarios such as telephoto,
  lift/wash variants beyond the two profiles, `drive_hitches`,
  `drive_sheets`, the `hitch_gameplay_*`/`gameplay_*` scenario
  profiles, screenshots and the walk-shader/minor-hitch/steady-second
  hitch options), `character-walk-android.ps1`,
  `character-variants-android.ps1`, the crash/shadow/upload probes,
  and installing the real game. Unsupported profile names are rejected
  with a usage error naming this list.

### A USB device from WSL

A tablet on a USB cable belongs to Windows; WSL does not see it. Without
`usbipd` or a network port:

1. On Windows, let the SDK adb start its server and allow debugging on
   the tablet: `& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" devices`.
   Never use another adb, for example from PATH.
2. In WSL, with platform-tools of the same version in the Linux SDK:

   ```bash
   python3 tools/vlacky.py device --device SERIAL --adb-server windows
   python3 tools/vlacky.py benchmark --device SERIAL --adb-server windows \
       --kind view3d --keep-installed --fixture village \
       --profile preset_build --apk benchmark.apk --reuse-installed
   ```

The lock is the Windows one, so runs from Windows and WSL still exclude
each other. A wireless device connected to the Windows server works the
same way.

Unit tests (offline; a fake device modelled on the Android sources, temp
lock directories; the PowerShell cross-checks run on Windows only).
`tools/testdata/vlacky_device_view3d.json` is reduced from real tablet
runs, without serials and paths:

```bash
python3 tools/test_vlacky_device.py
```

## Linux server (VPS)

A rented Ubuntu 24.04 x86_64 server can run the same Python tools
headlessly (agents through Relay), with the timeout scale above
making the slower core usable. `tools/server-setup.sh` prepares
such a machine in separate, lockout-safe steps (`system`, `tools`,
`lock-ssh`, `check`; the agents' user stays sudo-less, a separate
admin account keeps SSH administration); the full order, the manual Relay/agent and
`gh` steps, what must never be on the server, and how to measure
whether the machine is fast enough are in
[linux-server.md](linux-server.md).

## Troubleshooting

| Doctor result | Meaning | Fix |
|---|---|---|
| `godot-version FAIL` | engine differs from CI pin | install pinned archive above |
| `godot FAIL` mentions a Windows drive mount or `.exe` | Windows binary, or a `/mnt/<letter>/...` path on Linux | use the native build in `~/opt` |
| `display`/`xvfb WARN` | headless session | fine for tests; use `xvfb-run` for windows |
| `export WARN` | no templates or presets | templates only needed for exports |
| `worktree WARN` | uncommitted changes | commit or stash for a clean tree; the runner records dirty state with a diff hash |
| Python runner refuses to start on Windows | `powershell.exe`/`pwsh` or the supervisor script is missing | install PowerShell in PATH (the Win32 supervisor needs it); the PowerShell runner itself is unaffected |
| Stage C windowed run fails (`xvfb-run` / display) | no `DISPLAY` session and no `xvfb-run` in PATH | use WSLg/desktop, or install `xvfb` and `xauth`; `--xvfb auto` picks the available mode |
| Stage C command exits 1 with findings | the simulation, probe or capture actually found something (or an output is missing) | read `result.json` `reasons` in the printed run directory; a replay file reproduces simulation findings |
| `doctor --android` FAIL `android-jdk`/`android-sdk` | no JDK 17 or Android SDK in discovery order | pass `--jdk`/`--sdk`, set `JAVA_HOME`/`ANDROID_HOME`, or install them (a Windows SDK under `/mnt/<letter>/` is rejected on Linux) |
| `doctor --android` FAIL `android-templates` | Android templates missing | run `python3 tools/vlacky.py templates --platform android` |
| `build --signing keystore` exits 2 | `VLACKY_ANDROID_KEYSTORE_*` variables missing or both password sources set | set path, alias and exactly one of the password / password-file variables; there is no default location |
| `build` refuses a keystore/password file | POSIX file is group/other-readable or not owned by you | `chmod 600` the file you own; never point the variables at the update-feed key |
| device command refuses in WSL2 ("WSL interop unavailable") | `powershell.exe` interop or `wslpath` missing, so the shared lock holder cannot run | enable WSL interop / run from Windows Python; native-Linux lock only works with other native-Linux Python |
| device command refuses with "locked for measurement" | a live PowerShell or Python lock exists for the serial | wait for that run to finish; stale records are reclaimed automatically |
| `--adb-server` refused on version mismatch | running server version differs from the SDK client | use a matching server/client pair; never let a mismatched client start (it would kill the server) |
| `--adb-server windows`: "no adb server runs on Windows" | nothing listens on 5037 there; the tools never start it | run the SDK `adb.exe devices` on Windows, then repeat |
| `--adb-server windows`: "is not the Windows SDK adb" | another program's adb owns port 5037 | close that program; use one adb on the PC |
| `benchmark` exits 2 about `--keep-installed` | the explicit flag was omitted | pass `--keep-installed`; the Python commands never uninstall the benchmark |
