[CmdletBinding()]
param(
    # Always the exact device (Moto G73 over Tailscale is host:port, Galaxy Tab A7 a USB serial).
    [Parameter(Mandatory)][string]$Device,
    # One prebuilt benchmark APK (cz.vlacky.hra.benchmark) for every variant.
    [Parameter(Mandatory)][string]$Apk,
    # Required by the Family Link policy: the benchmark is never uninstalled.
    [switch]$KeepInstalled,
    # The APK is already installed (an earlier session): do not update it at all.
    [switch]$ReuseInstalled,
    # Quick: crowd view only, regular and stress, each variant once per repeat in an
    # alternating order. Full: every people view; pass the variants as e.g. C,D,D,C.
    [ValidateSet('Quick','Full')][string]$Set = 'Quick',
    # A variant may carry a diagnostic render scale, e.g. D@0.5 (fill versus vertex cost).
    [string[]]$Variants = @(),
    [ValidateSet('regular','stress')][string[]]$Fixtures = @('regular','stress'),
    # Views of the quick set (crowd_2d = the same platform crowd on the 2D map).
    [ValidateSet('map','near','cab','driver','crowd','crowd_2d')][string[]]$QuickViews = @('crowd'),
    [ValidateRange(1,5)][int]$Repeats = 1,
    [string]$Godot = $env:GODOT_CONSOLE,
    # Where the run folders and the summary go, e.g. %TEMP%\vlacky-cha3-perf\g73.
    [string]$LogRoot
)
# Character Art III performance recovery on a phone or tablet. Every variant is a
# request parameter of the same APK (character_variant), so the APK is installed or
# updated at most once and every later run reuses it. The normal game
# (cz.vlacky.hra) and its worlds are never touched; the benchmark stays installed.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\perf-fixes.ps1"
. "$PSScriptRoot\provenance-common.ps1"
. "$PSScriptRoot\adb-lock-common.ps1"
$projectRoot = Split-Path -Parent $PSScriptRoot
Assert-ProjectNotBusy $projectRoot
if (-not $KeepInstalled) { throw 'Mobile measurements require -KeepInstalled (Family Link policy).' }
$Apk = (Resolve-Path -LiteralPath $Apk -ErrorAction Stop).Path
$apkBuild = Get-ApkBuildProvenance -Apk $Apk
if (-not $Variants.Count) { $Variants = if ($Set -eq 'Quick') { @('C','D') } else { @('C','D','D','C') } }
foreach ($variant in $Variants) {
    if ($variant -notmatch '^(?i)(C|D|REFERENCE)(@(0\.[0-9]+|1(\.0+)?))?(\+(0|NONE|(?:O1|O2|B1A|B1B|B1C|B1D)(?:\+(?:O1|O2|B1A|B1B|B1C|B1D))*))?$') { throw "Unknown character variant: $variant" }
}
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$root = [IO.Path]::GetFullPath($(if ($LogRoot) { $LogRoot } else { Join-Path $tempRoot 'vlacky-cha3-perf' }))
# Logs, screenshots and summaries belong only under %TEMP%\vlacky-*, never in the repository.
if (-not $root.StartsWith((Join-Path $tempRoot 'vlacky-'), [StringComparison]::OrdinalIgnoreCase)) { throw "-LogRoot must be under $(Join-Path $tempRoot 'vlacky-*'): $root" }
New-Item -ItemType Directory -Force -Path $root | Out-Null
$output = Join-Path $root ('mobile-' + $Set.ToLowerInvariant() + '-' + ($Device -replace '[^A-Za-z0-9]', '_') + '-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.json')
$installed = [bool]$ReuseInstalled
# The SDK adb only: a second adb version on PATH restarts the server and drops wireless devices.
$sdkHome = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk") | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'platform-tools\adb.exe')) } | Select-Object -First 1
# No fallback to adb on PATH: it would drop the wireless connection, so stop instead.
if (-not $sdkHome) { throw 'Android SDK adb not found (ANDROID_HOME, ANDROID_SDK_ROOT or %LOCALAPPDATA%\Android\Sdk).' }
$adb = Join-Path $sdkHome 'platform-tools\adb.exe'
# The package's update time tells whether a failed first run had already installed the APK.
function Get-InstallStamp {
    $line = & $adb -s $Device shell dumpsys package cz.vlacky.hra.benchmark 2>$null | Select-String 'lastUpdateTime=' | Select-Object -First 1
    if ($line) { $line.Line.Trim() } else { '' }
}
$adbLock = Enter-AdbDeviceLock -Serial $Device
try {
$stampBefore = if ($installed) { '' } else { Get-InstallStamp }
$runs = @()
for ($repeat = 0; $repeat -lt $Repeats; $repeat++) {
    # Quick alternates forward and reversed order; Full keeps the given C,X,X,C pattern.
    $order = @($Variants)
    if ($Set -eq 'Quick' -and $repeat % 2 -eq 1) { [array]::Reverse($order) }
    foreach ($fixture in $Fixtures) {
        foreach ($variant in $order) {
            # A token is variant[@scale][+fixes], e.g. D@0.5 or D+0, D+O1, D+O1+O2.
            $spec, $fixText = $variant -split '\+', 2
            $name, $scaleText = $spec -split '@', 2
            $arguments = @{ Device = $Device; Apk = $Apk; KeepInstalled = $true; Fixture = $fixture; Profile = @('gameplay'); PeopleOnly = $true; CharacterVariant = $name.ToUpperInvariant() }
            if ($scaleText) { $arguments.RenderScale = [double]::Parse($scaleText, [Globalization.CultureInfo]::InvariantCulture) }
            if ($fixText) { $fixText = Get-CanonicalPerfFixes $fixText; $arguments.PerfFixes = $fixText }
            if ($Godot) { $arguments.Godot = $Godot }
            if ($Set -eq 'Quick') { $arguments.PeopleViews = @($QuickViews) }
            # Only the first run may update the installed benchmark (adb install -r keeps its data).
            if ($installed) { $arguments.ReuseInstalled = $true }
            # A wireless device (host:port) can drop between runs; the run's start-up check then
            # fails before anything is measured, so reconnect by address and start the run again.
            $text = $null
            for ($attempt = 1; $null -eq $text; $attempt++) {
                try { $text = (& "$PSScriptRoot\experiment-3d-android.ps1" @arguments 2>&1 | Out-String) }
                catch {
                    if ($Device -notmatch ':\d+$' -or $attempt -ge 4) { throw }
                    Write-Warning "Run $variant $fixture failed to start ($($_.Exception.Message)); reconnecting $Device"
                    Start-Sleep -Seconds 5
                    & $adb connect $Device 2>&1 | Out-Null
                    Start-Sleep -Seconds 2
                    # Installed before the drop: the retry must not install again.
                    if (-not $installed -and (Get-InstallStamp) -ne $stampBefore) { $installed = $true; $arguments.ReuseInstalled = $true }
                }
            }
            $installed = $true
            # Paths may contain spaces: take the rest of the line.
            $match = [regex]::Match($text, 'Results: (.+)')
            if (-not $match.Success) {
                throw "Run without results ($variant $fixture): $text"
            }
            $resultFolder = $match.Groups[1].Value.Trim()
            # The engine/PS wrapper may add ANSI colour codes; a raw path with an ESC
            # byte cannot be moved. Strip them before touching the filesystem.
            $resultFolder = ([regex]::Replace($resultFolder, '\x1B\[[0-9;?]*[ -/]*[@-~]', '')).Trim()
            if (-not (Test-Path -LiteralPath $resultFolder)) { throw "Run reported a missing result folder ($variant $fixture): $resultFolder" }
            # Keep each run's logs together with the summary.
            $runFolder = Join-Path $root ('{0}-{1}-{2}-{3}' -f ($runs.Count + 1).ToString('00'), $fixture, ($variant.ToUpperInvariant() -replace '@', 's' -replace '\+', 'p'), (Split-Path -Leaf $resultFolder))
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $runFolder) | Out-Null
            Move-Item -LiteralPath $resultFolder -Destination $runFolder
            $results = Get-Content -LiteralPath (Join-Path $runFolder 'results.json') -Raw -Encoding UTF8 | ConvertFrom-Json
            $runProvenance = $null
            foreach ($profile in @($results)) {
                if ($null -ne $profile.PSObject.Properties['provenance']) { $runProvenance = $profile.provenance; break }
            }
            if ($null -eq $runProvenance) {
                $runProvenance = [ordered]@{ Format = 'vlacky-benchmark-provenance/1'; Status = 'unknown'; Reason = 'run results.json has no provenance'; Commit = $null; Dirty = $null; DiffHash = $null; StartedAt = $null; FinishedAt = $null; GodotVersion = $null; Kind = $null; Configuration = $null; Device = $null; Apk = $null; Source = 'legacy' }
            }
            $views = @()
            foreach ($profile in @($results)) {
                foreach ($result in @($profile.results)) {
                    $mesh = @($profile.mesh | Where-Object { $_.mode -eq $result.mode })[0]
                    $views += [ordered]@{ mode = $result.mode; frames = $result.frames; mean_ms = $result.mean_ms; p50_ms = $mesh.p50_ms; p95_ms = $result.p95_ms; p99_ms = $result.p99_ms; max_ms = $result.max_ms
                        main_update_ms = $result.mean_main_update_ms; render_phase_ms = $result.mean_render_phase_ms; draw_calls = $result.draw_calls_mean; primitives = $result.primitives_mean
                        unique_meshes = $mesh.unique_meshes; unique_buffers = $mesh.unique_buffers; unique_bytes = $mesh.unique_bytes; lod_changes = $mesh.lod_changes; cache_bytes = $mesh.cache_bytes
                        car_distance = $result.car_distance_world; train_distance = $result.train_distance_world }
                }
            }
            $runs += [ordered]@{ repeat = $repeat + 1; fixture = $fixture; variant = $variant.ToUpperInvariant(); log = $runFolder; provenance = $runProvenance; views = $views }
            Write-Output ("{0} {1}: {2}" -f $variant, $fixture, (($views | ForEach-Object { '{0} P95 {1:N1} ms' -f $_.mode, $_.p95_ms }) -join ', '))
            [ordered]@{ device = $Device; set = $Set; apk = $Apk; apk_sha256 = (Get-FileHash -LiteralPath $Apk).Hash; apk_build = $apkBuild; provenance = $runProvenance; runs = $runs } | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $output -Encoding UTF8
        }
    }
}
Write-Output "Summary: $output"
Write-Output 'The benchmark remains installed; the normal game is untouched.'
} finally {
    Exit-AdbDeviceLock $adbLock
}
