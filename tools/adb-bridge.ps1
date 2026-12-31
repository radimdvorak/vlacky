# One connection of a WSL adb client to the adb server on Windows, for
# `--adb-server windows` of tools/vlacky_device.py. Relays raw bytes between
# stdin/stdout and 127.0.0.1:5037, so the server needs no network port. Refuses
# unless the listener is exactly the adb.exe of the Windows SDK; never starts
# a server.
[CmdletBinding()]
param(
    # Tests only: a fake server and the executable it must belong to.
    [int]$TestPort = 0,
    [string]$TestExecutable = ''
)
$ErrorActionPreference = 'Stop'
try {
    $port = 5037
    if ($TestPort) {
        $port = $TestPort
        $expected = $TestExecutable
    } else {
        $sdk = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk") |
            Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'platform-tools\adb.exe')) } | Select-Object -First 1
        if (-not $sdk) { throw 'no Android SDK with platform-tools\adb.exe found on Windows' }
        $expected = Join-Path $sdk 'platform-tools\adb.exe'
    }
    $client = [Net.Sockets.TcpClient]::new()
    try { $client.Connect('127.0.0.1', $port) }
    catch { throw "no adb server runs on Windows (127.0.0.1:$port); start it there with the SDK adb" }
    $client.NoDelay = $true

    # After connecting: whoever is checked is the one we are connected to.
    # A listener has no remote port in any language; the state is translated.
    $owners = @(& "$env:SystemRoot\System32\netstat.exe" -ano |
        Where-Object { $_ -match "^\s*TCP\s+\S+:$port\s+(0\.0\.0\.0|\[::\]):0\s.*\s(\d+)\s*$" } |
        ForEach-Object { $Matches[2] } | Select-Object -Unique)
    $actual = if ($owners.Count -eq 1) { (Get-Process -Id $owners[0]).Path }
    if (-not $actual) { throw "cannot identify the process listening on port $port" }
    if ([IO.Path]::GetFullPath($actual) -ne [IO.Path]::GetFullPath($expected)) {
        throw "the server on port $port is not the Windows SDK adb ($actual, expected $expected)"
    }

    # Raw streams only; the PowerShell pipeline would decode them as text.
    $network = $client.GetStream()
    $up = [Console]::OpenStandardInput().CopyToAsync($network, 65536)
    $down = $network.CopyToAsync([Console]::OpenStandardOutput(), 65536)
    if ([Threading.Tasks.Task]::WaitAny($up, $down) -eq 0) {
        # The client sent everything; the answer may still be coming.
        try { $client.Client.Shutdown([Net.Sockets.SocketShutdown]::Send) } catch { }
        # Bounded, because a killed WSL side looks the same.
        [void][Threading.Tasks.Task]::WaitAny(@($down), 30000)
    }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
}
# Everything is written, the streams have no buffer. A normal exit would wait
# for the pending read of stdin and [Environment]::Exit takes two seconds.
[Diagnostics.Process]::GetCurrentProcess().Kill()
