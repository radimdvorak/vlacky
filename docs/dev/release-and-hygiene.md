# New objects, CHANGELOG, releases and cleanup

The rules for agents are in [AGENTS.md](../../AGENTS.md). This file contains the checklist and procedure.

## A. New visual object (building, plant, vehicle)

In the response, state the status for each item; mark a missing element as a gap.

1. **Kind and catalog.** Add the kind to the shared constant, not as a new string in other files. Today the building kind is repeated in ~11 files and the icons are keyed by strings (audit A7).
2. **2D drawing.** A building has `scripts/<name>_art.gd` (pattern `house_art.gd`, `playground_art.gd`, `garden_art.gd`). Colors are driven by `world._season` and the Christmas state (`christmas_active()`). Winter has a snow variant: colors, cap, white fence.
3. **Plants.** Spring and autumn colors must match in 2D and 3D. In 2D they are taken from the palette table by `world._season`, in 3D from `_foliage()` in `scripts/view3d/scenery.gd`. Buildings without plants so far have only the winter variant (houses, stop, depot).
4. **3D model and LOD.** Trees and bushes use the shared groups `model_lod.add_grove` with three levels (`scripts/view3d/model_lod.gd`). Cars and wagons use shared models with LOD. Small details (lines, flowers, grass) have `distance_detail` so that they are hidden beyond a given distance. Buildings are a single merged mesh without their own LOD. Do not build plants and vehicles as hand-made boxes or cylinders.
5. **Dynamic state.** Values that change at runtime (gates, barriers) do not belong in the 3D rebuild signature. Pass them as a live value, like `barrier`.
6. **Render.** Render all four seasons in 2D and 3D with a real render. A suitable one is a capture script in `tools/*_capture.gd` that handles seasons (e.g. `tools/trunk_capture.gd`). Verify that the 3D render sets `view.model_lod_enabled = true`, otherwise it does not match the game. Save outputs to `%TEMP%\vlacky-*` and show the result. The look is judged by the user.

## B. CHANGELOG and releases

- Record changes visible to players in both changelogs in the same change: in Czech in `CHANGELOG.md` under `## [Nevydáno]` and in English in `CHANGELOG.en.md` under `## [Unreleased]`, the same bullets in the same order; briefly, from the player's point of view. `python3 tools/test_vlacky_android.py ChangelogParityTests` compares the two files (versions, order, dates, limits, number of unreleased bullets). Internal tools and tests do not belong there.
- Each version starts with a summary of up to **140 characters** (the game shows it in the update menu). The whole version section has at most **2000 characters** (GitHub release notes). Both limits apply to each language.
- The game shows Czech players `notes` from the signed `latest.json` (from `CHANGELOG.md`) and everyone else `notes_en` (from `CHANGELOG.en.md`). `notes_en` is optional for the game: older games ignore it, and a missing, empty or invalid one only leaves the notes out of the offer. The GitHub release page has the Czech notes and download lines, then the same under `## English`, then `Source commit:`.
- Start a release and its publication only on an explicit instruction from the user. The instruction “vydej” also determines the mode: `publish` (publish straight away), or `draft` (try first). If it is not stated, propose one and have it confirmed.
- **The primary route is GitHub Actions** (workflow [Vydání](../../.github/workflows/release.yml)). It builds on a clean runner, and the signing keys are given only after the user approves. It does not block the local PC or a running measurement. Details, secrets and recovery after a failure: [work/release-actions.md](../../work/release-actions.md).
- Procedure for releasing version `x.y.z`:
  1. In `CHANGELOG.md` move the contents of `Nevydáno`, and in `CHANGELOG.en.md` the contents of `Unreleased`, under `## [x.y.z] – RRRR-MM-DD` (the same heading in both, each with a short summary) and leave both unreleased sections empty. Without that, or over the 140/2000 limits in either language, the workflow and `release.ps1` reject the release.
  2. Tidy `README.md`: verify that it briefly matches the released game; merge overgrown sections and remove outdated information. In a patch version there is usually nothing to change.
  3. Tidy `PLAN.md`: remove completed and invalid items, keep only planned work.
  4. Commit to a branch, open a pull request and merge it into `main` with the user's consent (the `protect-main` ruleset rejects direct pushes). The workflow runs only from `main` and takes the commit that `main` is currently at.
  5. Run the workflow:
     ```powershell
     gh workflow run release.yml --repo radimdvorak/vlacky --ref main -f action=publish -f version=x.y.z
     # or -f action=draft; after a trial run and the instruction “zveřejni”: -f action=publish-draft
     gh run list --workflow=release.yml -L 1    # run ID
     ```
  6. **Tell the user that the run is waiting for their approval:** in the run, **Review deployments** → `release` → **Approve and deploy** (this can also be done from the GitHub app on a phone). An agent never approves it itself. State the run ID and the commit so that they can check what they are approving.
  7. Monitor the run in the background (`gh run watch <id> --exit-status`). When it finishes, verify with `gh release view vX.Y.Z --repo radimdvorak/vlacky-releases`: tag, not draft (for `publish`), 8 files, and the release is *latest*.
- **One publisher at a time.** Never run Actions, the local `release.ps1` and the GitHub web interface concurrently for the same version. If you interrupt a local run, verify that no tag or draft was created, and only then start the workflow.
- **Fallback – local `tools/release.ps1 -Version x.y.z -Publish`:** only when Actions are not available, or when the user explicitly wants it. It requires a clean checkout (it checks `git status`), `gh`, `openssl`, the Android SDK and the keys on this PC. It runs Full and both builds locally (tens of minutes of load). It cannot build Linux on Windows, so it publishes a seven-file release without the Linux tar.gz (its output says so); the strict verifier accepts exactly that complete seven-file set (manifest without `linux_tar`) or the complete eight-file set (manifest with `linux_tar`), and refuses every mismatched combination. `-NotesFile` and `-NotesFileEn` replace the Czech and the English notes with the text of a file (the same limits; CRLF is changed to LF); both finished changelogs are required anyway, and the draft verifier reports such notes as different from the changelog. The older `tools/release-android.ps1` serves only for an Android-only release.
- The combined release contains the Android APK with a signed manifest, the Windows x64 MSI and ZIP, the experimental Linux x86_64 tar.gz, and checksums. It is published to the public repository `radimdvorak/vlacky-releases`.

### Automatic draft verification

`tools/verify-release-draft.ps1 -Version x.y.z` verifies the GitHub release draft only with read-only operations (`gh api` GET and `gh release download` into a new empty `%TEMP%\vlacky-release-verify-*`; the folder is deleted after verification). It never creates, modifies, uploads, deletes or publishes anything, and never deletes tags. It checks: exactly one release with the tag `vX.Y.Z`, that it is a draft (it rejects a published release), the exact list of files including both missing and unexpected items (eight with the Linux tar.gz when the signed manifest contains `linux_tar`, seven without it for the local fallback; a tar without a manifest entry or a manifest entry without the tar fails, a null or non-object `linux_tar` fails, and the body download lines in both languages must match the files: Linux exactly with `linux_tar`, Windows whenever the release has the MSI or ZIP, Android alone only without them), the version match in the tag, the title, the file names, `CHANGELOG.md`, `CHANGELOG.en.md`, `latest.json` and the APK badging, `SHA256SUMS.txt` against the downloaded files, the signature `latest.json.sig` against `updates/release_public.pem`, the APK v2 signature and the SHA-256 of the certificate against `$publishedCertificate` in `tools/release-ci.ps1` (it can be overridden with `-ExpectedCertificateSha256` or `-CertificateFingerprintFile`; without a known fingerprint the result is `UNVERIFIED`, never PASS), the source commit (`source-commit.txt`, the body footer, `latest.json`) on `origin/main`, and the `target_commitish`/tag relationship in the release repository, the body notes and `latest.json` notes in both languages against the sections of `CHANGELOG.md` and `CHANGELOG.en.md` including the 140/2000-character limits, the type of both notes in `latest.json` (real JSON strings, no arrays), and the CI results of the source commit (see below). Each check is printed as `PASS`, `FAIL` or `UNVERIFIED` with a specific reason; the last line is `RESULT: PASS|FAIL|INCOMPLETE` and the exit code is 0/1/2 (UNVERIFIED is never counted as PASS). `-AllowPublished` is only read-only diagnostics of a published release, explicitly labeled “NOT a draft verification”; the draft check remains FAIL and the exit code is non-zero. Only in this mode may a published release whose source commit has no `CHANGELOG.en.md` (up to 0.58.3) have the older Czech-only body (with `./Vlacky.x86_64` in the Linux line) and no `notes_en`; a draft always needs both languages.

CI (`ci-results`) for the exact source SHA reads all pages (`--paginate --slurp`) and gives `PASS` only when:

- a successful `release.yml` run started by `workflow_dispatch` exists, and in the jobs of its latest attempt only (`actions/runs/{id}/attempts/{n}/jobs`, paginated) the jobs `Podepsat a publikovat` (creates the draft; the `publish-draft` run by itself skips it), `Sestavit Linux x86_64 (bez klíčů)`, `Testy / Hra (Godot, Windows)` and `Testy / Upload worker (Ubuntu)` are successful; same-named checks of other runs do not count, and jobs from different runs are not combined;
- no run or job of this commit (including from `build.yml` or `nightly.yml`) has failed or is still waiting.

Failure or waiting is `FAIL`; a missing required proof, a missing `total_count`, or fewer items than `total_count` is `UNVERIFIED`. A draft from the local `tools/release.ps1` therefore does not have CI `PASS`. After renaming jobs, update `Get-ReleaseVerifyRequiredCi` (a test watches this).

`CHANGELOG.md`, `CHANGELOG.en.md`, `updates/release.json`, `project.godot`, `export_presets.cfg` and `updates/release_public.pem` are read only via `git show` from the source commit; if they cannot be read there (run `git fetch` first), the affected checks are `UNVERIFIED`, and the working copy is not used. The exception is a `CHANGELOG.en.md` missing next to a readable `CHANGELOG.md`: a draft then fails. The expected certificate fingerprint, by contrast, is taken from the local `release-ci.ps1` or from a parameter.

Notes: `project.godot`, `updates/release.json` and `export_presets.cfg` have default versions in the repo, which the build scripts overwrite with the version being released during a staged build; the tool therefore verifies their repository/package metadata and checks the release version in the APK badging and `latest.json` (the check's detail lists the default values). The release repository `vlacky-releases` is separate from the source one: its tag `vX.Y.Z` points to a commit of the release repository (`target_commitish`), while the source commit is verified in `source-commit.txt`, `latest.json`, the release body and on `origin/main`. Offline tests `tools/test-verify-release-draft.ps1` (fixtures with stubbed `gh`/`apksigner`/`aapt`/`openssl`, negative scenarios) are included in the release workflow among the tool tests.

## C. Cleaning up temporary files and worktrees

### Temp (`%TEMP%\vlacky-*`)

- Logs, screenshots, exports, APKs and clones belong in `vlacky-*`. Each run of `tests/run.ps1` has its own folder `vlacky-tests-<guid>`.
- Before and after cleanup, record the free disk space so that the gain is visible.
- Delete only outputs of your own work. Do not touch items younger than **30 minutes**, or anything that another running thread or agent uses: its worktree, the APK for `-ReuseInstalled`, a measurement in progress.
- **Always keep** the shared caches `vlacky-godot-<version>`, `vlacky-android-setup`, `vlacky-sentry-sdk` and the latest reusable APK from `main` (`vlacky-tablet-3d-*`).
- **Before you delete a measurement folder**, copy the results JSON and the provenance needed for the conclusions into the versioned `work/...` via `tools/preserve-measurement.ps1 -Source <run folder> -Destination <work/...>` (it copies only top-level `*.json`, refuses to overwrite an existing different file, and deletes nothing), or explicitly mark the folder as disposable with the command `tools/preserve-measurement.ps1 -Source <run folder> -MarkDisposable` (it creates `DISPOSABLE.txt`). Without one of these steps, `%TEMP%\vlacky-*` folders with results must not be deleted; neither the cleanup itself nor this helper deletes anything needed for the conclusions.
- Delete `vlacky-releases` and `vlacky-svety` (submitted worlds) only on an explicit instruction.
- The real saved world (`user://`) and the main checkout are never deleted.
- Temporary clones contain read-only `.git` objects. Delete them via `Remove-Item -Recurse -Force`. If that fails, use Python with error handling that clears the read-only attribute, and try again.

### Worktree

- Do not remove a worktree by deleting its directory. Use `git worktree remove <path>` and then `git worktree prune`.
- Remove only a worktree that is clean (`git status`) and whose branch is merged into `main` (`git branch --merged main`), or one that the user explicitly wants removed. In no case remove the one a thread is working in.
- Relay worktrees in `%APPDATA%\Relay Experimental\worktrees\vlacky\` belong to their threads.
- Delete a merged branch with `git branch -d`. Delete an unmerged one (`-D`) only on an explicit instruction from the user.
