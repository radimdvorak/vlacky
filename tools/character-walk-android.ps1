[CmdletBinding()]
param(
    [string]$Device,
    [string]$Godot = $env:GODOT_CONSOLE, [string]$Jdk, [string]$Sdk,
    # Reuse an already built walk-probe APK for repeat measurements.
    [string]$Apk,
    [switch]$KeepInstalled,
    # Walk variant baked into the probe build: 'shader' (VI-A, never on
    # PowerVR) or 'rigid' (VI-A2 static-vs-rigid A/B, safe there).
    [ValidateSet('shader','rigid','a7','a7r','a7s','a7x','a7l','joint','jointr','scale','closeup','a7wish','a7wish_live','a7res','a7res80','a7sync','a7final')][string]$WalkMode = 'shader',
    [ValidateSet('0','8','16','32')][string]$WalkLimit = '32',
    [ValidateRange(60, 1200)][int]$TimeoutSeconds = 600
)
# Character Art VI-A walk benchmark on Android: 90 walking figures, A/B/B/A
# over the walk switch, churn + orbit + close-up segments. Requires an
# explicit device and -KeepInstalled (the benchmark package stays installed
# and is only updated in place); run only when the lead supplies -Device.
if (-not $Device) { throw 'Chůzový benchmark vyžaduje -Device <id zařízení>.' }
if (-not $KeepInstalled) { throw 'Chůzový benchmark vyžaduje -KeepInstalled.' }
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\android-common.ps1"
$projectRoot = Split-Path -Parent $PSScriptRoot
Assert-ProjectNotBusy $projectRoot
$runStartedAt = [DateTime]::UtcNow
$sourceProvenance = Get-SourceProvenance -ProjectRoot $projectRoot
$tools = Resolve-AndroidTools $Godot $Jdk $Sdk
$target = @(Get-AdbTarget $tools.Adb $Device)
$deviceParameters = Get-AndroidDeviceParameters -Adb $tools.Adb -Target $target
function Read-WalkAdb([string[]]$AdbArguments, [switch]$Optional) {
    $previousPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $captured = @(& $tools.Adb @target @AdbArguments 2>&1)
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previousPreference }
    if ($code -ne 0 -and -not $Optional) { throw "ADB měření chůze selhalo: $($captured -join ' ')" }
    return @($captured | ForEach-Object { "$_" })
}
function Join-WalkBench([string[]]$Lines) {
    $logical = @()
    foreach ($line in $Lines) {
        if ($line -match 'WALKBENCH \{') { $logical += ($line -replace '^.*?WALKBENCH ', '') }
        elseif ($line -match 'WALKBENCH~' -and $logical.Count -gt 0) { $logical[$logical.Count - 1] = $logical[$logical.Count - 1] + ($line -replace '^.*?WALKBENCH~', '') }
    }
    return $logical
}
$directory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-walk-probe-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $directory | Out-Null
Write-Output "Měření chůze a sestavení: $directory"
if (-not $Apk) {
    $Apk = Join-Path $directory 'walk.apk'
    & "$PSScriptRoot\android.ps1" -Release -WalkProbe -WalkMode $WalkMode -WalkLimit $WalkLimit -Godot $tools.Godot -Jdk $tools.Jdk -Sdk $tools.Sdk -Output $Apk *> (Join-Path $directory 'build.log')
}
$package = 'cz.vlacky.hra.benchmark'
$badging = @(& (Join-Path $tools.BuildTools 'aapt.exe') dump badging $Apk)
$badgingInfo = ConvertFrom-AaptBadging ($badging -join "`n")
if ($LASTEXITCODE -or $null -eq $badgingInfo -or $badgingInfo.Package -ne $package) { throw 'Měření chůze přijímá pouze oddělené benchmark APK.' }
$apkIdentity = New-ApkIdentity -Apk $Apk -Badging $badgingInfo
$benchmarkConfig = [ordered]@{
    Script = 'tools/character-walk-android.ps1'
    WalkMode = $WalkMode
    WalkLimit = $WalkLimit
    ApkProvided = $PSBoundParameters.ContainsKey('Apk')
    TimeoutSeconds = $TimeoutSeconds
}
function Get-WalkProvenance($Segments) {
    $startEntry = @($Segments | Where-Object { $null -ne $_.PSObject.Properties['start'] -and $_.start -eq $true }) | Select-Object -First 1
    if ($null -ne $startEntry) {
        if ($null -ne $startEntry.PSObject.Properties['adapter'] -and $startEntry.adapter) { $deviceParameters['Gpu'] = [string]$startEntry.adapter }
        if ($null -ne $startEntry.PSObject.Properties['os'] -and $startEntry.os) { $deviceParameters['GodotOs'] = [string]$startEntry.os }
    }
    $effectiveSource = Get-SourceProvenanceAfterRun -Start $sourceProvenance -ProjectRoot $projectRoot
    return (Get-AndroidBenchmarkProvenance -ProjectRoot $projectRoot -Godot $tools.Godot -StartedAt $runStartedAt -FinishedAt ([DateTime]::UtcNow) -Kind 'android-walk' -Configuration $benchmarkConfig -Device $deviceParameters -Apk $apkIdentity -Source $effectiveSource)
}
$adbLock = Enter-AdbDeviceLock -Serial $target[1]
try {
Invoke-Checked $tools.Adb ($target + @('install', '--no-incremental', '-r', $Apk))
Invoke-Checked $tools.Adb ($target + @('shell', 'am', 'force-stop', $package))
# A close-up left by an earlier run must not pass for this one.
Read-WalkAdb @('shell', 'rm', '-f', '/sdcard/Download/vlacky-joint-closeup-animal.png') -Optional | Out-Null
Invoke-Checked $tools.Adb ($target + @('shell', 'am', 'start', '-n', "$package/com.godot.game.GodotAppLauncher"))
$appProcessId = ''
for ($attempt = 0; $attempt -lt 20; $attempt++) {
    $appProcessId = ((Read-WalkAdb @('shell', 'pidof', $package) -Optional | Where-Object { $_ -match '^\d+$' }) -join '').Trim()
    if ($appProcessId -match '^\d+$') { break }
    Start-Sleep -Milliseconds 250
}
if ($appProcessId -notmatch '^\d+$') { throw "Měřicí aplikace neběží. Logy: $directory" }
# Crash detection: clear the crash buffer so anything appearing there from
# now on belongs to this run, then fail fast on a native crash (VLACKY-5
# shader-compiler SIGSEGV killed the app mid-run twice while this wrapper
# waited out its whole timeout) instead of polling a dead process.
Read-WalkAdb @('logcat', '-b', 'crash', '-c') -Optional | Out-Null
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$seen = 0
$windowShots = @{}
$measuredSaved = $false
$closeupShot = $false
try {
    do {
        $log = @(Read-WalkAdb @('logcat', '-d', "--pid=$appProcessId", '-v', 'brief', '-s', 'godot:I'))
        $log | Set-Content -LiteralPath (Join-Path $directory 'godot.log') -Encoding UTF8
        $benchJson = @(Join-WalkBench $log)
        if ($benchJson.Count -gt $seen) { $benchJson | Select-Object -Skip $seen | ForEach-Object { "WALKBENCH $_" } | Write-Output; $seen = $benchJson.Count }
        # End of the measured segments (rigid mode continues into the
        # unmeasured visual segment): persist results now, so a later
        # visual-segment failure or timeout cannot lose the numbers.
        if (-not $measuredSaved -and ($log -match 'WALKPROBE_MEASURED')) {
            $measuredResults = @($benchJson | ForEach-Object { $_ | ConvertFrom-Json })
            if ($measuredResults.Count -gt 0) {
                $provenance = Get-WalkProvenance $measuredResults
                $null = Add-ProvenanceToEntries $measuredResults $provenance
                $measuredResults | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $directory 'results.json') -Encoding UTF8
                Write-Output "Průběžné výsledky po konci měření: $directory (segmentů $($measuredResults.Count))"
                $measuredSaved = $true
            }
        }
        # VII-C WINDOW holds (a7res): the probe holds an identical static
        # pose ~5 s after its WINDOW marker. While it holds, verify the
        # benchmark package owns the focus (mCurrentFocus) and capture
        # the window byte-for-byte (no rescale, no sharpening); a focus
        # mismatch only skips the shot (the lead takes the ADB frame).
        if ($WalkMode -in 'a7res','a7res80') {
            foreach ($line in $log) {
                if ($line -match 'WINDOW (\{.*\})') {
                    $mark = $Matches[1] | ConvertFrom-Json
                    $shotName = "window-$($mark.label -replace 'a7res-', '').png"
                    if (-not $windowShots.ContainsKey($shotName)) {
                        $windowShots[$shotName] = $true
                        $focus = (Read-WalkAdb @('shell', 'dumpsys', 'window') -Optional) -join "`n"
                        if ($focus -match "mCurrentFocus=.*$([regex]::Escape($package))") {
                            $remoteShot = "/data/local/tmp/vlacky-$shotName"
                            Read-WalkAdb @('shell', 'screencap', '-p', $remoteShot) -Optional | Out-Null
                            Read-WalkAdb @('pull', $remoteShot, (Join-Path $directory $shotName)) -Optional | Out-Null
                            Read-WalkAdb @('shell', 'rm', $remoteShot) -Optional | Out-Null
                            if (Test-Path -LiteralPath (Join-Path $directory $shotName)) {
                                Write-Output "WINDOW snímek (popředí ověřeno, bez rescale/ostření): $(Join-Path $directory $shotName)"
                            } else {
                                Write-Output "WINDOW snímek $shotName se nepodařilo stáhnout (výsledky měření nejsou ovlivněny)."
                            }
                        } else {
                            Write-Output "WINDOW značka $shotName, ale benchmark není v popředí (mCurrentFocus neodpovídá); snímek přeskočen."
                        }
                    }
                }
            }
        }
        # Screencap fallback for the close-up, taken the moment the probe
        # reports its saved proof frame (the probe then holds the shot a
        # few seconds). Used only when run-as cannot read user:// (the
        # release benchmark package is not debuggable).
        if (-not $closeupShot -and ($log -match 'WALKPROBE_CLOSEUP_SAVED')) {
            $remoteShot = '/data/local/tmp/vlacky-walk-closeup.png'
            Read-WalkAdb @('shell', 'screencap', '-p', $remoteShot) -Optional | Out-Null
            Read-WalkAdb @('pull', $remoteShot, (Join-Path $directory 'closeup-screencap.png')) -Optional | Out-Null
            Read-WalkAdb @('shell', 'rm', $remoteShot) -Optional | Out-Null
            $closeupShot = $true
        }
        if ($log -match 'SCRIPT ERROR:') { throw "Měření chůze ohlásilo chybu skriptu. Logy: $directory" }
        if ($log -match 'WALKPROBE_DONE') { break }
        $crashLog = @(Read-WalkAdb @('logcat', '-d', '-b', 'crash', '-v', 'brief') -Optional)
        $crashLog | Set-Content -LiteralPath (Join-Path $directory 'crash.log') -Encoding UTF8
        if (($crashLog -join "`n") -match 'Fatal signal|SIGSEGV|FATAL EXCEPTION') { throw "Měřicí aplikace spadla (nativní pád, viz crash.log). Logy: $directory" }
        $aliveId = ((Read-WalkAdb @('shell', 'pidof', $package) -Optional | Where-Object { $_ -match '^\d+$' }) -join '').Trim()
        if ($aliveId -notmatch '^\d+$') { throw "Měřicí aplikace zmizela před dokončením (pád?). Logy: $directory" }
        if ((Get-Date) -ge $deadline) { throw "Měření chůze překročilo časový limit. Logy: $directory" }
        Start-Sleep -Seconds 2
    } while ($true)
    # Parse and save the measurement BEFORE any close-up pull: a failing
    # run-as (release APKs are not debuggable) must never lose results.
    $results = @(Join-WalkBench $log | ForEach-Object { $_ | ConvertFrom-Json })
    if ($results.Count -eq 0) { throw "Měření chůze nevrátilo žádné segmenty. Logy: $directory" }
    $allocErrors = @($log | Where-Object { $_ -match 'Too many instances|instance uniform|global_shader_parameters_instance_allocate' }).Count
    $results | ForEach-Object { $_ | Add-Member -NotePropertyName uniform_alloc_errors -NotePropertyValue $allocErrors -Force }
    $provenance = Get-WalkProvenance $results
    $null = Add-ProvenanceToEntries $results $provenance
    $results | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $directory 'results.json') -Encoding UTF8
    Write-Output "Provenance: $($provenance.Status)$(if ($provenance.Reason) { ' (' + $provenance.Reason + ')' } else { '' })"
    Write-Output "Výsledky a logy: $directory (segmentů $($results.Count), chyb alokace instance uniformů: $allocErrors)"
    $results | Format-Table label, mode, walk_on, render_factor, viewport_w, viewport_h, ms_p50, ms_p95, ms_p99, ms_p95_steady, over33_steady_pct, over40_steady_pct, over50_steady_pct, video_kb, view_sync_ms_p50, model_lod_update_ms_p50, main_update_ms_p50, slots_max, physical_shader_instances, ledger_entries, holders_per_sec, restores_per_sec, destroyed_per_sec, travelled_m, travelled_vehicles_m, walkers_rendered, walkers_rendered_min, walkers_rendered_max, walkers_animated_min, walkers_animated_max, declared_figures, expected_animated, scale_valid -AutoSize | Out-String | Write-Output
    # A run with instance-uniform allocation errors, or with no figure
    # animated in an enabled segment, proves nothing — fail loudly instead
    # of reporting the numbers as a successful measurement.
    if ($allocErrors -gt 0) { throw "Měření chůze hlásí $allocErrors chyb alokace instance uniformů. Logy: $directory" }
    $deadSegments = @($results | Where-Object { $null -ne $_.PSObject.Properties['walk_on'] -and $_.walk_on -eq $true -and ($_.slots_max -eq 0 -or $_.walkers_animated_max -eq 0) })
    # On a PowerVR-workaround device without a verified walk shader variant
    # the animation is deliberately blocked (VLACKY-5 fallback): enabled
    # segments then legitimately animate nobody and must compare equal to
    # the disabled ones instead of failing as a dead run.
    $startInfo = $results | Where-Object { $_.start -eq $true } | Select-Object -First 1
    # The variant is baked into the APK at build time: a reused -Apk built
    # for the other variant would silently measure the wrong thing.
    if ($WalkMode -eq 'rigid' -and ($startInfo -eq $null -or $startInfo.walk_mode -ne 'rigid')) { throw "Dodané APK neběží v rigid režimu (walk_mode=$($startInfo.walk_mode)); přebuilděte bez -Apk." }
    if ($WalkMode -in 'a7res','a7res80','a7sync','a7final' -and ($null -eq $startInfo -or $startInfo.walk_mode -ne $WalkMode)) { throw "Dodané APK neběží v režimu $WalkMode (walk_mode=$($startInfo.walk_mode)); přebuilděte bez -Apk." }
    $walkFallback = $startInfo -ne $null -and $startInfo.walk_powervr_blocked -eq $true
    if ($walkFallback) { Write-Output "Chůze na tomto zařízení zablokována fallbackem (PowerVR, VLACKY-5): zapnuté segmenty běží staticky." }
    if ($deadSegments.Count -gt 0 -and -not $walkFallback) { throw "Zapnuté segmenty bez jediné animované postavičky: $($deadSegments.label -join ', '). Logy: $directory" }
    # Joint scene gates (VI integration): the crowd must stay in frame for
    # the whole segment (the close-up segment frames one animal by design
    # and is excluded), and every shared-limit step must settle inside
    # physical <= holders <= limit. Results are already saved above.
    if ($WalkMode -eq 'joint' -or $WalkMode -eq 'jointr') {
        $frameBad = @($results | Where-Object { $null -ne $_.PSObject.Properties['label'] -and $_.label -ne 'joint-closeup-animal' -and ($_.label -like 'joint*') -and $null -ne $_.PSObject.Properties['walkers_rendered_min'] -and $_.walkers_rendered_min -lt 30 })
        if ($frameBad.Count -gt 0) { throw "Joint segmenty s davem mimo záběr (walkers_rendered_min < 30 z 36): $($frameBad.label -join ', '). Logy: $directory" }
        $limitBad = @($results | Where-Object { $null -ne $_.PSObject.Properties['limit_invariant_ok'] -and $_.limit_invariant_ok -eq $false })
        if ($limitBad.Count -gt 0) { throw "Porušení invariantu physical <= holders <= limit v segmentu limitů: $($limitBad.label -join ', '). Logy: $directory" }
    }
    # Scale-mode validity (A7 scaling): every declared figure must be
    # rendered in frame for the whole segment and the animated count
    # must be pinned at the expected value; anything else is not a
    # measurement of the declared crowd. Results are already saved.
    if ($WalkMode -eq 'scale') {
        $scaleBad = @($results | Where-Object { $null -ne $_.PSObject.Properties['label'] -and ($_.label -like 'scale-*') -and $null -ne $_.PSObject.Properties['scale_valid'] -and $_.scale_valid -eq $false })
        if ($scaleBad.Count -gt 0) { throw "Neplatné scaling segmenty (v záběru/animováno neodpovídá deklaraci): $($scaleBad.label -join ', '). Logy: $directory" }
    }
    # Close-up last: the probe saved the verified-stride frame directly
    # into user:// (files/walk-closeup.png); pull it out via run-as. The
    # measurement above is already saved, so a missing or empty file
    # (release APKs are not debuggable, so run-as refuses) fails only
    # the screenshot, never the results — a delayed outside screenshot
    # would not prove the deformed shot at all.
    # Only pull the close-up this run actually saved: the probe prints
    # WALKPROBE_CLOSEUP_SAVED with its PID, and a stale PNG from an older
    # run in user:// must never stand in for this run's verified stride.
    # Use the PID captured at app start: the probe calls quit() right
    # after WALKPROBE_DONE, so re-detecting the PID here would often
    # find nothing and reject a close-up this run actually saved.
    # Modes a7l/a7r/a7s/a7x have no close-up segment by design; only the
    # plain shader/rigid runs and the a7 joint mode save a proof frame.
    $needCloseup = @('shader', 'rigid', 'a7') -contains $WalkMode
    $needAnimalCloseup = @('joint', 'jointr') -contains $WalkMode
    if (-not $needCloseup -and -not $needAnimalCloseup) {
        Write-Output "Režim $WalkMode nemá close-up segment; close-up se přeskočí (výsledky jsou uložené v results.json)."
    } else {
    if ($needCloseup) {
    $closeupSaved = @($log | Where-Object { $_ -match 'WALKPROBE_CLOSEUP_SAVED' -and $_ -match ('"pid":\s*' + [regex]::Escape([string]$appProcessId) + '\b') })
    if ($closeupSaved.Count -eq 0) {
        throw "Close-up nebyl v tomto běhu uložen (žádný WALKPROBE_CLOSEUP_SAVED od PID $appProcessId v logu; výsledky měření jsou uložené v results.json). Logy: $directory"
    }
    # Verify the PNG signature: on a non-debuggable release package
    # run-as succeeds as a process but prints a plain-text error into
    # the output, which a mere non-empty check would wave through.
    $closeupPath = Join-Path $directory 'closeup.png'
    $userShot = Join-Path $directory 'closeup-user.png'
    $pull = Start-Process -FilePath $tools.Adb -ArgumentList @('-s', $Device, 'exec-out', 'run-as', $package, 'cat', 'files/walk-closeup.png') -RedirectStandardOutput $userShot -NoNewWindow -Wait -PassThru
    $userOk = $false
    if ($pull.ExitCode -eq 0 -and (Test-Path -LiteralPath $userShot)) {
        $head = [IO.File]::ReadAllBytes($userShot)
        $userOk = $head.Length -gt 4 -and $head[0] -eq 0x89 -and $head[1] -eq 0x50 -and $head[2] -eq 0x4E -and $head[3] -eq 0x47
    }
    if ($userOk) {
        Copy-Item -LiteralPath $userShot -Destination $closeupPath
        Write-Output "Close-up snímek: $closeupPath"
    } elseif (Test-Path -LiteralPath (Join-Path $directory 'closeup-screencap.png')) {
        Copy-Item -LiteralPath (Join-Path $directory 'closeup-screencap.png') -Destination $closeupPath
        Write-Output "Close-up snímek: run-as selhal (balíček není debuggovatelný), použit screencap okna při značce. $closeupPath"
    } else {
        throw "Close-up snímek se nepodařilo stáhnout z user:// přes run-as ani zachytit screencapem (výsledky měření jsou uložené v results.json). Logy: $directory"
    }
    }
    if ($needAnimalCloseup) {
        $animalSaved = @($log | Where-Object { $_ -match 'WALKPROBE_CLOSEUP_ANIMAL_SAVED' -and $_ -match ('"pid":\s*' + [regex]::Escape([string]$appProcessId) + '\b') })
        if ($animalSaved.Count -eq 0) {
            throw "Zvířecí close-up nebyl v tomto běhu uložen (žádný WALKPROBE_CLOSEUP_ANIMAL_SAVED od PID $appProcessId v logu; výsledky měření jsou uložené v results.json). Logy: $directory"
        }
        $animalPath = Join-Path $directory 'closeup-animal.png'
        $animalUserShot = Join-Path $directory 'closeup-animal-user.png'
        Read-WalkAdb @('pull', '/sdcard/Download/vlacky-joint-closeup-animal.png', $animalUserShot) -Optional | Out-Null
        $animalOk = $false
        if (Test-Path -LiteralPath $animalUserShot) {
            $headAnimal = [IO.File]::ReadAllBytes($animalUserShot)
            $animalOk = $headAnimal.Length -gt 4 -and $headAnimal[0] -eq 0x89 -and $headAnimal[1] -eq 0x50 -and $headAnimal[2] -eq 0x4E -and $headAnimal[3] -eq 0x47
        }
        if ($animalOk) {
            Copy-Item -LiteralPath $animalUserShot -Destination $animalPath
            Write-Output "Zvířecí close-up snímek: $animalPath"
        } else {
            throw "Zvířecí close-up snímek se nepodařilo stáhnout z Download (výsledky měření jsou uložené v results.json). Logy: $directory"
        }
    }
    }
    # Scale-mode proof frames: one per crowd size, saved by the probe
    # into Download during the run (outside the measured segments).
    if ($WalkMode -eq 'scale') {
        foreach ($n in @(8, 16, 24, 36)) {
            $shotLocal = Join-Path $directory "scale-$n.png"
            Read-WalkAdb @('pull', "/sdcard/Download/vlacky-scale-$n.png", $shotLocal) -Optional | Out-Null
            $shotOk = $false
            if (Test-Path -LiteralPath $shotLocal) {
                $headShot = [IO.File]::ReadAllBytes($shotLocal)
                $shotOk = $headShot.Length -gt 4 -and $headShot[0] -eq 0x89 -and $headShot[1] -eq 0x50 -and $headShot[2] -eq 0x4E -and $headShot[3] -eq 0x47
            }
            if (-not $shotOk) {
                throw "Scaling snímek scale-$n.png se nepodařilo stáhnout z Download (výsledky měření jsou uložené v results.json). Logy: $directory"
            }
            Write-Output "Scaling snímek: $shotLocal"
        }
    }
    # VII-A a7wish: per-frame wish rows from the benchmark package's external
    # files (written by the probe per segment, no screenshots in this mode).
    if ($WalkMode -eq 'a7wish_live') {
        $liveArms = @($results | Where-Object { $null -ne $_.PSObject.Properties['label'] -and $_.label -like 'a7wish-*' })
        if ($liveArms.Count -ne 2 -or ($log -match 'WALKPROBE_WISH ') -or @($liveArms | Where-Object { -not $_.scale_valid -or $_.wish_skip -or $_.wish_max_ms -le 0 -or $_.wish_frames -le 0 -or $_.wish_calls -le 0 -or $_.vehicles_tracked -ne 13 -or $_.travelled_vehicles_m -le 0 }).Count) {
            throw "Neplatné měření se zapnutou obnovou přání: $directory"
        }
    }
    # VII-C a7res (single APK): physical SubViewport arms 100/85/70 %
    # on the a7wish_live scene with walking off, plus the short 24+12
    # limit-16 confirmation. Validity: declared figures rendered in
    # frame all along (8, resp. 36), static arms animate nobody, the
    # on-arm pins 16 animated (unless the PowerVR fallback blocks the
    # shader, as in the dead-segment gate above), traffic travelled
    # and wishes ran live in every arm. Results are already saved.
    if ($WalkMode -eq 'a7final') {
        $arm = $results | Where-Object { $null -ne $_.PSObject.Properties['label'] -and $_.label -eq 'a7res-final-on16' } | Select-Object -First 1
        if ($null -eq $arm -or -not $arm.scale_valid -or $arm.guard_auto -or $arm.render_factor -ne 0.8 -or
            $arm.declared_figures -ne 36 -or $arm.walkers_animated_min -ne 16 -or $arm.animals_animated_now -lt 1 -or $arm.animals_animated_now -ge 16 -or
            $arm.effective_mode -ne 'shader' -or $arm.vehicles_tracked -ne 13 -or $arm.travelled_vehicles_m -le 0 -or $arm.wish_skip -or $arm.wish_calls -le 0 -or $arm.seconds -lt 24) {
            throw "Neplatné měření Maintenance VII v hustém davu. Logy: $directory"
        }
        $rawFrames = Join-Path $directory 'vlacky-a7final-frames.json'
        Read-WalkAdb @('pull', '/sdcard/Android/data/cz.vlacky.hra.benchmark/files/vlacky-a7final-frames.json', $rawFrames) | Out-Null
        if (-not (Test-Path -LiteralPath $rawFrames)) { throw "Chybí surové snímky. Logy: $directory" }
    }
    if ($WalkMode -eq 'a7sync') {
        $arms = @($results | Where-Object { $null -ne $_.PSObject.Properties['label'] -and $_.label -in 'a7res-100','a7res-confirm-on16' })
        $invalid = @($arms | Where-Object {
            -not $_.scale_valid -or $_.guard_auto -or $_.render_factor -ne 1 -or
            $_.vehicles_tracked -ne 13 -or $_.travelled_vehicles_m -le 0 -or $_.wish_skip -or $_.wish_calls -le 0 -or $_.seconds -lt 17
        })
        $static = @($arms | Where-Object { $_.label -eq 'a7res-100' -and $_.declared_figures -eq 8 -and $_.walkers_animated_max -eq 0 })
        $animated = @($arms | Where-Object { $_.label -eq 'a7res-confirm-on16' -and $_.declared_figures -eq 36 -and $_.walkers_animated_min -eq 16 -and $_.animals_animated_now -gt 0 -and $_.animals_animated_now -lt 16 })
        if ($arms.Count -ne 2 -or $invalid.Count -gt 0 -or $static.Count -ne 1 -or $animated.Count -ne 1) {
            throw "Neplatné měření VII-D a7sync. Logy: $directory"
        }
    }
    if ($WalkMode -eq 'a7res80') {
        $base = $results | Where-Object { $_.label -eq 'a7res-80' } | Select-Object -First 1
        $animated = $results | Where-Object { $_.label -eq 'a7res-80-on16' } | Select-Object -First 1
        if ($null -eq $base -or $null -eq $animated) { throw "Chybí ramena 80 %. Logy: $directory" }
        foreach ($arm in @($base, $animated)) {
            if (-not $arm.scale_valid -or [math]::Abs([double]$arm.render_factor - 0.8) -gt 0.001 -or $arm.viewport_w -le 0 -or $arm.viewport_h -le 0 -or $arm.vehicles_tracked -ne 13 -or $arm.travelled_vehicles_m -le 0 -or $arm.wish_skip -or $arm.wish_calls -le 0) {
                throw "Neplatné rameno 80 % $($arm.label). Logy: $directory"
            }
        }
        if ($base.declared_figures -ne 8 -or $base.seconds -lt 13.5 -or $base.walkers_animated_max -ne 0 -or $animated.declared_figures -ne 36 -or $animated.walkers_animated_min -ne 16 -or $animated.animals_animated_now -lt 1 -or $animated.animals_animated_now -ge 16) {
            throw "Neplatné obsazení nebo animace ramen 80 %. Logy: $directory"
        }
    }
    if ($WalkMode -eq 'a7res') {
        $resArms = @($results | Where-Object { $null -ne $_.PSObject.Properties['label'] -and $_.label -like 'a7res-*' })
        $resBad = @()
        $armByLabel = @{}
        foreach ($arm in $resArms) { $armByLabel[$arm.label] = $arm }
        foreach ($expect in @(@{ Label = 'a7res-100'; Factor = 1.0 }, @{ Label = 'a7res-85'; Factor = 0.85 }, @{ Label = 'a7res-70'; Factor = 0.7 })) {
            $arm = $armByLabel[$expect.Label]
            if ($null -eq $arm) { $resBad += "$($expect.Label) chybí"; continue }
            if ([math]::Abs([double]$arm.render_factor - $expect.Factor) -gt 0.001 -or $arm.viewport_w -le 0 -or $arm.viewport_h -le 0 -or $arm.window_w -le 0) { $resBad += "$($expect.Label) fyzický rozměr nesedí (factor=$($arm.render_factor), viewport=$($arm.viewport_w)x$($arm.viewport_h))" }
            if (-not $arm.scale_valid -or $arm.walk_on -or $arm.walkers_animated_max -ne 0 -or $arm.declared_figures -ne 8) { $resBad += "$($expect.Label) statické rameno neplatné (scale_valid=$($arm.scale_valid), walk_on=$($arm.walk_on), animated_max=$($arm.walkers_animated_max), declared=$($arm.declared_figures))" }
            if ($arm.seconds -lt 13.5) { $resBad += "$($expect.Label) měřené okno krátké: $($arm.seconds) s (má být 15-20 s po 5 s warm-upu)" }
            if ($null -eq $arm.PSObject.Properties['over33_steady_pct'] -or $null -eq $arm.PSObject.Properties['video_kb']) { $resBad += "$($expect.Label) chybí podíly nad limitem nebo VRAM" }
        }
        $fullArm = $armByLabel['a7res-100']
        if ($null -ne $fullArm) {
            $fullArea = [double]$fullArm.viewport_w * [double]$fullArm.viewport_h
            foreach ($expect in @(@{ Label = 'a7res-85'; Factor = 0.85 }, @{ Label = 'a7res-70'; Factor = 0.7 })) {
                $arm = $armByLabel[$expect.Label]
                if ($null -ne $arm -and $fullArea -gt 0) {
                    $ratio = ([double]$arm.viewport_w * [double]$arm.viewport_h) / $fullArea
                    if ([math]::Abs($ratio - $expect.Factor * $expect.Factor) -gt 0.03) { $resBad += "$($expect.Label) plocha viewportu neodpovídá faktoru (podíl $ratio, má být $($expect.Factor * $expect.Factor))" }
                }
            }
        }
        $activityBad = @($resArms | Where-Object { $_.vehicles_tracked -ne 13 -or $_.travelled_vehicles_m -le 0 -or $_.wish_skip -or $_.wish_calls -le 0 -or $_.wish_max_ms -le 0 })
        if ($activityBad.Count -gt 0) { $resBad += "aktivita/doprava/wishes neplatné v ramenech: $($activityBad.label -join ', ')" }
        $confirmStatic = $armByLabel['a7res-confirm-static']
        $confirmOn = $armByLabel['a7res-confirm-on16']
        if ($null -eq $confirmStatic -or $null -eq $confirmOn) {
            $resBad += "chybí potvrzovací segment limitu 16 (24+12)"
        } else {
            if (-not $confirmStatic.scale_valid -or $confirmStatic.declared_figures -ne 36 -or $confirmStatic.walkers_animated_max -ne 0) { $resBad += "potvrzovací statika (24+12) neplatná (scale_valid=$($confirmStatic.scale_valid), declared=$($confirmStatic.declared_figures), animated_max=$($confirmStatic.walkers_animated_max))" }
            if (-not $confirmOn.scale_valid -or $confirmOn.declared_figures -ne 36) { $resBad += "potvrzovací zapnuté rameno (24+12, limit 16) neplatné (scale_valid=$($confirmOn.scale_valid), declared=$($confirmOn.declared_figures))" }
            if ($confirmOn.walkers_animated_min -ne 16) {
                if ($startInfo -ne $null -and $startInfo.walk_powervr_blocked -eq $true) {
                    Write-Output "Potvrzení limitu 16: animace zablokována PowerVR fallbackem (animated_min=$($confirmOn.walkers_animated_min)); na Adrenu má být 16."
                } else {
                    $resBad += "limit 16 nenaplněn v potvrzovacím ramenu (animated_min=$($confirmOn.walkers_animated_min), má být 16)"
                }
            }
        }
        $candidateFactor = 0.70
        foreach ($scaleLabel in @('a7res-100', 'a7res-85', 'a7res-70')) {
            $fixed = $armByLabel[$scaleLabel]
            if ($null -ne $fixed -and $fixed.ms_p95 -gt 0 -and $fixed.ms_p95 -le 40) {
                $candidateFactor = [double]$fixed.render_factor
                break
            }
        }
        $candidateArm = $confirmOn
        if ($candidateFactor -lt 1.0) { $candidateArm = $armByLabel['a7res-confirm-candidate16'] }
        if ($null -eq $candidateArm -or [math]::Abs([double]$candidateArm.render_factor - $candidateFactor) -gt 0.001) {
            $resBad += "chybí animované potvrzení vybraného fyzického měřítka $candidateFactor"
        } elseif (-not $candidateArm.scale_valid -or $candidateArm.declared_figures -ne 36 -or $candidateArm.walkers_animated_min -ne 16 -or $candidateArm.animals_animated_now -lt 1 -or $candidateArm.animals_animated_now -ge 16) {
            $resBad += "animované potvrzení musí mít 36 viditelných, limit 16 a animované obě skupiny (animated_min=$($candidateArm.walkers_animated_min), animals_animated_now=$($candidateArm.animals_animated_now))"
        }
        $guardArm = $armByLabel['a7res-guard-auto']
        if ($null -eq $guardArm) {
            $resBad += "chybí guard-auto rameno (24+12, limit 16)"
        } else {
            if (-not $guardArm.scale_valid -or $guardArm.declared_figures -ne 36 -or -not $guardArm.guard_auto) { $resBad += "guard-auto rameno neplatné (scale_valid=$($guardArm.scale_valid), declared=$($guardArm.declared_figures), guard_auto=$($guardArm.guard_auto))" }
            if ($guardArm.guard_frames_fed -lt 100 -or -not $guardArm.guard_factor_matches) { $resBad += "guard nebyl poháněn/aplikován jednoznačně (frames_fed=$($guardArm.guard_frames_fed), factor_matches=$($guardArm.guard_factor_matches))" }
            $lastSwitchT = -1.0
            foreach ($sw in @($guardArm.guard_switches)) {
                $knownFactor = $false
                foreach ($known in @(1.0, 0.85, 0.7)) { if ([math]::Abs([double]$sw.factor - $known) -lt 0.001) { $knownFactor = $true } }
                if ([double]$sw.t -le $lastSwitchT -or [double]$sw.t -gt [double]$guardArm.seconds -or -not $knownFactor) { $resBad += "guard switch záznam neplatný (t=$($sw.t), factor=$($sw.factor))"; break }
                $lastSwitchT = [double]$sw.t
            }
            if (@($guardArm.guard_switches).Count -eq 0) { Write-Output "Guard-auto nepřepnul (frames_fed=$($guardArm.guard_frames_fed), over_budget=$($guardArm.guard_over_budget_frames), budget=$($guardArm.guard_budget_ms) ms); přepínač je živený a aplikovaný, scéna v tomto běhu jen nedosáhla spouštěcího podílu oken guardu." }
        }
        $guardLocal = Join-Path $directory 'vlacky-a7res-guard.jsonl'
        Read-WalkAdb @('pull', '/sdcard/Android/data/cz.vlacky.hra.benchmark/files/vlacky-a7res-guard.jsonl', $guardLocal) -Optional | Out-Null
        if (Test-Path -LiteralPath $guardLocal) {
            Write-Output "Guard-auto per-frame ms: $guardLocal ($((Get-Item -LiteralPath $guardLocal).Length) B)"
        } else {
            Write-Output "Guard-auto per-frame řádky se nepodařilo stáhnout; časy přepnutí jsou v results.json (guard_switches)."
        }
        if ($resBad.Count -gt 0) { throw "Neplatné VII-C a7res měření: $($resBad -join '; '). Logy: $directory" }
    }
    if ($WalkMode -eq 'a7wish') {
        $wishBad = @($results | Where-Object { $null -ne $_.PSObject.Properties['label'] -and ($_.label -like 'a7wish-*') -and $null -ne $_.PSObject.Properties['scale_valid'] -and $_.scale_valid -eq $false })
        if ($wishBad.Count -gt 0) { throw "Neplatné a7wish segmenty: $($wishBad.label -join ', '). Logy: $directory" }
        $wishMiss = @($results | Where-Object { $null -ne $_.PSObject.Properties['label'] -and ($_.label -like 'a7wish-*') -and $null -eq $_.PSObject.Properties['wish_calls'] })
        if ($wishMiss.Count -gt 0) { throw "a7wish segmenty bez wish statistik (stará APK?): $($wishMiss.label -join ', '). Logy: $directory" }
        $wishFiles = @(Read-WalkAdb @('shell','ls','/sdcard/Android/data/cz.vlacky.hra.benchmark/files') -Optional | Where-Object { $_ -match '^vlacky-a7wish-.*\.jsonl$' })
        foreach ($wishName in $wishFiles) {
            Read-WalkAdb @('pull', "/sdcard/Android/data/cz.vlacky.hra.benchmark/files/$wishName", (Join-Path $directory $wishName)) -Optional | Out-Null
            Write-Output "A7Wish per-frame: $(Join-Path $directory $wishName)"
        }
    }
} finally {
    Invoke-Checked $tools.Adb ($target + @('shell', 'am', 'force-stop', $package)) -ErrorAction SilentlyContinue
}
} finally {
    Exit-AdbDeviceLock $adbLock
}
