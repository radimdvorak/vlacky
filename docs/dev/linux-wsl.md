# Linux and WSL2 development

How to work on Vlacky from a native Linux environment (including WSL2 on
Windows). Stage A covers the environment check and selected headless test
suites only: the test runner is still PowerShell (`tests/run.ps1`, see
[testing.md](testing.md) and [AGENTS.md](../../AGENTS.md)). Stage B will
port the runner; its outline is at the end of this document.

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

Until Stage B lands there is no Linux test runner, so run individual
suites with Godot directly. The invocation mirrors `tests/run.ps1`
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

Cleanup, once the smoke and export outputs are no longer needed: delete
`$smoke_dir` and the download temp directories created by the recipes
above (`vlacky-godot-*` and `vlacky-godot-templates-*` under
`${TMPDIR:-/tmp}`), for example
`rm -rf "$smoke_dir" "${TMPDIR:-/tmp}"/vlacky-godot-*`.

## Portability audit of current scripts

| Group | Runs today | Blocker on Linux | Stage B plan |
|---|---|---|---|
| `tools/vlacky.py doctor` | Windows + Linux | none (stdlib) | stays, gains subcommands |
| `tools/audit/*.py`, `tools/agent-metrics/*.py` | both (CI job on Ubuntu) | none known | keep |
| `tools/check-bench-docs.py`, `check-probe-pairing.py` | both (read-only) | none known | keep |
| `tools/linux.sh` | Linux (CI build job) | needs Godot, templates, Xvfb | keep; doctor checks prerequisites |
| `server/upload-worker` (Node) | both (CI job on Ubuntu) | none | unchanged |
| `tests/run.ps1`, `tests/godot-import.ps1` | Windows only | Win32 job objects, CIM/WMI, `%TEMP%` | port core to Python |
| `tools/preflight.ps1`, `provenance-common.ps1` | Windows only | CIM process scan, User env scope | port with `/proc` scan |
| `tools/*_probe.ps1`, `simulate_*.ps1`, captures | Windows only | shared tracked-process helpers | follow the runner port |
| `tools/android*.ps1`, `install-android.ps1`, `performance_android.ps1`, `adb-lock-common.ps1` | Windows only | `adb.exe` paths, `%LOCALAPPDATA%` config/signing | later; lock semantics preserved |
| `tools/windows*.ps1`, `release*.ps1` | Windows only | MSI, `makecab`, Windows Installer | stay Windows-hosted |
| `tools/export-templates.ps1` | Windows only | `%APPDATA%` destination | Linux steps already in CI; doctor checks presence |

## Stage B outline (planned, not implemented in Stage A)

Port the test runner core from `tests/run.ps1` + `tests/godot-import.ps1`
to a Python subcommand in `tools/vlacky.py`, keeping PowerShell as the
default until parity is proven. The port must preserve, without
weakening: process trees; import and sidecar checks; logs, `results.json`
and parallelism; save protection; and device/source locks.

- **Process trees.** Each suite/import runs in its own session
  (`start_new_session=True`); on timeout or interruption the group gets
  `SIGTERM`, a grace period, then `SIGKILL` to the process group
  (`os.killpg`), and the group is verified empty before continuing —
  the Linux counterpart of the Win32 job object with
  `KILL_ON_JOB_CLOSE`. Mirror the current identity rules: track
  descendants by PID + start time (from `/proc/<pid>/stat` field 22)
  while the root runs, never kill by a bare recycled PID, and treat an
  unverifiable cleanup or tree as `FAIL`/`unverified`, never as success.
  Known limit to document: after the root exits, only the tracked set
  can be verified (orphans are reparented), so polling while running is
  load-bearing, as with the Windows fallback path today.
- **Imports and sidecars.** Same fixed preflight order as
  `tests/run.ps1`: missing `.uid`/`.import` metadata stops the run
  before any import; UTF-8-without-BOM check for `.gd`/`.md`/`.json`;
  import-cache completeness (`dest_files` vs `.godot/imported/`); a
  single `--import` accepted only with confirmed phases, no error lines
  (tolerating only the root-certificate message) and a complete, stable
  cache. `git status` after import must show no new metadata, as in CI.
- **Logs, results, parallelism.** One isolated run directory under
  `${TMPDIR:-/tmp}` (`vlacky-tests-<random>/`) with per-suite
  `.out`/`.err`/`.log`; a schema-compatible `results.json` (profile,
  jobs, seconds, checks, per-suite timeout/offset/worker/order, plus
  provenance); the same static LPT profile order and per-suite timeout
  table as `tests/run.ps1` (single source of truth moves with the port,
  guarded by a parity check); `-Jobs 1..4` queue semantics; `Quick`
  runs `advanced_play` in smoke mode; failure summary with up to 40
  unique error lines and the last 25 log lines; exit codes `0`/`1`/`2`
  with the same meanings, including the check-manifest environment
  contract (`VLACKY_CHECK_MANIFEST` single-suite file rule and the
  `VLACKY_CHECK_*` variables passed to suites).
- **Save protection.** Suites already run with persistence off; the
  runner additionally snapshots the real and development
  `user://world.json` before/after (resolved on Linux via the XDG user
  data dir — verify the exact development path with a Godot probe such
  as `OS.get_user_data_dir()` before trusting the guard) and marks
  provenance `unverified` on any change. Provenance itself (HEAD,
  dirty state, `DiffHash` including untracked content, tree-changed
  detection) ports from `tools/provenance-common.ps1` unchanged in
  meaning.
- **Device and source locks.** Keep the single-writer rule: the
  worktree process-conflict scan ports from CIM to `/proc/<pid>/cmdline`
  (unavailable reads stay `WARN`/`unverified`, never a silent pass).
  The ADB device lock (`tools/adb-lock-common.ps1`: JSON
  pid/start-time/token, atomic publication, stale takeover, re-entrant
  token for child processes) ports to an `flock`-based equivalent with
  identical token/stale rules; `-KeepInstalled` and explicit `-Device`
  behavior are unchanged.
- **Rollout.** (1) Python runner lands behind its own subcommand;
  `tests/run.ps1` stays default and untouched. (2) Parity: same profile
  on both runners on Windows — suite set, check counts, timeouts and
  provenance fields must match; then native Linux/WSL runs of selected
  suites, `Quick`, and finally `Full` (with `-Jobs 1` A/B for any
  failure, per [testing.md](testing.md)). (3) Only after parity, add a
  Linux CI job next to the existing Windows job and switch the commands
  in `AGENTS.md`/`README.md`. Rollback at every step is simply not
  using the Python runner; nothing is removed until parity is proven.

## Troubleshooting

| Doctor result | Meaning | Fix |
|---|---|---|
| `godot-version FAIL` | engine differs from CI pin | install pinned archive above |
| `godot FAIL` mentions a Windows drive mount or `.exe` | Windows binary, or a `/mnt/<letter>/...` path on Linux | use the native build in `~/opt` |
| `display`/`xvfb WARN` | headless session | fine for tests; use `xvfb-run` for windows |
| `export WARN` | no templates or presets | templates only needed for exports |
| `worktree WARN` | uncommitted changes | commit or stash for a clean tree; the runner records dirty state with a diff hash |
