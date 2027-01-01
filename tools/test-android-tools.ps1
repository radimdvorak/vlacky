# Offline checks for destructive-operation guards and release feed interoperability.
[CmdletBinding()]
param()
. "$PSScriptRoot\android-common.ps1"
$checks = 0
function Assert-Tool($Condition, [string]$Message) {
    $script:checks++
    if (-not $Condition) { throw $Message }
}
Assert-Tool ((Get-ReleaseCode '0.1.0') -eq 1000 -and (Get-ReleaseCode '0.1.1') -eq 1001 -and (Get-ReleaseCode '1.0.0') -eq 1000000) 'Monotonic Android version codes failed.'
foreach ($version in @('1.0', '1.02.3', '0.0.1', '../1.0.0', '1.1000.0')) {
    $rejected = $false
    try { $null = Get-ReleaseCode $version } catch { $rejected = $true }
    Assert-Tool $rejected "Invalid release version accepted: $version"
}
$sample = "# Novinky`r`n`r`n## [Nevydáno]`r`n`r`n## [0.1.1] – 2026-11-08`r`n`r`nShrnutí.`r`n- Bod`r`n`r`n## [0.1.0] – 2026-11-07`r`n`r`nStarší."
Assert-Tool ((Get-ChangelogSection $sample '0.1.1') -eq "Shrnutí.`n- Bod" -and -not (Get-ChangelogSection $sample 'Nevydáno') -and -not (Get-ChangelogSection $sample '0.2.0')) 'Changelog section parsing failed.'
$sampleEn = "# What's new`r`n`r`n## [Unreleased]`r`n`r`n## [0.1.1] – 2026-11-08`r`n`r`nSummary.`r`n- Item`r`n"
Assert-Tool ((Get-ChangelogSection $sampleEn '0.1.1') -eq "Summary.`n- Item" -and -not (Get-ChangelogSection $sampleEn 'Unreleased') -and (Get-ChangelogSection ($sampleEn -replace 'Unreleased\]', "Unreleased]`r`n- Rest") 'Unreleased') -eq '- Rest') 'English changelog section parsing failed.'
# Both changelogs hold the same versions with the same dates; tools/test_vlacky_android.py checks more.
$headings = @{}
foreach ($name in @('CHANGELOG.md', 'CHANGELOG.en.md')) {
    $projectChangelog = [IO.File]::ReadAllText((Join-Path (Split-Path -Parent $PSScriptRoot) $name))
    $headings[$name] = @([regex]::Matches($projectChangelog, '(?m)^## \[\d+\.\d+\.\d+\][^\r\n]*') | ForEach-Object { $_.Value.TrimEnd() }) -join "`n"
    foreach ($released in ([regex]::Matches($projectChangelog, '(?m)^## \[(\d+\.\d+\.\d+)\]') | ForEach-Object { $_.Groups[1].Value })) {
        $section = Get-ChangelogSection $projectChangelog $released
        $summary = ($section -split "`n")[0]
        Assert-Tool ($section.Length -le 2000 -and $summary.Length -gt 0 -and $summary.Length -le 140) "$name $released needs a summary up to 140 characters and at most 2000 characters."
    }
}
Assert-Tool ($headings['CHANGELOG.md'] -and $headings['CHANGELOG.md'] -ceq $headings['CHANGELOG.en.md']) 'CHANGELOG.md and CHANGELOG.en.md must have the same versions and dates in the same order.'
$parseErrors = @()
foreach ($file in (Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.ps1')) {
    $tokens = $null
    $errorsInFile = $null
    [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errorsInFile) | Out-Null
    $parseErrors += $errorsInFile
}
Assert-Tool ($parseErrors.Count -eq 0) 'Build and release PowerShell scripts must parse.'
foreach ($conflict in @('CrashProbe', 'View3DProbe', 'Install')) {
    $rejected = $false
    $arguments = @{ ShadowProbe = $true; $conflict = $true }
    try { & "$PSScriptRoot\android.ps1" @arguments } catch { $rejected = $_.Exception.Message -like 'ShadowProbe je samostatné APK*' }
    Assert-Tool $rejected "ShadowProbe must reject $conflict before building or installing."
}
$artifactDirectory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-feed-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $artifactDirectory | Out-Null
$artifactPath = Join-Path $artifactDirectory 'Vlacky-0.5.0-windows-x64.msi'
try {
    [IO.File]::WriteAllText($artifactPath, 'MSI fixture', [Text.Encoding]::ASCII)
    $artifact = Get-WindowsUpdateArtifact $artifactPath '0.5.0' 'radimdvorak/vlacky-releases'
    $roundtrip = ($artifact | ConvertTo-Json | ConvertFrom-Json)
    Assert-Tool ($roundtrip.url -eq 'https://github.com/radimdvorak/vlacky-releases/releases/download/v0.5.0/Vlacky-0.5.0-windows-x64.msi' -and $roundtrip.size -eq 11 -and $roundtrip.sha256 -eq (Get-FileHash -LiteralPath $artifactPath -Algorithm SHA256).Hash.ToLowerInvariant()) 'Signed Windows metadata must identify the exact MSI, size and SHA-256.'
    $rejected = $false
    try { $null = Get-WindowsUpdateArtifact $artifactPath '0.6.0' 'radimdvorak/vlacky-releases' } catch { $rejected = $true }
    Assert-Tool $rejected 'Windows metadata must reject the wrong artifact version.'
} finally {
    if (Test-Path -LiteralPath $artifactPath) { Remove-Item -LiteralPath $artifactPath }
    Remove-Item -LiteralPath $artifactDirectory
}
$adbStub = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-adb-' + [guid]::NewGuid().ToString('N') + '.cmd')
try {
    [IO.File]::WriteAllText($adbStub, "@echo off`r`necho * daemon started successfully 1>&2`r`necho List of devices attached`r`necho TEST_SERIAL`tdevice`r`nexit /b 0`r`n", [Text.Encoding]::ASCII)
    $selected = @(Get-AdbTarget $adbStub '')
    Assert-Tool ($selected.Count -eq 2 -and $selected[0] -eq '-s' -and $selected[1] -eq 'TEST_SERIAL') 'Normal ADB daemon startup on stderr must not block device detection.'
} finally { if (Test-Path -LiteralPath $adbStub) { Remove-Item -LiteralPath $adbStub } }

# A device that stays offline: every read fails with exit 7, a USB reconnect answers, a wireless
# connect fails. The stub logs each call so the reconnect command itself is checked.
$adbStub = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-adb-' + [guid]::NewGuid().ToString('N') + '.cmd')
$adbLog = "$adbStub.log"
try {
    [IO.File]::WriteAllText($adbStub, "@echo off`r`n>>`"$adbLog`" echo %*`r`nif `"%1`"==`"connect`" goto connect`r`nif `"%3`"==`"reconnect`" goto reconnect`r`necho error: device offline 1>&2`r`nexit /b 7`r`n:connect`r`necho failed to connect: connect diagnostic`r`nexit /b 1`r`n:reconnect`r`necho reconnect diagnostic`r`nexit /b 0`r`n", [Text.Encoding]::ASCII)
    $usb = Invoke-AdbRetry $adbStub @('-s', 'TEST_SERIAL') @('shell', 'pidof', 'cz.vlacky.hra.benchmark') -DelayMilliseconds 0
    $calls = @(Get-Content -LiteralPath $adbLog | ForEach-Object { $_.Trim() })
    Assert-Tool ($usb.Code -eq 7 -and $usb.Attempts -eq 3 -and $calls.Count -eq 5 -and @($calls | Where-Object { $_ -eq '-s TEST_SERIAL reconnect' }).Count -eq 2 -and -not ($calls -match '^reconnect ')) 'A USB device must be reconnected with adb -s <serial> reconnect, keeping the read''s own exit code.'
    $message = Format-AdbFailure @('shell', 'pidof', 'cz.vlacky.hra.benchmark') $usb
    Assert-Tool ($message -match '^ADB failed \(7\) after 3 attempt' -and $message -match 'device offline' -and $message -match 'last reconnect: adb -s TEST_SERIAL reconnect \(exit 0\): reconnect diagnostic') 'An exhausted retry must report the exit code and the last reconnect attempt.'
    Remove-Item -LiteralPath $adbLog
    $wireless = Invoke-AdbRetry $adbStub @('-s', '10.0.0.5:5555') @('shell', 'pidof', 'cz.vlacky.hra.benchmark') -DelayMilliseconds 0
    $calls = @(Get-Content -LiteralPath $adbLog | ForEach-Object { $_.Trim() })
    Assert-Tool ($wireless.Code -eq 7 -and @($calls | Where-Object { $_ -eq 'connect 10.0.0.5:5555' }).Count -eq 2 -and -not ($calls -match 'reconnect') -and $wireless.Reconnect -match 'connect 10\.0\.0\.5:5555 \(exit 1\): failed to connect: connect diagnostic') 'A wireless device must be connected again by its address, with the failed connect in the diagnostics.'
    [IO.File]::WriteAllText($adbStub, "@echo off`r`n>>`"$adbLog`" echo %*`r`necho error: closed 1>&2`r`nexit /b 5`r`n", [Text.Encoding]::ASCII)
    Remove-Item -LiteralPath $adbLog
    $plain = Invoke-AdbRetry $adbStub @('-s', 'TEST_SERIAL') @('shell', 'true') -DelayMilliseconds 0
    Assert-Tool ($plain.Code -eq 5 -and $plain.Attempts -eq 1 -and -not $plain.Reconnect -and @(Get-Content -LiteralPath $adbLog).Count -eq 1 -and (Format-AdbFailure @('shell', 'true') $plain) -notmatch 'last reconnect') 'An ADB error without a lost device must fail at once without a reconnect.'
} finally { foreach ($file in @($adbStub, $adbLog)) { if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file } } }

$timed = @(Invoke-TimedStep 'timing result' { [pscustomobject]@{ Value = 42 } } 6>&1)
$values = @($timed | Where-Object { $_ -isnot [Management.Automation.InformationRecord] })
$messages = ($timed | Where-Object { $_ -is [Management.Automation.InformationRecord] } | ForEach-Object { $_.MessageData.ToString() }) -join "`n"
Assert-Tool ($values.Count -eq 1 -and $values[0].Value -eq 42) 'Timing must preserve captured results without adding log strings.'
Assert-Tool ($messages -match '\[\d{4}-\d{2}-\d{2}T.*\] START timing result' -and $messages -match 'DONE timing result \| elapsed=') 'Successful steps must log a timestamp and duration.'
$failed = @(& {
    try { Invoke-TimedStep 'timing failure' { throw 'TIMING_TEST_ERROR' } }
    catch { Write-Output $_.Exception.Message }
} 6>&1)
$failureMessages = ($failed | ForEach-Object { $_.ToString() }) -join "`n"
Assert-Tool ($failureMessages -match 'TIMING_TEST_ERROR' -and $failureMessages -match 'FAILED timing failure \| elapsed=') 'Timing must preserve exceptions and report failed step durations.'

$nativeStub = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-timing-' + [guid]::NewGuid().ToString('N') + '.cmd')
try {
    [IO.File]::WriteAllText($nativeStub, "@echo off`r`necho native-output`r`nexit /b 0`r`n", [Text.Encoding]::ASCII)
    $records = @(Invoke-Checked $nativeStub @('DO_NOT_LOG_TEST_ARG') -Step 'native timing' 6>&1)
    $values = @($records | Where-Object { $_ -isnot [Management.Automation.InformationRecord] })
    $messages = ($records | ForEach-Object { $_.ToString() }) -join "`n"
    Assert-Tool ($values.Count -eq 1 -and $values[0] -eq 'native-output' -and $messages -match 'DONE native timing' -and $messages -notmatch 'DO_NOT_LOG_TEST_ARG') 'Native command timing must preserve stdout and hide arguments.'
    [IO.File]::WriteAllText($nativeStub, "@echo off`r`nexit /b 7`r`n", [Text.Encoding]::ASCII)
    $records = @(& {
        try { Invoke-Checked $nativeStub @() -Step 'native failure' }
        catch { Write-Output ('caught native failure: ' + $_.Exception.Message) }
    } 6>&1)
    $messages = ($records | ForEach-Object { $_.ToString() }) -join "`n"
    Assert-Tool ($messages -match 'FAILED native failure \| attempt=1/1 exit=7 elapsed=' -and $messages -match 'caught native failure:') 'Native failures must retain the nonzero exit code and failed timing event.'
} finally { if (Test-Path -LiteralPath $nativeStub) { Remove-Item -LiteralPath $nativeStub } }

# Simulate a timeout without starting an engine or waiting twenty minutes.
& {
    $mock = @{ Starts = 0; Stops = 0; Limits = [Collections.Generic.List[int]]::new(); Paths = [Collections.Generic.List[string]]::new() }
    function Start-Process($FilePath, $ArgumentList, [switch]$NoNewWindow, [switch]$PassThru) {
        $mock.Starts++
        $mock.Paths.Add($FilePath)
        $process = [pscustomobject]@{ Id = 4242; Handle = 0; ExitCode = 0; First = ($mock.Starts -eq 1); State = $mock }
        $process | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value {
            param($Limit)
            $this.State.Limits.Add($Limit)
            return -not $this.First
        }
        return $process
    }
    function Stop-Process($Id, [switch]$Force) { $mock.Stops++ }
    $records = @(Invoke-Checked 'GodotTimingFixture.exe' @('DO_NOT_LOG_TEST_ARG') -Step 'timing retry' 6>&1 3>&1)
    $messages = ($records | ForEach-Object { $_.ToString() }) -join "`n"
    Assert-Tool ($mock.Starts -eq 2 -and $mock.Stops -eq 0 -and $mock.Limits.Count -eq 2 -and $mock.Limits[0] -eq 1200000 -and $mock.Limits[1] -eq 1200000) 'Timing must preserve engine timeout and retry behavior through the tracked tree cleanup, not a root-only Stop-Process.'
    Assert-Tool ($messages -match 'TIMEOUT timing retry \| attempt=1/2 pid=4242 elapsed=' -and $messages -match 'RETRY timing retry \| next_attempt=2/2' -and $messages -match 'DONE timing retry \| attempt=2/2 pid=4242 exit=0 elapsed=') 'Retry logs must identify each attempt, PID, duration and final result.'
    Assert-Tool ($messages -notmatch 'DO_NOT_LOG_TEST_ARG') 'Timing logs must not expose command arguments.'
    $engineDirectory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-engine-test-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $engineDirectory | Out-Null
    $launcher = Join-Path $engineDirectory 'GodotFixture_console.exe'
    $engine = Join-Path $engineDirectory 'GodotFixture.exe'
    try {
        [IO.File]::WriteAllText($launcher, '')
        [IO.File]::WriteAllText($engine, '')
        $null = Invoke-Checked $launcher @('--headless','--import','--quit') -Step 'direct engine' 6>&1
        Assert-Tool ($mock.Paths[-1] -eq $engine) 'Godot imports must monitor the engine instead of a lingering console launcher.'
        Remove-Item -LiteralPath $engine
        $null = Invoke-Checked $launcher @('--headless','--import','--quit') -Step 'launcher fallback' 6>&1
        Assert-Tool ($mock.Paths[-1] -eq $launcher) 'A console-only engine distribution must retain its launcher fallback.'
    } finally {
        foreach ($file in @($engine,$launcher)) { if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file } }
        Remove-Item -LiteralPath $engineDirectory
    }
}
# A native crash is repeated once; a second crash and an ordinary error still fail.
& {
    $mock = @{ Starts = 0; Codes = @() }
    function Start-Process($FilePath, $ArgumentList, [switch]$NoNewWindow, [switch]$PassThru) {
        $process = [pscustomobject]@{ Id = 4243; Handle = 0; ExitCode = $mock.Codes[$mock.Starts] }
        $mock.Starts++
        $process | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value { param($Limit) return $true }
        return $process
    }
    foreach ($case in @(
        @{ Codes = @(-1073741819, 0); Starts = 2; Fails = $false },
        @{ Codes = @(-1073740940, -1073740940); Starts = 2; Fails = $true },
        @{ Codes = @(1, 0); Starts = 1; Fails = $true },
        @{ Codes = @(-1, 0); Starts = 1; Fails = $true })) {
        $mock.Starts = 0
        $mock.Codes = $case.Codes
        $records = @(& { try { Invoke-Checked 'GodotCrashFixture.exe' @() -Step 'crash retry' } catch { Write-Output 'CAUGHT' } } 6>&1 3>&1)
        $messages = ($records | ForEach-Object { $_.ToString() }) -join "`n"
        Assert-Tool ($mock.Starts -eq $case.Starts -and ($messages -match 'CAUGHT') -eq $case.Fails) ("Engine exit codes {0} must be repeated only after a native crash." -f ($case.Codes -join ', '))
        if ($case.Starts -eq 2) { Assert-Tool ($messages -match 'CRASHED crash retry \| attempt=1/2' -and $messages -match 'RETRY crash retry') 'A crash must be logged before it is repeated.' }
    }
    $log = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-crash-log-' + [guid]::NewGuid().ToString('N') + '.log')
    try {
        foreach ($case in @(@{ Text = 'ERROR: Failed to read the root certificate store.'; Starts = 2 }, @{ Text = 'SCRIPT ERROR: Parse Error'; Starts = 1 })) {
            [IO.File]::WriteAllText($log, $case.Text)
            $mock.Starts = 0
            $mock.Codes = @(-1073741819, 0)
            $null = & { try { Invoke-Checked 'GodotCrashFixture.exe' @('--import', '--log-file', $log) -Step 'crash log' } catch { } } 6>&1 3>&1
            Assert-Tool ($mock.Starts -eq $case.Starts) 'A crashed step that logged a build error must not be repeated.'
        }
    } finally { if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log } }
}
$cleanupStage = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-export-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $cleanupStage | Out-Null
$lockedPath = Join-Path $cleanupStage 'locked-fixture.dat'
$lockedFile = [IO.File]::Open($lockedPath, [IO.FileMode]::Create, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
try {
    $cleanupRecords = @(Remove-AndroidExportStage $cleanupStage 3>&1)
    $cleanupResults = @($cleanupRecords | Where-Object { $_ -is [bool] })
    Assert-Tool ($cleanupResults.Count -eq 1 -and -not $cleanupResults[0] -and (Test-Path -LiteralPath $lockedPath)) 'A locked export must remain available without failing a completed APK build.'
    Assert-Tool (@($cleanupRecords | Where-Object { $_ -is [Management.Automation.WarningRecord] }).Count -ge 1) 'Locked export cleanup must report why the temporary directory remains.'
} finally {
    $lockedFile.Dispose()
    $cleaned = Remove-AndroidExportStage $cleanupStage
}
Assert-Tool ($cleaned -and -not (Test-Path -LiteralPath $cleanupStage)) 'Unlocked export cleanup must remove only the validated temporary stage.'
Assert-Tool (Remove-AndroidExportStage $cleanupStage) 'Repeated cleanup of a removed export must be harmless.'
$unsafeCleanup = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-unrelated-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $unsafeCleanup | Out-Null
try {
    $rejected = $false
    try { $null = Remove-AndroidExportStage $unsafeCleanup } catch { $rejected = $true }
    Assert-Tool ($rejected -and (Test-Path -LiteralPath $unsafeCleanup)) 'Cleanup must reject unrelated temporary directories before deleting anything.'
} finally { Remove-Item -LiteralPath $unsafeCleanup }
Assert-Tool ((Get-GodotConsolePreference 'C:\explicit\godot.exe' 'C:\proc\godot.exe' 'C:\user\godot.exe') -eq 'C:\explicit\godot.exe') 'Explicit -Godot must win over environment variables.'
Assert-Tool ((Get-GodotConsolePreference '' 'C:\proc\godot.exe' 'C:\user\godot.exe') -eq 'C:\proc\godot.exe') 'Process GODOT_CONSOLE must win over User GODOT_CONSOLE.'
Assert-Tool ((Get-GodotConsolePreference '' '' 'C:\user\godot.exe') -eq 'C:\user\godot.exe') 'User GODOT_CONSOLE must apply in non-login shells.'
Assert-Tool ((Get-GodotConsolePreference '' '' '') -eq '') 'Missing GODOT_CONSOLE must fall through to saved machine config.'
Write-Output "Android tools: $checks checks passed."
# The intentional failing fixture must not become this test script's exit code.
$global:LASTEXITCODE = 0
