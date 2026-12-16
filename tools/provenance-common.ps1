# Shared benchmark/test provenance helpers (schema vlacky-benchmark-provenance/1).
# Missing or unreliable information is always reported as unverified/unknown with a reason,
# never as an empty value that could be mistaken for a verified source identity.
$script:BenchmarkProvenanceFormat = 'vlacky-benchmark-provenance/1'

function Format-ProvenanceTimestamp {
    param([DateTime]$Time)
    return $Time.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [Globalization.CultureInfo]::InvariantCulture)
}

function Get-GodotVersionText {
    param([string]$Godot)
    if (-not $Godot) { return $null }
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $line = & $Godot --version 2>$null | Select-Object -First 1
        if ($null -ne $line -and -not [string]::IsNullOrWhiteSpace([string]$line)) { return ([string]$line).Trim() }
        return $null
    } catch {
        return $null
    } finally {
        $ErrorActionPreference = $previous
    }
}

function Invoke-ProvenanceGit {
    param([string[]]$Arguments, [string]$ProjectRoot, [string]$GitCommand = '')
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $name = if ($GitCommand) { $GitCommand } else { 'git' }
        $command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $command) {
            $detail = if ($GitCommand) { "git executable not found: $GitCommand" } else { 'git executable not found on PATH' }
            return [pscustomobject]@{ Ok = $false; Kind = 'git-unavailable'; Output = ''; Detail = $detail; Code = $null }
        }
        $output = @(& $command.Source -C $ProjectRoot @Arguments 2>&1 | ForEach-Object { "$_" })
        $code = $LASTEXITCODE
        if ($code -ne 0) {
            $detail = (@($output | Where-Object { $_ -and $_.Trim() }) -join ' ').Trim()
            return [pscustomobject]@{ Ok = $false; Kind = 'git-failed'; Output = ($output -join "`n"); Detail = $detail; Code = $code }
        }
        return [pscustomobject]@{ Ok = $true; Kind = ''; Output = (($output | ForEach-Object { [string]$_ }) -join "`n"); Detail = ''; Code = 0 }
    } catch {
        return [pscustomobject]@{ Ok = $false; Kind = 'git-failed'; Output = ''; Detail = $_.Exception.Message; Code = $null }
    } finally {
        $ErrorActionPreference = $previous
    }
}

function Get-SourceProvenance {
    param([string]$ProjectRoot = '.', [string]$GitCommand = '')
    $resolved = $ProjectRoot
    try { $resolved = (Resolve-Path -LiteralPath $ProjectRoot -ErrorAction Stop).Path } catch { }
    $commitResult = Invoke-ProvenanceGit @('rev-parse', 'HEAD') $resolved $GitCommand
    if (-not $commitResult.Ok) {
        $detail = if ($commitResult.Detail) { ": $($commitResult.Detail)" } else { '' }
        $reason = if ($commitResult.Kind -eq 'git-unavailable') {
            "git unavailable$detail"
        } else {
            "commit unavailable (git rev-parse HEAD failed, exit $($commitResult.Code))$detail"
        }
        return [pscustomobject]@{ Commit = $null; Dirty = $null; DiffHash = $null; Status = 'unverified'; Reason = $reason }
    }
    $commit = $commitResult.Output.Trim()
    if ($commit -notmatch '^[0-9a-fA-F]{40}$') {
        return [pscustomobject]@{ Commit = $null; Dirty = $null; DiffHash = $null; Status = 'unverified'; Reason = 'commit unavailable (git rev-parse HEAD returned no full SHA)' }
    }
    $statusResult = Invoke-ProvenanceGit @('-c', 'core.quotepath=false', 'status', '--porcelain', '-uall') $resolved $GitCommand
    if (-not $statusResult.Ok) {
        $detail = if ($statusResult.Detail) { ": $($statusResult.Detail)" } else { '' }
        return [pscustomobject]@{ Commit = $commit; Dirty = $null; DiffHash = $null; Status = 'unverified'; Reason = "worktree status unavailable (git status failed, exit $($statusResult.Code))$detail" }
    }
    $status = $statusResult.Output
    $dirty = -not [string]::IsNullOrWhiteSpace($status)
    if (-not $dirty) {
        return [pscustomobject]@{ Commit = $commit; Dirty = $false; DiffHash = $null; Status = 'verified'; Reason = $null }
    }
    $diffResult = Invoke-ProvenanceGit @('diff', 'HEAD') $resolved $GitCommand
    if (-not $diffResult.Ok) {
        $detail = if ($diffResult.Detail) { ": $($diffResult.Detail)" } else { '' }
        return [pscustomobject]@{ Commit = $commit; Dirty = $true; DiffHash = $null; Status = 'unverified'; Reason = "diff hash unavailable (git diff HEAD failed, exit $($diffResult.Code))$detail" }
    }
    $diff = $diffResult.Output
    $sha = [Security.Cryptography.SHA256]::Create()
    $memory = [IO.MemoryStream]::new()
    $failure = $null
    $diffHash = $null
    try {
        $header = [Text.Encoding]::UTF8.GetBytes($status + "`n--- diff HEAD ---`n" + $diff + "`n--- untracked ---`n")
        $memory.Write($header, 0, $header.Length)
        foreach ($line in ($status -split "`r?`n")) {
            if (-not $line.StartsWith('?? ')) { continue }
            $relative = $line.Substring(3).Trim('"')
            $full = [IO.Path]::Combine($resolved, $relative.Replace('/', '\'))
            if (-not [IO.File]::Exists($full)) {
                $failure = "diff hash unavailable: untracked file '$relative' is missing or not a regular file"
                break
            }
            try {
                $fileBytes = [IO.File]::ReadAllBytes($full)
            } catch {
                $failure = "diff hash unavailable: untracked file '$relative' cannot be read (locked or unreadable): $($_.Exception.Message)"
                break
            }
            $pathBytes = [Text.Encoding]::UTF8.GetBytes($relative + "`0")
            $memory.Write($pathBytes, 0, $pathBytes.Length)
            $memory.Write($fileBytes, 0, $fileBytes.Length)
            $memory.WriteByte(0)
        }
        if (-not $failure) {
            $bytes = $memory.ToArray()
            $diffHash = ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLowerInvariant().Substring(0, 12)
        }
    } catch {
        $failure = "diff hash unavailable: $($_.Exception.Message)"
    } finally {
        $memory.Dispose()
        $sha.Dispose()
    }
    if ($failure) {
        return [pscustomobject]@{ Commit = $commit; Dirty = $true; DiffHash = $null; Status = 'unverified'; Reason = $failure }
    }
    return [pscustomobject]@{ Commit = $commit; Dirty = $true; DiffHash = $diffHash; Status = 'verified'; Reason = $null }
}

function Get-ProvenanceField {
    param($Object, [string]$Name)
    if ($null -eq $Object) { return $null }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { return $Object[$Name] }
        return $null
    }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -ne $property) { return $property.Value }
    return $null
}

function New-BenchmarkProvenance {
    param(
        [string]$Kind,
        $Source = $null,
        [string]$ProjectRoot = '',
        [string]$GitCommand = '',
        [string]$StartedAt = '',
        [string]$FinishedAt = '',
        [string]$GodotVersion = '',
        $Configuration = $null,
        $Device = $null,
        $Apk = $null,
        [switch]$RequireDevice,
        [switch]$RequireApk,
        [string[]]$Issues = @()
    )
    $problems = [Collections.Generic.List[string]]::new()
    foreach ($issue in @($Issues)) { if ($issue -and $issue.Trim()) { $problems.Add($issue.Trim()) } }
    if ($null -eq $Source) {
        if ($ProjectRoot) { $Source = Get-SourceProvenance -ProjectRoot $ProjectRoot -GitCommand $GitCommand }
        else { $problems.Add('source identity unavailable: no source provenance or project root supplied') }
    }
    if ($null -ne $Source) {
        if ($Source.Status -ne 'verified') {
            $sourceReason = if ($Source.Reason) { $Source.Reason } else { 'source provenance unverified without reason' }
            $problems.Add("source: $sourceReason")
        }
    }
    if ([string]::IsNullOrWhiteSpace($StartedAt)) { $problems.Add('start time unavailable') }
    if ([string]::IsNullOrWhiteSpace($GodotVersion)) { $problems.Add('Godot version unavailable') }
    if ($null -eq $Configuration -or @($Configuration.Keys).Count -eq 0) { $problems.Add('benchmark configuration unavailable') }
    if ($RequireDevice) {
        if ($null -eq $Device) { $problems.Add('device/renderer parameters unavailable') }
        elseif ($Device -is [System.Collections.IDictionary] -and $Device.Contains('Status') -and $Device['Status'] -ne 'verified') {
            $deviceReason = if ($Device['Reason']) { $Device['Reason'] } else { 'device parameters could not be read' }
            $problems.Add("device: $deviceReason")
        }
    }
    if ($RequireApk) {
        if ($null -eq $Apk) { $problems.Add('APK identity unavailable') }
        else {
            if ($Apk -is [System.Collections.IDictionary] -and $Apk.Contains('Status') -and $Apk['Status'] -ne 'verified') {
                $apkReason = if ($Apk['Reason']) { $Apk['Reason'] } else { 'APK identity could not be read' }
                $problems.Add("apk: $apkReason")
            }
            $missing = @()
            $sha = [string](Get-ProvenanceField $Apk 'Sha256')
            if ($sha -notmatch '^[0-9a-fA-F]{64}$') { $missing += 'sha256' }
            if (-not [string](Get-ProvenanceField $Apk 'Package')) { $missing += 'package' }
            if (-not [string](Get-ProvenanceField $Apk 'VersionName')) { $missing += 'versionName' }
            if (-not [string](Get-ProvenanceField $Apk 'VersionCode')) { $missing += 'versionCode' }
            if ($missing.Count -gt 0) { $problems.Add("apk identity incomplete: missing $($missing -join ', ')") }
        }
    }
    $status = if ($problems.Count -eq 0) { 'verified' } else { 'unverified' }
    $reason = if ($problems.Count -eq 0) { $null } else { ($problems -join '; ') }
    return [ordered]@{
        Format = $script:BenchmarkProvenanceFormat
        Status = $status
        Reason = $reason
        Kind = $(if ($Kind) { $Kind } else { $null })
        Commit = $(if ($null -ne $Source) { $Source.Commit } else { $null })
        Dirty = $(if ($null -ne $Source) { $Source.Dirty } else { $null })
        DiffHash = $(if ($null -ne $Source) { $Source.DiffHash } else { $null })
        StartedAt = $(if ($StartedAt) { $StartedAt } else { $null })
        FinishedAt = $(if ($FinishedAt) { $FinishedAt } else { $null })
        GodotVersion = $(if ($GodotVersion) { $GodotVersion } else { $null })
        Configuration = $Configuration
        Device = $Device
        Apk = $Apk
    }
}

function ConvertTo-NormalizedProvenance {
    param($Record, [string]$Source)
    $format = [string](Get-ProvenanceField $Record 'Format')
    $rawStatus = [string](Get-ProvenanceField $Record 'Status')
    $reasonValue = Get-ProvenanceField $Record 'Reason'
    $reason = if ($null -eq $reasonValue) { $null } else { [string]$reasonValue }
    $commit = [string](Get-ProvenanceField $Record 'Commit')
    $dirtyRaw = Get-ProvenanceField $Record 'Dirty'
    $dirty = $null
    $issues = [Collections.Generic.List[string]]::new()
    if ($null -ne $dirtyRaw) {
        if ($dirtyRaw -is [bool]) { $dirty = [bool]$dirtyRaw }
        else { $issues.Add('Dirty flag is not a boolean') }
    }
    $diffHash = [string](Get-ProvenanceField $Record 'DiffHash')
    $startedAt = [string](Get-ProvenanceField $Record 'StartedAt')
    $finishedAt = [string](Get-ProvenanceField $Record 'FinishedAt')
    $godotVersion = [string](Get-ProvenanceField $Record 'GodotVersion')
    $kind = [string](Get-ProvenanceField $Record 'Kind')
    $configuration = Get-ProvenanceField $Record 'Configuration'
    $device = Get-ProvenanceField $Record 'Device'
    $apk = Get-ProvenanceField $Record 'Apk'
    if ($format -ne $script:BenchmarkProvenanceFormat) { $issues.Add("unsupported provenance format '$format'") }
    if ($rawStatus -notin @('verified', 'unverified')) { $issues.Add("invalid provenance status '$rawStatus'") }
    if ($rawStatus -eq 'verified') {
        if ($commit -notmatch '^[0-9a-fA-F]{40}$') { $issues.Add('missing or invalid Commit') }
        if ($null -eq $dirty) { $issues.Add('missing Dirty flag') }
        elseif ($dirty -and $diffHash -notmatch '^[0-9a-f]{12}$') { $issues.Add('dirty tree has no valid DiffHash') }
        if ([string]::IsNullOrWhiteSpace($startedAt)) { $issues.Add('missing StartedAt') }
        if ([string]::IsNullOrWhiteSpace($godotVersion)) { $issues.Add('missing GodotVersion') }
        if ($null -ne $reason -and $reason.Trim()) { $issues.Add("verified provenance carries a reason: $reason") }
    } elseif ($rawStatus -eq 'unverified') {
        if ([string]::IsNullOrWhiteSpace($reason)) { $issues.Add('unverified provenance has no reason') }
    }
    $status = $rawStatus
    if ($issues.Count -gt 0) {
        $status = 'unverified'
        $combined = ($issues -join '; ')
        if ($rawStatus -eq 'unverified' -and -not [string]::IsNullOrWhiteSpace($reason)) { $combined = "$reason; $combined" }
        $reason = $combined
    } elseif ($status -eq 'verified') {
        $reason = $null
    }
    return [ordered]@{
        Format = $script:BenchmarkProvenanceFormat
        Status = $status
        Reason = $reason
        Kind = $(if ($kind) { $kind } else { $null })
        Commit = $(if ($commit) { $commit } else { $null })
        Dirty = $dirty
        DiffHash = $(if ($diffHash) { $diffHash } else { $null })
        StartedAt = $(if ($startedAt) { $startedAt } else { $null })
        FinishedAt = $(if ($finishedAt) { $finishedAt } else { $null })
        GodotVersion = $(if ($godotVersion) { $godotVersion } else { $null })
        Configuration = $configuration
        Device = $device
        Apk = $apk
        Source = $Source
    }
}

function Read-StoredProvenance {
    param([string]$Path)
    $result = [ordered]@{
        Format = $script:BenchmarkProvenanceFormat
        Status = 'unknown'
        Reason = ''
        Kind = $null
        Commit = $null
        Dirty = $null
        DiffHash = $null
        StartedAt = $null
        FinishedAt = $null
        GodotVersion = $null
        Configuration = $null
        Device = $null
        Apk = $null
        Source = 'legacy'
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        $result.Status = 'unverified'
        $result.Source = 'unreadable'
        $result.Reason = "result file not found or not a file: $Path"
        return $result
    }
    try {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        $result.Status = 'unverified'
        $result.Source = 'unreadable'
        $result.Reason = "result JSON could not be read: $($_.Exception.Message)"
        return $result
    }
    $candidate = $null
    $source = ''
    if ($null -ne $raw -and $raw -isnot [System.Array]) {
        $embedded = Get-ProvenanceField $raw 'provenance'
        if ($null -ne $embedded) {
            $candidate = $embedded
            $source = 'embedded'
        } else {
            $format = [string](Get-ProvenanceField $raw 'Format')
            if ($format -eq $script:BenchmarkProvenanceFormat) {
                $candidate = $raw
                $source = 'direct'
            } else {
                $topStatus = Get-ProvenanceField $raw 'ProvenanceStatus'
                if ($null -ne $topStatus) {
                    $candidate = [ordered]@{
                        Format = $script:BenchmarkProvenanceFormat
                        Status = [string]$topStatus
                        Reason = Get-ProvenanceField $raw 'ProvenanceReason'
                        Commit = Get-ProvenanceField $raw 'Commit'
                        Dirty = Get-ProvenanceField $raw 'Dirty'
                        DiffHash = Get-ProvenanceField $raw 'DiffHash'
                        StartedAt = Get-ProvenanceField $raw 'StartedAt'
                        FinishedAt = $null
                        GodotVersion = Get-ProvenanceField $raw 'GodotVersion'
                        Kind = 'tests'
                        Configuration = $null
                        Device = $null
                        Apk = $null
                    }
                    $source = 'top-level'
                }
            }
        }
    } elseif ($null -ne $raw -and $raw -is [System.Array]) {
        foreach ($entry in $raw) {
            $embedded = Get-ProvenanceField $entry 'provenance'
            if ($null -ne $embedded) {
                $candidate = $embedded
                $source = 'embedded-array'
                break
            }
        }
    }
    if ($null -eq $candidate) {
        $parent = Split-Path -Parent ([IO.Path]::GetFullPath($Path))
        $sidecar = Join-Path $parent 'provenance.json'
        if ((Test-Path -LiteralPath $sidecar -PathType Leaf) -and ([IO.Path]::GetFullPath($sidecar) -ne [IO.Path]::GetFullPath($Path))) {
            try {
                $side = Get-Content -LiteralPath $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
                $sideFormat = [string](Get-ProvenanceField $side 'Format')
                if ($sideFormat -eq $script:BenchmarkProvenanceFormat) {
                    $candidate = $side
                    $source = 'sidecar'
                } else {
                    $result.Status = 'unverified'
                    $result.Source = 'sidecar'
                    $result.Reason = "sidecar provenance.json has unsupported format '$sideFormat'"
                    return $result
                }
            } catch {
                $result.Status = 'unverified'
                $result.Source = 'sidecar'
                $result.Reason = "sidecar provenance.json could not be read: $($_.Exception.Message)"
                return $result
            }
        }
    }
    if ($null -eq $candidate) {
        $hasLegacyFields = $false
        if ($null -ne $raw -and $raw -isnot [System.Array]) {
            $hasLegacyFields = ($null -ne (Get-ProvenanceField $raw 'Commit')) -or ($null -ne (Get-ProvenanceField $raw 'Dirty'))
        }
        $result.Reason = if ($hasLegacyFields) {
            'legacy result file has only pre-VIII-E provenance fields and no ProvenanceStatus/provenance marker; identity not verified'
        } else {
            'legacy result file has no provenance; identity not verified'
        }
        return $result
    }
    return (ConvertTo-NormalizedProvenance $candidate $source)
}

function Add-ProvenanceToEntries {
    param($Entries, $Provenance)
    foreach ($entry in @($Entries)) {
        if ($null -eq $entry) { continue }
        if ($entry -is [System.Collections.IDictionary]) { $entry['provenance'] = $Provenance }
        else { $entry | Add-Member -NotePropertyName provenance -NotePropertyValue $Provenance -Force }
    }
    return $Entries
}

function Write-BenchmarkProvenanceFile {
    param([string]$Directory, $Provenance)
    $path = Join-Path $Directory 'provenance.json'
    [IO.File]::WriteAllText($path, ($Provenance | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
    return $path
}

# Compare the source identity captured before a run with a fresh read after it. Any change in
# HEAD, dirty state or DiffHash means files changed during the run; such a run is never verified.
function Compare-SourceProvenance {
    param($Start, $End)
    if ($null -eq $Start) { return [pscustomobject]@{ Same = $false; Reason = 'source provenance unavailable at start' } }
    if ($null -eq $End) { return [pscustomobject]@{ Same = $false; Reason = 'source provenance unavailable after run' } }
    if ([string]$Start.Status -ne 'verified') {
        $detail = if ($Start.Reason) { [string]$Start.Reason } else { 'status ' + [string]$Start.Status }
        return [pscustomobject]@{ Same = $false; Reason = "start provenance unverified: $detail" }
    }
    if ([string]$End.Status -ne 'verified') {
        $detail = if ($End.Reason) { [string]$End.Reason } else { 'status ' + [string]$End.Status }
        return [pscustomobject]@{ Same = $false; Reason = "end provenance unverified: $detail" }
    }
    $startHash = if ($null -eq $Start.DiffHash) { 'none' } else { [string]$Start.DiffHash }
    $endHash = if ($null -eq $End.DiffHash) { 'none' } else { [string]$End.DiffHash }
    if ([string]$Start.Commit -ne [string]$End.Commit -or [bool]$Start.Dirty -ne [bool]$End.Dirty -or [string]$startHash -ne [string]$endHash) {
        $reason = "tree changed during run: HEAD $($Start.Commit) dirty $($Start.Dirty) diffhash $startHash -> HEAD $($End.Commit) dirty $($End.Dirty) diffhash $endHash"
        return [pscustomobject]@{ Same = $false; Reason = $reason }
    }
    return [pscustomobject]@{ Same = $true; Reason = $null }
}

function Get-SourceProvenanceAfterRun {
    param($Start, [string]$ProjectRoot, [string]$GitCommand = '')
    $end = Get-SourceProvenance -ProjectRoot $ProjectRoot -GitCommand $GitCommand
    $comparison = Compare-SourceProvenance -Start $Start -End $end
    if ($comparison.Same) { return $end }
    $commit = if ($null -ne $Start -and $Start.Commit) { $Start.Commit } else { $end.Commit }
    $dirty = if ($null -ne $Start) { $Start.Dirty } else { $end.Dirty }
    $diffHash = if ($null -ne $Start) { $Start.DiffHash } else { $end.DiffHash }
    return [pscustomobject]@{ Commit = $commit; Dirty = $dirty; DiffHash = $diffHash; Status = 'unverified'; Reason = $comparison.Reason }
}

function Get-ProcessAncestorIds {
    param($Processes, [int]$ProcessId)
    $parents = @{}
    foreach ($proc in @($Processes)) {
        $procId = Get-ProvenanceField $proc 'ProcessId'
        if ($null -eq $procId) { $procId = Get-ProvenanceField $proc 'Id' }
        $parentId = Get-ProvenanceField $proc 'ParentProcessId'
        if ($null -eq $parentId) { $parentId = Get-ProvenanceField $proc 'ParentId' }
        if ($null -eq $procId -or $null -eq $parentId) { continue }
        $parents[[int]$procId] = [int]$parentId
    }
    $result = [Collections.Generic.List[int]]::new()
    $seen = @{}
    $cursor = $ProcessId
    for ($step = 0; $step -lt 64; $step++) {
        if (-not $parents.ContainsKey($cursor)) { break }
        $parent = [int]$parents[$cursor]
        if ($parent -le 0 -or $seen.ContainsKey($parent) -or $parent -eq $ProcessId) { break }
        $seen[$parent] = $true
        $result.Add($parent)
        $cursor = $parent
    }
    return $result.ToArray()
}

# Pure process matcher used by preflight: other Godot or test/tool PowerShell processes whose
# command line references this project root. Current process and its ancestors are excluded.
function Find-ProjectProcessConflicts {
    param([string]$ProjectRoot, $Processes, [int]$CurrentProcessId = 0, [int[]]$ExcludeIds = @())
    if (-not $Processes -or -not $ProjectRoot) { return @() }
    $full = [IO.Path]::GetFullPath($ProjectRoot).TrimEnd('\', '/')
    $variants = @($full, ($full -replace '\\', '/')) | Where-Object { $_ } | Select-Object -Unique
    $excluded = @{}
    foreach ($id in @($ExcludeIds)) { if ($null -ne $id) { $excluded[[int]$id] = $true } }
    if ($CurrentProcessId -gt 0) {
        $excluded[$CurrentProcessId] = $true
        foreach ($ancestor in @(Get-ProcessAncestorIds -Processes $Processes -ProcessId $CurrentProcessId)) { $excluded[[int]$ancestor] = $true }
    }
    $conflicts = [Collections.Generic.List[object]]::new()
    foreach ($proc in @($Processes)) {
        if ($null -eq $proc) { continue }
        $procIdValue = Get-ProvenanceField $proc 'ProcessId'
        if ($null -eq $procIdValue) { $procIdValue = Get-ProvenanceField $proc 'Id' }
        if ($null -eq $procIdValue) { continue }
        $procId = [int]$procIdValue
        if ($excluded.ContainsKey($procId)) { continue }
        $commandLine = [string](Get-ProvenanceField $proc 'CommandLine')
        if ([string]::IsNullOrWhiteSpace($commandLine)) { continue }
        $name = [string](Get-ProvenanceField $proc 'Name')
        $isGodot = $name -match '^(?i)godot'
        $isScript = $commandLine -match '(?i)(tests|tools)[\\/][^\\/\s"'']+\.ps1'
        if (-not ($isGodot -or $isScript)) { continue }
        $lower = $commandLine.ToLowerInvariant()
        $sameRoot = $false
        foreach ($variant in $variants) {
            if ($lower.Contains(([string]$variant).ToLowerInvariant())) { $sameRoot = $true; break }
        }
        if (-not $sameRoot) { continue }
        $conflicts.Add([pscustomobject]@{ ProcessId = $procId; Name = $name; CommandLine = $commandLine })
    }
    return @($conflicts.ToArray())
}

function Get-ProjectProcessConflicts {
    param([string]$ProjectRoot, $Processes = $null, [int]$CurrentProcessId = $PID)
    if ($null -eq $Processes) {
        try {
            $Processes = @(Get-CimInstance -ClassName Win32_Process -Property ProcessId, ParentProcessId, Name, CommandLine -ErrorAction Stop)
        } catch {
            try {
                $Processes = @(Get-WmiObject -Class Win32_Process -Property ProcessId, ParentProcessId, Name, CommandLine -ErrorAction Stop)
            } catch {
                return [pscustomobject]@{ Verified = $false; Reason = ("process scan unavailable: " + $_.Exception.Message); Conflicts = @() }
            }
        }
    }
    $conflicts = @(Find-ProjectProcessConflicts -ProjectRoot $ProjectRoot -Processes $Processes -CurrentProcessId $CurrentProcessId)
    return [pscustomobject]@{ Verified = $true; Reason = ''; Conflicts = $conflicts }
}

function Assert-ProjectNotBusy {
    param([string]$ProjectRoot)
    $scan = Get-ProjectProcessConflicts -ProjectRoot $ProjectRoot
    if (-not $scan.Verified) {
        Write-Warning ('Preflight process scan unavailable: ' + $scan.Reason)
        return
    }
    if (@($scan.Conflicts).Count -gt 0) {
        $listed = @($scan.Conflicts | ForEach-Object { "PID $($_.ProcessId) $($_.Name)" }) -join ', '
        throw "Refusing measurement: other Godot/test/tool process(es) reference this worktree ($listed). Wait for them to finish."
    }
}

function Test-PreflightSha {
    param([string]$Label, [string]$Actual, [string]$Expected)
    if (-not $Actual) {
        return [pscustomobject]@{ Status = 'FAIL'; Detail = "$Label unavailable" }
    }
    if ($Actual -notmatch '^[0-9a-fA-F]{40}$') {
        return [pscustomobject]@{ Status = 'FAIL'; Detail = "$Label is not a full 40-hex SHA: $Actual" }
    }
    if (-not $Expected) {
        return [pscustomobject]@{ Status = 'PASS'; Detail = "$Label $Actual (no expected SHA supplied)" }
    }
    if ($Expected -notmatch '^[0-9a-fA-F]{40}$') {
        return [pscustomobject]@{ Status = 'FAIL'; Detail = "$Label expected SHA '$Expected' is not a full 40-hex SHA" }
    }
    if ($Actual -ne $Expected) {
        return [pscustomobject]@{ Status = 'FAIL'; Detail = "$Label mismatch: expected $Expected, actual $Actual" }
    }
    return [pscustomobject]@{ Status = 'PASS'; Detail = "$Label matches $Expected" }
}

function Get-ProjectUserWorldPath {
    param([string]$ProjectRoot = '.')
    if (-not $env:APPDATA) { return $null }
    $name = ''
    $projectFile = Join-Path $ProjectRoot 'project.godot'
    if (Test-Path -LiteralPath $projectFile -PathType Leaf) {
        try {
            $text = [IO.File]::ReadAllText($projectFile, [Text.Encoding]::UTF8)
            if ($text -match '(?m)^config/name="([^"]+)"') { $name = $Matches[1] }
        } catch { $name = '' }
    }
    if (-not $name) { return $null }
    return [IO.Path]::Combine($env:APPDATA, 'Godot', 'app_userdata', $name, 'world.json')
}

function Get-UserWorldState {
    param([string]$Path)
    if (-not $Path) {
        return [pscustomobject]@{ Path = ''; Exists = $false; Sha256 = $null; Length = $null; LastWriteTimeUtc = $null; Error = 'user world path unavailable' }
    }
    if (-not [IO.File]::Exists($Path)) {
        return [pscustomobject]@{ Path = $Path; Exists = $false; Sha256 = $null; Length = $null; LastWriteTimeUtc = $null; Error = $null }
    }
    try {
        $file = [IO.FileInfo]::new($Path)
        $sha = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
        return [pscustomobject]@{ Path = $Path; Exists = $true; Sha256 = $sha; Length = [long]$file.Length; LastWriteTimeUtc = $file.LastWriteTimeUtc.ToString('o', [Globalization.CultureInfo]::InvariantCulture); Error = $null }
    } catch {
        return [pscustomobject]@{ Path = $Path; Exists = $true; Sha256 = $null; Length = $null; LastWriteTimeUtc = $null; Error = $_.Exception.Message }
    }
}

function Compare-UserWorldState {
    param($Before, $After)
    if ($null -eq $Before -or $null -eq $After) { return [pscustomobject]@{ Changed = $true; Detail = 'user world snapshot unavailable' } }
    if ($Before.Error -or $After.Error) {
        return [pscustomobject]@{ Changed = $true; Detail = "user world snapshot failed: before '$($Before.Error)', after '$($After.Error)'" }
    }
    if (-not $Before.Exists -and -not $After.Exists) { return [pscustomobject]@{ Changed = $false; Detail = 'user world absent before and after' } }
    if ([bool]$Before.Exists -ne [bool]$After.Exists) {
        return [pscustomobject]@{ Changed = $true; Detail = "user world existence changed: before $($Before.Exists), after $($After.Exists)" }
    }
    if ([string]$Before.Sha256 -ne [string]$After.Sha256 -or [long]$Before.Length -ne [long]$After.Length) {
        return [pscustomobject]@{ Changed = $true; Detail = "user world content changed: sha256 $($Before.Sha256) -> $($After.Sha256), length $($Before.Length) -> $($After.Length)" }
    }
    return [pscustomobject]@{ Changed = $false; Detail = 'user world unchanged' }
}
