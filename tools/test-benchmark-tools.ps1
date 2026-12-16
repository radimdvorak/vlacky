# Offline checks for APK reuse verification (E1) and benchmark provenance (E2).
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\android-common.ps1"
. "$PSScriptRoot\pc-benchmark-common.ps1"
$script:checks = 0
function Assert-BenchmarkTool([bool]$Condition, [string]$Message) {
    $script:checks++
    if (-not $Condition) { throw $Message }
}
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-benchmark-tools-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot | Out-Null
$failed = $false
try {
    $hashA = ('a' * 64)
    $hashB = ('b' * 64)

    # E1: pure decision logic.
    $identical = Get-ApkReuseDecision -SuppliedSha256 $hashA -InstalledSha256 $hashA -InstalledPaths @('/data/app/x/base.apk') -HashSource 'adb-shell-sha256sum'
    Assert-BenchmarkTool ($identical.Action -eq 'Reuse' -and $identical.Reason -eq 'identical' -and $identical.SuppliedSha256 -eq $hashA -and $identical.InstalledSha256 -eq $hashA -and $identical.Message -match 'matches' -and $identical.HashSource -eq 'adb-shell-sha256sum') 'Identical APK hashes must reuse the installed package.'
    $mismatch = Get-ApkReuseDecision -SuppliedSha256 $hashA -InstalledSha256 $hashB -InstalledPaths @('/data/app/x/base.apk')
    Assert-BenchmarkTool ($mismatch.Action -eq 'Install' -and $mismatch.Reason -eq 'hash-mismatch' -and $mismatch.SuppliedSha256 -eq $hashA -and $mismatch.InstalledSha256 -eq $hashB -and $mismatch.Message -match 'differs' -and $mismatch.Message -match 'installing') 'Different APK hashes must request a safe in-place install, not reuse.'
    $versionCodeEqual = Get-ApkReuseDecision -SuppliedSha256 $hashA -InstalledSha256 $hashB -SuppliedVersionCode '22001' -InstalledVersionCode '22001' -InstalledPaths @('/data/app/x/base.apk')
    Assert-BenchmarkTool ($versionCodeEqual.Action -eq 'Install' -and $versionCodeEqual.Reason -eq 'hash-mismatch' -and $versionCodeEqual.Message -match 'VersionCode is equal' -and $versionCodeEqual.Message -match 'never proof') 'Equal versionCode with different hashes must still install (versionCode is diagnostic only).'
    $hashUnavailable = Get-ApkReuseDecision -SuppliedSha256 $hashA -InstalledPaths @('/data/app/x/base.apk') -InstalledSha256 '' -HashError 'sha256sum failed; pull failed'
    Assert-BenchmarkTool ($hashUnavailable.Action -eq 'Fail' -and $hashUnavailable.Reason -eq 'hash-unavailable' -and $hashUnavailable.Message -match 'unverifiable' -and $hashUnavailable.Message -match 'pull failed') 'Missing installed hash must fail with a clear unverifiable message.'
    $pmFailed = Get-ApkReuseDecision -SuppliedSha256 $hashA -PmPathFailed $true -PmPathError 'device offline'
    Assert-BenchmarkTool ($pmFailed.Action -eq 'Fail' -and $pmFailed.Reason -eq 'pm-path-failed' -and $pmFailed.Message -match 'device offline') 'ADB pm path failure must fail with the underlying reason.'
    $split = Get-ApkReuseDecision -SuppliedSha256 $hashA -InstalledPaths @('/data/app/x/base.apk', '/data/app/x/split_config.arm64_v8a.apk') -InstalledSha256 $hashA
    Assert-BenchmarkTool ($split.Action -eq 'Fail' -and $split.Reason -eq 'split-apk' -and $split.Message -match 'split_config\.arm64_v8a\.apk' -and $split.InstalledPaths.Count -eq 2) 'Split APK installations must be refused honestly even when base.apk matches.'
    $notInstalled = Get-ApkReuseDecision -SuppliedSha256 $hashA -InstalledPaths @()
    Assert-BenchmarkTool ($notInstalled.Action -eq 'Install' -and $notInstalled.Reason -eq 'not-installed') 'Missing benchmark package must safely install the supplied APK.'
    $badSupplied = Get-ApkReuseDecision -SuppliedSha256 'invalid' -InstalledPaths @('/data/app/x/base.apk') -InstalledSha256 $hashA
    Assert-BenchmarkTool ($badSupplied.Action -eq 'Fail' -and $badSupplied.Reason -eq 'supplied-hash-unavailable') 'An invalid supplied hash must fail rather than reuse.'
    Assert-BenchmarkTool ($null -eq $badSupplied.SuppliedSha256 -and $badSupplied.InstalledSha256 -eq $hashA) 'An invalid supplied hash must not be reported as a valid SHA-256 value.'

    # E1: output parsers.
    $pmLines = @('* daemon started successfully', 'package:/data/app/~~x==/pkg/base.apk', '', 'package:/data/app/~~x==/pkg/base.apk')
    $pmPaths = @(ConvertFrom-PmPathOutput -Lines $pmLines)
    Assert-BenchmarkTool ($pmPaths.Count -eq 1 -and $pmPaths[0] -eq '/data/app/~~x==/pkg/base.apk') 'pm path parser must ignore daemon noise and deduplicate base.apk.'
    $splitPaths = @(ConvertFrom-PmPathOutput -Lines @('package:/data/app/x/base.apk', 'package:/data/app/x/split_config.arm64_v8a.apk'))
    Assert-BenchmarkTool ($splitPaths.Count -eq 2) 'pm path parser must keep every split APK path.'
    Assert-BenchmarkTool (@(ConvertFrom-PmPathOutput -Lines @('', '* daemon started successfully')).Count -eq 0) 'pm path parser must return no paths for an uninstalled package.'
    Assert-BenchmarkTool ((ConvertFrom-Sha256SumOutput -Lines @('* daemon started successfully', "$hashA  /data/app/x/base.apk")) -eq $hashA) 'sha256sum output parser must extract a lowercase SHA-256.'
    Assert-BenchmarkTool ((ConvertFrom-Sha256SumOutput -Lines @('not-a-hash  /data/app/x/base.apk')) -eq '') 'sha256sum output parser must reject malformed hashes.'
    $badging = ConvertFrom-AaptBadging "package: name='cz.vlacky.hra.benchmark' versionCode='22001' versionName='0.22.1' platformBuildVersionName='15'`napplication-label:'Benchmark'"
    Assert-BenchmarkTool ($null -ne $badging -and $badging.Package -eq 'cz.vlacky.hra.benchmark' -and $badging.VersionCode -eq '22001' -and $badging.VersionName -eq '0.22.1') 'aapt badging parser must extract package, versionCode and versionName.'
    Assert-BenchmarkTool ($null -eq (ConvertFrom-AaptBadging 'garbage')) 'aapt badging parser must reject output without package identity.'
    $dumpsys = ConvertFrom-DumpsysPackageVersion -Lines @('    versionCode=22001 minSdk=26 targetSdk=36', '    versionName=0.22.1')
    Assert-BenchmarkTool ($dumpsys.VersionCode -eq '22001' -and $dumpsys.VersionName -eq '0.22.1') 'dumpsys parser must extract installed version diagnostics.'
    $props = ConvertFrom-AndroidGetpropOutput -Lines @('[ro.product.manufacturer]: [samsung]', '[ro.product.model]: [SM-T500]', '[ro.build.version.release]: [12]', '[ro.build.version.sdk]: [31]', '[ro.product.cpu.abi]: [arm64-v8a]', '[ro.product.device]: [gta4lwifi]', '[ro.hardware]: [qcom]')
    Assert-BenchmarkTool ($props.Manufacturer -eq 'samsung' -and $props.Model -eq 'SM-T500' -and $props.AndroidRelease -eq '12' -and $props.AndroidSdk -eq '31' -and $props.Abi -eq 'arm64-v8a' -and $props.Device -eq 'gta4lwifi' -and $props.Hardware -eq 'qcom') 'getprop parser must extract relevant device parameters.'
    $gles = ConvertFrom-SurfaceFlingerGlesOutput -Lines @('GPU missed frame count: 1', 'GLES: Qualcomm, Adreno (TM) 610, OpenGL ES 3.2 V@0502.0 (GIT@x)')
    Assert-BenchmarkTool ($null -ne $gles -and $gles.Vendor -eq 'Qualcomm' -and $gles.Gpu -eq 'Adreno (TM) 610' -and $gles.Api -match '^OpenGL ES 3\.2') 'SurfaceFlinger parser must extract GPU vendor, renderer and API.'
    Assert-BenchmarkTool ($null -eq (ConvertFrom-SurfaceFlingerGlesOutput -Lines @('no GLES line here'))) 'SurfaceFlinger parser must return null when no GLES line exists.'

    # E1: APK identity helper.
    $identityFile = Join-Path $tempRoot 'vlacky-identity-test.apk'
    [IO.File]::WriteAllText($identityFile, 'apk fixture', [Text.Encoding]::ASCII)
    $expectedIdentityHash = (Get-FileHash -LiteralPath $identityFile -Algorithm SHA256).Hash.ToLowerInvariant()
    $identity = New-ApkIdentity -Apk $identityFile -Badging $badging
    Assert-BenchmarkTool ($identity.Status -eq 'verified' -and $identity.Sha256 -eq $expectedIdentityHash -and $identity.Package -eq 'cz.vlacky.hra.benchmark' -and $identity.VersionCode -eq '22001' -and $identity.VersionName -eq '0.22.1' -and $identity.SizeBytes -eq 11) 'APK identity must include SHA-256, package, versionCode and versionName.'
    Assert-BenchmarkTool ($identity.Build -and $identity.Build.Status -eq 'unverified' -and $identity.Build.Reason -match 'build record sidecar not found' -and $null -eq $identity.Build.SourceCommit -and $null -eq $identity.Build.GodotVersion) 'APK identity without a build-record sidecar must keep APK source revision and Godot version unverified and empty.'
    $missingIdentity = New-ApkIdentity -Apk (Join-Path $tempRoot 'missing.apk') -Badging $badging
    Assert-BenchmarkTool ($missingIdentity.Status -eq 'unverified' -and $missingIdentity.Reason -match 'not found' -and $null -eq $missingIdentity.Sha256) 'Missing APK must produce an explicit unverified identity with reason.'
    $incompleteIdentity = New-ApkIdentity -Apk $identityFile -Badging ([ordered]@{ Package = 'cz.vlacky.hra.benchmark'; VersionCode = ''; VersionName = '' })
    Assert-BenchmarkTool ($incompleteIdentity.Status -eq 'unverified' -and $incompleteIdentity.Reason -match 'incomplete') 'Incomplete badging must produce an unverified identity with reason.'

    # E1: device selection and adb failure paths using batch stubs.
    $adbMulti = Join-Path $tempRoot 'vlacky-adb-multi.cmd'
    [IO.File]::WriteAllText($adbMulti, "@echo off`r`necho List of devices attached`r`necho SERIAL_A`tdevice`r`necho SERIAL_B`tdevice`r`nexit /b 0`r`n", [Text.Encoding]::ASCII)
    $multiRejected = $false
    try { $null = Get-AdbTarget $adbMulti '' } catch { $multiRejected = $true }
    Assert-BenchmarkTool $multiRejected 'Multiple attached devices without -Device must be rejected.'
    $selectedTarget = @(Get-AdbTarget $adbMulti 'SERIAL_B')
    Assert-BenchmarkTool ($selectedTarget.Count -eq 2 -and $selectedTarget[0] -eq '-s' -and $selectedTarget[1] -eq 'SERIAL_B') 'Explicit -Device must select the requested device among several.'

    $adbDevice = Join-Path $tempRoot 'vlacky-adb-device.cmd'
    $adbDeviceText = @"
@echo off
if "%4"=="getprop" goto getprop
if "%4"=="dumpsys" goto gles
exit /b 7
:getprop
echo [ro.product.manufacturer]: [samsung]
echo [ro.product.model]: [SM-T500]
echo [ro.build.version.release]: [12]
echo [ro.build.version.sdk]: [31]
echo [ro.product.cpu.abi]: [arm64-v8a]
echo [ro.product.device]: [gta4lwifi]
echo [ro.hardware]: [qcom]
exit /b 0
:gles
echo GLES: Qualcomm, Adreno (TM) 610, OpenGL ES 3.2 V@0502.0
exit /b 0
"@
    [IO.File]::WriteAllText($adbDevice, ($adbDeviceText -replace "`r?`n", "`r`n"), [Text.Encoding]::ASCII)
    $deviceParams = Get-AndroidDeviceParameters -Adb $adbDevice -Target @('-s', 'SERIAL_A')
    Assert-BenchmarkTool ($deviceParams.Status -eq 'verified' -and $null -eq $deviceParams.Reason -and $deviceParams.Model -eq 'SM-T500' -and $deviceParams.AndroidRelease -eq '12' -and $deviceParams.AndroidSdk -eq '31' -and $deviceParams.GlesVendor -eq 'Qualcomm' -and $deviceParams.Gpu -eq 'Adreno (TM) 610' -and $deviceParams.GlesApi -match '^OpenGL ES 3\.2') 'Device parameters must combine getprop identity with SurfaceFlinger GPU/renderer parameters.'

    $adbFailure = Join-Path $tempRoot 'vlacky-adb-failure.cmd'
    [IO.File]::WriteAllText($adbFailure, "@echo off`r`necho error: closed 1>&2`r`nexit /b 5`r`n", [Text.Encoding]::ASCII)
    $failedDevice = Get-AndroidDeviceParameters -Adb $adbFailure -Target @('-s', 'SERIAL_A')
    Assert-BenchmarkTool ($failedDevice.Status -eq 'unverified' -and $failedDevice.Reason -match 'getprop failed' -and $null -eq $failedDevice.Gpu) 'Failed getprop must leave device parameters explicitly unverified with reason.'
    $failedEvidence = Get-InstalledApkEvidence -Adb $adbFailure -Target @('-s', 'SERIAL_A') -Package 'cz.vlacky.hra.benchmark' -TempRoot $tempRoot
    Assert-BenchmarkTool (-not $failedEvidence.PmPathOk -and $failedEvidence.PmPathError -match 'ADB failed \(5\)') 'An adb pm path failure must be returned as unverified evidence, not an empty install.'
    $failedEvidenceDecision = Get-ApkReuseDecision -SuppliedSha256 $hashA -PmPathFailed (-not $failedEvidence.PmPathOk) -PmPathError $failedEvidence.PmPathError
    Assert-BenchmarkTool ($failedEvidenceDecision.Action -eq 'Fail' -and $failedEvidenceDecision.Reason -eq 'pm-path-failed') 'Evidence from a failed adb call must produce a refusal.'

    $adbHashFail = Join-Path $tempRoot 'vlacky-adb-hashfail.cmd'
    $adbHashFailText = @"
@echo off
if "%4"=="pm" goto pmpath
if "%4"=="sha256sum" goto hashfail
if "%3"=="pull" goto pullfail
exit /b 7
:pmpath
echo package:/data/app/x/base.apk
exit /b 0
:hashfail
echo sha256sum: not found 1>&2
exit /b 127
:pullfail
echo error: remote object does not exist 1>&2
exit /b 1
"@
    [IO.File]::WriteAllText($adbHashFail, ($adbHashFailText -replace "`r?`n", "`r`n"), [Text.Encoding]::ASCII)
    $hashFailEvidence = Get-InstalledApkEvidence -Adb $adbHashFail -Target @('-s', 'SERIAL_A') -Package 'cz.vlacky.hra.benchmark' -TempRoot $tempRoot
    Assert-BenchmarkTool ($hashFailEvidence.PmPathOk -and @($hashFailEvidence.Paths).Count -eq 1 -and -not $hashFailEvidence.Sha256 -and $hashFailEvidence.HashError -match 'sha256sum' -and $hashFailEvidence.HashError -match 'pull') 'Failed shell sha256sum and adb pull must leave the hash empty with both errors recorded.'
    $hashFailDecision = Get-ApkReuseDecision -SuppliedSha256 $hashA -InstalledPaths $hashFailEvidence.Paths -InstalledSha256 $hashFailEvidence.Sha256 -HashSource $hashFailEvidence.HashSource -PmPathFailed (-not $hashFailEvidence.PmPathOk) -PmPathError $hashFailEvidence.PmPathError -HashError $hashFailEvidence.HashError
    Assert-BenchmarkTool ($hashFailDecision.Action -eq 'Fail' -and $hashFailDecision.Reason -eq 'hash-unavailable' -and $hashFailDecision.Message -match 'unverifiable') 'Unavailable hash evidence must refuse measurement with an explicit reason.'
    Assert-BenchmarkTool (@(Get-ChildItem -LiteralPath $tempRoot -Filter 'vlacky-installed-apk-*' -ErrorAction SilentlyContinue).Count -eq 0) 'Failed pull fallback must not leave a temporary APK behind.'

    $adbHashOk = Join-Path $tempRoot 'vlacky-adb-hashok.cmd'
    $adbHashOkText = @"
@echo off
if "%4"=="pm" goto pmpath
if "%4"=="dumpsys" goto dump
if "%4"=="sha256sum" goto hashok
exit /b 7
:pmpath
echo package:/data/app/x/base.apk
exit /b 0
:dump
echo     versionCode=22001 minSdk=26 targetSdk=36
echo     versionName=0.22.1
exit /b 0
:hashok
echo $hashA  /data/app/x/base.apk
exit /b 0
"@
    [IO.File]::WriteAllText($adbHashOk, ($adbHashOkText -replace "`r?`n", "`r`n"), [Text.Encoding]::ASCII)
    $hashOkEvidence = Get-InstalledApkEvidence -Adb $adbHashOk -Target @('-s', 'SERIAL_A') -Package 'cz.vlacky.hra.benchmark' -TempRoot $tempRoot
    Assert-BenchmarkTool ($hashOkEvidence.PmPathOk -and $hashOkEvidence.Sha256 -eq $hashA -and $hashOkEvidence.HashSource -eq 'adb-shell-sha256sum' -and $hashOkEvidence.InstalledVersionCode -eq '22001' -and $hashOkEvidence.InstalledVersionName -eq '0.22.1') 'Shell sha256sum evidence must include hash, version diagnostics and source.'
    $hashOkReuse = Get-ApkReuseDecision -SuppliedSha256 $hashA -SuppliedVersionCode '22001' -InstalledPaths $hashOkEvidence.Paths -InstalledSha256 $hashOkEvidence.Sha256 -HashSource $hashOkEvidence.HashSource -InstalledVersionCode $hashOkEvidence.InstalledVersionCode -InstalledVersionName $hashOkEvidence.InstalledVersionName
    Assert-BenchmarkTool ($hashOkReuse.Action -eq 'Reuse' -and $hashOkReuse.Reason -eq 'identical') 'Collected identical hash evidence must reuse.'
    $hashOkDifferent = Get-ApkReuseDecision -SuppliedSha256 $hashB -SuppliedVersionCode '22001' -InstalledPaths $hashOkEvidence.Paths -InstalledSha256 $hashOkEvidence.Sha256 -HashSource $hashOkEvidence.HashSource -InstalledVersionCode $hashOkEvidence.InstalledVersionCode -InstalledVersionName $hashOkEvidence.InstalledVersionName
    Assert-BenchmarkTool ($hashOkDifferent.Action -eq 'Install' -and $hashOkDifferent.Reason -eq 'hash-mismatch' -and $hashOkDifferent.Message -match 'VersionCode is equal') 'Same versionCode with a different collected hash must still install.'

    $pullFixture = Join-Path $tempRoot 'vlacky-pull-fixture.apk'
    [IO.File]::WriteAllText($pullFixture, 'pulled apk fixture', [Text.Encoding]::ASCII)
    $pullHash = (Get-FileHash -LiteralPath $pullFixture -Algorithm SHA256).Hash.ToLowerInvariant()
    $adbPull = Join-Path $tempRoot 'vlacky-adb-pull.cmd'
    $adbPullText = @"
@echo off
if "%4"=="pm" goto pmpath
if "%3"=="pull" goto pullok
if "%4"=="sha256sum" goto hashfail
exit /b 7
:pmpath
echo package:/data/app/x/base.apk
exit /b 0
:hashfail
echo sha256sum: not found 1>&2
exit /b 127
:pullok
copy /y "%~dp0vlacky-pull-fixture.apk" "%~5" >nul
if errorlevel 1 exit /b 1
exit /b 0
"@
    [IO.File]::WriteAllText($adbPull, ($adbPullText -replace "`r?`n", "`r`n"), [Text.Encoding]::ASCII)
    $pullEvidence = Get-InstalledApkEvidence -Adb $adbPull -Target @('-s', 'SERIAL_A') -Package 'cz.vlacky.hra.benchmark' -TempRoot $tempRoot
    Assert-BenchmarkTool ($pullEvidence.PmPathOk -and $pullEvidence.Sha256 -eq $pullHash -and $pullEvidence.HashSource -eq 'adb-pull-sha256') 'Pull fallback must hash the pulled APK locally when shell sha256sum fails.'
    Assert-BenchmarkTool (@(Get-ChildItem -LiteralPath $tempRoot -Filter 'vlacky-installed-apk-*' -ErrorAction SilentlyContinue).Count -eq 0) 'Successful pull fallback must delete its temporary APK.'

    # E2: source provenance (deterministic temp git repository).
    $gitCommand = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    Assert-BenchmarkTool ($null -ne $gitCommand) 'git is required to verify source provenance.'
    $repo = Join-Path $tempRoot 'repo'
    New-Item -ItemType Directory -Path $repo | Out-Null
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $gitCommand.Source -C $repo init -q 2>$null | Out-Null
        & $gitCommand.Source -C $repo config user.email 'test@example.invalid' 2>$null | Out-Null
        & $gitCommand.Source -C $repo config user.name 'Vlacky Test' 2>$null | Out-Null
        [IO.File]::WriteAllText((Join-Path $repo 'file.txt'), "one`n", [Text.Encoding]::ASCII)
        [IO.File]::WriteAllBytes((Join-Path $repo 'binary.bin'), [byte[]](0, 1, 2, 3, 255))
        & $gitCommand.Source -C $repo add file.txt binary.bin 2>$null | Out-Null
        & $gitCommand.Source -C $repo commit -q -m 'init' 2>$null | Out-Null
    } finally { $ErrorActionPreference = $previousPreference }
    $clean = Get-SourceProvenance -ProjectRoot $repo
    Assert-BenchmarkTool ($clean.Status -eq 'verified' -and $null -eq $clean.Reason -and $clean.Dirty -eq $false -and $null -eq $clean.DiffHash -and $clean.Commit -match '^[0-9a-f]{40}$') 'Clean repository must be verified with exact commit and no DiffHash.'

    # P2-2: APK build-record sidecar bound to the APK SHA-256. A prebuilt APK from revision A
    # keeps its own source revision/Godot version when launched from revision B; the launcher
    # provenance is recorded separately and missing/mismatched sidecars stay unverified.
    $sidecarApk = Join-Path $tempRoot 'vlacky-sidecar-test.apk'
    [IO.File]::WriteAllBytes($sidecarApk, [byte[]](1, 2, 3, 4, 5, 6, 7, 8))
    $revA = '1' * 40
    $revASource = [pscustomobject]@{ Commit = $revA; Dirty = $false; DiffHash = $null; Status = 'verified'; Reason = $null }
    $built = Write-ApkBuildRecord -Apk $sidecarApk -Source $revASource -GodotVersion '4.7.1.stable.apk-build' -BuiltAt '2026-12-15T09:00:00.000Z'
    $sidecarSha = (Get-FileHash -LiteralPath $sidecarApk -Algorithm SHA256).Hash.ToLowerInvariant()
    Assert-BenchmarkTool ($built.Status -eq 'verified' -and (Test-Path -LiteralPath $built.Path) -and $built.ApkSha256 -eq $sidecarSha) 'Build-time writer must create a verified sidecar bound to the APK SHA-256.'
    $sidecarInfo = Get-ApkBuildProvenance -Apk $sidecarApk
    Assert-BenchmarkTool ($sidecarInfo.Status -eq 'verified' -and $sidecarInfo.ApkSha256 -eq $sidecarSha -and $sidecarInfo.SourceCommit -eq $revA -and $sidecarInfo.SourceDirty -eq $false -and $null -eq $sidecarInfo.SourceDiffHash -and $sidecarInfo.GodotVersion -eq '4.7.1.stable.apk-build' -and $sidecarInfo.BuiltAt -eq '2026-12-15T09:00:00.000Z') 'Sidecar reader must expose source revision and Godot version only after hash binding matches.'
    $sidecarIdentity = New-ApkIdentity -Apk $sidecarApk -Badging $badging
    Assert-BenchmarkTool ($sidecarIdentity.Status -eq 'verified' -and $null -ne $sidecarIdentity.Build -and $sidecarIdentity.Build.Status -eq 'verified' -and $sidecarIdentity.Build.SourceCommit -eq $revA -and $sidecarIdentity.Build.GodotVersion -eq '4.7.1.stable.apk-build') 'New-ApkIdentity must attach the verified build-record provenance.'
    $mismatchApk = Join-Path $tempRoot 'vlacky-sidecar-mismatch.apk'
    [IO.File]::WriteAllBytes($mismatchApk, [byte[]](9, 8, 7, 6, 5, 4, 3, 2))
    $null = Write-ApkBuildRecord -Apk $mismatchApk -Source $revASource -GodotVersion '4.7.1.stable.apk-build'
    [IO.File]::AppendAllText($mismatchApk, 'changed bytes', [Text.Encoding]::ASCII)
    $mismatchInfo = Get-ApkBuildProvenance -Apk $mismatchApk
    Assert-BenchmarkTool ($mismatchInfo.Status -eq 'unverified' -and $mismatchInfo.Reason -match 'does not match APK SHA-256' -and $null -eq $mismatchInfo.SourceCommit -and $null -eq $mismatchInfo.GodotVersion) 'A sidecar not bound to the exact APK bytes must be unverified with a reason and no source identity.'
    $mismatchIdentity = New-ApkIdentity -Apk $mismatchApk -Badging $badging
    $mismatchProvenance = New-BenchmarkProvenance -Kind 'test' -Source $clean -StartedAt '2026-12-15T10:00:00.000Z' -FinishedAt '2026-12-15T10:01:00.000Z' -GodotVersion '4.7.2.stable' -Configuration @{ Script = 'test' } -Device @{ Status = 'verified'; Model = 'SM-T500' } -Apk $mismatchIdentity -RequireDevice -RequireApk
    Assert-BenchmarkTool ($mismatchProvenance.Status -eq 'unverified' -and $mismatchProvenance.Reason -match 'apk build' -and $mismatchProvenance.Reason -match 'does not match APK SHA-256') 'Mismatched APK build record must make the whole measurement provenance unverified with the reason.'
    $badSourceSidecar = Get-SourceProvenance -ProjectRoot $repo -GitCommand (Join-Path $tempRoot 'missing-git.exe')
    $unverifiedApk = Join-Path $tempRoot 'vlacky-sidecar-unverified.apk'
    [IO.File]::WriteAllBytes($unverifiedApk, [byte[]](4, 4, 4, 4))
    $null = Write-ApkBuildRecord -Apk $unverifiedApk -Source $badSourceSidecar -GodotVersion '4.7.1.stable.apk-build'
    $unverifiedBuildInfo = Get-ApkBuildProvenance -Apk $unverifiedApk
    Assert-BenchmarkTool ($unverifiedBuildInfo.Status -eq 'unverified' -and $unverifiedBuildInfo.Reason -match 'git unavailable' -and $null -eq $unverifiedBuildInfo.SourceCommit -and $null -eq $unverifiedBuildInfo.GodotVersion) 'A build record written from unavailable source provenance must stay unverified when read.'

    # E2: provenance builders and Godot version parsing.
    $godotStub = Join-Path $tempRoot 'vlacky-godot-stub.cmd'
    [IO.File]::WriteAllText($godotStub, "@echo off`r`necho 4.7.2.stable.official.test`r`nexit /b 0`r`n", [Text.Encoding]::ASCII)
    Assert-BenchmarkTool ((Get-GodotVersionText $godotStub) -eq '4.7.2.stable.official.test') 'Godot version helper must read the first version line.'
    Assert-BenchmarkTool ($null -eq (Get-GodotVersionText (Join-Path $tempRoot 'missing-godot.exe'))) 'Missing Godot must yield no version text instead of throwing.'
    $config = [ordered]@{ Script = 'test'; Profile = 'tablet'; Fixture = 'demo' }
    $device = [ordered]@{ Status = 'verified'; Reason = $null; Model = 'SM-T500'; AndroidRelease = '12'; AndroidSdk = '31'; Gpu = 'Adreno 610'; Renderer = 'Compatibility/OpenGL' }
    $started = '2026-12-15T10:00:00.000Z'
    $finished = '2026-12-15T10:01:00.000Z'
    $apkBuild = [ordered]@{ Format = 'vlacky-apk-build-record/1'; Status = 'verified'; Reason = $null; ApkSha256 = $hashA; SourceCommit = $clean.Commit; SourceDirty = $false; SourceDiffHash = $null; GodotVersion = '4.7.2.stable'; BuiltAt = $started }
    $apk = [ordered]@{ Status = 'verified'; Reason = $null; Sha256 = $hashA; Package = 'cz.vlacky.hra.benchmark'; VersionCode = '22001'; VersionName = '0.22.1'; SizeBytes = 11; Build = $apkBuild }
    $good = New-BenchmarkProvenance -Kind 'test' -Source $clean -StartedAt $started -FinishedAt $finished -GodotVersion '4.7.2.stable' -Configuration $config -Device $device -Apk $apk -RequireDevice -RequireApk
    Assert-BenchmarkTool ($good.Status -eq 'verified' -and $null -eq $good.Reason -and $good.Commit -eq $clean.Commit -and $good.Dirty -eq $false -and $null -eq $good.DiffHash -and $good.StartedAt -eq $started -and $good.FinishedAt -eq $finished -and $good.GodotVersion -eq '4.7.2.stable' -and $good.Configuration['Profile'] -eq 'tablet' -and $good.Device['Model'] -eq 'SM-T500' -and $good.Apk['Sha256'] -eq $hashA -and $good.Apk['Build']['Status'] -eq 'verified') 'Complete provenance must be verified with commit, timestamps, Godot version, configuration, device and APK identity.'
    $missingDigestBuild = [ordered]@{ Format = 'vlacky-apk-build-record/1'; Status = 'verified'; Reason = $null; SourceCommit = $clean.Commit; SourceDirty = $false; SourceDiffHash = $null; GodotVersion = '4.7.2.stable'; BuiltAt = $started }
    $missingDigestApk = [ordered]@{ Status = 'verified'; Reason = $null; Sha256 = $hashA; Package = 'cz.vlacky.hra.benchmark'; VersionCode = '22001'; VersionName = '0.22.1'; SizeBytes = 11; Build = $missingDigestBuild }
    $missingDigestProvenance = New-BenchmarkProvenance -Kind 'test' -Source $clean -StartedAt $started -FinishedAt $finished -GodotVersion '4.7.2.stable' -Configuration $config -Device $device -Apk $missingDigestApk -RequireDevice -RequireApk
    Assert-BenchmarkTool ($missingDigestProvenance.Status -eq 'unverified' -and $missingDigestProvenance.Reason -match 'missing or invalid SHA-256 digest') 'APK build record without an ApkSha256 digest must not make provenance verified.'
    $wrongDigestBuild = [ordered]@{ Format = 'vlacky-apk-build-record/1'; Status = 'verified'; Reason = $null; ApkSha256 = $hashB; SourceCommit = $clean.Commit; SourceDirty = $false; SourceDiffHash = $null; GodotVersion = '4.7.2.stable'; BuiltAt = $started }
    $wrongDigestApk = [ordered]@{ Status = 'verified'; Reason = $null; Sha256 = $hashA; Package = 'cz.vlacky.hra.benchmark'; VersionCode = '22001'; VersionName = '0.22.1'; SizeBytes = 11; Build = $wrongDigestBuild }
    $wrongDigestProvenance = New-BenchmarkProvenance -Kind 'test' -Source $clean -StartedAt $started -FinishedAt $finished -GodotVersion '4.7.2.stable' -Configuration $config -Device $device -Apk $wrongDigestApk -RequireDevice -RequireApk
    Assert-BenchmarkTool ($wrongDigestProvenance.Status -eq 'unverified' -and $wrongDigestProvenance.Reason -match 'build record SHA-256 differs from APK SHA-256') 'APK build record with a mismatched digest must not make provenance verified.'
    $badSource = Get-SourceProvenance -ProjectRoot $repo -GitCommand (Join-Path $tempRoot 'missing-git.exe')
    Assert-BenchmarkTool ($badSource.Status -eq 'unverified' -and $badSource.Reason -match 'git unavailable' -and $null -eq $badSource.Commit -and $null -eq $badSource.Dirty -and $null -eq $badSource.DiffHash) 'Missing git must be explicitly unverified with a reason and null identity.'
    $unverifiedProvenance = New-BenchmarkProvenance -Kind 'test' -Source $badSource -StartedAt $started -FinishedAt $finished -GodotVersion '4.7.2.stable' -Configuration $config -Device $device -Apk $apk -RequireDevice -RequireApk
    Assert-BenchmarkTool ($unverifiedProvenance.Status -eq 'unverified' -and $unverifiedProvenance.Reason -match 'git unavailable' -and $null -eq $unverifiedProvenance.Commit) 'Unverified source must make the whole provenance unverified with the source reason.'
    $noVersion = New-BenchmarkProvenance -Kind 'test' -Source $clean -StartedAt $started -GodotVersion '' -Configuration $config -Device $device -Apk $apk -RequireDevice -RequireApk
    Assert-BenchmarkTool ($noVersion.Status -eq 'unverified' -and $noVersion.Reason -match 'Godot version') 'Missing Godot version must never be verified.'
    $noDevice = New-BenchmarkProvenance -Kind 'test' -Source $clean -StartedAt $started -GodotVersion '4.7.2.stable' -Configuration $config -Apk $apk -RequireDevice -RequireApk
    Assert-BenchmarkTool ($noDevice.Status -eq 'unverified' -and $noDevice.Reason -match 'device') 'Missing device parameters must never be verified.'
    $noApk = New-BenchmarkProvenance -Kind 'test' -Source $clean -StartedAt $started -GodotVersion '4.7.2.stable' -Configuration $config -Device $device -RequireDevice -RequireApk
    Assert-BenchmarkTool ($noApk.Status -eq 'unverified' -and $noApk.Reason -match 'APK identity') 'Missing APK identity must never be verified.'
    $incompleteApk = New-BenchmarkProvenance -Kind 'test' -Source $clean -StartedAt $started -GodotVersion '4.7.2.stable' -Configuration $config -Device $device -Apk ([ordered]@{ Status = 'verified'; Reason = $null; Sha256 = $hashA; Package = 'cz.vlacky.hra.benchmark'; VersionCode = ''; VersionName = '0.22.1'; Build = $apkBuild }) -RequireDevice -RequireApk
    Assert-BenchmarkTool ($incompleteApk.Status -eq 'unverified' -and $incompleteApk.Reason -match 'versionCode') 'Incomplete APK identity must never be verified.'
    $noBuildApk = [ordered]@{ Status = 'verified'; Reason = $null; Sha256 = $hashA; Package = 'cz.vlacky.hra.benchmark'; VersionCode = '22001'; VersionName = '0.22.1'; Build = [ordered]@{ Status = 'unverified'; Reason = 'APK build record sidecar not found' } }
    $noBuildProvenance = New-BenchmarkProvenance -Kind 'test' -Source $clean -StartedAt $started -GodotVersion '4.7.2.stable' -Configuration $config -Device $device -Apk $noBuildApk -RequireDevice -RequireApk
    Assert-BenchmarkTool ($noBuildProvenance.Status -eq 'unverified' -and $noBuildProvenance.Reason -match 'apk build' -and $noBuildProvenance.Reason -match 'sidecar not found') 'APK without a verified build-record sidecar must never make provenance verified.'
    $androidProvenance = Get-AndroidBenchmarkProvenance -ProjectRoot $repo -Godot $godotStub -StartedAt ([DateTime]::UtcNow) -FinishedAt ([DateTime]::UtcNow) -Kind 'android-test' -Configuration $config -Device $device -Apk $apk
    Assert-BenchmarkTool ($androidProvenance.Status -eq 'verified' -and $androidProvenance.Commit -eq $clean.Commit -and $androidProvenance.GodotVersion -eq '4.7.2.stable.official.test' -and $androidProvenance.Apk['Sha256'] -eq $hashA -and $androidProvenance.Device['Model'] -eq 'SM-T500') 'Android provenance helper must combine source, Godot, device and APK identity.'
    Assert-BenchmarkTool ($androidProvenance.Launcher -and $androidProvenance.Launcher.Commit -eq $clean.Commit -and $androidProvenance.Launcher.GodotVersion -eq '4.7.2.stable.official.test' -and $androidProvenance.Launcher.Status -eq 'verified') 'Android provenance helper must record launcher provenance separately.'
    $prebuiltProvenance = Get-AndroidBenchmarkProvenance -ProjectRoot $repo -Godot $godotStub -StartedAt ([DateTime]::UtcNow) -FinishedAt ([DateTime]::UtcNow) -Kind 'android-prebuilt' -Configuration $config -Device $device -Apk $sidecarIdentity -Source $clean
    $prebuiltBuild = Get-ProvenanceField $prebuiltProvenance.Apk 'Build'
    Assert-BenchmarkTool ($prebuiltProvenance.Status -eq 'verified' -and $prebuiltProvenance.Commit -eq $clean.Commit -and $prebuiltProvenance.Launcher.Commit -eq $clean.Commit -and $prebuiltBuild.SourceCommit -eq $revA -and $prebuiltBuild.GodotVersion -eq '4.7.1.stable.apk-build' -and $prebuiltBuild.SourceCommit -ne $prebuiltProvenance.Commit) 'Prebuilt APK revision A run from launcher revision B must keep APK build identity separate from launcher provenance and launcher Godot version.'
    $prebuiltJson = $prebuiltProvenance | ConvertTo-Json -Depth 12
    Assert-BenchmarkTool ($null -eq $prebuiltBuild.PSObject.Properties['RecordPath'] -and $null -eq $sidecarInfo.PSObject.Properties['RecordPath'] -and $prebuiltJson -notmatch [regex]::Escape($tempRoot) -and $prebuiltJson -notmatch 'RecordPath' -and $prebuiltJson -notmatch '\.build\.json') 'APK build provenance must not persist an absolute sidecar path or RecordPath diagnostics into benchmark JSON.'
    $noSidecarProvenance = Get-AndroidBenchmarkProvenance -ProjectRoot $repo -Godot $godotStub -StartedAt ([DateTime]::UtcNow) -FinishedAt ([DateTime]::UtcNow) -Kind 'android-prebuilt' -Configuration $config -Device $device -Apk $identity -Source $clean
    $noSidecarBuild = Get-ProvenanceField $noSidecarProvenance.Apk 'Build'
    Assert-BenchmarkTool ($noSidecarProvenance.Status -eq 'unverified' -and $noSidecarProvenance.Reason -match 'apk build' -and $noSidecarProvenance.Reason -match 'sidecar not found' -and $null -eq $noSidecarBuild.SourceCommit -and $null -eq $noSidecarBuild.GodotVersion) 'Prebuilt APK without a build-record sidecar must be unverified with a reason and no APK source identity.'
    $report = [pscustomobject]@{ device = 'NVIDIA GeForce RTX 4060'; renderer = 'gl_compatibility'; driver = '617.14'; os = 'Windows'; model = 'PC'; vsync = 0; viewport = @(1280, 720); profile = 'tablet'; clock = 'realtime'; measure_seconds = 8; fixture = 'demo' }
    $pcDevice = Get-PcDeviceParameters -Report $report
    Assert-BenchmarkTool ($pcDevice.Status -eq 'verified' -and $pcDevice.Gpu -eq 'NVIDIA GeForce RTX 4060' -and $pcDevice.Renderer -eq 'gl_compatibility' -and $pcDevice.Driver -eq '617.14' -and $pcDevice.Viewport[0] -eq 1280) 'PC device parameters must capture GPU, renderer, driver and viewport from the report.'
    $missingDevice = Get-PcDeviceParameters -Report ([pscustomobject]@{ device = '' })
    Assert-BenchmarkTool ($missingDevice.Status -eq 'unverified' -and $missingDevice.Reason -match 'device' -and $missingDevice.Reason -match 'renderer' -and $null -eq $missingDevice.Gpu) 'PC report without device/renderer must be explicitly unverified.'
    $pcProvenance = Get-PcBenchmarkProvenance -ProjectRoot $repo -Godot $godotStub -StartedAt ([DateTime]::UtcNow) -FinishedAt ([DateTime]::UtcNow) -Kind 'pc-test' -Configuration $config -Device $pcDevice
    Assert-BenchmarkTool ($pcProvenance.Status -eq 'verified' -and $pcProvenance.GodotVersion -eq '4.7.2.stable.official.test' -and $pcProvenance.Device['Gpu'] -eq 'NVIDIA GeForce RTX 4060') 'PC provenance helper must combine source, Godot and device parameters.'
    $pcNoGodot = Get-PcBenchmarkProvenance -ProjectRoot $repo -Godot '' -StartedAt ([DateTime]::UtcNow) -FinishedAt ([DateTime]::UtcNow) -Kind 'pc-test' -Configuration $config -Device $pcDevice
    Assert-BenchmarkTool ($pcNoGodot.Status -eq 'unverified' -and $pcNoGodot.Reason -match 'Godot version') 'PC provenance without a Godot version must be unverified.'
    $startSnapshotAndroid = Get-AndroidBenchmarkProvenance -ProjectRoot (Join-Path $tempRoot 'missing-repo') -Godot $godotStub -StartedAt ([DateTime]::UtcNow) -FinishedAt ([DateTime]::UtcNow) -Kind 'android-test' -Configuration $config -Device $device -Apk $apk -Source $clean
    Assert-BenchmarkTool ($startSnapshotAndroid.Status -eq 'verified' -and $startSnapshotAndroid.Commit -eq $clean.Commit) 'Android provenance helper must use the start-time source snapshot when supplied.'
    $startSnapshotPc = Get-PcBenchmarkProvenance -ProjectRoot (Join-Path $tempRoot 'missing-repo') -Godot $godotStub -StartedAt ([DateTime]::UtcNow) -FinishedAt ([DateTime]::UtcNow) -Kind 'pc-test' -Configuration $config -Device $pcDevice -Source $clean
    Assert-BenchmarkTool ($startSnapshotPc.Status -eq 'verified' -and $startSnapshotPc.Commit -eq $clean.Commit) 'PC provenance helper must use the start-time source snapshot when supplied.'

    # E2: dirty tree, locked file and unavailable git.
    [IO.File]::AppendAllText((Join-Path $repo 'file.txt'), "two`n", [Text.Encoding]::ASCII)
    $tracked = Get-SourceProvenance -ProjectRoot $repo
    Assert-BenchmarkTool ($tracked.Status -eq 'verified' -and $tracked.Dirty -eq $true -and $tracked.DiffHash -match '^[0-9a-f]{12}$' -and $null -eq $tracked.Reason) 'Dirty tracked tree must be verified with a DiffHash.'
    [IO.File]::WriteAllBytes((Join-Path $repo 'binary.bin'), [byte[]](0, 4, 5, 6, 255))
    $binaryA = Get-SourceProvenance -ProjectRoot $repo
    [IO.File]::WriteAllBytes((Join-Path $repo 'binary.bin'), [byte[]](0, 7, 8, 9, 254))
    $binaryB = Get-SourceProvenance -ProjectRoot $repo
    Assert-BenchmarkTool ($binaryA.Status -eq 'verified' -and $binaryA.Dirty -eq $true -and $binaryA.DiffHash -match '^[0-9a-f]{12}$' -and $binaryB.Status -eq 'verified' -and $binaryB.Dirty -eq $true -and $binaryB.DiffHash -match '^[0-9a-f]{12}$' -and $binaryA.DiffHash -ne $binaryB.DiffHash) 'Successive edits of an already-dirty tracked binary file must change DiffHash (git diff --binary).'
    [IO.File]::WriteAllText((Join-Path $repo 'extra.txt'), 'alpha', [Text.Encoding]::ASCII)
    $untrackedA = Get-SourceProvenance -ProjectRoot $repo
    Assert-BenchmarkTool ($untrackedA.Status -eq 'verified' -and $untrackedA.Dirty -eq $true -and $untrackedA.DiffHash -match '^[0-9a-f]{12}$' -and $untrackedA.DiffHash -ne $tracked.DiffHash) 'Untracked file content must be included in DiffHash.'
    [IO.File]::WriteAllText((Join-Path $repo 'extra.txt'), 'beta', [Text.Encoding]::ASCII)
    $untrackedB = Get-SourceProvenance -ProjectRoot $repo
    Assert-BenchmarkTool ($untrackedB.Status -eq 'verified' -and $untrackedB.DiffHash -ne $untrackedA.DiffHash) 'Changing untracked content must change DiffHash.'
    $lockedPath = Join-Path $repo 'locked.txt'
    [IO.File]::WriteAllText($lockedPath, 'locked payload', [Text.Encoding]::ASCII)
    $lockStream = [IO.File]::Open($lockedPath, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try {
        $lockedProvenance = $null
        $lockThrew = $false
        try { $lockedProvenance = Get-SourceProvenance -ProjectRoot $repo } catch { $lockThrew = $true }
        Assert-BenchmarkTool (-not $lockThrew) 'A locked untracked file must not throw out of provenance.'
        Assert-BenchmarkTool ($lockedProvenance.Status -eq 'unverified' -and $lockedProvenance.Reason -match 'locked\.txt' -and $lockedProvenance.Reason -match 'locked|unreadable|cannot be read' -and $null -eq $lockedProvenance.DiffHash -and $lockedProvenance.Dirty -eq $true -and $lockedProvenance.Commit -match '^[0-9a-f]{40}$') "Locked untracked file must yield explicit unverified reason, got: $($lockedProvenance.Status) / $($lockedProvenance.Reason)"
    } finally { $lockStream.Dispose() }
    $unlocked = Get-SourceProvenance -ProjectRoot $repo
    Assert-BenchmarkTool ($unlocked.Status -eq 'verified' -and $unlocked.DiffHash -match '^[0-9a-f]{12}$') 'Unlocking the untracked file must restore verified DiffHash.'
    $notRepo = Join-Path $tempRoot 'not-a-repo'
    New-Item -ItemType Directory -Path $notRepo | Out-Null
    $notRepoProvenance = Get-SourceProvenance -ProjectRoot $notRepo
    Assert-BenchmarkTool ($notRepoProvenance.Status -eq 'unverified' -and $notRepoProvenance.Reason -match 'commit unavailable' -and -not [string]::IsNullOrWhiteSpace($notRepoProvenance.Reason) -and $null -eq $notRepoProvenance.Commit -and $null -eq $notRepoProvenance.Dirty -and $null -eq $notRepoProvenance.DiffHash) 'Non-repository directory must be unverified with reason and null fields.'

    # E2: reader/backwards compatibility.
    $dirEmbedded = Join-Path $tempRoot 'read-embedded'
    New-Item -ItemType Directory -Path $dirEmbedded | Out-Null
    [IO.File]::WriteAllText((Join-Path $dirEmbedded 'results.json'), (([ordered]@{ results = @(); provenance = $good } | ConvertTo-Json -Depth 10)), [Text.UTF8Encoding]::new($false))
    $readEmbedded = Read-StoredProvenance -Path (Join-Path $dirEmbedded 'results.json')
    Assert-BenchmarkTool ($readEmbedded.Status -eq 'verified' -and $readEmbedded.Source -eq 'embedded' -and $readEmbedded.Commit -eq $clean.Commit -and (Get-ProvenanceField $readEmbedded.Apk 'Sha256') -eq $hashA -and $null -eq $readEmbedded.Reason) 'Embedded provenance in an object result must read back verified.'
    $dirArray = Join-Path $tempRoot 'read-array'
    New-Item -ItemType Directory -Path $dirArray | Out-Null
    [IO.File]::WriteAllText((Join-Path $dirArray 'results.json'), (ConvertTo-Json -InputObject @([ordered]@{ mode = 'x'; provenance = $good }) -Depth 10), [Text.UTF8Encoding]::new($false))
    $readArray = Read-StoredProvenance -Path (Join-Path $dirArray 'results.json')
    Assert-BenchmarkTool ($readArray.Status -eq 'verified' -and $readArray.Source -eq 'embedded-array' -and $readArray.Commit -eq $clean.Commit) 'Embedded provenance in an array result must read back verified.'
    $dirSidecar = Join-Path $tempRoot 'read-sidecar'
    New-Item -ItemType Directory -Path $dirSidecar | Out-Null
    [IO.File]::WriteAllText((Join-Path $dirSidecar 'results.json'), (([ordered]@{ metadata = @{ fixture = 'demo' }; results = @() } | ConvertTo-Json -Depth 5)), [Text.UTF8Encoding]::new($false))
    $sidecarPath = Write-BenchmarkProvenanceFile -Directory $dirSidecar -Provenance $good
    Assert-BenchmarkTool ((Test-Path -LiteralPath $sidecarPath) -and (Split-Path -Leaf $sidecarPath) -eq 'provenance.json') 'Sidecar provenance file must be written as provenance.json.'
    $readSidecar = Read-StoredProvenance -Path (Join-Path $dirSidecar 'results.json')
    Assert-BenchmarkTool ($readSidecar.Status -eq 'verified' -and $readSidecar.Source -eq 'sidecar' -and $readSidecar.Commit -eq $clean.Commit) 'Provenance sidecar must be discovered for a result file without embedded provenance.'
    $dirLegacy = Join-Path $tempRoot 'read-legacy'
    New-Item -ItemType Directory -Path $dirLegacy | Out-Null
    [IO.File]::WriteAllText((Join-Path $dirLegacy 'results.json'), (([ordered]@{ metadata = @{ fixture = 'demo' }; results = @() } | ConvertTo-Json -Depth 5)), [Text.UTF8Encoding]::new($false))
    $readLegacy = Read-StoredProvenance -Path (Join-Path $dirLegacy 'results.json')
    Assert-BenchmarkTool ($readLegacy.Status -eq 'unknown' -and $readLegacy.Source -eq 'legacy' -and $readLegacy.Reason -match 'no provenance' -and $null -eq $readLegacy.Commit) 'Old benchmark JSON without provenance must be reported unknown, never verified.'
    $dirLegacyArray = Join-Path $tempRoot 'read-legacy-array'
    New-Item -ItemType Directory -Path $dirLegacyArray | Out-Null
    [IO.File]::WriteAllText((Join-Path $dirLegacyArray 'results.json'), (ConvertTo-Json -InputObject @([ordered]@{ metadata = @{ fixture = 'demo' }; results = @() }) -Depth 5), [Text.UTF8Encoding]::new($false))
    $readLegacyArray = Read-StoredProvenance -Path (Join-Path $dirLegacyArray 'results.json')
    Assert-BenchmarkTool ($readLegacyArray.Status -eq 'unknown' -and $readLegacyArray.Source -eq 'legacy' -and $readLegacyArray.Reason -match 'no provenance' -and $null -eq $readLegacyArray.Commit) 'Old array benchmark JSON without provenance must be reported unknown, never verified.'
    $dirLegacyTests = Join-Path $tempRoot 'read-legacy-tests'
    New-Item -ItemType Directory -Path $dirLegacyTests | Out-Null
    $legacyTests = [ordered]@{ Profile = 'Full'; Jobs = 3; Seconds = 1.0; Checks = 1; FailedSuites = 0; Commit = $clean.Commit; Dirty = $false; DiffHash = $null; StartedAt = $started; GodotVersion = '4.7.2.stable'; Suites = @() }
    [IO.File]::WriteAllText((Join-Path $dirLegacyTests 'results.json'), ($legacyTests | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
    $readLegacyTests = Read-StoredProvenance -Path (Join-Path $dirLegacyTests 'results.json')
    Assert-BenchmarkTool ($readLegacyTests.Status -eq 'unknown' -and $readLegacyTests.Source -eq 'legacy' -and $readLegacyTests.Reason -match 'legacy' -and $null -eq $readLegacyTests.Commit) 'Old tests results.json without ProvenanceStatus must be reported unknown, never verified.'
    $dirNewTests = Join-Path $tempRoot 'read-new-tests'
    New-Item -ItemType Directory -Path $dirNewTests | Out-Null
    $newTests = [ordered]@{ Profile = 'Full'; Jobs = 3; Seconds = 1.0; Checks = 1; FailedSuites = 0; Commit = $clean.Commit; Dirty = $false; DiffHash = $null; ProvenanceStatus = 'verified'; ProvenanceReason = $null; StartedAt = $started; GodotVersion = '4.7.2.stable'; Suites = @() }
    [IO.File]::WriteAllText((Join-Path $dirNewTests 'results.json'), ($newTests | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
    $readNewTests = Read-StoredProvenance -Path (Join-Path $dirNewTests 'results.json')
    Assert-BenchmarkTool ($readNewTests.Status -eq 'verified' -and $readNewTests.Source -eq 'top-level' -and $readNewTests.Commit -eq $clean.Commit -and $null -eq $readNewTests.Reason) 'New tests results.json with ProvenanceStatus must read back verified.'
    $dirTampered = Join-Path $tempRoot 'read-tampered'
    New-Item -ItemType Directory -Path $dirTampered | Out-Null
    $tampered = [ordered]@{ Format = 'vlacky-benchmark-provenance/1'; Status = 'verified'; Reason = $null; Kind = 'x'; Commit = $null; Dirty = $false; DiffHash = $null; StartedAt = $started; FinishedAt = $finished; GodotVersion = '4.7.2.stable'; Configuration = $config; Device = $device; Apk = $apk }
    [IO.File]::WriteAllText((Join-Path $dirTampered 'results.json'), (([ordered]@{ results = @(); provenance = $tampered } | ConvertTo-Json -Depth 10)), [Text.UTF8Encoding]::new($false))
    $readTampered = Read-StoredProvenance -Path (Join-Path $dirTampered 'results.json')
    Assert-BenchmarkTool ($readTampered.Status -eq 'unverified' -and $readTampered.Reason -match 'Commit' -and $readTampered.Source -eq 'embedded') 'A verified marker with missing identity fields must be downgraded to unverified with reason.'
    $dirStoredMissingDigest = Join-Path $tempRoot 'read-stored-missing-digest'
    New-Item -ItemType Directory -Path $dirStoredMissingDigest | Out-Null
    $storedMissingDigest = [ordered]@{ Format = 'vlacky-benchmark-provenance/1'; Status = 'verified'; Reason = $null; Kind = 'x'; Commit = $clean.Commit; Dirty = $false; DiffHash = $null; StartedAt = $started; FinishedAt = $finished; GodotVersion = '4.7.2.stable'; Configuration = $config; Device = $device; Apk = $missingDigestApk }
    [IO.File]::WriteAllText((Join-Path $dirStoredMissingDigest 'results.json'), (([ordered]@{ results = @(); provenance = $storedMissingDigest } | ConvertTo-Json -Depth 10)), [Text.UTF8Encoding]::new($false))
    $readStoredMissingDigest = Read-StoredProvenance -Path (Join-Path $dirStoredMissingDigest 'results.json')
    Assert-BenchmarkTool ($readStoredMissingDigest.Status -eq 'unverified' -and $readStoredMissingDigest.Reason -match 'missing or invalid SHA-256 digest' -and $readStoredMissingDigest.Source -eq 'embedded') 'Stored verified provenance with a missing APK build digest must be downgraded to unverified at readback.'
    $dirStoredWrongDigest = Join-Path $tempRoot 'read-stored-wrong-digest'
    New-Item -ItemType Directory -Path $dirStoredWrongDigest | Out-Null
    $storedWrongDigest = [ordered]@{ Format = 'vlacky-benchmark-provenance/1'; Status = 'verified'; Reason = $null; Kind = 'x'; Commit = $clean.Commit; Dirty = $false; DiffHash = $null; StartedAt = $started; FinishedAt = $finished; GodotVersion = '4.7.2.stable'; Configuration = $config; Device = $device; Apk = $wrongDigestApk }
    [IO.File]::WriteAllText((Join-Path $dirStoredWrongDigest 'results.json'), (([ordered]@{ results = @(); provenance = $storedWrongDigest } | ConvertTo-Json -Depth 10)), [Text.UTF8Encoding]::new($false))
    $readStoredWrongDigest = Read-StoredProvenance -Path (Join-Path $dirStoredWrongDigest 'results.json')
    Assert-BenchmarkTool ($readStoredWrongDigest.Status -eq 'unverified' -and $readStoredWrongDigest.Reason -match 'build record SHA-256 differs from APK SHA-256' -and $readStoredWrongDigest.Source -eq 'embedded') 'Stored verified provenance with a mismatched APK build digest must be downgraded to unverified at readback.'
    $dirNoReason = Join-Path $tempRoot 'read-no-reason'
    New-Item -ItemType Directory -Path $dirNoReason | Out-Null
    $noReason = [ordered]@{ Format = 'vlacky-benchmark-provenance/1'; Status = 'unverified'; Reason = ''; Kind = 'x'; Commit = $clean.Commit; Dirty = $false; DiffHash = $null; StartedAt = $started; FinishedAt = $finished; GodotVersion = '4.7.2.stable'; Configuration = $config; Device = $device; Apk = $apk }
    [IO.File]::WriteAllText((Join-Path $dirNoReason 'results.json'), (([ordered]@{ results = @(); provenance = $noReason } | ConvertTo-Json -Depth 10)), [Text.UTF8Encoding]::new($false))
    $readNoReason = Read-StoredProvenance -Path (Join-Path $dirNoReason 'results.json')
    Assert-BenchmarkTool ($readNoReason.Status -eq 'unverified' -and $readNoReason.Reason -match 'reason' -and -not [string]::IsNullOrWhiteSpace($readNoReason.Reason)) 'An unverified provenance without a reason must still report an explicit reason.'
    $readMissing = Read-StoredProvenance -Path (Join-Path $tempRoot 'does-not-exist.json')
    Assert-BenchmarkTool ($readMissing.Status -eq 'unverified' -and $readMissing.Source -eq 'unreadable' -and $readMissing.Reason -match 'not found') 'Missing result file must return explicit unverified instead of throwing.'
    $dirBroken = Join-Path $tempRoot 'read-broken'
    New-Item -ItemType Directory -Path $dirBroken | Out-Null
    [IO.File]::WriteAllText((Join-Path $dirBroken 'results.json'), '{broken', [Text.Encoding]::ASCII)
    $readBroken = Read-StoredProvenance -Path (Join-Path $dirBroken 'results.json')
    Assert-BenchmarkTool ($readBroken.Status -eq 'unverified' -and $readBroken.Source -eq 'unreadable' -and $readBroken.Reason -match 'could not be read') 'Corrupt result JSON must return explicit unverified instead of throwing.'

    Write-Output "Benchmark tools: $script:checks checks passed."
} catch {
    $failed = $true
    Write-Output ('FAIL: ' + $_.Exception.Message)
} finally {
    Get-ChildItem -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Attributes = 'Normal' } catch { } }
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failed) { exit 1 }
$global:LASTEXITCODE = 0
exit 0
