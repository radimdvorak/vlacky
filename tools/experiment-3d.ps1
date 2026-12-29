[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT_CONSOLE,
    [string]$WorldFile,
    [ValidateSet("demo","regular","stress","village","town","waterside")][string]$Fixture = "demo",
    [switch]$Test,
    [switch]$Benchmark,
    [switch]$CpuCost,
    [ValidateRange(30, 900)][int]$TimeoutSeconds = 180,
    [switch]$FixedStep,
    [switch]$Capture,
    [switch]$Silent,
    [switch]$Wait,
    [ValidateSet('gl_compatibility','mobile','forward_plus')][string]$RenderingMethod = '',
    [ValidateRange(0,4)][double]$FixedFactor = 0,
    [switch]$Uncapped,
    # A/B capture: draw every person as look 0 while the saved world keeps its looks.
    [switch]$ReferencePeople,
    # A/B people: only the views where people are visible plus the crowd view.
    [switch]$PeopleOnly,
    # Full gameplay profile (map, parking, depot, near, cab, driver, driver_fog).
    [switch]$Gameplay,
    # Include platform crowd & 2D crowd views in -Gameplay.
    [switch]$IncludeCrowd,
    # Enable per-script CPU/draw/queue_redraw diagnostics and viewport CPU/GPU split.
    [switch]$ScriptDiag,
    # Measure 2D <-> 3D switch latency after the run.
    [switch]$SwitchDiag,
    # Dedicated post-3D 2D cycle probe (one-shot switch costs, memory before/after/reset, ground shadows tail).
    [switch]$Post3dDiag,
    # Existing specialized scene profiles with gardens, playgrounds or stream boats.
    [switch]$GameplayGarden,
    [switch]$GameplayPlayground,
    [switch]$GameplayBoatStreams,
    # A/B display mode, display only: C (reference, every person look 0) or D (production).
    # The removed diagnostic variants are reproducible from revision f460d25.
    [ValidatePattern('^(?i)(C|D|REFERENCE)?$')][string]$CharacterVariant = '',
    # Add all five animal species to the benchmark platform.
    [switch]$AnimalCrowd,
    # Subset of gameplay/people views (map, parking, depot, near, cab, driver, driver_fog, crowd, crowd_2d, animal_eye).
    [ValidateSet('map','parking','depot','near','cab','driver','driver_fog','crowd','crowd_2d','animal_eye')][string[]]$PeopleViews = @(),
    # Override measured seconds per view (0 = profile default).
    [ValidateRange(0,120)][double]$MeasureSeconds = 0,
    # Live scenarios measured over the full gameplay view set:
    # S1 one playground, S2 six playgrounds, S3 four sailing boats, S4 combined live world,
    # S5 inhabited houses with chimneys, Christmas and moving locomotives (2D smoke).
    [ValidateSet('S1','S2','S3','S4','S5')][string]$Scenario = '',
    # Diagnostic 3D render scale (fill versus vertex cost); 1 = full resolution.
    [ValidateRange(0.25,1.0)][double]$RenderScale = 1.0,
    # Benchmark A/B of the performance fixes: '' = production (all), 0, O1, O2, B1A, B1B, B1C, B1D, or a combination.
    [ValidatePattern('^$|^(?i)(0|NONE|(?:O1|O2|B1A|B1B|B1C|B1D)(?:\+(?:O1|O2|B1A|B1B|B1C|B1D))*)$')][string]$PerfFixes = '',
    # Diagnostic frame-guard switch for A/B: on = production, off = fixed 3D resolution.
    [ValidateSet('on','off')][string]$FrameGuard = 'on',
    # Optional steady-state window: case summary gets `steady` for frames at or after N seconds.
    [ValidateRange(0,600)][double]$SteadyFromSeconds = 0,
    # E5: live gameplay stress world with the hitch recorder (near and cab).
    [switch]$HitchGameplay,
    [switch]$HitchNoProbes,
    [ValidateRange(1,1000)][double]$HitchThreshold = 0,
    [ValidateRange(1,1000)][double]$HitchMinorThreshold = 0,
    [ValidateRange(1,600)][double]$HitchSeconds = 0,
    [ValidateSet('near','cab','both')][string]$HitchViews = 'both',
    # VII-A one-factor hitch switches (defaults are production).
    [ValidateSet('','off','on')][string]$HitchShadows = '',
    [ValidateSet('','0','8','16','32')][string]$HitchWalkLimit = '',
    [switch]$HitchTrafficOff,
    [ValidateRange(0.25,1.0)][double]$HitchViewportScale = 1.0,
    # Astronomical-sky A/B for hitch_gameplay (empty keeps fixture defaults):
    # light phase, sky mode and star renderer, one run per combination.
    [ValidateSet('','day','evening','night')][string]$SkyBenchPhase = '',
    [ValidateSet('','classic','astronomical')][string]$SkyBenchMode = '',
    [ValidateSet('','auto','shader','standard')][string]$SkyBenchRenderer = '',
    # Optional fixed sky instant (YYYY-MM-DDTHH:MM[:SS]) for the A/B, e.g.
    # placing the Moon above or below the horizon at night.
    [string]$SkyBenchDatetime = '',
    # Astronomical Sky III deep-sky toggles (empty keeps production).
    [ValidateSet('','on','off')][string]$SkyBenchMilkyWay = '',
    [ValidateSet('','on','off')][string]$SkyBenchPlanets = '',
    # Spoken sky names in the Sky Explorer scenarios (empty keeps the world's preference).
    [ValidateSet('','on','off')][string]$SkyBenchVoice = '',
    # Etapa IV Sky Explorer harness scenario (hitch_gameplay, near view):
    # scripted planetarium/telescope run through the public game APIs.
    [ValidateSet('','lines','leo','all_art','lookaround','reselect','telescope_moon','telescope_jupiter','telescope_saturn_detail','atlas_markers_off','atlas_markers_symbols','atlas_markers_names','atlas_open','atlas_glide','atlas_telescope','atlas_telescope_true','atlas_telescope_uranus','atlas_telescope_neptune_true','telescope_free','balloon_night','balloon_flight','sun_day','solar_filter','solar_eclipse','balloon_return')][string]$SkyExplorerScenario = ''
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\perf-fixes.ps1"
. "$PSScriptRoot\pc-benchmark-common.ps1"
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'tests\godot-import.ps1')
# The pattern ignores case; the request and the variant check use upper case.
if ($CharacterVariant) { $CharacterVariant = $CharacterVariant.ToUpperInvariant() }
# ValidateSet is case-insensitive; the CLI argument and the report use lower case.
$FrameGuard = $FrameGuard.ToLowerInvariant()
$projectRoot = Split-Path -Parent $PSScriptRoot
if ($Benchmark) { Assert-ProjectNotBusy $projectRoot }
if (-not $Godot) {
    $configPath = Join-Path $env:LOCALAPPDATA 'Vlacky\android-tools.json'
    if (Test-Path -LiteralPath $configPath) { $Godot = (Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json).Godot }
}
if (-not $Godot) { $Godot = Get-Command godot, godot4 -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source }
if (-not $Godot) { throw 'Předejte -Godot nebo nastavte GODOT_CONSOLE.' }
$Godot = (Get-Command $Godot -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
# The console wrapper starts the GUI process and can exit before it finishes, so a
# benchmark waits on the GUI executable itself.
if ($Benchmark -and $Godot -match '_console\.exe$') {
    $gui = $Godot -replace '_console\.exe$', '.exe'
    if (Test-Path -LiteralPath $gui) { $Godot = $gui }
}
if ($Capture) { $Test = $true }
if ($Test -and $Benchmark) { throw 'Vyberte -Test nebo -Benchmark.' }
if ($Test -and $Benchmark) { throw 'Vyberte -Test nebo -Benchmark.' }
if ($Test -and $WorldFile) { throw 'Regresní test používá vlastní demo; -WorldFile je pro ruční prohlídku.' }
# These run before the project import so an invalid invocation fails fast instead
# of spending a minute importing a scene that would ignore the flags anyway.
if ($CpuCost -and -not $Benchmark) { throw '-CpuCost je součástí benchmarku; přidejte -Benchmark (jinak ho scéna ignoruje).' }
if ($PeopleViews.Count -and -not ($PeopleOnly -or $Gameplay -or $Scenario)) { throw '-PeopleViews vybírá pohledy z -PeopleOnly, -Gameplay nebo -Scenario; přidejte jeden z nich.' }
if ($PeopleOnly -and -not $Benchmark) { throw '-PeopleOnly je součástí benchmarku; přidejte -Benchmark.' }
if ($Gameplay -and -not $Benchmark) { throw '-Gameplay je součástí benchmarku; přidejte -Benchmark.' }
if ($PeopleOnly -and ($Gameplay -or $GameplayGarden -or $GameplayPlayground -or $GameplayBoatStreams)) { throw 'Vyberte pouze jeden profil.' }
if (@($Gameplay,$GameplayGarden,$GameplayPlayground,$GameplayBoatStreams | Where-Object { $_ }).Count -gt 1) { throw 'Vyberte pouze jeden gameplay profil.' }
if ($Scenario -and ($Gameplay -or $GameplayGarden -or $GameplayPlayground -or $GameplayBoatStreams -or $PeopleOnly)) { throw 'Scénář se kombinuje jen s -Benchmark a -Fixture, ne s jiným profilem.' }
if ($Scenario -and -not $Benchmark) { throw '-Scenario je součástí benchmarku; přidejte -Benchmark.' }
if ($SteadyFromSeconds -gt 0 -and -not $Benchmark) { throw '-SteadyFromSeconds je součástí benchmarku; přidejte -Benchmark.' }
if ($Scenario -and $Fixture -eq 'demo') { throw 'Scénáře vyžadují -Fixture regular nebo stress.' }
if ($HitchGameplay -and -not $Benchmark) { throw '-HitchGameplay je součástí benchmarku; přidejte -Benchmark.' }
if ($HitchGameplay -and ($Gameplay -or $PeopleOnly -or $Scenario -or $GameplayGarden -or $GameplayPlayground -or $GameplayBoatStreams)) { throw 'Vyberte pouze jeden profil.' }
if ($HitchGameplay -and $Fixture -eq 'demo') { throw 'hitch_gameplay vyžaduje -Fixture regular nebo stress.' }
if ($HitchNoProbes -and -not $HitchGameplay) { throw '-HitchNoProbes platí jen s -HitchGameplay.' }
if (-not $HitchGameplay -and ($HitchThreshold -gt 0 -or $HitchMinorThreshold -gt 0 -or $HitchSeconds -gt 0 -or $HitchViews -ne 'both')) { throw 'Hitch parametry platí jen s -HitchGameplay.' }
if (-not $HitchGameplay -and ($HitchShadows -or $HitchWalkLimit -ne '' -or $HitchTrafficOff -or $HitchViewportScale -lt 1.0)) { throw 'Hitch přepínače platí jen s -HitchGameplay.' }
if (-not $HitchGameplay -and ($SkyBenchPhase -or $SkyBenchMode -or $SkyBenchRenderer -or $SkyBenchDatetime -or $SkyBenchMilkyWay -or $SkyBenchPlanets)) { throw '-SkyBenchPhase/-SkyBenchMode/-SkyBenchRenderer/-SkyBenchDatetime/-SkyBenchMilkyWay/-SkyBenchPlanets platí jen s -HitchGameplay.' }
if ($SkyExplorerScenario -and -not $HitchGameplay) { throw '-SkyExplorerScenario platí jen s -HitchGameplay.' }
$SkyExplorerScenario = $SkyExplorerScenario.ToLowerInvariant()
$SkyBenchPhase = $SkyBenchPhase.ToLowerInvariant()
$SkyBenchMode = $SkyBenchMode.ToLowerInvariant()
$SkyBenchMilkyWay = $SkyBenchMilkyWay.ToLowerInvariant()
$SkyBenchPlanets = $SkyBenchPlanets.ToLowerInvariant()
$SkyBenchVoice = $SkyBenchVoice.ToLowerInvariant()
if ($SkyBenchVoice -and -not $SkyExplorerScenario) { throw '-SkyBenchVoice platí jen s -SkyExplorerScenario.' }
$SkyBenchRenderer = $SkyBenchRenderer.ToLowerInvariant()
if ($HitchGameplay -and $RenderScale -lt 1.0) { throw '-RenderScale pro hitch_gameplay nepoužívejte; použijte -HitchViewportScale (fyzický rozměr viewportu).' }
if ($ReferencePeople -and $CharacterVariant -and $CharacterVariant -notin @('C','REFERENCE')) { throw '-ReferencePeople je alias varianty C; nekombinujte ho s variantou D.' }
if ($PerfFixes) { $PerfFixes = Get-CanonicalPerfFixes $PerfFixes }
if ($CpuCost -and $FixedStep) { throw '-CpuCost měří skutečný čas a nelze ho kombinovat s -FixedStep.' }
$runStartedAt = [DateTime]::UtcNow
$sourceProvenance = Get-SourceProvenance -ProjectRoot $projectRoot
$directory = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-3d-pc-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $directory | Out-Null
# First import in a fresh worktree. Normal game and project settings are not changed.
$importOut = Join-Path $directory 'import.out'
$importErr = Join-Path $directory 'import.err'
$importTracked = Start-TrackedProcess @{ FilePath = $Godot; ArgumentList = @('--headless','--path',('"{0}"' -f $projectRoot),'--editor','--import'); WindowStyle = 'Hidden'; RedirectStandardOutput = $importOut; RedirectStandardError = $importErr }
$import = $importTracked.Process
$importExited = $false
$importDeadline = [DateTime]::UtcNow.AddSeconds(60)
while ($true) {
    if ($import.HasExited) { $importExited = $true; break }
    if ([DateTime]::UtcNow -ge $importDeadline) { break }
    Update-TrackedProcess $importTracked
    if ($import.WaitForExit(200)) { $importExited = $true; break }
}
if (-not $importExited) {
    $null = Stop-TrackedProcess $importTracked -TimeoutMilliseconds 5000
    $import.Dispose()
    throw "Import překročil limit. Logy: $directory"
}
$importExit = $import.ExitCode
$importStopped = Stop-TrackedProcess $importTracked -TimeoutMilliseconds 5000
if (-not $importStopped) { Write-Warning ("Import process tree (PID {0}) could not be confirmed stopped." -f $import.Id) }
$import.Dispose()
if ($importExit -ne 0 -or ([IO.File]::ReadAllText($importErr) -match 'SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store)')) { throw "Import selhal. Logy: $directory" }
$arguments = @('--path',('"{0}"' -f $projectRoot),'--log-file',('"{0}"' -f (Join-Path $directory 'engine.log')))
if ($RenderingMethod) { $arguments += @('--rendering-method', $RenderingMethod) }
if ($Test -or $Benchmark -or $Silent) { $arguments += @('--audio-driver','Dummy') }
if ($Benchmark) {
    $arguments += @('--script','res://experiments/view3d/benchmark.gd')
} elseif ($Test) {
    if (-not $Capture) { $arguments += '--headless' }
    $arguments += @('--script','res://experiments/view3d/smoke_test.gd')
} else { $arguments += 'res://experiments/view3d/experiment.tscn' }
$userArguments = @(('"--fixture={0}"' -f $Fixture))
if ($WorldFile) {
    $original = (Resolve-Path -LiteralPath $WorldFile -ErrorAction Stop).Path
    $snapshot = Join-Path $directory 'world-snapshot.json'
    Copy-Item -LiteralPath $original -Destination $snapshot
    $userArguments += ('"--world={0}"' -f $snapshot)
}
if ($FixedStep) { $userArguments += "--fixed-step" }
if ($CpuCost) { $userArguments += "--cpu-cost" }
if ($FixedFactor -gt 0) { $userArguments += ('"--fixed-factor={0}"' -f $FixedFactor) }
if ($Uncapped) { $userArguments += "--uncapped" }
if ($ReferencePeople) { $userArguments += "--character-reference" }
if ($CharacterVariant) { $userArguments += ('"--character-variant={0}"' -f $CharacterVariant) }
if ($AnimalCrowd) { $userArguments += "--animal-crowd" }
if ($PeopleViews.Count) { $userArguments += ('"--people-views={0}"' -f ($PeopleViews -join ',')) }
if ($PerfFixes) { $userArguments += ('"--perf-fixes={0}"' -f $PerfFixes) }
if ($RenderScale -lt 1.0) { $userArguments += ('"--render-scale={0}"' -f $RenderScale.ToString([Globalization.CultureInfo]::InvariantCulture)) }
$userArguments += ('"--frame-guard={0}"' -f $FrameGuard)
if ($PeopleOnly) { $userArguments += "--people-only" }
if ($Gameplay) { $userArguments += "--gameplay" }
if ($Scenario) { $userArguments += ('"--scenario={0}"' -f $Scenario) }
if ($HitchGameplay) {
    $userArguments += '--hitch-gameplay'
    if ($HitchNoProbes) { $userArguments += '--hitch-no-probes' }
    if ($HitchThreshold -gt 0) { $userArguments += ('"--hitch-threshold={0}"' -f $HitchThreshold.ToString([Globalization.CultureInfo]::InvariantCulture)) }
    if ($HitchMinorThreshold -gt 0) { $userArguments += ('"--hitch-minor-threshold={0}"' -f $HitchMinorThreshold.ToString([Globalization.CultureInfo]::InvariantCulture)) }
    if ($HitchSeconds -gt 0) { $userArguments += ('"--hitch-seconds={0}"' -f $HitchSeconds.ToString([Globalization.CultureInfo]::InvariantCulture)) }
    if ($HitchViews -ne 'both') { $userArguments += ('"--hitch-views={0}"' -f $HitchViews) }
    if ($SkyBenchPhase) { $userArguments += ('"--sky-bench-phase={0}"' -f $SkyBenchPhase) }
    if ($SkyBenchMode) { $userArguments += ('"--sky-bench-mode={0}"' -f $SkyBenchMode) }
    if ($SkyBenchRenderer) { $userArguments += ('"--sky-bench-renderer={0}"' -f $SkyBenchRenderer) }
    if ($SkyBenchDatetime) { $userArguments += ('"--sky-bench-datetime={0}"' -f $SkyBenchDatetime) }
    if ($SkyBenchMilkyWay) { $userArguments += ('"--sky-bench-milky-way={0}"' -f $SkyBenchMilkyWay) }
    if ($SkyBenchPlanets) { $userArguments += ('"--sky-bench-planets={0}"' -f $SkyBenchPlanets) }
    if ($SkyBenchVoice) { $userArguments += ('"--sky-bench-voice={0}"' -f $SkyBenchVoice) }
    if ($SkyExplorerScenario) { $userArguments += ('"--sky-explorer-scenario={0}"' -f $SkyExplorerScenario) }
    if ($HitchShadows) { $userArguments += ('"--hitch-shadows={0}"' -f $HitchShadows) }
    if ($HitchWalkLimit -ne '') { $userArguments += ('"--hitch-walk-limit={0}"' -f $HitchWalkLimit) }
    if ($HitchTrafficOff) { $userArguments += '--hitch-traffic-off' }
    if ($HitchViewportScale -lt 1.0) { $userArguments += ('"--hitch-viewport-scale={0}"' -f $HitchViewportScale.ToString([Globalization.CultureInfo]::InvariantCulture)) }
    $userArguments += ('"--hitch-dir={0}"' -f $directory)
}
if ($GameplayGarden) { $userArguments += "--gameplay-garden" }
if ($GameplayPlayground) { $userArguments += "--gameplay-playground" }
if ($GameplayBoatStreams) { $userArguments += "--gameplay-boat-streams" }
if ($IncludeCrowd) { $userArguments += "--include-crowd" }
if ($ScriptDiag) { $userArguments += "--script-diag" }
if ($SwitchDiag) { $userArguments += "--switch-diag" }
if ($Post3dDiag) { $userArguments += "--post3d-diag" }
if ($MeasureSeconds -gt 0) { $userArguments += ('"--seconds={0}"' -f $MeasureSeconds.ToString([Globalization.CultureInfo]::InvariantCulture)) }
if ($SteadyFromSeconds -gt 0) { $userArguments += ('"--steady-from={0}"' -f $SteadyFromSeconds.ToString([Globalization.CultureInfo]::InvariantCulture)) }
if ($Benchmark) { $userArguments += ('"--report={0}"' -f (Join-Path $directory 'pc-frame-comparison.json')) }
if ($Capture) { $userArguments += ('"--capture={0}"' -f $directory) }
if ($userArguments.Count) { $arguments += @('--') + $userArguments }
$start = @{ FilePath=$Godot; ArgumentList=$arguments; WorkingDirectory=$projectRoot; PassThru=$true; RedirectStandardOutput=(Join-Path $directory 'run.out'); RedirectStandardError=(Join-Path $directory 'run.err') }
if ($Test -or $Benchmark) { $start.WindowStyle = 'Hidden' }
$guardedRun = $Test -or $Benchmark -or $Wait
$runTracked = $null
if ($guardedRun) {
    $runTracked = Start-TrackedProcess $start
    $process = $runTracked.Process
} else {
    # A detached interactive window must outlive the launcher; it cannot use a job handle
    # bound to this PowerShell process.
    $process = Start-Process @start
    $null = $process.Handle
}
Write-Output "3D experiment PC: $projectRoot"
if ($RenderingMethod) { Write-Output "Renderer: $RenderingMethod" }
if ($FixedFactor -gt 0) { Write-Output "Fixed picture factor: $FixedFactor" }
Write-Output "Logy a případné snímky: $directory"
Write-Output "Proces: $($process.Id)"
if ($WorldFile) { Write-Output 'Běží kopie světa bez ukládání. Původní soubor se nemění.' }
if ($Test -or $Benchmark -or $Wait) {
    $limitMilliseconds = if ($Benchmark) { $TimeoutSeconds * 1000 } else { 60000 }
    if ($Test -or $Benchmark) {
        $runExited = $false
        $runDeadline = [DateTime]::UtcNow.AddMilliseconds($limitMilliseconds)
        while ($true) {
            if ($process.HasExited) { $runExited = $true; break }
            if ([DateTime]::UtcNow -ge $runDeadline) { break }
            Update-TrackedProcess $runTracked
            if ($process.WaitForExit(250)) { $runExited = $true; break }
        }
        if (-not $runExited) {
            $null = Stop-TrackedProcess $runTracked -TimeoutMilliseconds 5000
            $process.Dispose()
            throw "Test překročil limit. Logy: $directory"
        }
    } else {
        while (-not $process.HasExited) {
            Update-TrackedProcess $runTracked
            Start-Sleep -Milliseconds 250
        }
    }
    $process.WaitForExit()
    $runExitCode = $process.ExitCode
    $runStopped = Stop-TrackedProcess $runTracked -TimeoutMilliseconds 5000
    if (-not $runStopped) { Write-Warning ("Experiment process tree (PID {0}) could not be confirmed stopped." -f $process.Id) }
    $stdout = [IO.File]::ReadAllText((Join-Path $directory 'run.out'))
    $stderr = [IO.File]::ReadAllText((Join-Path $directory 'run.err'))
    $process.Dispose()
    Write-Output $stdout
    if ($runExitCode -ne 0 -or $stderr -match 'SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store)') { throw "Experiment selhal. $stderr Logy: $directory" }
    if ($Benchmark) {
        # The report must prove which guard arm was measured; an older harness
        # without the switch would otherwise silently keep the guard on.
        $reportFile = Join-Path $directory 'pc-frame-comparison.json'
        if (-not (Test-Path -LiteralPath $reportFile)) { throw "Chybí report měření: $directory" }
        $report = Get-Content -LiteralPath $reportFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($report.frame_guard -ne $FrameGuard) { throw "Report neběžel s frame guard $FrameGuard (má '$($report.frame_guard)'): $directory" }
        if ($FrameGuard -eq 'off') {
            $guarded = @($report.results | Where-Object { $null -eq $_.guard_level -or $_.guard_level -ne 0 })
            if ($guarded.Count) { throw "Frame guard nebyl vypnutý ve všech případech: $directory" }
            $wrongScale = @($report.results | Where-Object { [Math]::Abs([double]$_.render_scale - $RenderScale) -gt 0.001 })
            if ($wrongScale.Count) { throw "Měření neběželo na render scale $RenderScale`: $directory" }
        }
        if ($HitchGameplay) {
            if ($report.hitch.traffic_paused -ne [bool]$HitchTrafficOff) { throw "Hitch traffic pause mismatch: $directory" }
            if ([Math]::Abs([double]$report.hitch.viewport_scale - $HitchViewportScale) -gt 0.001) { throw "Hitch neběžel s viewport scale $HitchViewportScale`: $directory" }
            if ($HitchWalkLimit -ne '' -and $report.hitch.walk_limit -ne [int]$HitchWalkLimit) { throw "Hitch neběžel s walk limitem $HitchWalkLimit`: $directory" }
            if ($HitchShadows -eq 'off' -and @($report.results | Where-Object { $_.shadows -ne $false }).Count) { throw "Hitch stíny nebyly vypnuté: $directory" }
            if ($SkyExplorerScenario) {
                if ($null -eq $report.hitch.PSObject.Properties['sky_explorer_scenario']) { throw "Build nepodporuje -SkyExplorerScenario (chybí sky_explorer_scenario v metadatech): $directory" }
                if ($report.hitch.sky_explorer_scenario -ne $SkyExplorerScenario) { throw "Scénář planetária neodpovídá ($($report.hitch.sky_explorer_scenario)): $directory" }
                if (-not $report.sky_explorer.ok) { throw "Scénář planetária $SkyExplorerScenario neběžel: $directory" }
                if ($SkyExplorerScenario -eq 'atlas_markers_off') {
                    if ($report.sky_explorer.markers_mode -ne 'off' -or [int]$report.sky_explorer.drawn_markers -ne 0) { throw "Atlas markers-off důkaz selhal (markers_mode=$($report.sky_explorer.markers_mode), drawn_markers=$($report.sky_explorer.drawn_markers)): $directory" }
                    if ($report.sky_explorer.atlas_opened -eq $true -or $report.sky_explorer.target_id) { throw "Atlas markers-off stav není čistý (atlas_opened=$($report.sky_explorer.atlas_opened), target_id=$($report.sky_explorer.target_id)): $directory" }
                }
                if ($SkyExplorerScenario -in @('atlas_markers_symbols', 'atlas_markers_names')) {
                    $expectedMode = if ($SkyExplorerScenario -eq 'atlas_markers_symbols') { 'symbols' } else { 'names' }
                    if ($report.sky_explorer.markers_mode -ne $expectedMode) { throw "Atlas markers režim neodpovídá (chci $expectedMode, mám $($report.sky_explorer.markers_mode)): $directory" }
                    if ($report.sky_explorer.drawn_marker_ids -notcontains $report.sky_explorer.target_id) { throw "Atlas markers scénář nekreslil značku pro svůj cíl ($($report.sky_explorer.target_id)): $directory" }
                }
                if ($SkyExplorerScenario -eq 'atlas_open') {
                    if ($report.sky_explorer.atlas_opened -ne $true -or $report.sky_explorer.target_id -ne 'planet:saturn' -or $report.sky_explorer.markers_mode -ne 'names') { throw "Atlas police důkaz selhal (atlas_opened=$($report.sky_explorer.atlas_opened), target_id=$($report.sky_explorer.target_id), markers_mode=$($report.sky_explorer.markers_mode)): $directory" }
                }
                if ($SkyExplorerScenario -eq 'atlas_glide') {
                    if ([int]$report.sky_explorer.glide_count -lt 5 -or $report.sky_explorer.glide_active_end -eq $true) { throw "Atlas glide důkaz selhal (glide_count=$($report.sky_explorer.glide_count), glide_active_end=$($report.sky_explorer.glide_active_end)): $directory" }
                    if ([double]$report.sky_explorer.glide_separation_deg -lt 45) { throw "Atlas glide cíle nejsou daleko od sebe (separace=$($report.sky_explorer.glide_separation_deg) deg): $directory" }
                }
                if ($SkyExplorerScenario -eq 'atlas_telescope' -and ($null -eq $report.sky_explorer.telescope -or -not $report.sky_explorer.telescope.active)) { throw "Atlas dalekohled se neotevřel: $directory" }
                if ($SkyExplorerScenario -eq 'atlas_telescope_true' -and ($null -eq $report.sky_explorer.telescope -or -not $report.sky_explorer.telescope.active -or $report.sky_explorer.telescope.detail -or -not $report.sky_explorer.telescope.detail_toggle)) { throw "Atlas dalekohled (true view) se neotevřel s přepínačem detailu: $directory" }
                if ($SkyExplorerScenario -eq 'telescope_free' -and ($null -eq $report.sky_explorer.telescope -or -not $report.sky_explorer.telescope.active -or $report.sky_explorer.telescope.target_id -ne '' -or $report.sky_explorer.telescope.detail -or $report.sky_explorer.telescope.detail_toggle -ne '')) { throw "Volný dalekohled se neotevřel bez cíle a bez přepínače: $directory" }
                if ($SkyExplorerScenario -eq 'atlas_telescope_uranus' -and ($null -eq $report.sky_explorer.telescope -or -not $report.sky_explorer.telescope.detail -or $report.sky_explorer.telescope.detail_body -ne 'uranus' -or -not $report.sky_explorer.telescope.outer_point_visible_in_eyepiece)) { throw "Atlas dalekohled (Uran) se neotevřel v detailu s kotoučem v okuláru: $directory" }
                if ($SkyExplorerScenario -eq 'atlas_telescope_neptune_true' -and ($null -eq $report.sky_explorer.telescope -or -not $report.sky_explorer.telescope.active -or $report.sky_explorer.telescope.detail -or $report.sky_explorer.telescope.detail_toggle -ne 'neptune' -or -not $report.sky_explorer.telescope.outer_point_visible_in_eyepiece)) { throw "Atlas dalekohled (Neptun, true view) se neotevřel s přepínačem a bodem v okuláru: $directory" }
                if ($SkyExplorerScenario -like 'telescope_*' -or $SkyExplorerScenario -in @('atlas_telescope', 'atlas_telescope_true', 'atlas_telescope_uranus', 'atlas_telescope_neptune_true', 'telescope_free')) {
                    # Vlastní důkaz místo globálního picture_colors prahu (ten
                    # PC wrapper jinak neuplatňuje a beze změny chování ho
                    # nepřidáváme): otevřený dalekohled, cíl nad horizontem
                    # a jasné vzorky hustě vzorkované v surovém 3D SubViewportu
                    # (před 2D překrytím rámečkem/clonou) v kruhu okuláru.
                    if ($null -eq $report.sky_explorer.telescope -or -not $report.sky_explorer.telescope.active) { throw "Scénář dalekohledu $SkyExplorerScenario neotevřel dalekohled: $directory" }
                    if ($null -eq $report.sky_explorer.PSObject.Properties['target_alt_deg'] -or $null -eq $report.sky_explorer.PSObject.Properties['eyepiece_bright']) { throw "Build nepodporuje důkaz okuláru dalekohledu (chybí target_alt_deg/eyepiece_bright): $directory" }
                    if ([double]$report.sky_explorer.target_alt_deg -le 0) { throw "Cíl dalekohledu není nad horizontem: $directory" }
                    # telescope_free aims at empty sky by design: its proof is
                    # no target/no toggle above, not a bright sample.
                    if ($SkyExplorerScenario -ne 'telescope_free' -and [int]$report.sky_explorer.eyepiece_bright -lt 1) { throw "Okulár dalekohledu nic jasného nevykreslil (eyepiece_bright=$($report.sky_explorer.eyepiece_bright)): $directory" }
                    if ($null -eq $report.sky_explorer.telescope_end -or $report.sky_explorer.telescope_end.sun_blocked) { throw "Clona dalekohledu byla při vzorkování okuláru zavřená (sun_blocked): $directory" }
                    if ($SkyExplorerScenario -in @('atlas_telescope_uranus', 'atlas_telescope_neptune_true') -and -not $report.sky_explorer.telescope_end.outer_point_visible_in_eyepiece) { throw "Vnější planeta nebyla při koncovém vzorkování vidět v okuláru (outer_point_visible_in_eyepiece): $directory" }
                }
            }
        }
    }
    if ($Benchmark -and $stdout -notmatch 'PC frame comparison complete') { throw 'Chybí úspěšný výsledek měření.' }
    if ($Benchmark) {
        $benchmarkConfig = [ordered]@{
            Script = 'tools/experiment-3d.ps1'
            Fixture = $Fixture
            WorldFileSupplied = [bool]$WorldFile
            CpuCost = [bool]$CpuCost
            FixedStep = [bool]$FixedStep
            Capture = [bool]$Capture
            Silent = [bool]$Silent
            RenderingMethod = $RenderingMethod
            FixedFactor = $FixedFactor
            Uncapped = [bool]$Uncapped
            ReferencePeople = [bool]$ReferencePeople
            PeopleOnly = [bool]$PeopleOnly
            Gameplay = [bool]$Gameplay
            IncludeCrowd = [bool]$IncludeCrowd
            ScriptDiag = [bool]$ScriptDiag
            SwitchDiag = [bool]$SwitchDiag
            Post3dDiag = [bool]$Post3dDiag
            GameplayGarden = [bool]$GameplayGarden
            GameplayPlayground = [bool]$GameplayPlayground
            GameplayBoatStreams = [bool]$GameplayBoatStreams
            CharacterVariant = $CharacterVariant
            AnimalCrowd = [bool]$AnimalCrowd
            PeopleViews = @($PeopleViews)
            MeasureSeconds = $MeasureSeconds
            SteadyFromSeconds = $SteadyFromSeconds
            Scenario = $Scenario
            RenderScale = $RenderScale
            PerfFixes = $PerfFixes
            FrameGuard = $FrameGuard
            HitchGameplay = [bool]$HitchGameplay
            HitchNoProbes = [bool]$HitchNoProbes
            HitchThreshold = $HitchThreshold
            HitchMinorThreshold = $HitchMinorThreshold
            HitchSeconds = $HitchSeconds
            HitchViews = $HitchViews
            HitchShadows = $HitchShadows
            HitchWalkLimit = $HitchWalkLimit
            HitchTrafficOff = [bool]$HitchTrafficOff
            HitchViewportScale = $HitchViewportScale
            SkyBenchPhase = $SkyBenchPhase
            SkyBenchMode = $SkyBenchMode
            SkyBenchRenderer = $SkyBenchRenderer
            SkyBenchDatetime = $SkyBenchDatetime
            SkyBenchMilkyWay = $SkyBenchMilkyWay
            SkyBenchPlanets = $SkyBenchPlanets
            SkyBenchVoice = $SkyBenchVoice
            SkyExplorerScenario = $SkyExplorerScenario
            TimeoutSeconds = $TimeoutSeconds
        }
        $effectiveSource = Get-SourceProvenanceAfterRun -Start $sourceProvenance -ProjectRoot $projectRoot
        $provenance = Get-PcBenchmarkProvenance -ProjectRoot $projectRoot -Godot $Godot -StartedAt $runStartedAt -FinishedAt ([DateTime]::UtcNow) -Kind 'pc-3d' -Configuration $benchmarkConfig -Device (Get-PcDeviceParameters -Report $report) -Source $effectiveSource
        $null = Write-BenchmarkProvenanceFile $directory $provenance
        Write-Output "Provenance: $($provenance.Status)$(if ($provenance.Reason) { ' (' + $provenance.Reason + ')' } else { '' })"
    }
    if ($Test -and $stdout -notmatch '3D experiment: \d+ checks, 0 failures') { throw 'Chybí úspěšný výsledek testu.' }
}
