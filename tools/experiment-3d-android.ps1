[CmdletBinding()]
param(
    [string]$Device,
    [string]$Godot = $env:GODOT_CONSOLE,
    [string]$Apk,
    [string]$WorldFile,
    [ValidateSet("demo","regular","stress","village","town","waterside")][string]$Fixture = "demo",
    [ValidateSet('lamps','original','no_msaa','no_shadows','balanced','tablet','breakdown','environment','fog_guard','fog_recovery','camera','prepare','render_cost','compat_cost','grove_diag','forest_hlod','forest_hlod_play','forest_hlod_play_b','forest_hlod_zoom','forest_hlod_prepare','painted_prepare','large_world_hlod','large_world_plain','close_tune','hitch_world','hitch_world_b','hitch_world_short','hitch_gameplay','large_world','cpu_cost','gpu_cost','fog_cost','lod_cost','trunk_cost','meadow_cost','fieldroad_cost','field_cost','field_heavy_cost','field_winter_cost','field_press_cost','drive_tracks','drive_tracks_return','drive_piles','drive_lift','drive_wash','drive_hitches','drive_sheets','drive_preset','preset_build','train_signals','shore_cost','surface_flicker','details','cost','guard','near','models','model_lod','model_lod_tune','painted','painted_tune','painted_final','models_guard','models_fog','gameplay','gameplay_hitch','gameplay_rocks','gameplay_playground','gameplay_garden','gameplay_forest','gameplay_boats','gameplay_boat_live','gameplay_boat_view','gameplay_boat_streams','gameplay_piers','gameplay_christmas','gameplay_smoke')][string[]]$Profile = @('tablet'),
    [switch]$KeepInstalled,
    [switch]$Play,
    [switch]$PlayOnly,
    [switch]$ReuseInstalled,
    [switch]$LongRun,
    [switch]$FixedStep,
    # A/B people: draw every figure as look 0 in the same APK; the request carries it.
    [switch]$ReferencePeople,
    # A/B people: measure only the views where people are visible plus the crowd
    # view (parking, depot and fog hide them); the request carries it.
    [switch]$PeopleOnly,
    # Include crowd and crowd_2d views inside -Profile gameplay.
    [switch]$IncludeCrowd,
    # Per-script CPU/draw/queue_redraw diagnostics and viewport CPU/GPU split.
    [switch]$ScriptDiag,
    # Dedicated 2D <-> 3D switch latency probe.
    [switch]$SwitchDiag,
    # A/B display mode, display only: C (reference, every person look 0) or D (production).
    # The removed diagnostic variants are reproducible from revision f460d25. The request JSON carries it.
    [ValidatePattern('^(?i)(C|D|REFERENCE)?$')][string]$CharacterVariant = '',
    [switch]$AnimalCrowd,
    # Diagnostic 3D render scale (fill versus vertex cost); 1 = full resolution.
    [ValidateRange(0.25,1.0)][double]$RenderScale = 1.0,
    # Benchmark A/B of the performance fixes: '' = production (all), 0, O1, O2, B1A, B1B, B1C, B1D, or a combination.
    [ValidatePattern('^$|^(?i)(0|NONE|(?:O1|O2|B1A|B1B|B1C|B1D)(?:\+(?:O1|O2|B1A|B1B|B1C|B1D))*)$')][string]$PerfFixes = '',
    # Diagnostic frame-guard switch for A/B: on = production, off = fixed 3D resolution.
    [ValidateSet('on','off')][string]$FrameGuard = 'on',
    # Subset of views (quick set: crowd).
    [ValidateSet('map','parking','depot','near','cab','driver','driver_fog','crowd','crowd_2d','animal_eye')][string[]]$PeopleViews = @(),
    [ValidateSet('gl_compatibility','mobile','forward_plus')][string]$RenderingMethod = '',
    [ValidateRange(0,4)][double]$PictureFactor = 0,
    # Live scenarios over the full gameplay view set (S1-S5). They use the
    # gameplay profile and require -Fixture regular or stress.
    [ValidateSet('S1','S2','S3','S4','S5')][string]$Scenario = '',
    # E5 hitch_gameplay: window seconds, slow threshold and the measured views.
    [ValidateRange(1,600)][double]$MeasureSeconds = 0,
    [ValidateRange(0,600)][double]$SteadyFromSeconds = 0,
    [ValidateRange(1,1000)][double]$HitchThreshold = 0,
    [ValidateRange(1,1000)][double]$HitchMinorThreshold = 0,
    [ValidateSet('near','cab','both','map','overview')][string]$HitchViews = 'both',
    [switch]$HitchNoProbes,
    # VII-A one-factor hitch switches (hitch_gameplay only; defaults are production).
    [ValidateSet('','off','on')][string]$HitchShadows = '',
    [ValidateSet('','0','8','16','32')][string]$HitchWalkLimit = '',
    [switch]$HitchWalkShader,
    [switch]$HitchTrafficOff,
    # Physical 3D viewport scale via the render factor (1 = production size).
    # -RenderScale only sets scaling_3d_scale, which does not resize the
    # Compatibility viewport, so hitch runs must use this switch instead.
    [ValidateRange(0.25,1.0)][double]$HitchViewportScale = 1.0,
    # Astronomical-sky A/B for hitch_gameplay (empty keeps fixture defaults):
    # light phase, sky mode and star renderer travel in the request JSON, so
    # one installed APK serves the whole A/B (classic vs shader vs standard).
    [ValidateSet('','day','evening','night')][string]$SkyBenchPhase = '',
    [ValidateSet('','classic','astronomical')][string]$SkyBenchMode = '',
    [ValidateSet('','auto','shader','standard')][string]$SkyBenchRenderer = '',
    # Fixed sky datetime (hitch_gameplay only): YYYY-MM-DDTHH:MM:SS civil
    # time applied via the game's --sky-datetime= before the phase anchor.
    [string]$SkyBenchDatetime = '',
    # Fixed sky weather (hitch_gameplay only): clear|rain|snow|fog travels in
    # the request JSON (sky_weather) and is applied through Main._set_weather.
    [ValidateSet('','clear','rain','snow','fog')][string]$SkyBenchWeather = '',
    # Astronomical Sky III deep-sky toggles (hitch_gameplay only, III+ APKs):
    # on|off travels in the request JSON (sky_milky_way/sky_planets) and is
    # applied through SkyState.apply_cli_arguments. Empty keeps production.
    [ValidateSet('','on','off')][string]$SkyBenchMilkyWay = '',
    [ValidateSet('','on','off')][string]$SkyBenchPlanets = '',
    # Spoken sky names in the Sky Explorer scenarios (empty keeps the world's preference).
    [ValidateSet('','on','off')][string]$SkyBenchVoice = '',
    # Etapa IV Sky Explorer harness scenario (hitch_gameplay, -HitchViews near):
    # scripted planetarium/telescope run through the public game APIs.
    [ValidateSet('','lines','leo','all_art','lookaround','reselect','telescope_moon','telescope_jupiter','telescope_saturn_detail','atlas_markers_off','atlas_markers_symbols','atlas_markers_names','atlas_open','atlas_glide','atlas_telescope','atlas_telescope_true','atlas_telescope_uranus','atlas_telescope_neptune_true','telescope_free','balloon_night','balloon_flight','sun_day','solar_filter','solar_eclipse','balloon_return')][string]$SkyExplorerScenario = '',
    # Astronomical Sky II-C automatic cycle (hitch_gameplay only; production
    # API II-C+): the request JSON carries day_auto/day_auto_minutes/
    # day_progress, so one APK serves fixed phases and the flowing cycle.
    [ValidateSet('','0','1')][string]$DayAuto = '',
    [ValidateRange(0,60)][int]$DayAutoMinutes = 0,
    [ValidateRange(-1.0,1.0)][double]$DayProgress = -1.0,
    # Automatic seasons alongside the day cycle (hitch_gameplay only): >0 turns
    # season_auto on with this shortened interval in seconds (benchmark only).
    [ValidateRange(0,3600)][int]$SeasonAutoSeconds = 0,
    # Skip the automatic MODEL_CAPTURE screencap pull (the in-app wait stays).
    [switch]$NoScreenshots,
    [ValidateRange(30,900)][int]$TimeoutSeconds = 300,
    # V-C: S5 season overrides (empty keeps the winter+Christmas defaults).
    [ValidateSet('spring','summer','autumn','winter')][string]$VcSeason = '',
    [ValidateSet('','0','1')][string]$VcChristmas = ''
)
. "$PSScriptRoot\android-common.ps1"
. "$PSScriptRoot\perf-fixes.ps1"
$projectRoot = Split-Path -Parent $PSScriptRoot
Assert-ProjectNotBusy $projectRoot
$runStartedAt = [DateTime]::UtcNow
$sourceProvenance = Get-SourceProvenance -ProjectRoot $projectRoot
# PowerShell is case-insensitive, but the request travels as text: normalise so the
# app sees exactly the fixture and profile keys it recognises.
$Fixture = $Fixture.ToLowerInvariant()
$Profile = @($Profile | ForEach-Object { $_.ToLowerInvariant() })
$HitchViews = $HitchViews.ToLowerInvariant()
if ($Scenario -and $PSBoundParameters.ContainsKey('Profile')) { throw 'Scénář se kombinuje jen s -Fixture, ne s -Profile.' }
if ($Scenario -and ($Play -or $PlayOnly -or $FixedStep -or $LongRun)) { throw 'Scénář se kombinuje jen s -Fixture regular nebo stress.' }
if ($Scenario -and $PeopleOnly) { throw 'Scénář se nekombinuje s -PeopleOnly.' }
if ($Scenario -and $Fixture -eq 'demo') { throw 'Scénáře vyžadují -Fixture regular nebo stress.' }
if ($Scenario) { $RequestProfiles = @('gameplay_' + $Scenario.ToLowerInvariant()) } else { $RequestProfiles = @($Profile) }
# E5 hitch_gameplay only: the real-time stress/regular gameplay profile, never a supplied world.
if (@($RequestProfiles | Where-Object { $_ -eq 'hitch_gameplay' }).Count) {
    if ($Fixture -eq 'demo') { throw 'hitch_gameplay requires -Fixture regular or stress.' }
    if ($RequestProfiles.Count -ne 1) { throw 'hitch_gameplay must run alone, not with another profile.' }
}
if ($HitchThreshold -gt 0 -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-HitchThreshold applies only to -Profile hitch_gameplay.' }
if ($HitchMinorThreshold -gt 0 -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-HitchMinorThreshold applies only to -Profile hitch_gameplay.' }
if ($HitchViews -ne 'both' -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-HitchViews applies only to -Profile hitch_gameplay.' }
if ($HitchViews -eq 'overview' -and $Fixture -notin @('village', 'town', 'waterside')) { throw '-HitchViews overview applies only to finished-world fixtures (village, town or waterside).' }
if ($HitchNoProbes -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-HitchNoProbes applies only to -Profile hitch_gameplay.' }
if ($HitchShadows -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-HitchShadows applies only to -Profile hitch_gameplay.' }
if ($HitchWalkShader -and ($HitchWalkLimit -ne '16' -or -not ($RequestProfiles -contains 'hitch_gameplay'))) { throw '-HitchWalkShader requires hitch_gameplay and -HitchWalkLimit 16.' }
if ($HitchWalkLimit -ne '' -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-HitchWalkLimit applies only to -Profile hitch_gameplay.' }
if ($HitchTrafficOff -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-HitchTrafficOff applies only to -Profile hitch_gameplay.' }
if ($HitchViewportScale -lt 1.0 -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-HitchViewportScale applies only to -Profile hitch_gameplay.' }
if (($SkyBenchPhase -or $SkyBenchMode -or $SkyBenchRenderer -or $SkyBenchDatetime -or $SkyBenchWeather -or $SkyBenchMilkyWay -or $SkyBenchPlanets) -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-SkyBenchPhase/-SkyBenchMode/-SkyBenchRenderer/-SkyBenchDatetime/-SkyBenchWeather/-SkyBenchMilkyWay/-SkyBenchPlanets apply only to -Profile hitch_gameplay.' }
if ($SkyExplorerScenario -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-SkyExplorerScenario applies only to -Profile hitch_gameplay.' }
if ($SkyExplorerScenario -and $HitchViews -ne 'near' -and -not $PSBoundParameters.ContainsKey('HitchViews')) { $HitchViews = 'near' }
if ($SkyExplorerScenario -and $HitchViews -ne 'near') { throw '-SkyExplorerScenario requires -HitchViews near.' }
if (($DayAuto -ne '' -or $DayAutoMinutes -gt 0 -or $DayProgress -ge 0.0 -or $SeasonAutoSeconds -gt 0) -and -not ($RequestProfiles -contains 'hitch_gameplay')) { throw '-DayAuto/-DayAutoMinutes/-DayProgress apply only to -Profile hitch_gameplay.' }
if ($DayAutoMinutes -gt 0 -and $DayAutoMinutes -notin @(10, 20, 40, 60)) { throw '-DayAutoMinutes must be one of 10, 20, 40, 60.' }
$SkyBenchPhase = $SkyBenchPhase.ToLowerInvariant()
$SkyBenchMode = $SkyBenchMode.ToLowerInvariant()
$SkyBenchRenderer = $SkyBenchRenderer.ToLowerInvariant()
$SkyBenchWeather = $SkyBenchWeather.ToLowerInvariant()
$SkyBenchMilkyWay = $SkyBenchMilkyWay.ToLowerInvariant()
$SkyBenchPlanets = $SkyBenchPlanets.ToLowerInvariant()
$SkyBenchVoice = $SkyBenchVoice.ToLowerInvariant()
if ($SkyBenchVoice -and -not $SkyExplorerScenario) { throw '-SkyBenchVoice applies only with -SkyExplorerScenario.' }
$SkyExplorerScenario = $SkyExplorerScenario.ToLowerInvariant()
if (@($RequestProfiles | Where-Object { $_ -eq 'hitch_gameplay' }).Count -and $RenderScale -lt 1.0) { throw '-RenderScale does not resize the Compatibility viewport; use -HitchViewportScale for hitch_gameplay.' }
if ($MeasureSeconds -gt 0 -and -not (@($RequestProfiles | Where-Object { $_ -eq 'hitch_gameplay' -or $_.StartsWith('gameplay') }).Count)) { throw '-MeasureSeconds applies to -Profile hitch_gameplay and to the gameplay profiles.' }
# The pattern ignores case; the request and the variant check use upper case.
if ($PerfFixes) { $PerfFixes = Get-CanonicalPerfFixes $PerfFixes }
if ($CharacterVariant) { $CharacterVariant = $CharacterVariant.ToUpperInvariant() }
# ValidateSet is case-insensitive; the request and the report use lower case.
$FrameGuard = $FrameGuard.ToLowerInvariant()
if (-not $KeepInstalled) { throw '3D tablet measurements require -KeepInstalled (Family Link policy).' }
if ($ReferencePeople -and $CharacterVariant -and $CharacterVariant -notin @('C','REFERENCE')) { throw '-ReferencePeople is an alias of variant C; do not combine it with variant D.' }
if ($PeopleViews.Count -and -not ($PeopleOnly -or (@($RequestProfiles | Where-Object { $_.StartsWith('gameplay') }).Count -gt 0))) { throw '-PeopleViews selects views of -PeopleOnly or gameplay; add -PeopleOnly or -Profile gameplay.' }
if ($ReuseInstalled -and -not $Apk) { throw '-ReuseInstalled requires the exact previously installed -Apk.' }
if ($LongRun -and $FixedStep) { throw "Choose real-time long run or fixed-step diagnostics." }
if (($FixedStep -or $LongRun) -and @($RequestProfiles | Where-Object { $_ -ne 'tablet' }).Count -gt 0) { throw '-FixedStep and -LongRun apply only to -Profile tablet.' }
if (@($RequestProfiles | Where-Object { $_.StartsWith('gameplay') }).Count -gt 0 -and $Fixture -eq 'demo') { throw 'Gameplay requires -Fixture regular, stress or a preset (village, town, waterside).' }
if (@($RequestProfiles | Where-Object { $_ -in @('drive_preset', 'preset_build') }).Count -gt 0 -and $Fixture -notin @('village', 'town', 'waterside')) { throw 'drive_preset and preset_build require a preset fixture (village, town or waterside).' }
# One shared list for the profiles that read the supplied world; surface_flicker
# also accepts a world but runs without one as well.
$worldRequired = @('grove_diag','forest_hlod','forest_hlod_play','forest_hlod_play_b','forest_hlod_zoom','forest_hlod_prepare','painted_prepare','large_world','large_world_hlod','large_world_plain','close_tune','hitch_world','hitch_world_b','hitch_world_short')
if ($WorldFile) {
    if ($Play -or $PlayOnly -or $FixedStep -or $LongRun -or @($RequestProfiles | Where-Object { $_ -notin $worldRequired -and $_ -ne 'surface_flicker' }).Count) {
        throw '-WorldFile is supported only by the world-landscape profiles (large_world*, close_tune, grove_diag, forest_hlod*, hitch_world*) and surface_flicker, in real time.'
    }
    $WorldFile = (Resolve-Path -LiteralPath $WorldFile -ErrorAction Stop).Path
} elseif (@($RequestProfiles | Where-Object { $_ -in $worldRequired }).Count) {
    throw 'This profile requires -WorldFile.'
}
if ($PlayOnly) { $RequestProfiles = @(); $Play = $true }
$tools = Resolve-AndroidTools $Godot '' ''
$target = @(Get-AdbTarget $tools.Adb $Device)
$deviceParameters = Get-AndroidDeviceParameters -Adb $tools.Adb -Target $target
$directory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-tablet-3d-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $directory | Out-Null
Write-Output "3D tablet: $directory"
if ($RenderingMethod) { Write-Output "Renderer: $RenderingMethod" }
if ($PictureFactor -gt 0) { Write-Output "Fixed picture factor: $PictureFactor" }
if (-not $Apk) {
    $Apk = Join-Path $directory 'view3d.apk'
    $buildArguments = @{ Release = $true; View3DProbe = $true; Godot = $tools.Godot; Output = $Apk }
    if ($RenderingMethod) { $buildArguments.RenderingMethod = $RenderingMethod }
    if ($PictureFactor -gt 0) { $buildArguments.PictureFactor = $PictureFactor }
    & "$PSScriptRoot\android.ps1" @buildArguments *> (Join-Path $directory 'build.log')
    if ([IO.File]::ReadAllText((Join-Path $directory 'build.log')) -match 'SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store)') { throw "3D build reported errors: $directory" }
}
$package = 'cz.vlacky.hra.benchmark'
$badging = @(& (Join-Path $tools.BuildTools 'aapt.exe') dump badging $Apk)
$badgingInfo = ConvertFrom-AaptBadging ($badging -join "`n")
if ($LASTEXITCODE -or $null -eq $badgingInfo -or $badgingInfo.Package -ne $package) { throw 'Only the isolated benchmark APK is accepted.' }
$apkIdentity = New-ApkIdentity -Apk $Apk -Badging $badgingInfo
function Adb([string[]]$Arguments, [switch]$Optional) {
    # A wireless device or the adb daemon may drop between two polls; Invoke-AdbRetry reconnects
    # and repeats the read while the measurement keeps running on the tablet.
    $result = Invoke-AdbRetry $tools.Adb $target $Arguments
    if ($result.Code -ne 0 -and -not $Optional) { throw (Format-AdbFailure $Arguments $result) }
    return @($result.Output | Where-Object { $_ -notmatch '^\* daemon (not running|started successfully)' })
}
function Get-ProfileTimeout([string]$Name) {
    # A profile's own cases and durations decide how long it may take; the
    # default 300 s is shorter than a full railside zoom or a long hitch run.
    switch ($Name) {
        'forest_hlod_zoom' { return 600 }
        'forest_hlod_play' { return 600 }
        'forest_hlod_play_b' { return 600 }
        'hitch_world' { return 900 }
        'hitch_world_b' { return 900 }
        'hitch_gameplay' { return 600 }
        'gameplay_hitch' { return 600 }
        'gameplay_christmas' { return 900 }
        'gameplay_smoke' { return 900 }
        'gameplay_boat_view' { return 500 }
        'gameplay_boat_streams' { return 500 }
        'close_tune' { return 420 }
        'drive_tracks' { return 1500 }
        'drive_piles' { return 600 }
        'drive_lift' { return 840 }
        'drive_wash' { return 600 }
        'train_signals' { return 600 }
        'drive_hitches' { return 900 }
        { $_ -like 'gameplay_s*' } { return 600 }
        default { return 300 }
    }
}
function Save-FailureDiagnostics {
    # The filtered Godot log hides crashes and system events; keep the full
    # buffers and the activity/power state when a run fails.
    @(Adb @('logcat','-d','-v','threadtime') -Optional) | Set-Content (Join-Path $directory 'failure-logcat.txt') -Encoding UTF8
    @(Adb @('shell','dumpsys','activity','activities') -Optional) | Set-Content (Join-Path $directory 'failure-activity.txt') -Encoding UTF8
    @(Adb @('shell','dumpsys','power') -Optional) | Set-Content (Join-Path $directory 'failure-power.txt') -Encoding UTF8
}
function Stop-Probe {
    Adb @('shell','am','force-stop',$package) | Out-Null
    # The old process must be gone before the request is written, or the intent
    # could reach a dying instance. A half-dead process is a hard error.
    for ($attempt = 0; $attempt -lt 40; $attempt++) {
        $left = (Adb @('shell','pidof',$package) -Optional | Where-Object { $_ -match '^\d+$' }) -join ''
        if (-not $left) { return }
        Start-Sleep -Milliseconds 250
    }
    throw "The benchmark process did not stop before the request: $directory"
}
function Start-Probe([string]$RequestId, [switch]$Play) {
    Adb @('shell','am','start','-n',"$package/com.godot.game.GodotAppLauncher") | Out-Null
    # The app confirms it read the request (VIEW3D_REQUEST {id}); play instead
    # waits for the viewing scene to actually come up (VIEW3D_PLAY). An older APK
    # that does not understand requests only shows the menu and never confirms.
    # The request is read right after the menu appears; a menu without confirmation
    # for 20 s means an APK that cannot read requests, so stop instead of waiting.
    $menuSince = $null
    for ($attempt = 0; $attempt -lt 240; $attempt++) {
        $appId = (Adb @('shell','pidof',$package) -Optional | Where-Object { $_ -match '^\d+$' }) -join ''
        if ($appId) {
            $script:processId = $appId.Trim()
            $lines = Read-Log
            if (-not $menuSince -and ($lines -match 'VIEW3D_READY \{')) { $menuSince = [Diagnostics.Stopwatch]::StartNew() }
            if ($menuSince -and $menuSince.Elapsed.TotalSeconds -gt 20 -and -not ($lines -match 'VIEW3D_REQUEST \{|VIEW3D_PLAY ')) { break }
            # A rejected request (bad fixture or action) fails at once instead of waiting.
            if ($lines -match 'VIEW3D_FAILED') {
                $lines | Set-Content (Join-Path $directory 'failure.log') -Encoding UTF8
                throw "The benchmark rejected the request: $(@($lines -match 'VIEW3D_FAILED')[0]) ($directory)"
            }
            if ($Play) {
                if ($lines -match 'VIEW3D_PLAY ') { return }
            } else {
                $confirm = @($lines | Where-Object { $_ -match 'VIEW3D_REQUEST \{' } | ForEach-Object { ($_ -replace '^.*?VIEW3D_REQUEST ', '') | ConvertFrom-Json })
                if (@($confirm | Where-Object { $_.id -eq $RequestId }).Count) { return }
            }
        }
        Start-Sleep -Milliseconds 300
    }
    $lines = @(Adb @('logcat','-d',"--pid=$script:processId",'-v','brief','-s','godot:I') -Optional)
    if ($lines -match 'VIEW3D_READY \{') {
        throw "The installed benchmark APK does not support launch requests (it stayed in the menu). Build and install a new APK: $directory"
    }
    throw "3D launcher did not start: $directory"
}
function Read-Log {
    $lines = @(Adb @('logcat','-d',"--pid=$script:processId",'-v','brief','-s','godot:I'))
    if ($lines -match 'SCRIPT ERROR:|ERROR:') {
        $lines | Set-Content (Join-Path $directory 'failure.log') -Encoding UTF8
        Save-FailureDiagnostics
        throw "3D reported an error: $directory"
    }
    return $lines
}
function Write-BenchmarkRequest([string]$Fixture, [string]$Action, [string]$RequestId, [bool]$Reference, [bool]$PeopleOnly) {
    $local = Join-Path $directory ('request-' + [guid]::NewGuid().ToString('N') + '.json')
    $request = @{ id = $RequestId; fixture = $Fixture; action = $Action; reference = $Reference; people_only = $PeopleOnly; include_crowd = [bool]$IncludeCrowd; script_diag = [bool]$ScriptDiag; switch_diag = [bool]$SwitchDiag; frame_guard = $FrameGuard }
    if ($CharacterVariant) { $request.character_variant = $CharacterVariant }
    if ($AnimalCrowd) { $request.animal_crowd = $true }
    if ($PeopleViews.Count) { $request.people_views = @($PeopleViews) }
    if ($RenderScale -lt 1.0) { $request.render_scale = $RenderScale }
    if ($PerfFixes) { $request.perf_fixes = $PerfFixes }
    if ($MeasureSeconds -gt 0) { $request.seconds = $MeasureSeconds }
    if ($HitchThreshold -gt 0) { $request.hitch_threshold = $HitchThreshold }
    if ($HitchMinorThreshold -gt 0) { $request.hitch_minor_threshold = $HitchMinorThreshold }
    if ($HitchViews -ne 'both') { $request.hitch_views = @($HitchViews) }
    if ($SkyBenchPhase) { $request.sky_phase = $SkyBenchPhase }
    if ($SkyBenchMode) { $request.sky_mode = $SkyBenchMode }
    if ($SkyBenchRenderer) { $request.sky_renderer = $SkyBenchRenderer }
    if ($SkyBenchDatetime) { $request.sky_datetime = $SkyBenchDatetime }
    if ($SkyBenchWeather) { $request.sky_weather = $SkyBenchWeather }
    if ($SkyBenchMilkyWay) { $request.sky_milky_way = $SkyBenchMilkyWay }
    if ($SkyBenchPlanets) { $request.sky_planets = $SkyBenchPlanets }
    if ($SkyBenchVoice) { $request.sky_voice = $SkyBenchVoice }
    if ($SkyExplorerScenario) { $request.sky_explorer_scenario = $SkyExplorerScenario }
    if ($DayAuto -ne '') { $request.day_auto = ($DayAuto -eq '1') }
    if ($DayAutoMinutes -gt 0) { $request.day_auto_minutes = $DayAutoMinutes }
    if ($DayProgress -ge 0.0) { $request.day_progress = $DayProgress }
    if ($SeasonAutoSeconds -gt 0) { $request.season_auto_seconds = $SeasonAutoSeconds }
    if ($HitchNoProbes) { $request.hitch_no_probes = $true }
    if ($HitchShadows) { $request.hitch_shadows = if ($HitchShadows -eq 'off') { 0 } else { 1 } }
    if ($HitchWalkLimit -ne '') { $request.hitch_walk_limit = [int]$HitchWalkLimit }
    if ($HitchWalkShader) { $request.hitch_walk_shader = $true }
    if ($HitchTrafficOff) { $request.hitch_traffic_off = $true }
    if ($HitchViewportScale -lt 1.0) { $request.hitch_viewport_scale = $HitchViewportScale }
    if ($SteadyFromSeconds -gt 0) { $request.steady_from = $SteadyFromSeconds }
    if ($VcSeason) { $request.vc_season = $VcSeason }
    if ($VcChristmas -ne '') { $request.vc_christmas = $VcChristmas }
    [IO.File]::WriteAllText($local, ($request | ConvertTo-Json -Compress))
    $external = $requestPath.Substring(0, $requestPath.LastIndexOf('/'))
    Adb @('shell','mkdir','-p',$external) | Out-Null
    # Write under a temporary name, verify the transfer, then rename atomically so
    # the app never reads a half-written request.
    $temporary = "$requestPath.tmp"
    Adb @('push',$local,$temporary) | Out-Null
    $remoteHash = ((Adb @('shell','sha256sum',$temporary)) -split '\s+')[0]
    if ($remoteHash -ine (Get-FileHash -LiteralPath $local).Hash) { throw 'Benchmark request transfer digest mismatch.' }
    Adb @('shell','mv',$temporary,$requestPath) | Out-Null
    Remove-Item -LiteralPath $local -Force
}
$adbLock = Enter-AdbDeviceLock -Serial $target[1]
try {
$reuseDecision = $null
$reuseEvidence = $null
$installedAfterVerification = $null
if ($ReuseInstalled) {
    $reuseEvidence = Get-InstalledApkEvidence -Adb $tools.Adb -Target $target -Package $package
    $reuseDecision = Get-ApkReuseDecision -SuppliedSha256 $apkIdentity.Sha256 -SuppliedVersionCode $apkIdentity.VersionCode -SuppliedVersionName $apkIdentity.VersionName -InstalledPaths $reuseEvidence.Paths -InstalledSha256 $reuseEvidence.Sha256 -HashSource $reuseEvidence.HashSource -InstalledVersionCode $reuseEvidence.InstalledVersionCode -InstalledVersionName $reuseEvidence.InstalledVersionName -PmPathFailed (-not $reuseEvidence.PmPathOk) -PmPathError $reuseEvidence.PmPathError -HashError $reuseEvidence.HashError
    Write-Output $reuseDecision.Message
    if ($reuseDecision.Action -eq 'Fail') { throw "Installed APK identity could not be verified for -ReuseInstalled: $($reuseDecision.Message)" }
}
$installRequired = (-not $ReuseInstalled) -or ($reuseDecision.Action -eq 'Install')
if ($installRequired) {
    try {
        Invoke-Checked $tools.Adb ($target + @('install','--no-incremental','-r',$Apk))
    } catch {
        throw "Installing the supplied benchmark APK failed; no removal or user-data clear was attempted: $($_.Exception.Message)"
    }
    if ($ReuseInstalled) {
        $installedAfterVerification = Get-InstalledApkEvidence -Adb $tools.Adb -Target $target -Package $package
        $afterDecision = Get-ApkReuseDecision -SuppliedSha256 $apkIdentity.Sha256 -SuppliedVersionCode $apkIdentity.VersionCode -SuppliedVersionName $apkIdentity.VersionName -InstalledPaths $installedAfterVerification.Paths -InstalledSha256 $installedAfterVerification.Sha256 -HashSource $installedAfterVerification.HashSource -InstalledVersionCode $installedAfterVerification.InstalledVersionCode -InstalledVersionName $installedAfterVerification.InstalledVersionName -PmPathFailed (-not $installedAfterVerification.PmPathOk) -PmPathError $installedAfterVerification.PmPathError -HashError $installedAfterVerification.HashError
        if ($afterDecision.Action -ne 'Reuse') {
            throw "Installed APK identity could not be verified after installing the supplied APK: $($afterDecision.Message)"
        }
        Write-Output "Installed APK verified after in-place install (SHA-256 $($installedAfterVerification.Sha256))."
    }
}
$reuseAction = if (-not $ReuseInstalled) { 'installed' } elseif ($reuseDecision.Action -eq 'Reuse') { 'reused' } else { 'installed-correct-apk' }
$apkIdentity['Reuse'] = [ordered]@{
    Requested = [bool]$ReuseInstalled
    Decision = $(if ($reuseDecision) { $reuseDecision.Reason } else { 'not-requested' })
    Action = $reuseAction
    HashSource = $(if ($installedAfterVerification -and $installedAfterVerification.HashSource) { $installedAfterVerification.HashSource } elseif ($reuseEvidence -and $reuseEvidence.HashSource) { $reuseEvidence.HashSource } else { $null })
    InstalledSha256Before = $(if ($reuseEvidence -and $reuseEvidence.Sha256) { $reuseEvidence.Sha256 } else { $null })
    InstalledSha256AfterInstall = $(if ($installedAfterVerification -and $installedAfterVerification.Sha256) { $installedAfterVerification.Sha256 } else { $null })
    InstalledVersionCodeBefore = $(if ($reuseEvidence -and $reuseEvidence.InstalledVersionCode) { $reuseEvidence.InstalledVersionCode } else { $null })
    VerifiedAfterInstall = $(if ($ReuseInstalled -and $reuseDecision.Action -eq 'Reuse') { $true } elseif ($ReuseInstalled -and $installedAfterVerification) { $true } else { $null })
}
$externalWorld = "/sdcard/Android/data/$package/files/vlacky-benchmark-world.json"
$requestPath = "/sdcard/Android/data/$package/files/vlacky-benchmark-request.json"
$remoteFiles = "/sdcard/Android/data/$package/files"
function Clear-HitchFiles {
    # Only this run's recorder output may be pulled; a stale file from an older
    # profile would silently mix two worlds.
    Adb @('shell','rm','-f',"$remoteFiles/hitch-*.json") -Optional | Out-Null
}
function Pull-HitchFiles([string]$Setting) {
    $pulled = @()
    foreach ($name in @(Adb @('shell','ls',$remoteFiles) -Optional | Where-Object { $_ -match '^hitch-.*\.json$' })) {
        $local = Join-Path $directory ($Setting + '-' + $name)
        Adb @('pull', "$remoteFiles/$name", $local) | Out-Null
        $pulled += $local
    }
    Clear-HitchFiles
    return $pulled
}
$all = @()
try {
    if ($WorldFile) {
        $external = $externalWorld.Substring(0, $externalWorld.LastIndexOf('/'))
        Adb @('shell','mkdir','-p',$external) | Out-Null
        Adb @('push',$WorldFile,$externalWorld) | Out-Null
        $remoteHash = ((Adb @('shell','sha256sum',$externalWorld)) -split '\s+')[0]
        if ($remoteHash -ine (Get-FileHash -LiteralPath $WorldFile).Hash) { throw 'Saved world transfer digest mismatch.' }
    }
    foreach ($setting in $RequestProfiles) {
        # The app reads a small request file at launch and runs the action itself,
        # so no tap is needed and profiles below the short landscape screen work.
        $key = if ($FixedStep) { "${setting}_fixed" } elseif ($LongRun) { "${setting}_long" } else { $setting }
        $requestId = [guid]::NewGuid().ToString('N')
        Stop-Probe
        if ($setting -in @('hitch_gameplay','drive_lift','drive_wash','drive_hitches','drive_sheets')) { Clear-HitchFiles }
        Write-BenchmarkRequest $Fixture $key $requestId ([bool]$ReferencePeople) ([bool]$PeopleOnly)
        $null = Start-Probe -RequestId $requestId
        $hitchFiles = @()
        if ($setting -in @('gameplay_boats','gameplay_boat_live','gameplay_boat_view','gameplay_boat_streams','gameplay_piers')) { Start-Sleep -Milliseconds 500 }
        # An explicit timeout wins; otherwise the profile's own default keeps a
        # long zoom run from being mistaken for a hang.
        $profileTimeout = if ($PSBoundParameters.ContainsKey('TimeoutSeconds')) { $TimeoutSeconds } else { Get-ProfileTimeout $setting }
        $deadline = (Get-Date).AddSeconds($profileTimeout)
        $seen = 0
        $seen_cases = 0
        # A long profile can outlive logcat's ring buffer. Keep records already
        # observed instead of replacing the report with each shorter snapshot.
        $captured = [Collections.Generic.List[string]]::new()
        $knownLines = [Collections.Generic.HashSet[string]]::new()
        $pictures = [Collections.Generic.HashSet[string]]::new()
        $memories = [Collections.Generic.HashSet[string]]::new()
        do {
            foreach ($line in @(Read-Log)) {
                if ($knownLines.Add($line)) { $captured.Add($line) }
            }
            $lines = @($captured.ToArray())
            $lines | Set-Content (Join-Path $directory "$setting.log") -Encoding UTF8
            $bench = @($lines | Where-Object { $_ -match 'BENCH_3D \{' })
            if ($bench.Count -gt $seen) { $bench | Select-Object -Skip $seen | Write-Output; $seen = $bench.Count }
            $cases = @($lines | Where-Object { $_ -match '(HLOD|RAILSIDE)_CASE \{' })
            if ($cases.Count -gt $seen_cases) { $cases | Select-Object -Skip $seen_cases | Write-Output; $seen_cases = $cases.Count }
            foreach ($capture in @($lines | Where-Object { $_ -match 'MODEL_CAPTURE (\w+)' })) {
                $name = $capture -replace '^.*?MODEL_CAPTURE ', ''
                if ($pictures.Add($name) -and -not $NoScreenshots) {
                    $focus = Adb @('shell','dumpsys','window') -Optional
                    if (-not ($focus -match ('mCurrentFocus=.*' + [regex]::Escape($package) + '/'))) {
                        Write-Warning "Skipped $name capture because the benchmark is outside the foreground."
                        continue
                    }
                    # The app pauses outside the measured interval for this capture.
                    $remote = '/data/local/tmp/vlacky-model-study.png'
                    Adb @('shell','screencap','-p',$remote) | Out-Null
                    Adb @('pull',$remote,(Join-Path $directory "$name.png")) | Out-Null
                    Adb @('shell','rm',$remote) | Out-Null
                    if ($setting -like 'gameplay*') {
                        Adb @('shell','dumpsys','meminfo',$package) -Optional | Set-Content (Join-Path $directory "$name-meminfo.txt") -Encoding UTF8
                    }
                }
            }
            foreach ($memory in @($lines | Where-Object { $_ -match 'MODEL_MEM (\w+)' })) {
                $name = $memory -replace '^.*?MODEL_MEM ', ''
                if ($memories.Add($name)) {
                    Adb @('shell','dumpsys','meminfo',$package) -Optional | Set-Content (Join-Path $directory "$name-meminfo.txt") -Encoding UTF8
                }
            }
            if ($lines -match "VIEW3D_DONE $Fixture $setting") { break }
            if ($lines -match 'VIEW3D_FAILED') {
                Save-FailureDiagnostics
                throw "3D measurement failed: $directory"
            }
            if ((Get-Date) -ge $deadline) {
                Save-FailureDiagnostics
                $capturedCases = @($lines | Where-Object { $_ -match 'BENCH_3D \{' }).Count
                throw "3D measurement timed out after $profileTimeout s ($capturedCases cases captured): $directory"
            }
            $alive = (Adb @('shell','pidof',$package) -Optional | Where-Object { $_ -match '^\d+$' }) -join ''
            if (-not $alive) {
                Save-FailureDiagnostics
                throw "3D application exited during $setting; full logcat is in $directory"
            }
            Start-Sleep -Seconds 2
        } while ($true)
        if ($setting -in @('hitch_gameplay','drive_lift','drive_wash','drive_hitches','drive_sheets')) { $hitchFiles = @(Pull-HitchFiles $setting) }
        $results = @($bench | ForEach-Object { ($_ -replace '^.*?BENCH_3D ', '') | ConvertFrom-Json })
        # The worst interval travels on its own line, so the summary stays inside
        # one log entry; put it back with the case it belongs to.
        $worst = @($lines | Where-Object { $_ -match 'BENCH_3D_WORST \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_WORST ', '') | ConvertFrom-Json })
        $steady = @($lines | Where-Object { $_ -match 'BENCH_3D_STEADY \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_STEADY ', '') | ConvertFrom-Json })
        # Whole-window and steady-window memory per case (separate short line).
        $memoryReports = @($lines | Where-Object { $_ -match 'BENCH_3D_MEM \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_MEM ', '') | ConvertFrom-Json })
        # Slow frames, build time and pressing of the field cost cases.
        $fieldReports = @($lines | Where-Object { $_ -match 'BENCH_FIELD \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_FIELD ', '') | ConvertFrom-Json })
        foreach ($result in $results) {
            $fieldEntry = @($fieldReports | Where-Object { $_.mode -eq $result.mode })
            if ($fieldEntry.Count) { $result | Add-Member -NotePropertyName field -NotePropertyValue $fieldEntry[-1] -Force }
            $entry = @($worst | Where-Object { $_.mode -eq $result.mode -and $_.profile -eq $result.profile })
            if ($entry.Count) { $result | Add-Member -NotePropertyName worst_frame -NotePropertyValue $entry[-1].frame -Force }
            $steadyEntry = @($steady | Where-Object { $_.mode -eq $result.mode -and $_.profile -eq $result.profile })
            if ($steadyEntry.Count) { $result | Add-Member -NotePropertyName steady -NotePropertyValue $steadyEntry[-1].steady -Force }
            $memoryEntry = @($memoryReports | Where-Object { $_.mode -eq $result.mode -and $_.profile -eq $result.profile })
            if ($memoryEntry.Count) { $result | Add-Member -NotePropertyName memory -NotePropertyValue $memoryEntry[-1] -Force }
        }
        $metaLine = (@($lines | Where-Object { $_ -match 'VIEW3D_META \{' })[-1] -replace '^.*?VIEW3D_META ', '')
        if ($metaLine -match ',"switch_diag":' -and -not $metaLine.EndsWith('}')) { $metaLine = ($metaLine -replace ',"switch_diag":.*$', '}') }
        $metadata = $metaLine | ConvertFrom-Json
        # The two long text fields travel on their own line (logcat entry limit).
        $metaTextLine = (@($lines | Where-Object { $_ -match 'VIEW3D_META_TEXT \{' })[-1] -replace '^.*?VIEW3D_META_TEXT ', '')
        if ($metaTextLine) {
            $metaText = $metaTextLine | ConvertFrom-Json
            foreach ($name in $metaText.PSObject.Properties.Name) {
                $metadata | Add-Member -NotePropertyName $name -NotePropertyValue $metaText.$name -Force
            }
        }
        # Etapa IV scenario evidence travels on its own line (logcat limit).
        $metaExplorerMatches = @($lines | Where-Object { $_ -match 'VIEW3D_META_EXPLORER \{' })
        $metaExplorerLine = ''
        if ($metaExplorerMatches.Count) { $metaExplorerLine = ($metaExplorerMatches[-1] -replace '^.*?VIEW3D_META_EXPLORER ', '') }
        if ($metaExplorerLine) {
            if ([System.Text.Encoding]::UTF8.GetByteCount($metaExplorerLine) -gt 900) { throw "VIEW3D_META_EXPLORER line exceeds 900 bytes ($([System.Text.Encoding]::UTF8.GetByteCount($metaExplorerLine))): sky_explorer metadata must shrink (logcat truncates at 1024): $directory" }
            $metadata | Add-Member -NotePropertyName sky_explorer -NotePropertyValue ($metaExplorerLine | ConvertFrom-Json) -Force
        }
        # A profile may report its own lines instead of BENCH_3D (surface_flicker).
        $modes = @($results | ForEach-Object { $_.mode })
        if ($results.Count -ne $metadata.cases -or @($modes | Select-Object -Unique).Count -ne $metadata.cases -or @($results | Where-Object profile -NE $setting).Count -or $metadata.fixture -ne $Fixture) { throw 'Incomplete or mismatched 3D comparison.' }
        if ($WorldFile -and $metadata.fixture_stats.supplied_world -ne $true) { throw 'Benchmark did not use the supplied world.' }
        if ($setting -in @('drive_lift','drive_wash') -and $hitchFiles.Count -ne $results.Count) { throw "$setting saved $($hitchFiles.Count) of $($results.Count) case files: $directory" }
        if ($setting -eq 'hitch_gameplay') {
            # The recorder is the measurement: a missing JSON means the run cannot be attributed.
            $expectedHitchCases = if ($HitchViews -eq 'both') { 2 } else { 1 }
            if ($results.Count -ne $expectedHitchCases) { throw "hitch_gameplay expected $expectedHitchCases cases, got $($results.Count): $directory" }
            if ($metadata.frame_guard -ne $FrameGuard) { throw "hitch_gameplay did not run frame guard $FrameGuard`: $directory" }
            if ($HitchNoProbes -and $metadata.hitch.no_probes -ne $true) { throw "hitch_gameplay did not run the probe-free recorder: $directory" }
            if (-not $HitchNoProbes -and $metadata.hitch.no_probes -eq $true) { throw "hitch_gameplay unexpectedly ran the probe-free recorder: $directory" }
            if ($hitchFiles.Count -ne $expectedHitchCases) { throw "hitch_gameplay saved $($hitchFiles.Count) of $expectedHitchCases hitch JSON files: $directory" }
            if (-not $HitchTrafficOff -and @($results | Where-Object { $_.car_distance_world -le 0 -or $_.train_distance_world -le 0 }).Count) { throw "hitch_gameplay did not move the vehicles: $directory" }
            if ($HitchShadows -eq 'off' -and @($results | Where-Object { $_.shadows -ne $false }).Count) { throw "hitch_gameplay shadows were not off: $directory" }
            if ($HitchShadows -eq 'on' -and -not @($results | Where-Object { $_.mode -eq 'cab' -and $_.shadows -eq $true }).Count) { throw "hitch_gameplay shadows were not on in the cab view: $directory" }
            if (($HitchTrafficOff -or $HitchViewportScale -lt 1.0 -or $HitchWalkLimit -ne '') -and $null -eq $metadata.hitch.PSObject.Properties['traffic_paused']) { throw "Installed APK does not support the VII-A hitch switches; rebuild it: $directory" }
            if ($HitchWalkLimit -ne '' -and $metadata.hitch.walk_limit -ne [int]$HitchWalkLimit) { throw "hitch_gameplay did not run walk limit $HitchWalkLimit`: $directory" }
            if ($null -ne $metadata.hitch.PSObject.Properties['traffic_paused'] -and $metadata.hitch.traffic_paused -ne [bool]$HitchTrafficOff) { throw "hitch_gameplay traffic pause mismatch: $directory" }
            if ($null -ne $metadata.hitch.PSObject.Properties['viewport_scale'] -and [Math]::Abs([double]$metadata.hitch.viewport_scale - $HitchViewportScale) -gt 0.001) { throw "hitch_gameplay did not run viewport scale $HitchViewportScale`: $directory" }
            if ($HitchThreshold -gt 0 -and [Math]::Abs([double]$metadata.hitch.threshold_ms - $HitchThreshold) -gt 0.001) { throw "hitch_gameplay used threshold $($metadata.hitch.threshold_ms), not $HitchThreshold`: $directory" }
            if ($DayAuto -ne '' -and $null -ne $metadata.hitch.PSObject.Properties['day_auto'] -and [bool]$metadata.hitch.day_auto -ne ($DayAuto -eq '1')) { throw "hitch_gameplay day_auto mismatch: $directory" }
            if ($DayAutoMinutes -gt 0 -and $null -ne $metadata.hitch.PSObject.Properties['day_auto_minutes'] -and [int]$metadata.hitch.day_auto_minutes -ne $DayAutoMinutes) { throw "hitch_gameplay day_auto_minutes mismatch: $directory" }
            # An APK without the sky_weather switch ignores the request and
            # would pass silently; refuse the run instead (review P2).
            if ($SkyBenchWeather -and $null -eq $metadata.hitch.PSObject.Properties['sky_weather']) { throw "Installed APK does not support -SkyBenchWeather (no sky_weather in metadata); rebuild it: $directory" }
            if ($SkyBenchWeather -and $metadata.hitch.sky_weather -ne $SkyBenchWeather) { throw "hitch_gameplay sky_weather mismatch: $directory" }
            if ($SkyBenchMilkyWay -and $null -eq $metadata.hitch.PSObject.Properties['sky_milky_way']) { throw "Installed APK does not support -SkyBenchMilkyWay (no sky_milky_way in metadata); rebuild it: $directory" }
            if ($SkyBenchMilkyWay -and $metadata.hitch.sky_milky_way -ne $SkyBenchMilkyWay) { throw "hitch_gameplay sky_milky_way mismatch: $directory" }
            if ($SkyBenchPlanets -and $null -eq $metadata.hitch.PSObject.Properties['sky_planets']) { throw "Installed APK does not support -SkyBenchPlanets (no sky_planets in metadata); rebuild it: $directory" }
            if ($SkyBenchPlanets -and $metadata.hitch.sky_planets -ne $SkyBenchPlanets) { throw "hitch_gameplay sky_planets mismatch: $directory" }
            if ($SkyBenchVoice -and $null -eq $metadata.hitch.PSObject.Properties['sky_voice']) { throw "Installed APK does not support -SkyBenchVoice (no sky_voice in metadata); rebuild it: $directory" }
            if ($SkyBenchVoice -and $metadata.hitch.sky_voice -ne $SkyBenchVoice) { throw "hitch_gameplay sky_voice mismatch: $directory" }
            if ($SkyExplorerScenario) {
                if ($null -eq $metadata.hitch.PSObject.Properties['sky_explorer_scenario']) { throw "Installed APK does not support -SkyExplorerScenario (no sky_explorer_scenario in metadata); rebuild it: $directory" }
                if ($metadata.hitch.sky_explorer_scenario -ne $SkyExplorerScenario) { throw "hitch_gameplay sky_explorer_scenario mismatch: $directory" }
                $explorerInfo = $metadata.sky_explorer
                if ($null -eq $explorerInfo -or -not $explorerInfo.ok) { throw "Sky Explorer scenario $SkyExplorerScenario did not run: $directory" }
                if ($SkyExplorerScenario -eq 'leo' -and [int]$explorerInfo.visible_art -lt 1) { throw "Leo scenario shows no artwork: $directory" }
                if ($SkyExplorerScenario -eq 'all_art' -and [int]$explorerInfo.visible_art -lt 2) { throw "All-art scenario shows fewer than 2 illustrations: $directory" }
                if ($SkyExplorerScenario -like 'telescope_*' -and ($null -eq $explorerInfo.telescope -or -not $explorerInfo.telescope.active)) { throw "Telescope scenario did not open the telescope: $directory" }
                if ($SkyExplorerScenario -eq 'telescope_saturn_detail' -and (-not $explorerInfo.telescope.detail -or $explorerInfo.telescope.detail_body -ne 'saturn')) { throw "Saturn detail did not engage: $directory" }
                if ($SkyExplorerScenario -eq 'atlas_markers_off') {
                    if ($explorerInfo.markers_mode -ne 'off' -or [int]$explorerInfo.drawn_markers -ne 0) { throw "Atlas markers-off evidence failed (markers_mode=$($explorerInfo.markers_mode), drawn_markers=$($explorerInfo.drawn_markers)): $directory" }
                    if ($explorerInfo.atlas_opened -eq $true -or $explorerInfo.target_id) { throw "Atlas markers-off state is not clean (atlas_opened=$($explorerInfo.atlas_opened), target_id=$($explorerInfo.target_id)): $directory" }
                }
                if ($SkyExplorerScenario -in @('atlas_markers_symbols', 'atlas_markers_names')) {
                    $expectedMode = if ($SkyExplorerScenario -eq 'atlas_markers_symbols') { 'symbols' } else { 'names' }
                    if ($explorerInfo.markers_mode -ne $expectedMode) { throw "Atlas markers mode mismatch (want $expectedMode, got $($explorerInfo.markers_mode)): $directory" }
                    if ($explorerInfo.drawn_marker_ids -notcontains $explorerInfo.target_id) { throw "Atlas markers scenario drew no marker for its target ($($explorerInfo.target_id)): $directory" }
                }
                if ($SkyExplorerScenario -eq 'atlas_open') {
                    if ($explorerInfo.atlas_opened -ne $true -or $explorerInfo.target_id -ne 'planet:saturn' -or $explorerInfo.markers_mode -ne 'names') { throw "Atlas shelf evidence failed (atlas_opened=$($explorerInfo.atlas_opened), target_id=$($explorerInfo.target_id), markers_mode=$($explorerInfo.markers_mode)): $directory" }
                }
                if ($SkyExplorerScenario -eq 'atlas_glide') {
                    if ([int]$explorerInfo.glide_count -lt 5 -or $explorerInfo.glide_active_end -eq $true) { throw "Atlas glide evidence failed (glide_count=$($explorerInfo.glide_count), glide_active_end=$($explorerInfo.glide_active_end)): $directory" }
                    if ([double]$explorerInfo.glide_separation_deg -lt 45) { throw "Atlas glide targets are not far apart (separation=$($explorerInfo.glide_separation_deg) deg): $directory" }
                }
                if ($SkyExplorerScenario -eq 'atlas_telescope' -and ($null -eq $explorerInfo.telescope -or -not $explorerInfo.telescope.active)) { throw "Atlas telescope did not open: $directory" }
                if ($SkyExplorerScenario -eq 'atlas_telescope_true' -and ($null -eq $explorerInfo.telescope -or -not $explorerInfo.telescope.active -or $explorerInfo.telescope.detail -or -not $explorerInfo.telescope.detail_toggle)) { throw "Atlas telescope (true view) did not open with the detail toggle: $directory" }
                if ($SkyExplorerScenario -eq 'telescope_free' -and ($null -eq $explorerInfo.telescope -or -not $explorerInfo.telescope.active -or $explorerInfo.telescope.target_id -ne '' -or $explorerInfo.telescope.detail -or $explorerInfo.telescope.detail_toggle -ne '')) { throw "Free telescope did not open without a target and without the toggle: $directory" }
                if ($SkyExplorerScenario -eq 'atlas_telescope_uranus' -and ($null -eq $explorerInfo.telescope -or -not $explorerInfo.telescope.detail -or $explorerInfo.telescope.detail_body -ne 'uranus' -or -not $explorerInfo.telescope.outer_point_visible_in_eyepiece)) { throw "Atlas telescope (Uranus) did not open in the detail with its disc in the eyepiece: $directory" }
                if ($SkyExplorerScenario -eq 'atlas_telescope_neptune_true' -and ($null -eq $explorerInfo.telescope -or -not $explorerInfo.telescope.active -or $explorerInfo.telescope.detail -or $explorerInfo.telescope.detail_toggle -ne 'neptune' -or -not $explorerInfo.telescope.outer_point_visible_in_eyepiece)) { throw "Atlas telescope (Neptune, true view) did not open with the toggle and point in eyepiece: $directory" }
                if ($SkyExplorerScenario -like 'telescope_*' -or $SkyExplorerScenario -in @('atlas_telescope', 'atlas_telescope_true', 'atlas_telescope_uranus', 'atlas_telescope_neptune_true', 'telescope_free')) {
                    # Own evidence for the eyepiece blank check below: the
                    # target sat above the horizon, bright samples were
                    # dense-sampled in the raw 3D SubViewport (before the
                    # 2D frame/shutter overlay) inside the eyepiece circle,
                    # and the shutter was open at sampling time. An APK
                    # without these fields cannot prove the view drew.
                    if ($null -eq $explorerInfo.PSObject.Properties['target_alt_deg'] -or $null -eq $explorerInfo.PSObject.Properties['eyepiece_bright']) { throw "Installed APK does not support telescope eyepiece evidence (no target_alt_deg/eyepiece_bright in sky_explorer metadata); rebuild it: $directory" }
                    if ([double]$explorerInfo.target_alt_deg -le 0) { throw "Telescope target is not above the horizon: $directory" }
                    # telescope_free aims at empty sky by design: its proof is
                    # no target/no toggle above, not a bright sample.
                    if ($SkyExplorerScenario -ne 'telescope_free' -and [int]$explorerInfo.eyepiece_bright -lt 1) { throw "Telescope eyepiece drew nothing bright (eyepiece_bright=$($explorerInfo.eyepiece_bright)): $directory" }
                    if ($null -eq $explorerInfo.telescope_end -or $explorerInfo.telescope_end.sun_blocked) { throw "Telescope shutter was closed (sun blocked) when the eyepiece was sampled: $directory" }
                    if ($SkyExplorerScenario -in @('atlas_telescope_uranus', 'atlas_telescope_neptune_true') -and -not $explorerInfo.telescope_end.outer_point_visible_in_eyepiece) { throw "Outer planet was not visible in the eyepiece at end sampling (outer_point_visible_in_eyepiece): $directory" }
                }
            }
        }
        $blank = @($results | Where-Object { $_.PSObject.Properties.Name -contains 'picture_colors' -and $_.picture_colors -ge 0 -and $_.picture_colors -lt 12 })
        # A telescope scenario is exempt from the global colour floor only
        # after its own evidence passed above (ok, open telescope, target
        # above the horizon, bright samples in the eyepiece): a true-size
        # Jupiter is a small bright disc on a black field (11 colours on
        # Moto G73). Every other profile keeps the flat-colour rejection.
        if ($blank.Count -and $SkyExplorerScenario -notlike 'telescope_*' -and $SkyExplorerScenario -notlike 'atlas_telescope*') { throw "3D picture looks blank (flat colour) in: $(($blank.mode) -join ', '). Frame times are meaningless: $directory" }
        $windows = @($lines | Where-Object { $_ -match 'BENCH_3D_WINDOW \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_WINDOW ', '') | ConvertFrom-Json })
        $hitches = @($lines | Where-Object { $_ -match 'BENCH_HITCH \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_HITCH ', '') | ConvertFrom-Json })
        $cpu = @($lines | Where-Object { $_ -match 'BENCH_3D_CPU \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_CPU ', '') | ConvertFrom-Json })
        # Character Art III A/B: people census (look 0 in C, catalogue in D) and the
        # cold 3D preparation with the worst frame while people were built.
        $people = @($lines | Where-Object { $_ -match 'BENCH_3D_PEOPLE \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_PEOPLE ', '') | ConvertFrom-Json })
        $prep = @($lines | Where-Object { $_ -match 'BENCH_3D_PREP \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_PREP ', '') | ConvertFrom-Json })
        # Character Art III performance: person buffers, P50 and LOD switches per view.
        $mesh = @($lines | Where-Object { $_ -match 'BENCH_3D_MESH \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_MESH ', '') | ConvertFrom-Json })
        $draws2d = @($lines | Where-Object { $_ -match 'BENCH_2D_DRAWS \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_2D_DRAWS ', '') | ConvertFrom-Json })
        $queues2d = @($lines | Where-Object { $_ -match 'BENCH_2D_QUEUES \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_2D_QUEUES ', '') | ConvertFrom-Json })
        $switchReports = @($lines | Where-Object { $_ -match 'BENCH_3D_SWITCH \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_SWITCH ', '') | ConvertFrom-Json })
        $activity = @($lines | Where-Object { $_ -match 'BENCH_3D_ACTIVITY \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_ACTIVITY ', '') | ConvertFrom-Json })
        # The counters travel on their own log line (the combined activity
        # record overflows the 1024-byte logcat entry).
        $activityCounters = @($lines | Where-Object { $_ -match 'BENCH_3D_ACTIVITY_COUNTERS \{' } | ForEach-Object { ($_ -replace '^.*?BENCH_3D_ACTIVITY_COUNTERS ', '') | ConvertFrom-Json })
        foreach ($entry in $activity) {
            $extra = @($activityCounters | Where-Object { $_.mode -eq $entry.mode })[-1]
            if ($extra) { $entry | Add-Member -NotePropertyName counters -NotePropertyValue $extra.counters -Force }
        }
        if (@($activity | Where-Object { $_.ok -eq $false }).Count) {
            $captured | Set-Content (Join-Path $directory "$setting.log") -Encoding UTF8
            throw "Scenario activity did not happen in $setting`: $directory"
        }
        if ($Scenario) {
            # The scenario line carries the guard arm actually measured. An APK
            # without the FrameGuard switch would silently keep the guard on.
            if (-not $activity.Count) { throw "The scenario did not report activity: $directory" }
            if (@($activity | Where-Object { $null -eq $_.counters }).Count) { throw "The scenario did not report its counters (log line truncated?): $directory" }
            if (@($activity | Where-Object { $_.frame_guard -ne $FrameGuard }).Count) { throw "The scenario did not run frame guard $FrameGuard`: $directory" }
            if (@($activity | Where-Object { $null -eq $_.guard_level -or $null -eq $_.render_size -or $null -eq $_.render_scale }).Count) { throw "The scenario did not report its render state: $directory" }
            if (@($activity | Where-Object { $null -eq $_.video_memory_start_bytes -or $null -eq $_.video_memory_bytes -or $null -eq $_.memory_static_start_bytes -or $null -eq $_.memory_static_end_bytes }).Count) { throw "The scenario did not report window-edge memory: $directory" }
            if ($FrameGuard -eq 'off') {
                if (@($activity | Where-Object { $_.guard_level -ne 0 }).Count) { throw "The frame guard was not off in every scenario case: $directory" }
                if (@($activity | Where-Object { [Math]::Abs([double]$_.render_scale - $RenderScale) -gt 0.001 }).Count) { throw "The scenario did not render at scale $RenderScale`: $directory" }
            }
        }
        $expectedVariant = if ($CharacterVariant) { if ($CharacterVariant -eq 'REFERENCE') { 'C' } else { $CharacterVariant } } elseif ($ReferencePeople) { 'C' } else { 'D' }
        if ($PeopleOnly -and (-not $mesh.Count -or @($mesh | Where-Object { $_.variant -ne $expectedVariant }).Count)) { throw "The benchmark did not run character variant $expectedVariant`: $directory" }
        if ($PeopleOnly -and @($mesh | Where-Object { [Math]::Abs([double]$_.render_scale - $RenderScale) -gt 0.001 }).Count) { throw "The benchmark did not render at scale $RenderScale`: $directory" }
        $expectedFixes = Get-CanonicalPerfFixes $PerfFixes
        # An APK older than the switch reports no perf_fixes; that only matters when -PerfFixes asks for a combination.
        if ($PeopleOnly -and @($mesh | Where-Object { ($PerfFixes -or $null -ne $_.perf_fixes) -and $_.perf_fixes -ne $expectedFixes }).Count) { throw "The benchmark did not run performance fixes $expectedFixes`: $directory" }
        # A scenario run reports the fixes it actually ran in BENCH_3D_ACTIVITY; a mismatch would silently measure the wrong arm.
        if ($PerfFixes -and @($activity | Where-Object { $_.perf_fixes -ne $expectedFixes }).Count) { throw "The scenario did not run performance fixes $expectedFixes`: $directory" }
        $all += @{ metadata=$metadata; results=$results; windows=$windows; hitches=$hitches; cpu=$cpu; people=$people; prep=$prep; memory=$memoryReports; mesh=$mesh; draws_2d=$draws2d; queues_2d=$queues2d; switch_diag=$switchReports; activity=$activity; character_variant=$expectedVariant; hitch_files=$hitchFiles }
    }
    if ($Play) {
        # Play mode runs under the same cleanup: a failed request must still leave
        # no stale file behind.
        $requestId = [guid]::NewGuid().ToString('N')
        Stop-Probe
        Write-BenchmarkRequest $Fixture 'play' $requestId ([bool]$ReferencePeople) ([bool]$PeopleOnly)
        $null = Start-Probe -Play
    }
} finally {
    # Each cleanup step is independent, so a failure of one never skips another.
    if ($WorldFile) { try { Adb @('shell','rm','-f',$externalWorld) | Out-Null } catch {} }
    # Never leave a stale request behind: a later manual launch must stay idle.
    try { Adb @('shell','rm','-f',$requestPath) -Optional | Out-Null } catch {}
    # A failed run must not leave a half-finished benchmark in the foreground
    # to mix its log with the next attempt. Play mode intentionally keeps it.
    if (-not $Play) { try { Adb @('shell','am','force-stop',$package) -Optional | Out-Null } catch {} }
}
if ($all.Count) {
    $firstMeta = $all[0].metadata
    if ($null -ne $firstMeta) {
        foreach ($pair in @(@('Gpu', 'device'), @('Renderer', 'renderer'), @('GodotOs', 'os'), @('GodotModel', 'model'), @('Viewport', 'viewport'))) {
            $metaProperty = $firstMeta.PSObject.Properties[$pair[1]]
            if ($null -ne $metaProperty -and $null -ne $metaProperty.Value) { $deviceParameters[$pair[0]] = $metaProperty.Value }
        }
    }
}
$benchmarkConfig = [ordered]@{
    Script = 'tools/experiment-3d-android.ps1'
    Fixture = $Fixture
    Profiles = @($RequestProfiles)
    Scenario = $Scenario
    FrameGuard = $FrameGuard
    RenderingMethod = $RenderingMethod
    PictureFactor = $PictureFactor
    RenderScale = $RenderScale
    CharacterVariant = $CharacterVariant
    PerfFixes = $PerfFixes
    ReferencePeople = [bool]$ReferencePeople
    PeopleOnly = [bool]$PeopleOnly
    PeopleViews = @($PeopleViews)
    IncludeCrowd = [bool]$IncludeCrowd
    AnimalCrowd = [bool]$AnimalCrowd
    ScriptDiag = [bool]$ScriptDiag
    SwitchDiag = [bool]$SwitchDiag
    FixedStep = [bool]$FixedStep
    LongRun = [bool]$LongRun
    ReuseInstalled = [bool]$ReuseInstalled
    NoScreenshots = [bool]$NoScreenshots
    TimeoutSeconds = $TimeoutSeconds
    MeasureSeconds = $MeasureSeconds
    SteadyFromSeconds = $SteadyFromSeconds
    HitchThreshold = $HitchThreshold
    HitchMinorThreshold = $HitchMinorThreshold
    HitchViews = $HitchViews
    HitchNoProbes = [bool]$HitchNoProbes
    HitchShadows = $HitchShadows
    HitchWalkLimit = $HitchWalkLimit
    HitchWalkShader = [bool]$HitchWalkShader
    HitchTrafficOff = [bool]$HitchTrafficOff
    HitchViewportScale = $HitchViewportScale
    SkyBenchPhase = $SkyBenchPhase
    SkyBenchMode = $SkyBenchMode
    SkyBenchRenderer = $SkyBenchRenderer
    SkyBenchDatetime = $SkyBenchDatetime
    SkyBenchWeather = $SkyBenchWeather
    SkyBenchMilkyWay = $SkyBenchMilkyWay
    SkyBenchPlanets = $SkyBenchPlanets
    SkyBenchVoice = $SkyBenchVoice
    SkyExplorerScenario = $SkyExplorerScenario
    DayAuto = $DayAuto
    DayAutoMinutes = $DayAutoMinutes
    DayProgress = $DayProgress
    SeasonAutoSeconds = $SeasonAutoSeconds
    VcSeason = $VcSeason
    VcChristmas = $VcChristmas
    WorldFileSupplied = [bool]$WorldFile
}
$effectiveSource = Get-SourceProvenanceAfterRun -Start $sourceProvenance -ProjectRoot $projectRoot
$provenance = Get-AndroidBenchmarkProvenance -ProjectRoot $projectRoot -Godot $tools.Godot -StartedAt $runStartedAt -FinishedAt ([DateTime]::UtcNow) -Kind 'android-3d' -Configuration $benchmarkConfig -Device $deviceParameters -Apk $apkIdentity -Source $effectiveSource
$null = Add-ProvenanceToEntries $all $provenance
Write-Output "Provenance: $($provenance.Status)$(if ($provenance.Reason) { ' (' + $provenance.Reason + ')' } else { '' })"
if ($all.Count) { $all | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $directory 'results.json') -Encoding UTF8 }
Write-Output "Results: $directory"
Write-Output "Reusable APK: $Apk"
Write-Output 'The benchmark remains installed; the normal game is untouched.'
} finally {
    Exit-AdbDeviceLock $adbLock
}
