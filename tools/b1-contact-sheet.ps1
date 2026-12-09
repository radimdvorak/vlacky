[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT_CONSOLE,
    [string]$Output = (Join-Path ([IO.Path]::GetTempPath()) 'vlacky-b1-visual')
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
if (-not $Godot) { $Godot = (Get-Command godot, godot4 -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
if (-not $Godot) { throw 'Pass -Godot or set GODOT_CONSOLE.' }
$project = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Path $Output -Force | Out-Null
$stdout = Join-Path $Output 'stdout.log'
$stderr = Join-Path $Output 'stderr.log'
$engine = Join-Path $Output 'engine.log'
# A real window is required: the board captures the rendered map and the 3D view.
$arguments = @(
    '--path', ('"{0}"' -f $project),
    '--audio-driver', 'Dummy',
    '--log-file', ('"{0}"' -f $engine),
    '--script', 'res://tests/view_test.gd',
    '--', ('"--b1-visual={0}"' -f $Output)
)
$process = Start-Process -FilePath $Godot -ArgumentList $arguments -WorkingDirectory $project -WindowStyle Normal -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
$null = $process.Handle
Write-Output "VI-B1 visual board: $Output"
$watch = [Diagnostics.Stopwatch]::StartNew()
$lines = 0
function Read-Log([string]$Path) {
    try {
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $reader = [IO.StreamReader]::new($stream)
        try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
    } catch [IO.IOException] { return '' }
}
try {
    while (-not $process.HasExited) {
        Start-Sleep -Milliseconds 250
        $errors = Read-Log $stderr
        if ($errors -match 'SCRIPT ERROR:') { throw $errors }
        $content = @((Read-Log $stdout) -split "\r?\n" | Where-Object { $_ -ne '' })
        if ($content.Count -gt $lines) { $content | Select-Object -Skip $lines | Write-Output; $lines = $content.Count }
        if ($watch.Elapsed.TotalSeconds -gt 600) { throw 'The VI-B1 visual board timed out.' }
    }
    $process.WaitForExit()
    $errors = [IO.File]::ReadAllText($stderr)
    if ($process.ExitCode -ne 0 -or $errors -match 'SCRIPT ERROR:') {
        throw "The VI-B1 visual board failed (exit $($process.ExitCode)): $errors"
    }
} finally {
    if (-not $process.HasExited) { Stop-Process -InputObject $process -Force }
}
foreach ($name in @('b1-contact-sheet-2d.png', 'b1-contact-sheet-3d.png', 'b1-visual-report.txt')) {
    $path = Join-Path $Output $name
    if (-not (Test-Path -LiteralPath $path)) { throw "Missing $name in $Output" }
    Write-Output $path
}
Get-Content -LiteralPath (Join-Path $Output 'b1-visual-report.txt') -Encoding UTF8
