# Shared benchmark/test provenance helpers (schema vlacky-benchmark-provenance/1).
# Missing or unreliable information is always reported as unverified/unknown with a reason,
# never as an empty value that could be mistaken for a verified source identity.
$script:BenchmarkProvenanceFormat = 'vlacky-benchmark-provenance/1'
$script:ApkBuildRecordFormat = 'vlacky-apk-build-record/1'

function Get-ApkBuildRecordPath {
    param([Parameter(Mandatory)][string]$Apk)
    return ([IO.Path]::GetFullPath($Apk) + '.build.json')
}

# Write the build-time record next to the APK. Its identity fields are only trusted later when the
# recorded ApkSha256 matches the exact bytes being measured.
function Write-ApkBuildRecord {
    param(
        [Parameter(Mandatory)][string]$Apk,
        $Source = $null,
        [string]$GodotVersion = '',
        [string]$BuiltAt = ''
    )
    if (-not [IO.File]::Exists($Apk)) { throw "Cannot write APK build record: APK file not found: $Apk" }
    $apkPath = [IO.Path]::GetFullPath($Apk)
    $sha = (Get-FileHash -LiteralPath $apkPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $status = 'verified'
    $reason = $null
    $commit = $null
    $dirty = $null
    $diffHash = $null
    $godot = $null
    if ($null -eq $Source) {
        $status = 'unverified'
        $reason = 'source provenance unavailable at build time'
    } elseif ([string]$Source.Status -ne 'verified') {
        $status = 'unverified'
        $reason = if ($Source.Reason) { [string]$Source.Reason } else { 'source provenance unverified at build time' }
    } elseif ([string]$Source.Commit -notmatch '^[0-9a-fA-F]{40}$') {
        $status = 'unverified'
        $reason = 'build source commit is missing or invalid'
    } elseif ([bool]$Source.Dirty -and [string]$Source.DiffHash -notmatch '^[0-9a-f]{12}$') {
        $status = 'unverified'
        $reason = 'dirty build source has no valid DiffHash'
    } else {
        $commit = ([string]$Source.Commit).ToLowerInvariant()
        $dirty = [bool]$Source.Dirty
        $diffHash = if ($Source.DiffHash) { [string]$Source.DiffHash } else { $null }
    }
    if ([string]::IsNullOrWhiteSpace($GodotVersion)) {
        if ($status -eq 'verified') {
            $status = 'unverified'
            $reason = 'Godot version unavailable at build time'
        }
    } else {
        $godot = $GodotVersion.Trim()
    }
    if ([string]::IsNullOrWhiteSpace($BuiltAt)) {
        $BuiltAt = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [Globalization.CultureInfo]::InvariantCulture)
    }
    $record = [ordered]@{
        Format = $script:ApkBuildRecordFormat
        Status = $status
        Reason = $reason
        ApkSha256 = $sha
        SourceCommit = $commit
        SourceDirty = $dirty
        SourceDiffHash = $diffHash
        GodotVersion = $godot
        BuiltAt = $BuiltAt
    }
    $path = Get-ApkBuildRecordPath $apkPath
    $temp = "$path.$([guid]::NewGuid().ToString('N')).tmp"
    [IO.File]::WriteAllText($temp, ($record | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
    try {
        if ([IO.File]::Exists($path)) {
            try { [IO.File]::Replace($temp, $path, $null) }
            catch { Move-Item -LiteralPath $temp -Destination $path -Force }
        } else {
            [IO.File]::Move($temp, $path)
        }
    } finally {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
    }
    return [pscustomobject]@{ Path = $path; Status = $status; Reason = $reason; ApkSha256 = $sha }
}

# Read and validate the build-time sidecar bound to the APK SHA-256. A missing, unreadable,
# mismatched or unverified record never contributes source revision or Godot version fields.
function Get-ApkBuildProvenance {
    param(
        [string]$Apk = '',
        $Identity = $null,
        [string]$ApkSha256 = ''
    )
    $result = [ordered]@{
        Format = $script:ApkBuildRecordFormat
        Status = 'unverified'
        Reason = $null
        ApkSha256 = $null
        SourceCommit = $null
        SourceDirty = $null
        SourceDiffHash = $null
        GodotVersion = $null
        BuiltAt = $null
    }
    $sha = ''
    if ($ApkSha256 -match '^[0-9a-fA-F]{64}$') { $sha = $ApkSha256.ToLowerInvariant() }
    if (-not $sha -and $null -ne $Identity) {
        $identitySha = [string](Get-ProvenanceField $Identity 'Sha256')
        if ($identitySha -match '^[0-9a-fA-F]{64}$') { $sha = $identitySha.ToLowerInvariant() }
    }
    if (-not $sha -and $Apk -and [IO.File]::Exists($Apk)) {
        try { $sha = (Get-FileHash -LiteralPath $Apk -Algorithm SHA256).Hash.ToLowerInvariant() } catch { $sha = '' }
    }
    if ($sha) { $result.ApkSha256 = $sha }
    if (-not $Apk) {
        $result.Reason = 'APK path unavailable for build-record lookup'
        return [pscustomobject]$result
    }
    if (-not $sha) {
        $result.Reason = 'APK SHA-256 unavailable for build-record lookup'
        return [pscustomobject]$result
    }
    $path = Get-ApkBuildRecordPath $Apk
    if (-not [IO.File]::Exists($path)) {
        $result.Reason = "APK build record sidecar not found: $([IO.Path]::GetFileName($path))"
        return [pscustomobject]$result
    }
    $record = $null
    try {
        $record = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        $result.Reason = "APK build record sidecar $([IO.Path]::GetFileName($path)) could not be read ($($_.Exception.GetType().Name))"
        return [pscustomobject]$result
    }
    if ($null -eq $record) {
        $result.Reason = 'APK build record sidecar is empty'
        return [pscustomobject]$result
    }
    $format = [string](Get-ProvenanceField $record 'Format')
    if ($format -ne $script:ApkBuildRecordFormat) {
        $result.Reason = "unsupported APK build record format '$format'"
        return [pscustomobject]$result
    }
    $recordSha = [string](Get-ProvenanceField $record 'ApkSha256')
    if ($recordSha -notmatch '^[0-9a-fA-F]{64}$') {
        $result.Reason = 'APK build record has no valid ApkSha256'
        return [pscustomobject]$result
    }
    if ($recordSha.ToLowerInvariant() -ne $sha) {
        $result.Reason = "APK build record SHA-256 $($recordSha.ToLowerInvariant()) does not match APK SHA-256 $sha"
        return [pscustomobject]$result
    }
    $recordStatus = [string](Get-ProvenanceField $record 'Status')
    if ($recordStatus -ne 'verified') {
        $recordReason = [string](Get-ProvenanceField $record 'Reason')
        $result.Reason = if ($recordReason) { "APK build record is unverified: $recordReason" } else { 'APK build record is unverified without reason' }
        return [pscustomobject]$result
    }
    $commitRaw = [string](Get-ProvenanceField $record 'SourceCommit')
    $dirtyRaw = Get-ProvenanceField $record 'SourceDirty'
    $diffHashRaw = [string](Get-ProvenanceField $record 'SourceDiffHash')
    $godotRaw = [string](Get-ProvenanceField $record 'GodotVersion')
    $issues = [Collections.Generic.List[string]]::new()
    if ($commitRaw -notmatch '^[0-9a-fA-F]{40}$') { $issues.Add('missing or invalid SourceCommit') }
    if (-not ($dirtyRaw -is [bool])) { $issues.Add('missing or invalid SourceDirty') }
    elseif ($dirtyRaw -and $diffHashRaw -notmatch '^[0-9a-f]{12}$') { $issues.Add('dirty build has no valid SourceDiffHash') }
    if ([string]::IsNullOrWhiteSpace($godotRaw)) { $issues.Add('missing GodotVersion') }
    if ($issues.Count -gt 0) {
        $result.Reason = 'APK build record invalid: ' + ($issues -join '; ')
        return [pscustomobject]$result
    }
    $result.Status = 'verified'
    $result.Reason = $null
    $result.SourceCommit = $commitRaw.ToLowerInvariant()
    $result.SourceDirty = [bool]$dirtyRaw
    $result.SourceDiffHash = if ($diffHashRaw) { $diffHashRaw } else { $null }
    $result.GodotVersion = $godotRaw.Trim()
    $result.BuiltAt = [string](Get-ProvenanceField $record 'BuiltAt')
    return [pscustomobject]$result
}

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
        # Select-Object -First would stop Godot early and leave exit code -1 behind.
        $line = @(& $Godot --version 2>$null)[0]
        if ($null -ne $line -and -not [string]::IsNullOrWhiteSpace([string]$line)) { return ([string]$line).Trim() }
        return $null
    } catch {
        return $null
    } finally {
        $ErrorActionPreference = $previous
    }
}

function ConvertTo-ProvenanceProcessArgument {
    param([string]$Value)
    if ($null -eq $Value -or $Value -eq '') { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }
    $escaped = $Value -replace '(\\*)"', '$1$1\"'
    $escaped = $escaped -replace '(\\+)$', '$1$1'
    return '"' + $escaped + '"'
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

# Binary-safe variant for git diff --binary: PowerShell pipelines decode native output as text,
# which would collapse different binary edits to the same "Binary files differ" text.
function Invoke-ProvenanceGitBytes {
    param([string[]]$Arguments, [string]$ProjectRoot, [string]$GitCommand = '')
    $name = if ($GitCommand) { $GitCommand } else { 'git' }
    $command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $command) {
        $detail = if ($GitCommand) { "git executable not found: $GitCommand" } else { 'git executable not found on PATH' }
        return [pscustomobject]@{ Ok = $false; Kind = 'git-unavailable'; Bytes = $null; Detail = $detail; Code = $null }
    }
    $process = $null
    $outStream = $null
    $errStream = $null
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $command.Source
        $allArguments = @('-C', $ProjectRoot) + @($Arguments)
        $psi.Arguments = (@($allArguments | ForEach-Object { ConvertTo-ProvenanceProcessArgument ([string]$_) }) -join ' ')
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.CreateNoWindow = $true
        $process = [System.Diagnostics.Process]::Start($psi)
        $outStream = New-Object System.IO.MemoryStream
        $errStream = New-Object System.IO.MemoryStream
        $outTask = $process.StandardOutput.BaseStream.CopyToAsync($outStream)
        $errTask = $process.StandardError.BaseStream.CopyToAsync($errStream)
        $process.WaitForExit()
        $outTask.Wait()
        $errTask.Wait()
        $code = $process.ExitCode
        $bytes = $outStream.ToArray()
        $errText = [Text.Encoding]::UTF8.GetString($errStream.ToArray()).Trim()
        if ($code -ne 0) {
            return [pscustomobject]@{ Ok = $false; Kind = 'git-failed'; Bytes = $bytes; Detail = $errText; Code = $code }
        }
        return [pscustomobject]@{ Ok = $true; Kind = ''; Bytes = $bytes; Detail = ''; Code = 0 }
    } catch {
        return [pscustomobject]@{ Ok = $false; Kind = 'git-failed'; Bytes = $null; Detail = $_.Exception.Message; Code = $null }
    } finally {
        if ($null -ne $outStream) { $outStream.Dispose() }
        if ($null -ne $errStream) { $errStream.Dispose() }
        if ($null -ne $process) { $process.Dispose() }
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
    $diffResult = Invoke-ProvenanceGitBytes @('-c', 'core.quotepath=false', 'diff', '--binary', '--no-color', '--no-ext-diff', 'HEAD') $resolved $GitCommand
    if (-not $diffResult.Ok) {
        $detail = if ($diffResult.Detail) { ": $($diffResult.Detail)" } else { '' }
        return [pscustomobject]@{ Commit = $commit; Dirty = $true; DiffHash = $null; Status = 'unverified'; Reason = "diff hash unavailable (git diff --binary HEAD failed, exit $($diffResult.Code))$detail" }
    }
    $diffBytes = $diffResult.Bytes
    $sha = [Security.Cryptography.SHA256]::Create()
    $memory = [IO.MemoryStream]::new()
    $failure = $null
    $diffHash = $null
    try {
        $header = [Text.Encoding]::UTF8.GetBytes($status + "`n--- diff --binary HEAD ---`n")
        $memory.Write($header, 0, $header.Length)
        if ($diffBytes.Length -gt 0) { $memory.Write($diffBytes, 0, $diffBytes.Length) }
        $untrackedHeader = [Text.Encoding]::UTF8.GetBytes("`n--- untracked ---`n")
        $memory.Write($untrackedHeader, 0, $untrackedHeader.Length)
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

# One digest/identity validator shared by the provenance constructor and stored-report readback.
# A build record only counts when its ApkSha256 is a valid digest equal to the measured APK SHA-256.
function Get-ProvenanceApkBuildIssues {
    param($Apk, $Build)
    $issues = [Collections.Generic.List[string]]::new()
    if ($null -eq $Build) {
        $issues.Add('apk build provenance unavailable: missing APK build record sidecar data')
        return @($issues.ToArray())
    }
    $buildStatus = [string](Get-ProvenanceField $Build 'Status')
    if ($buildStatus -ne 'verified') {
        $buildReason = [string](Get-ProvenanceField $Build 'Reason')
        if ([string]::IsNullOrWhiteSpace($buildReason)) { $buildReason = 'APK build record sidecar unverified without reason' }
        $issues.Add("apk build: $buildReason")
        return @($issues.ToArray())
    }
    $apkSha = [string](Get-ProvenanceField $Apk 'Sha256')
    $buildSha = [string](Get-ProvenanceField $Build 'ApkSha256')
    if ($apkSha -notmatch '^[0-9a-fA-F]{64}$') {
        $issues.Add('apk identity incomplete: missing or invalid sha256')
    }
    if ($buildSha -notmatch '^[0-9a-fA-F]{64}$') {
        $issues.Add('apk build identity incomplete: missing or invalid SHA-256 digest')
    } elseif ($apkSha -match '^[0-9a-fA-F]{64}$' -and ($buildSha.ToLowerInvariant() -ne $apkSha.ToLowerInvariant())) {
        $issues.Add('apk build identity mismatch: build record SHA-256 differs from APK SHA-256')
    }
    $buildCommit = [string](Get-ProvenanceField $Build 'SourceCommit')
    $buildGodot = [string](Get-ProvenanceField $Build 'GodotVersion')
    $buildDirty = Get-ProvenanceField $Build 'SourceDirty'
    $buildDiff = [string](Get-ProvenanceField $Build 'SourceDiffHash')
    if ($buildCommit -notmatch '^[0-9a-fA-F]{40}$') { $issues.Add('apk build identity incomplete: missing SourceCommit') }
    if ([string]::IsNullOrWhiteSpace($buildGodot)) { $issues.Add('apk build identity incomplete: missing GodotVersion') }
    if (-not ($buildDirty -is [bool])) { $issues.Add('apk build identity incomplete: missing SourceDirty') }
    elseif ($buildDirty -and $buildDiff -notmatch '^[0-9a-f]{12}$') { $issues.Add('apk build identity incomplete: dirty build has no DiffHash') }
    return @($issues.ToArray())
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
        $Launcher = $null,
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
            $apkBuild = Get-ProvenanceField $Apk 'Build'
            foreach ($buildIssue in @(Get-ProvenanceApkBuildIssues $Apk $apkBuild)) { $problems.Add($buildIssue) }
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
        Launcher = $Launcher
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
    $launcher = Get-ProvenanceField $Record 'Launcher'
    if ($format -ne $script:BenchmarkProvenanceFormat) { $issues.Add("unsupported provenance format '$format'") }
    if ($rawStatus -notin @('verified', 'unverified')) { $issues.Add("invalid provenance status '$rawStatus'") }
    if ($rawStatus -eq 'verified') {
        if ($commit -notmatch '^[0-9a-fA-F]{40}$') { $issues.Add('missing or invalid Commit') }
        if ($null -eq $dirty) { $issues.Add('missing Dirty flag') }
        elseif ($dirty -and $diffHash -notmatch '^[0-9a-f]{12}$') { $issues.Add('dirty tree has no valid DiffHash') }
        if ([string]::IsNullOrWhiteSpace($startedAt)) { $issues.Add('missing StartedAt') }
        if ([string]::IsNullOrWhiteSpace($godotVersion)) { $issues.Add('missing GodotVersion') }
        if ($null -ne $reason -and $reason.Trim()) { $issues.Add("verified provenance carries a reason: $reason") }
        if ($null -ne $apk) {
            $storedBuild = Get-ProvenanceField $apk 'Build'
            foreach ($buildIssue in @(Get-ProvenanceApkBuildIssues $apk $storedBuild)) { $issues.Add($buildIssue) }
        }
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
        Launcher = $launcher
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
        Launcher = $null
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

# Release (default) user world path: derived from the base config/name only.
# The .editor feature overrides in project.godot are intentionally ignored here,
# so this keeps resolving the installed/exported game's real world.json even
# though editor-binary runs use the development user dir below.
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

# Development user world path: runs with the Godot editor binary (`Godot --path .`,
# `--editor`, headless `--script` tests/tools) opt in via the .editor feature
# override (config/use_custom_user_dir.editor=true). Exported builds have no
# editor feature, ignore the override and keep the release path above. A custom
# Godot user dir is a plain folder directly under %APPDATA% (no Godot\app_userdata
# prefix); see the upload-probe profile in tests/advanced_play_test.gd.
function Get-ProjectDevUserWorldPath {
    param([string]$ProjectRoot = '.')
    if (-not $env:APPDATA) { return $null }
    $projectFile = Join-Path $ProjectRoot 'project.godot'
    if (-not (Test-Path -LiteralPath $projectFile -PathType Leaf)) { return $null }
    try {
        $text = [IO.File]::ReadAllText($projectFile, [Text.Encoding]::UTF8)
    } catch { return $null }
    $enabled = [regex]::Match($text, '(?m)^config/use_custom_user_dir\.editor=(\w+)')
    $nameMatch = [regex]::Match($text, '(?m)^config/custom_user_dir_name\.editor="([^"]+)"')
    if (-not $enabled.Success -or $enabled.Groups[1].Value -ne 'true' -or -not $nameMatch.Success) { return $null }
    $devName = $nameMatch.Groups[1].Value
    if (-not $devName -or $devName -match '[\\/:]') { return $null }
    return [IO.Path]::Combine($env:APPDATA, $devName, 'world.json')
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
