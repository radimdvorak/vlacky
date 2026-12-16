<#
.SYNOPSIS
Změří profily testovacího runneru sekvenčně a uloží JSON s časy a offsety.

.DESCRIPTION
Spouští tests/run.ps1 v zadaném worktree (výchozí je tento repozitář) vždy
sekvenčně po jednom běhu, bez paralelních měření. Výstup neobsahuje osobní
cesty ani jména stroje. Pro starší runner bez StartOffsetSeconds je pořadí
a offsety rekonstruováno z pořadí sad a naměřených časů (OffsetsSource).

.PARAMETER Worktree
Kořen worktree, jehož tests/run.ps1 se má měřit. Výchozí je kořen tohoto repa.

.PARAMETER Revision
Nepovinná očekávaná revize (prefix nebo plný SHA); skript ověří, že HEAD
worktree ji odpovídá.

.PARAMETER Profile
Název profilu nebo více profilů k postupnému změření (výchozí Full).

.PARAMETER Suite
Nepovinný vlastní seznam sad v přesném pořadí pro run.ps1 -Suite. Použij
např. pro změření starého pořadí bez zásahu do kódu. Lze použít jen s jedním
profilem.

.PARAMETER Jobs
Počet workerů předaný run.ps1 (výchozí 3).

.PARAMETER Repeat
Počet opakování každé konfigurace (výchozí 1).

.PARAMETER TimeoutSeconds
Přepis limitů předaný run.ps1 (výchozí 600).

.PARAMETER Godot
Volitelná cesta k enginu; předá se run.ps1 jako -Godot.

.PARAMETER Out
Výstupní JSON. Bez něj se JSON vypíše na standardní výstup.

.PARAMETER Label
Volitelný štítek konfigurace uložený do každého běhu.
#>
[CmdletBinding()]
param(
    [string]$Worktree = (Split-Path -Parent $PSScriptRoot),
    [string]$Revision = '',
    [string[]]$Profile = @('Full'),
    [string[]]$Suite = @(),
    [ValidateRange(1, 4)]
    [int]$Jobs = 3,
    [ValidateRange(1, 100)]
    [int]$Repeat = 1,
    [ValidateRange(0, 600)]
    [int]$TimeoutSeconds = 600,
    [string]$Godot = '',
    [string]$Out = '',
    [string]$Label = ''
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\provenance-common.ps1"

function Invoke-Git([string[]]$arguments, [string]$directory) {
    try {
        $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $git) { return $null }
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $output = & $git.Source -C $directory @arguments 2>$null
            if ($LASTEXITCODE -ne 0) { return $null }
            return (($output | ForEach-Object { [string]$_ }) -join "`n")
        } finally {
            $ErrorActionPreference = $previousPreference
        }
    } catch {
        return $null
    }
}

function Resolve-Godot([string]$explicit) {
    if ($explicit) { return $explicit }
    if ($env:GODOT_CONSOLE) { return $env:GODOT_CONSOLE }
    $user = [Environment]::GetEnvironmentVariable('GODOT_CONSOLE', 'User')
    if ($user) { return $user }
    $cmd = Get-Command godot, godot4 -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    throw 'Godot nebyl nalezen (nastav GODOT_CONSOLE nebo předej -Godot).'
}

function Get-ProfileSuites([string]$runnerPath, [string]$profileName) {
    $list = & $runnerPath -List 2>&1
    foreach ($line in @($list)) {
        $text = [string]$line
        if ($text -match ('^' + [regex]::Escape($profileName) + ':\s*(.*)$')) {
            $value = $Matches[1]
            $value = [regex]::Replace($value, '\s*\([^)]*\)\s*$', '')
            return @($value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        }
    }
    throw "Profil '$profileName' nebyl v -List nalezen."
}

function Reconstruct-Offsets($suites, [string[]]$launchOrder, [int]$workers) {
    $byName = @{}
    $durations = @{}
    foreach ($suiteItem in @($suites)) {
        $name = [string]$suiteItem.Name
        $byName[$name] = $suiteItem
        $durations[$name] = [double]$suiteItem.Seconds
    }
    $free = [Collections.Generic.List[double]]::new()
    for ($i = 0; $i -lt $workers; $i++) { $free.Add(0.0) }
    $records = [Collections.Generic.List[object]]::new()
    $order = 0
    foreach ($name in $launchOrder) {
        if (-not $byName.ContainsKey($name)) { throw "Sada '$name' chybí ve results.json." }
        $order++
        $worker = 0
        for ($i = 1; $i -lt $workers; $i++) {
            if ($free[$i] -lt $free[$worker] - 0.000001) { $worker = $i }
        }
        $start = $free[$worker]
        $end = $start + $durations[$name]
        $free[$worker] = $end
        $suiteItem = $byName[$name]
        $records.Add([pscustomobject][ordered]@{
            Name = $name
            Mode = [string]$suiteItem.Mode
            Passed = [bool]$suiteItem.Passed
            Checks = [int]$suiteItem.Checks
            Seconds = [math]::Round($durations[$name], 3)
            StartOffsetSeconds = [math]::Round($start, 3)
            EndOffsetSeconds = [math]::Round($end, 3)
            Worker = $worker + 1
            Order = $order
            TimedOut = [bool]$suiteItem.TimedOut
            ExitCode = $suiteItem.ExitCode
            ScriptErrors = [bool]$suiteItem.ScriptErrors
        })
    }
    return $records.ToArray()
}

if ($Suite.Count -gt 0 -and $Profile.Count -gt 1) {
    throw '-Suite lze použít jen s jedním profilem.'
}
$worktreePath = (Resolve-Path -LiteralPath $Worktree).Path
$runnerPath = Join-Path $worktreePath 'tests\run.ps1'
if (-not (Test-Path -LiteralPath $runnerPath)) { throw "Chybí $runnerPath" }
$sourceProvenance = Get-SourceProvenance -ProjectRoot $worktreePath
$head = $sourceProvenance.Commit
if ($null -eq $head) { throw "Worktree $worktreePath není git repozitář." }
if ($Revision) {
    $expected = Invoke-Git @('rev-parse', ($Revision + '^{commit}')) $worktreePath
    if ($null -eq $expected) { throw "Revizi '$Revision' nelze přečíst." }
    $expected = $expected.Trim()
    if ($head -ne $expected) {
        throw ("Worktree HEAD {0} neodpovídá požadované revizi {1} ({2})." -f $head, $Revision, $expected)
    }
}
$dirty = $sourceProvenance.Dirty
$godotPath = Resolve-Godot $Godot
$version = $null
try {
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $versionLine = & $godotPath --version 2>$null | Select-Object -First 1
        if ($null -ne $versionLine) { $version = ([string]$versionLine).Trim() }
    } finally {
        $ErrorActionPreference = $previousPreference
    }
} catch {
    $version = $null
}
$provenanceStatus = $sourceProvenance.Status
$provenanceReason = $sourceProvenance.Reason
if ($null -eq $version) {
    $provenanceStatus = 'unverified'
    $provenanceReason = if ($provenanceReason) { "$provenanceReason; Godot version unavailable" } else { 'Godot version unavailable' }
}
$runs = [Collections.Generic.List[object]]::new()
$startedAt = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [Globalization.CultureInfo]::InvariantCulture)
foreach ($profileName in $Profile) {
    $launchOrder = if ($Suite.Count -gt 0) { @($Suite) } else { Get-ProfileSuites $runnerPath $profileName }
    $profileLabel = if ($Suite.Count -gt 0) { 'selected' } else { $profileName }
    for ($iteration = 1; $iteration -le $Repeat; $iteration++) {
        $suiteLabel = if ($Label) { $Label } else { "$profileName-j$Jobs" }
        Write-Output ("Měření {0} (opakování {1}/{2}, {3} workerů): {4}" -f $suiteLabel, $iteration, $Repeat, $Jobs, ($launchOrder -join ', '))
        $runnerArgs = @{}
        if ($Suite.Count -gt 0) { $runnerArgs['Suite'] = $Suite } else { $runnerArgs['Profile'] = $profileName }
        $runnerArgs['Jobs'] = $Jobs
        $runnerArgs['TimeoutSeconds'] = $TimeoutSeconds
        if ($Godot) { $runnerArgs['Godot'] = $Godot }
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $output = & $runnerPath @runnerArgs 2>&1
        $runnerExit = $LASTEXITCODE
        $watch.Stop()
        $lines = @($output | ForEach-Object { [string]$_ })
        foreach ($line in $lines) { Write-Output $line }
        $reportPath = $null
        foreach ($line in $lines) {
            $plain = [regex]::Replace($line, '\x1b\[[0-9;]*[A-Za-z]', '')
            if ($plain -match '^Report:\s*(.+)$') { $reportPath = $Matches[1].Trim() }
        }
        if (-not $reportPath -or -not (Test-Path -LiteralPath $reportPath)) {
            throw "Nebyl nalezen results.json z výstupu runneru (exit $runnerExit)."
        }
        $report = [IO.File]::ReadAllText($reportPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
        $rawSuites = @($report.Suites)
        $measuredOffsets = ($rawSuites.Count -gt 0 -and $null -ne $rawSuites[0].PSObject.Properties['StartOffsetSeconds'])
        $suiteRecords = if ($measuredOffsets) {
            $ordered = @($rawSuites | Sort-Object { [int]$_.Order })
            $list = [Collections.Generic.List[object]]::new()
            foreach ($suiteItem in $ordered) {
                $list.Add([pscustomobject][ordered]@{
                    Name = [string]$suiteItem.Name
                    Mode = [string]$suiteItem.Mode
                    Passed = [bool]$suiteItem.Passed
                    Checks = [int]$suiteItem.Checks
                    Seconds = [math]::Round([double]$suiteItem.Seconds, 3)
                    StartOffsetSeconds = [math]::Round([double]$suiteItem.StartOffsetSeconds, 3)
                    EndOffsetSeconds = [math]::Round([double]$suiteItem.EndOffsetSeconds, 3)
                    Worker = [int]$suiteItem.Worker
                    Order = [int]$suiteItem.Order
                    TimedOut = [bool]$suiteItem.TimedOut
                    ExitCode = $suiteItem.ExitCode
                    ScriptErrors = [bool]$suiteItem.ScriptErrors
                })
            }
            $list.ToArray()
        } else {
            Reconstruct-Offsets $rawSuites $launchOrder $Jobs
        }
        $wall = [double]$report.Seconds
        if ($wall -le 0) { $wall = $watch.Elapsed.TotalSeconds }
        $sumWork = 0.0
        $checks = 0
        $failed = 0
        $maxEnd = 0.0
        foreach ($suiteItem in @($suiteRecords)) {
            $sumWork += [double]$suiteItem.Seconds
            $checks += [int]$suiteItem.Checks
            if (-not [bool]$suiteItem.Passed) { $failed++ }
            if ([double]$suiteItem.EndOffsetSeconds -gt $maxEnd) { $maxEnd = [double]$suiteItem.EndOffsetSeconds }
        }
        $utilization = if ($wall -gt 0 -and $Jobs -gt 0) { $sumWork / ($wall * $Jobs) } else { 0.0 }
        $effectiveRunSource = Get-SourceProvenanceAfterRun -Start $sourceProvenance -ProjectRoot $worktreePath
        $runStatus = $effectiveRunSource.Status
        $runReason = $effectiveRunSource.Reason
        if ($null -eq $version) {
            $runStatus = 'unverified'
            $runReason = if ($runReason) { "$runReason; Godot version unavailable" } else { 'Godot version unavailable' }
        }
        $runs.Add([pscustomobject][ordered]@{
            Label = $suiteLabel
            Profile = $profileLabel
            LaunchOrder = @($launchOrder)
            Jobs = $Jobs
            Repeat = $iteration
            TimeoutSeconds = $TimeoutSeconds
            Commit = $head
            Dirty = $dirty
            DiffHash = $effectiveRunSource.DiffHash
            ProvenanceStatus = $runStatus
            ProvenanceReason = $runReason
            GodotVersion = $version
            WallSeconds = [math]::Round($wall, 3)
            SumWorkSeconds = [math]::Round($sumWork, 3)
            Utilization = [math]::Round($utilization, 4)
            CriticalPathSeconds = [math]::Round($maxEnd, 3)
            OffsetsSource = if ($measuredOffsets) { 'results.json' } else { 'reconstructed-fcfs' }
            Checks = $checks
            FailedSuites = $failed
            ExitCode = $runnerExit
            Suites = @($suiteRecords)
        })
    }
}
$document = [ordered]@{
    Format = 'vlacky-test-measurements/1'
    Commit = $head
    Dirty = $dirty
    DiffHash = $sourceProvenance.DiffHash
    ProvenanceStatus = $provenanceStatus
    ProvenanceReason = $provenanceReason
    GodotVersion = $version
    StartedAtUtc = $startedAt
    WorktreeLabel = $(if ($Revision) { $Revision } else { 'worktree' })
    Runs = @($runs.ToArray())
}
$json = $document | ConvertTo-Json -Depth 8
if ($Out) {
    $outDir = Split-Path -Parent $Out
    if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { [IO.Directory]::CreateDirectory($outDir) | Out-Null }
    [IO.File]::WriteAllText($Out, $json, [Text.UTF8Encoding]::new($false))
    Write-Output ("Uloženo: {0}" -f $Out)
} else {
    Write-Output $json
}
