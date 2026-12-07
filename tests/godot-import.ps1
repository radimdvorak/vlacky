# Shared Godot import helpers for tests/run.ps1 and tests/test-godot-import.ps1.
# PowerShell 5.1 compatible: no ternary, null-coalescing, && or ||.
$script:GodotEngineErrorPattern = '(?m)^[ \t]*(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.)).*$'

# Godot console output: colour codes are stripped before any pattern runs, and error lines may be indented.
function Remove-AnsiCodes([string]$text) {
    if ($null -eq $text) { return '' }
    return [regex]::Replace($text, '\x1b\[[0-9;]*m', '')
}

function Get-GodotEngineErrorLines([string]$text) {
    $clean = Remove-AnsiCodes $text
    return @([regex]::Matches($clean, $script:GodotEngineErrorPattern) | ForEach-Object { $_.Value.TrimEnd() })
}

function Test-Utf8Bom([string]$path) {
    $stream = [IO.File]::OpenRead($path)
    try {
        return ($stream.Length -ge 3) -and ($stream.ReadByte() -eq 0xEF) -and ($stream.ReadByte() -eq 0xBB) -and ($stream.ReadByte() -eq 0xBF)
    } finally {
        $stream.Dispose()
    }
}

# One walk over the project. Missing .uid / .import metadata must be reported before any engine
# work, so an import can never hide files that were not committed.
function Get-GodotProjectScan([string]$root) {
    $missingMetadata = [Collections.Generic.List[string]]::new()
    $bomFiles = [Collections.Generic.List[string]]::new()
    $importFiles = [Collections.Generic.List[string]]::new()
    $assetExts = @('.svg', '.png', '.ogg', '.wav', '.ttf', '.otf', '.glb', '.gltf')
    $bomExts = @('.gd', '.md', '.json')
    $scanDirs = [Collections.Generic.Queue[string]]::new()
    $scanDirs.Enqueue($root)
    while ($scanDirs.Count -gt 0) {
        $dir = $scanDirs.Dequeue()
        if ($dir -ne $root -and [IO.File]::Exists((Join-Path $dir '.gdignore'))) { continue }
        foreach ($file in [IO.Directory]::EnumerateFiles($dir)) {
            $ext = [IO.Path]::GetExtension($file).ToLowerInvariant()
            $meta = if ($ext -eq '.gd') { $file + '.uid' } elseif ($assetExts -contains $ext) { $file + '.import' } else { $null }
            if ($meta -and -not [IO.File]::Exists($meta)) {
                $missingMetadata.Add($meta.Substring($root.Length + 1).Replace('\', '/'))
            }
            if ($bomExts -contains $ext -and (Test-Utf8Bom $file)) {
                $bomFiles.Add($file.Substring($root.Length + 1).Replace('\', '/'))
            }
            if ($ext -eq '.import') { $importFiles.Add($file) }
        }
        foreach ($sub in [IO.Directory]::EnumerateDirectories($dir)) {
            if (-not [IO.Path]::GetFileName($sub).StartsWith('.')) { $scanDirs.Enqueue($sub) }
        }
    }
    $missingMetadata.Sort()
    $bomFiles.Sort()
    $importFiles.Sort()
    return [pscustomobject]@{
        MissingMetadata = $missingMetadata.ToArray()
        BomFiles = $bomFiles.ToArray()
        ImportFiles = $importFiles.ToArray()
    }
}

# Returns the import-cache entries that are missing. dest_files may span several lines; an .import
# without a readable dest_files is reported too (not skipped), so it cannot hide an incomplete cache.
function Get-MissingImportCache([string[]]$importPaths, [string]$root) {
    $missing = [Collections.Generic.List[string]]::new()
    foreach ($importPath in $importPaths) {
        $relativeImport = $importPath.Substring($root.Length + 1).Replace('\', '/')
        $destList = [regex]::Match([IO.File]::ReadAllText($importPath), '(?ms)^dest_files=\[(.*?)\]')
        if (-not $destList.Success) { $missing.Add($relativeImport + ' (no readable dest_files)'); continue }
        foreach ($dest in [regex]::Matches($destList.Groups[1].Value, '"res://([^"]+)"')) {
            $relative = $dest.Groups[1].Value
            if (-not [IO.File]::Exists([IO.Path]::Combine($root, $relative.Replace('/', '\')))) { $missing.Add($relative) }
        }
    }
    return $missing.ToArray()
}

function Test-GodotImportRequired([string]$root, [string[]]$importPaths) {
    if (-not [IO.Directory]::Exists((Join-Path $root '.godot\imported'))) { return $true }
    return (@(Get-MissingImportCache $importPaths $root).Count -gt 0)
}

# Metadata-only fingerprint of every dest_files entry. Two equal samples after the process tree is
# gone prove that no writer is still changing the cache; hashing whole audio files would be slower
# without adding a meaningful guarantee (a normal write updates length or mtime).
function Get-ImportCacheFingerprint([string[]]$importPaths, [string]$root) {
    $parts = [Collections.Generic.List[string]]::new()
    foreach ($importPath in $importPaths) {
        $relativeImport = $importPath.Substring($root.Length + 1).Replace('\', '/')
        $destList = [regex]::Match([IO.File]::ReadAllText($importPath), '(?ms)^dest_files=\[(.*?)\]')
        if (-not $destList.Success) { $parts.Add($relativeImport + '|unreadable'); continue }
        foreach ($dest in [regex]::Matches($destList.Groups[1].Value, '"res://([^"]+)"')) {
            $relative = $dest.Groups[1].Value
            $full = [IO.Path]::Combine($root, $relative.Replace('/', '\'))
            if ([IO.File]::Exists($full)) {
                $info = [IO.FileInfo]::new($full)
                $parts.Add($relative + '|' + $info.Length + '|' + $info.LastWriteTimeUtc.Ticks)
            } else {
                $parts.Add($relative + '|missing')
            }
        }
    }
    $parts.Sort()
    return ($parts -join "`n")
}

# Godot's editor progress output uses "[ 42% ] phase | message" and "[ DONE ] phase". A phase is
# open after its "Started" line and closes only on its DONE line, so a repeated phase (reimport runs
# twice) and a hang in the middle of a phase are both detected.
function Get-GodotImportPhaseState([string]$text) {
    $clean = Remove-AnsiCodes $text
    $open = @{}
    $completed = @{}
    foreach ($line in ($clean -split "`r?`n")) {
        $done = [regex]::Match($line, '^\[\s*DONE\s*\]\s+([A-Za-z0-9_]+)\s*$')
        if ($done.Success) {
            $phase = $done.Groups[1].Value
            if ($open.ContainsKey($phase)) { $open.Remove($phase) }
            $completed[$phase] = $true
            continue
        }
        $progress = [regex]::Match($line, '^\[\s*\d+%\s*\]\s+([A-Za-z0-9_]+)\s*\|(.*)$')
        if ($progress.Success -and $progress.Groups[2].Value.Trim().StartsWith('Started')) {
            $open[$progress.Groups[1].Value] = $true
        }
    }
    $unfinished = @($open.Keys | Sort-Object)
    return [pscustomobject]@{
        Complete = ($completed.ContainsKey('loading_editor_layout') -and $unfinished.Count -eq 0)
        LayoutDone = $completed.ContainsKey('loading_editor_layout')
        ReimportDone = $completed.ContainsKey('reimport')
        FirstScanDone = $completed.ContainsKey('first_scan_filesystem')
        Unfinished = $unfinished
        Completed = @($completed.Keys | Sort-Object)
    }
}

# The single acceptance gate. A timeout is accepted only when every independent check agrees:
# completed import phases, no engine errors, a complete cache, a stopped process tree and a stable
# cache. Exit code zero is still required for an import that exited on its own; a nonzero exit is a
# real failure even when the files look complete.
function Get-GodotImportDecision {
    param(
        [AllowNull()][object]$ExitCode,
        [bool]$TimedOut,
        [string]$Output,
        [AllowNull()][string[]]$MissingCache,
        [bool]$CacheStable,
        [bool]$ProcessTreeStopped
    )
    $errors = @(Get-GodotEngineErrorLines $Output)
    $missing = @()
    if ($null -ne $MissingCache) { $missing = @($MissingCache) }
    $phase = Get-GodotImportPhaseState $Output
    if ($errors.Count -gt 0) {
        $reason = 'import-errors'
    } elseif ($missing.Count -gt 0) {
        $reason = 'missing-cache'
    } elseif (-not $ProcessTreeStopped) {
        $reason = 'process-tree-alive'
    } elseif (-not $CacheStable) {
        $reason = 'unstable-cache'
    } elseif (-not $phase.Complete) {
        $reason = 'incomplete-output'
    } elseif (-not $TimedOut -and ($null -eq $ExitCode -or [int]$ExitCode -ne 0)) {
        $reason = 'exit-code'
    } elseif ($TimedOut) {
        $reason = 'recovered-shutdown-hang'
    } else {
        $reason = 'completed'
    }
    return [pscustomobject]@{
        Accepted = ($reason -eq 'completed' -or $reason -eq 'recovered-shutdown-hang')
        Reason = $reason
        TimedOut = $TimedOut
        ExitCode = $ExitCode
        ErrorLines = $errors
        MissingCache = $missing
        CacheStable = $CacheStable
        ProcessTreeStopped = $ProcessTreeStopped
        Phase = $phase
    }
}

function Get-GodotProcessTreeIds([int]$RootId) {
    $ids = [Collections.Generic.List[int]]::new()
    $ids.Add($RootId)
    $all = $null
    try {
        $all = @(Get-CimInstance -ClassName Win32_Process -Property ProcessId, ParentProcessId -ErrorAction Stop)
    } catch {
        try {
            $all = @(Get-WmiObject -Class Win32_Process -Property ProcessId, ParentProcessId -ErrorAction Stop)
        } catch {
            return $ids.ToArray()
        }
    }
    $added = $true
    while ($added) {
        $added = $false
        foreach ($proc in $all) {
            $child = [int]$proc.ProcessId
            $parent = [int]$proc.ParentProcessId
            if ($ids.Contains($parent) -and -not $ids.Contains($child)) {
                $ids.Add($child)
                $added = $true
            }
        }
    }
    return $ids.ToArray()
}

# Stops only the process tree that this runner created. taskkill /T covers children that PowerShell
# did not see; the recorded PIDs are the fallback and the verification. No Godot process is ever
# selected by name.
function Stop-GodotProcessTree([int]$RootId, [int]$TimeoutMilliseconds = 5000) {
    $ids = @(Get-GodotProcessTreeIds $RootId)
    $taskkill = Join-Path $env:SystemRoot 'System32\taskkill.exe'
    if ([IO.File]::Exists($taskkill)) {
        & $taskkill /T /F /PID $RootId 2>$null | Out-Null
    }
    $deadline = [DateTime]::UtcNow.AddMilliseconds($TimeoutMilliseconds)
    while ($true) {
        $alive = [Collections.Generic.List[object]]::new()
        foreach ($id in $ids) {
            $process = Get-Process -Id $id -ErrorAction SilentlyContinue
            if ($process) { $alive.Add($process) }
        }
        if ($alive.Count -eq 0) { return $true }
        if ([DateTime]::UtcNow -ge $deadline) { return $false }
        foreach ($process in $alive) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
        Start-Sleep -Milliseconds 100
    }
}

function Read-GodotLogText([string]$path) {
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        try { return [IO.File]::ReadAllText($path) } catch { Start-Sleep -Milliseconds 50 }
    }
    return ''
}

# Starts one import, waits for it, stops only its own tree on timeout, then applies the decision
# gate to the actual output and cache. There is deliberately no retry: an ambiguous result fails
# with diagnostics instead of looping.
function Invoke-GodotImportCache {
    param(
        [string]$Godot,
        [string]$ProjectRoot,
        [string[]]$ImportPaths,
        [string]$LogDirectory,
        [ValidateRange(1, 600)][int]$TimeoutSeconds = 90,
        [ValidateRange(0, 5000)][int]$StabilityDelayMilliseconds = 250,
        [string[]]$EngineArguments
    )
    $importOut = Join-Path $LogDirectory 'import.out'
    $importErr = Join-Path $LogDirectory 'import.err'
    if (-not $EngineArguments -or $EngineArguments.Count -eq 0) {
        $EngineArguments = @('--headless', '--path', ('"{0}"' -f $ProjectRoot), '--import', '--quit')
    }
    $importProcess = Start-Process -FilePath $Godot -ArgumentList $EngineArguments -WorkingDirectory $ProjectRoot -NoNewWindow -PassThru -RedirectStandardOutput $importOut -RedirectStandardError $importErr
    # Keep the handle: Windows PowerShell otherwise loses ExitCode on a fast exit.
    $null = $importProcess.Handle
    $timedOut = -not $importProcess.WaitForExit($TimeoutSeconds * 1000)
    $killed = $false
    $processTreeStopped = $true
    if ($timedOut) {
        $killed = $true
        $processTreeStopped = Stop-GodotProcessTree -RootId $importProcess.Id
        $null = $importProcess.WaitForExit(5000)
    }
    $exitCode = $null
    if ($importProcess.HasExited) { $exitCode = $importProcess.ExitCode }
    $importProcess.Dispose()
    $importText = (Read-GodotLogText $importOut) + "`n" + (Read-GodotLogText $importErr)
    $missingCache = @(Get-MissingImportCache $ImportPaths $ProjectRoot)
    $cacheStable = $false
    if ($processTreeStopped -and $missingCache.Count -eq 0) {
        $before = Get-ImportCacheFingerprint $ImportPaths $ProjectRoot
        Start-Sleep -Milliseconds $StabilityDelayMilliseconds
        $after = Get-ImportCacheFingerprint $ImportPaths $ProjectRoot
        $missingAfter = @(Get-MissingImportCache $ImportPaths $ProjectRoot)
        $cacheStable = ($before -eq $after) -and ($missingAfter.Count -eq 0)
        if ($missingAfter.Count -gt 0) { $missingCache = $missingAfter }
    }
    $decision = Get-GodotImportDecision -ExitCode $exitCode -TimedOut $timedOut -Output $importText -MissingCache $missingCache -CacheStable $cacheStable -ProcessTreeStopped $processTreeStopped
    $decision | Add-Member -NotePropertyName Killed -NotePropertyValue $killed
    $decision | Add-Member -NotePropertyName LogDirectory -NotePropertyValue $LogDirectory
    $decision | Add-Member -NotePropertyName Output -NotePropertyValue $importText
    $decision | Add-Member -NotePropertyName OutputPath -NotePropertyValue $importOut
    return $decision
}
