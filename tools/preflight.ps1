# Advisory preflight before benchmark/test work. Read-only except optional `git fetch origin main`
# (remote-tracking ref only) when -NoFetch is not given.
[CmdletBinding()]
param(
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot),
    [string]$ExpectedCommit = '',
    [string]$ExpectedOriginMain = '',
    [switch]$NoFetch
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\provenance-common.ps1"
$ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path
$failed = $false
function Write-Preflight([string]$Status, [string]$Name, [string]$Detail) {
    Write-Output ("[{0}] {1}: {2}" -f $Status, $Name, $Detail)
    if ($Status -eq 'FAIL') { $script:failed = $true }
}

$headResult = Invoke-ProvenanceGit @('rev-parse', 'HEAD') $ProjectRoot
$actualHead = ''
if ($headResult.Ok) {
    $actualHead = @($headResult.Output -split "`r?`n") | Select-Object -First 1
    if ($null -eq $actualHead) { $actualHead = '' }
    $actualHead = ([string]$actualHead).Trim()
}
$headCheck = Test-PreflightSha -Label 'head' -Actual $actualHead -Expected $ExpectedCommit
Write-Preflight $headCheck.Status 'head' $headCheck.Detail

$source = Get-SourceProvenance -ProjectRoot $ProjectRoot
if ($source.Status -ne 'verified') {
    Write-Preflight 'FAIL' 'worktree' ([string]$source.Reason)
} elseif ($source.Dirty) {
    Write-Preflight 'WARN' 'worktree' ("dirty tree at HEAD {0}; DiffHash {1}; provenance is unverified" -f $source.Commit, $source.DiffHash)
} else {
    Write-Preflight 'PASS' 'worktree' ("clean at HEAD {0}" -f $source.Commit)
}

$processConflicts = Get-ProjectProcessConflicts -ProjectRoot $ProjectRoot
if (-not $processConflicts.Verified) {
    Write-Preflight 'WARN' 'processes' $processConflicts.Reason
} elseif (@($processConflicts.Conflicts).Count -gt 0) {
    $listed = @($processConflicts.Conflicts | ForEach-Object { "PID $($_.ProcessId) $($_.Name)" }) -join ', '
    Write-Preflight 'FAIL' 'processes' ("other Godot/test/tool process(es) reference this worktree: $listed")
} else {
    Write-Preflight 'PASS' 'processes' 'no other Godot/test/tool process references this worktree'
}

$fetchOk = $true
$fetchError = ''
if (-not $NoFetch) {
    $fetchResult = Invoke-ProvenanceGit @('fetch', 'origin', 'main', '--quiet') $ProjectRoot
    if (-not $fetchResult.Ok) {
        $fetchOk = $false
        $fetchError = if ($fetchResult.Detail) { $fetchResult.Detail } else { "git fetch exited $($fetchResult.Code)" }
    }
}
$originResult = Invoke-ProvenanceGit @('rev-parse', 'origin/main') $ProjectRoot
$actualOrigin = ''
if ($originResult.Ok) {
    $actualOrigin = @($originResult.Output -split "`r?`n") | Select-Object -First 1
    if ($null -eq $actualOrigin) { $actualOrigin = '' }
    $actualOrigin = ([string]$actualOrigin).Trim()
}
if (-not $fetchOk) {
    if ($ExpectedOriginMain) {
        Write-Preflight 'FAIL' 'origin-main' ("fetch failed: {0}; cannot verify expected {1} (local origin/main '{2}')" -f $fetchError, $ExpectedOriginMain, $actualOrigin)
    } else {
        Write-Preflight 'WARN' 'origin-main' ("fetch failed: {0}; local origin/main '{1}'" -f $fetchError, $actualOrigin)
    }
} else {
    $originCheck = Test-PreflightSha -Label 'origin/main' -Actual $actualOrigin -Expected $ExpectedOriginMain
    Write-Preflight $originCheck.Status 'origin-main' $originCheck.Detail
}

if ($failed) { exit 1 }
exit 0
