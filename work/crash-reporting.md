# Crash reporting via Sentry

The first implementation uses the official Sentry Godot SDK 2.5.0 (`96bfb46`). Android also exports an experiment and a diagnostic APK via Gradle. The SDK does not initialize itself: the game first checks the configuration and the saved consent of an adult. Regression tests and layouts without saving do not turn collection on; the manual tablet 3D experiment has its own explicitly enabled connection in a separate benchmark package.

## Project setup

The current project is [`radim-dvorak/vlacky`](https://radim-dvorak.sentry.io/settings/projects/vlacky/), platform Godot, ingest address in the DE region. Its public DSN is in `diagnostics/sentry.json`; consent in the game remains off by default. On the project, IP address removal and the advanced rule `remove_user` for `user.*` and `user.geo.*` are enabled. Seer automation is off.

1. Create a Sentry account and a Godot project Vláčky. The free Developer plan is enough to start.
2. In the project settings, copy Client Keys → DSN. It is a public ingest address, not a personal token. Choose the data storage region and check server-side IP address and sensitive data removal.
3. Pass the DSN to the build with the `-SentryDsn` parameter or the `SENTRY_DSN` variable. For the editor use `tools/sentry-sdk.ps1 -Destination . -Dsn '<HTTPS DSN>'` and re-import the project. This command overwrites `diagnostics/sentry.json`; the export itself changes only its temporary copy of the project. On Linux use `SENTRY_DSN='<HTTPS DSN>' bash tools/sentry-sdk.sh .` (without the variable it keeps the project's file).
4. In the game, enable ☰ → Hlášení chyb. Consent is off by default and is stored in `user://crash-report-consent.json`, separately from the world. Without consent or a DSN, the SDK is not initialized and sends nothing.
5. A custom e-mail rule is not being set up for now, per the user's choice; the `alerts:write` permission is not added. Connecting Codex/Claude via the Sentry MCP is a separate developer login; its access token does not belong in the game.

The Sentry CLI 0.49.0 is logged in on this PC via OAuth; the credentials are outside the repository. An agent may fetch reports directly:

```powershell
npx --yes --package sentry@0.49.0 sentry issue list radim-dvorak/vlacky
npx --yes --package sentry@0.49.0 sentry event view radim-dvorak/vlacky '@latest'
```

For an MCP client, the same logged-in CLI process can be used as a stdio server: `npx --yes --package sentry@0.49.0 sentry mcp radim-dvorak/vlacky`. Adding the server to a specific application is a separate step; the MCP connector was not connected in this session. Creating the project and reading reports was verified via the CLI.

## Test on a phone without a tablet connected

```powershell
$env:SENTRY_DSN = '<HTTPS DSN of the project>'
$apk = Join-Path $env:TEMP 'vlacky-crash-probe\Vlacky-crash-probe.apk'
.\tools\android.ps1 -CrashProbe -Output $apk
```

Transfer the APK to the phone and install it manually, or after verifying the phone and the package `cz.vlacky.hra.crashprobe`, use `adb -s '<phone serial>' install -r $apk`. `tools/install-android.ps1` accepts only the regular game. The diagnostic package has its own data and never opens or saves the regular layout. It is not a release of the game. Test buttons are not part of the regular game APK.

1. First, without consent, verify that sending is not active. Then enable it in the settings.
2. Press **Odeslat testovací chybu** and find the matching ID in Sentry. The ID alone does not confirm delivery.
3. Press **Vyzkoušet nativní pád** and confirm it. After the app actually terminates, reopen it, check the report in Sentry and the available native stack trace.
4. Repeat offline, and connect the phone only after the next launch; verify retention and subsequent delivery by the SDK. At the next launch the same crash must not appear again as a new event.
5. Turn off consent and verify that the app rejects the next test message. Separately verify a regular sleep and return without a false crash.

On the tablet the same diagnostic app can be tried later. During measurement, always keep the benchmark installed via `-KeepInstalled`; the new diagnostic app is a different package. The Sentry project and consent must also be set for the regular game and for the manual 3D experiment, if their crashes are to be reported.

## Scope and limitations

- The SDK captures script and native errors and, depending on the platform, also ANRs. No unclean-exit marker is automatically issued as a crash. A separate diagnostic for system termination due to memory is not yet implemented.
- The world context is updated every 2 s, on selected actions, and at most four times per second during 3D zoom. History keeps at most 24 actions. Collection with consent may have overhead; the impact on Android remains to be measured.
- The versions of the game/SDK/engine, hardware, object counts, season, weather, 3D preparation state and camera parameters are added. Godot memory monitors are not the full process memory nor evidence of OOM; some monitors are not available in all builds.
- Logs, screenshots, the scene tree, source context and GDScript local variables are not attached. The saved world is not serialized into the report. Native diagnostics are processed by the SDK; on the server, the removal of sensitive data must be kept.
- The SDK manages storage and repeated sending of reports. When disabled, it closes without waiting for sending; an already running network request cannot be taken back. Re-enabling may restore sending of a queue the SDK kept earlier. This procedure needs verification on the device.
- The seed in the context belongs to the new landscape created in the current run. It does not restore the child's later edits and is not yet stored in the world schema.

## Linux package

`tools/linux.sh` calls `tools/sentry-sdk.sh`, which stages the pinned SDK 2.5.0 (x86_64 only, SHA-256 verified) into the temporary project. The archive is cached in `${TMPDIR:-/tmp}/vlacky-sentry-sdk-<uid>/2.5.0/` (one per user). The DSN comes from `diagnostics/sentry.json` unless `SENTRY_DSN` is set. The export puts `libsentry.linux.release.x86_64.so` and `crashpad_handler` next to the executable; the build fails without them. When `SENTRY_DSN` is set, the temporary `diagnostics/sentry.json` is installed with `mv -fT` and refused outright when a directory or a symlink sits at the target, so the temp file can never be moved silently inside a directory.

The package also contains `Vlacky.sh` (mode 0755, from `tools/linux-launcher.sh`), and `CTI-ME.txt` tells the player to start the game with `./Vlacky.sh`. The launcher resolves its own directory (following symlinks; paths with spaces are quoted throughout) and `exec`s `Vlacky.x86_64` through `env -i`, forwarding the caller's command line arguments unchanged and only these variables, when set and non-empty in the caller's environment (unset variables are not created; a missing or empty `PATH` falls back to `/usr/local/bin:/usr/bin:/bin`), plus its own `VLACKY_CLEAN_ENV=1` marker, which is never copied from the caller:

The launcher runs as `#!/bin/bash -p`, so `BASH_ENV`, `ENV`, shell-option overrides and imported `BASH_FUNC_*` functions from the caller's environment are ignored. It saves the caller's `PATH` verbatim for the game but resolves its own helpers (`readlink`, `dirname`, `basename`) through a fixed `/usr/bin:/bin` and `env` at a trusted absolute path (`/usr/bin/env`, falling back to `/bin/env`), so a poisoned caller `PATH` cannot shadow them. `--` is passed to `env` before the assignments (the position GNU env accepts), and an install path containing `=` — which GNU env would mistake for another assignment — is handled by exec'ing the game through `/bin/sh` under `env -i` with shell-added `PWD`/`OLDPWD`/`SHLVL`/`_` unset, leaving the caller's working directory untouched so relative arguments keep their meaning.

- Core/paths: `HOME`, `PATH`, `TMPDIR`
- Display/desktop: `DISPLAY`, `XAUTHORITY`, `WAYLAND_DISPLAY`, `XDG_RUNTIME_DIR`, `XDG_DATA_HOME`, `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `XDG_STATE_HOME`, `XDG_SESSION_TYPE`, `XDG_CURRENT_DESKTOP`, `XDG_DATA_DIRS`
- Session bus: `DBUS_SESSION_BUS_ADDRESS`
- Audio: `PULSE_SERVER`, `PULSE_RUNTIME_PATH`, `PIPEWIRE_RUNTIME_DIR`, `PIPEWIRE_REMOTE`, `ALSA_CONFIG_PATH`
- Locale/time: `LANG`, `LANGUAGE`, `LC_ALL`, `LC_CTYPE`, `LC_MESSAGES`, `LC_NUMERIC`, `LC_TIME`, `TZ`
- Graphics/loader: `LIBGL_ALWAYS_SOFTWARE`, `DRI_PRIME`, `__GLX_VENDOR_LIBRARY_NAME`, `__NV_PRIME_RENDER_OFFLOAD`, `MESA_LOADER_DRIVER_OVERRIDE`, `MESA_GL_VERSION_OVERRIDE`, `GALLIUM_DRIVER`, `LD_LIBRARY_PATH`

Everything else is dropped, in particular `USER`, `LOGNAME`, `SHELL`, `PWD`, `OLDPWD`, `SSH_*` and `*_TOKEN` / `*_KEY` / `*_SECRET` / `*_PASSWORD` / `SENTRY_DSN`: none of it is needed to run the game, and none of it may reach a minidump. The forwarded values are passed unchanged, so their values can appear in a native dump — `HOME` (the user folder lives under it; the path may contain the user name), `PATH`, `LD_LIBRARY_PATH`, `DBUS_SESSION_BUS_ADDRESS` and the rest of the list are not a place for sensitive data. Through file paths, the Sentry installation ID (`device_unique_identifier`) can also appear; `PRIVACY.md` says so. No `eval` is used to build the environment.

On Linux the game enforces this itself (`scripts/diagnostics/crash_reports.gd`): in an exported Linux build, `start()` initializes the SDK only when `_environment_ready()` holds — `VLACKY_CLEAN_ENV` is `1` **and** every variable name in `/proc/self/environ` (the initial `execve` environment block; unreadable or malformed input fails closed) is in the same allowlist plus the marker. The lists are kept identical by an offline parity test. The editor defaults to off (`clean_env_required` is false under `editor`), so tests and desktop development are unaffected. A direct `./Vlacky.x86_64` launch therefore leaves crash reporting inactive even with consent stored on disk — the SDK never initializes and `crashpad_handler` never starts — and the settings panel then says reporting activates only via `./Vlacky.sh`, hiding the enable button while still offering revoke for stored consent.

Verified 2026-12-31 on the Linux VPS:

- `tools/check-crash-sdk.gd` against the staged project: 0 failures, transport not initialized.
- A throwaway release export with the production `_configure` options and a fake endpoint on `127.0.0.1` delivered an error message, a session and, after `OS.crash`, a minidump through `crashpad_handler`. Nothing was sent to Sentry.
- **Direct launch of `Vlacky.x86_64` (before the gate): the minidump contains the process environment** (main thread stack): 50 of 51 variables of the test shell, including `HOME`, `USER` and a token. SDK 2.5.0 exposes no option to disable only native crash capture. This is why the package ships the `Vlacky.sh` launcher and the in-game gate above.
- **Launch through `Vlacky.sh`:** a throwaway export of the current tree with the launcher installed, consent on, production `_configure` options and an `http://127.0.0.1` DSN (throwaway autoload probe in the temporary copy only; the copy's `diagnostics/sentry.json` was blanked so production code could never initialize against the real DSN). After `OS.crash` the fake endpoint received the session envelopes and a minidump upload. With `VLACKY_SECRET_CANARY=do_not_leak_9f3a7c` and a `GH_TOKEN` exported in the caller shell, neither the canary name or value, nor `GH_TOKEN`, nor `USER=` appears in any received body; `HOME=` does appear, as documented. Without consent the same launcher made zero requests and `crashpad_handler` was never observed during the run. Nothing was sent to Sentry.
- **Gate verified on the packaged export (both launch paths, consent pre-enabled on disk, same throwaway-probe setup):** the gate reads `/proc/self/environ` in chunks until EOF (procfs reports size 0) and parses the raw NUL-delimited bytes (`_parse_environ_bytes`: split on byte 0, decode only the ASCII name slice before the first `=`, fail closed on malformed/empty input; regression-tested in `tests/crash_report_checks.gd`, including the real unhooked parse of the test process). Via `./Vlacky.sh` the parsed names were exactly 15 allowlisted variables plus `VLACKY_CLEAN_ENV` — empirically, Godot/Mesa/libsentry add nothing unexpected to the initial `execve` block — `_environment_ready()` and `active` were true, session envelopes and a 307 269-byte minidump arrived, with the canary, `GH_TOKEN` and `USER=` absent and `HOME=` present as documented. Launched directly via `./Vlacky.x86_64` with `VLACKY_CLEAN_ENV=1` manually spoofed alongside the dirty caller environment, the parser returned 49 names including `GH_TOKEN` and the canary, `_environment_ready()` and `active` stayed false, the process still crashed on request, and the endpoint received zero requests while `crashpad_handler` was never observed. No Unicode parsing errors in either run. Nothing was sent to Sentry.
- Offline tests (`LinuxLauncherTests` in `tools/test_vlacky_android.py`, run by CI): a fake game binary in a path with spaces, also invoked through a symlink and from a path containing `=`, dumps its environment/argv; allowlisted variables arrive verbatim, unset ones are not created, `GH_TOKEN`/`USER`/`LOGNAME`/`SENTRY_DSN`/`MY_SECRET_TOKEN` are absent, `PATH` falls back when unset/empty, arguments (including ones with spaces and `--flags`) arrive verbatim, an inherited `BASH_ENV` and exported shell functions neither execute nor leak, and poisoned `env`/`readlink`/`dirname`/`basename` wrappers in the caller `PATH` are ignored while the caller `PATH` is still forwarded. The parity test there compares the launcher allowlist with `CLEAN_ENV_ALLOWLIST` in `crash_reports.gd`. The DSN-write refusal above is covered in `LinuxSentryStagingTests` for both a directory and a symlink-to-directory at the target. Gate behavior (dirty/unmarked stays inactive, settings guidance, marked-clean initializes, byte-parser accept/refuse cases, real `/proc/self/environ` parse on Linux) is covered in `tests/crash_report_checks.gd` (`world_input`: 391 checks, 0 failures).
- The reports carried the SDK's installation ID in `contexts.device.device_unique_identifier` even after `remove_user()`. Not checked on Windows or Android.
- The SDK writes `user://sentry.dat` (installation ID) when the library loads, also without consent; nothing is sent.

Not verified: delivery to the Sentry project, symbolication of Linux stacks, the project's "Store Native Crash Reports" setting, the offline queue, desktops other than this VPS. The VPS build of `tools/linux.sh` extracted the four X11 client libraries (`libxcursor1`, `libxinerama1`, `libxi6`, `libxfixes3`) into a private temp directory instead of installing them system-wide; no system packages were changed.

## Symbols and verification on PC

For every tested/released build, keep the exact Godot version, template type (debug/release), ABI and Sentry SDK version. For the released game with Godot 4.7.2, the official archive `Godot_native_debug_symbols.4.7.2.stable.template_release.android.zip` is available; for SDK 2.5.0 there is `sentry-godot-debug-symbols-2.5.0+96bfb46.zip`. Godot 4.7.2 does not offer a separate symbol archive for the Android debug template: for the diagnostic APK, first verify the Build ID, or obtain symbols from the corresponding own template. Extract the symbols and upload them to the corresponding Sentry project via Debug Files. Before uploading, check the Build ID against the APK libraries; with custom templates use symbols from the same build. Symbols must not go onto the phone or into the public APK.

```powershell
.\tools\sentry-sdk.ps1 -Destination .
# After importing the project; the SDK is not initialized during this check and sends nothing:
& $env:GODOT_CONSOLE --headless --path . --script res://tools/check-crash-sdk.gd
.\tests\run.ps1 -Profile Full
```

The native API check verifies the actual loading of the extension and the setup of its objects. Regression checks of consent and context limits are part of `world_input`; they use their own file in temp and a SDK stub. These checks do not replace receipt of a native Android report in Sentry. The binary SDK, APK builds, logs and screenshots are created in temp or in the ignored `addons/sentry/`.

References: [Sentry Godot SDK](https://github.com/getsentry/sentry-godot), [Godot symbols](https://docs.godotengine.org/en/stable/tutorials/platform/android/resolving_crashes_on_android.html), [Sentry MCP](https://mcp.sentry.dev/).

## Verification 2026-11-11 without an Android device

- All regression suites passed. During the Full run, `advanced_play` exceeded the default 20 s limit; a separate full run with a 60 s limit passed in 24.43 s. After the last small change to consent writing, the affected `world_input` passed again.
- On PC the native SDK 2.5.0 was actually loaded, and the check of its configuration API passed without initializing the transport. The offer and the dialog were checked with a real OpenGL render.
- The Windows export produced MSI/ZIP and passed an isolated check of render, input and train ride. The diagnostic Android APK was built and passed signature verification; the manifest contains the correct separate package and automatic Sentry initialization disabled.
- During the initial checks the DSN was empty; delivery to Sentry was not verified.

## Sentry connection 2026-11-11

- Godot project `radim-dvorak/vlacky` created and public DSN added. Sending a synthetic CLI message and its subsequent retrieval work.
- Real native initialization and sending a message via the Godot SDK were verified in a separate minimal project with data physically in temp. Result: [`VLACKY-4`](https://radim-dvorak.sentry.io/issues/160262739/), event `b7a1fc0a2b87466e6e98638460169736`, backend `sentry.native.godot` 0.17.6. A technical world context arrived; there are no attachments, IP values or geographic data. The initial synthetic CLI messages, before the rules were applied, still had a derived geolocation; changing the rules does not delete them retroactively.
- The diagnostic Android APK was rebuilt with the current DSN; the configuration was verified inside the resulting package too.
- The custom e-mail rule is not active. After the preview was prepared and creation was rejected for lack of `alerts:write`, the user chose to continue without a custom rule. CLI access is not being expanded, and no further consent is now required. Sentry's default rules remain unchanged.
- At the initial connection the native Android crash was not verified; the first real report is described in the analysis below. The offline queue, sleep behavior and overhead on the device still await a phone or tablet. In the PC message, Sentry pointed to a missing `debug_id` for one loaded module.

## Release 0.6.2

[Public release](https://github.com/radimdvorak/vlacky-releases/releases/tag/v0.6.2) was made from commit `4c54acb`. It contains the regular game for Android and Windows; the button for a deliberate crash is only in the separate diagnostic APK. Sending remains off by default.

- Full passed in a clean separate checkout (1,997 checks). Windows render, input, installation, updates, rejection of an older version, uninstalling the test identity and retention of test data also passed. The Android APK and the update manifest have verified signatures; the script downloaded the uploaded artifacts again and compared their SHA-256.
- Six symbol files were uploaded to Sentry and processed by the server: Godot and libc++ for Android arm64 release, the Android Sentry extension release, and three PDB files of the Sentry/Crashpad libraries for Windows x64. These were not uploads of the game's sources. The Godot Android archive had SHA-256 `4bc879f6ef3967dadd55d60382fe36cd79c700877280e5b410527a5ddcb72e49`, the SDK archive `8cc598193ea63837e9b1c2377a0ab8a30b47ee5d39aa6e25714079bf4e13fa4e`.
- The Build ID was compared directly with the resulting APK: Godot `270121fef88100c19643517c328b5868e01d345c`, libc++ `ba615e4ff75bc2d8ba1eee93f983e02bc427c433`, Sentry `11223b21f37461b3bb9b1ec507a39a08fcc65503`. The Windows Sentry DLL and PDB share Debug ID `bfb95da9-5705-4a53-ba39-ec07a78e07b3-1`; the DLL/EXE libraries of Sentry in the distribution package are identical to the verified SDK.
- The verified symbol match of the released game does not replace a native crash test on the device and does not confirm symbols of a different debug template of the diagnostic APK. For Windows this step verified the Sentry symbols, not the whole Godot engine.

## Real PowerVR crash and the shadow switch

[VLACKY-5](https://radim-dvorak.sentry.io/issues/160270924/), event `bee24729795741f7433156dc2a9374ce` from 2026-11-11, comes from the regular game 0.6.2 on Moto G73 5G / Android 14 / PowerVR B-Series BXM-8-256, OpenGL ES 3.2 driver `1.15@6133110`. The last recorded actions were switching to the 3D landscape and zoom. The report contains a real native SIGSEGV with the mechanism `TombstoneMerged`; symbolication identifies `RasterizerSceneGLES3::_render_shadows`, `_render_shadow_pass`, `ShaderGLES3::_compile_specialization`, then the vendor `glCompileShader` and `GLSLCompileToUniflex` in `libufwriter.so`. Delivery and readability of the Android arm64 release stack are thereby confirmed.

A crash inside the driver's compiler matches [Godot reports for MediaTek/PowerVR](https://github.com/godotengine/godot/issues/102413). The report alone does not prove a specific faulty shader pattern or termination due to lack of memory. For comparison, version 0.6.3 offers ☰ → **3D stíny: ano/ne**. The choice is written before the render change to a separate `user://graphics.cfg`, does not create or overwrite the layout, and can be changed in the map before the first 3D preparation. The default remains on. The report records the selected state; after 3D is created, the real light state, including the diagnostic profiles.

The user reported on 2026-11-11, after testing version 0.6.3 on the phone: „Bez stínů to nepadá.“ The result, together with the stack, strongly supports a link between the crash and compiling the shadow-pass shader in the PowerVR driver. Turning off shadows is a functional workaround for this tested scenario; the driver itself is not fixed by it. Longer play and keeping the choice after a restart are not yet confirmed by the user. If another crash occurs, compare the new stack and the shadow state in the report.

### Isolated comparison of shadow shaders

`tools/shadow_probe.gd` is copied only into a separate APK **Vláčky – stíny**, package `cz.vlacky.hra.shadowprobe`. It uses the release template like the released game, the same materials, orthogonal shadows and the production tree generator. It neither draws nor saves the regular layout; it has no automatic updates. The regular APK does not contain this entry script.

```powershell
$apk = Join-Path $env:TEMP 'vlacky-shadow-probe\Vlacky-shadow-probe.apk'
.\tools\android.ps1 -Release -ShadowProbe -Output $apk
```

After connecting the phone, first verify its model and authorization with `adb devices -l`. Before `adb -s '<phone serial>' install -r $apk`, check `aapt dump badging $apk`: accept only `cz.vlacky.hra.shadowprobe`. Install via the existing diagnostic app; uninstall nothing. `tools/install-android.ps1` is intended exclusively for the regular game and rejects the diagnostic package.

In the separate app, enable error reporting and run cases 1–4 in sequence: a cube as MeshInstance3D, an identical cube as MultiMesh, trees as individual MeshInstance3D and the same trees as the production MultiMesh. In both forest cases there are 162 identically placed trees from a 9 × 9 cell grid; only the drawing method changes. Each 20-second run rotates and zooms the camera in real time. For a comparison without shadows, return to the menu, switch the option and repeat the same case. A successful small forest does not confirm the stability of a large layout.

Before creating 3D and then every second, the case ID, shadow state, phase and camera are written to the local `user://shadow-probe-last.json` and, with consent, to the `shadow_probe` context in Sentry. The last phase remains shown after a restart; the app does not rerun the test itself. For the connected phone, capture logcat with `SHADOW_PROBE` lines, the native stack and any new Sentry report. The `render` state after a restart means only an unfinished test; by itself it does not prove a crash.

Preparation on PC 2026-11-11: a real render of all four scenes, completion, turning shadows off and returning to the menu ran without errors; the paired forest scenes have 162 identical trees. The Android tool checks passed, including rejection of invalid combinations of ShadowProbe/Install/other probes. The built release APK 0.6.3 has SHA-256 `dc6d1e4c4b6ab1d8113409dfb5c2b584e8e2fee82dec91d2768bb8a3a1bfa5d2`; the signature, the separate package, the diagnostic flags and the Sentry configuration are verified. All five native arm64 libraries are binary-identical to the released game 0.6.3, so the engine and its uploaded symbols too. Nothing has yet been installed or run on the phone.

On the connected Moto G73 on 2026-11-11, this separate diagnostic was installed via `install -r`. The `cube_mesh` test with shadows ended in a native SIGSEGV already on the first frame (last sample 0.015 s). Logcat showed `GLSLCompileToUniflex` in `libufwriter.so`; after a restart the Sentry event `d9d5b648581d4f10765128de1e945386` was delivered. Its symbolication again contains `_render_shadows`, `_render_shadow_pass` and `_compile_specialization`; the context confirms `cube_mesh` and `shadows: true`. The same cube without shadows completed the full run in 20.016 s. Therefore neither a large landscape nor MultiMesh is necessary for reproduction; the other three original cases with shadows have not been needed to run yet.

To narrow further, cases `cube_scissor` and `forest_scissor` were added: the objects remain fully opaque, but enabling alpha scissor with a threshold of 0.5 makes Godot use its own shadow shader for the material instead of the shared shader for opaque objects. This branch is distinguished in the [Godot source](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/drivers/gles3/rasterizer_scene_gles3.cpp). On the same phone `cube_scissor` completed a run of 20.008 s and `forest_scissor` with 162 production MultiMesh trees 20.008 s; in both cases shadows were on and visible in a real frame. This is a verified workaround of the bug for small diagnostic scenes. The exact faulty shader construction in the driver is not determined; transfer to the whole game, a large layout and performance are not yet verified. The render of all six variants on PC also passed.

The diagnostics also fix the interference of touches on the reporting dialog by an emulated mouse; opening and closing the dialog and the subsequent start of a case were verified by real touches via ADB. The export leaves the ADB server running so as not to interrupt USB logging. The last tested APK has SHA-256 `44bf8922d47916bed528f97f5202c612bd179739880c88185dab673e71ae6a7d` and remains installed as a separate package. The regular game was neither updated nor started during this test.

### Transfer to the shared renderer

The fix included in 0.6.4 selects compatibility automatically based on Android, Compatibility/OpenGL and GPU BXM-8-256. It uses a zero clipping threshold, keeps merging and shared models, and records the state in Sentry. On the Moto G73, a load scene with shadows on in overview, in cabs and during zoom passed; the control render on PC was pixel-identical to the original path. [Implementation, verification scope and measured timings](powervr-shadows.md).
