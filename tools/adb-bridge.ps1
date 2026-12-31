# One connection of a WSL adb client to the adb server on Windows, for
# `--adb-server windows` of tools/vlacky_device.py. Relays raw bytes between
# stdin/stdout and 127.0.0.1:5037, so the server needs no network port. Refuses
# unless the server at the other end is exactly the adb.exe of the Windows
# SDK; never starts a server.
[CmdletBinding()]
param(
    # Tests only: a fake server and the executable it must belong to.
    [int]$TestPort = 0,
    [string]$TestExecutable = '',
    # After the client finished sending: the longest silence of the server.
    [int]$IdleMilliseconds = 30000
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

    # The owner of the server's end of this very connection, before any byte
    # of the client is sent. Matched by both endpoints: other listeners on
    # the port do not matter and the state names are translated.
    $ends = '^\s*TCP\s+127\.0\.0\.1:{0}\s+127\.0\.0\.1:{1}\s.*\s([1-9]\d*)\s*$' -f $port, $client.Client.LocalEndPoint.Port
    $actual = ''
    for ($attempt = 0; $attempt -lt 20 -and -not $actual; $attempt++) {
        if ($attempt) { Start-Sleep -Milliseconds 100 }
        $owner = & "$env:SystemRoot\System32\netstat.exe" -ano -p TCP | Where-Object { $_ -match $ends } |
            ForEach-Object { $Matches[1] } | Select-Object -First 1
        if ($owner) { $actual = (Get-Process -Id $owner).Path }
    }
    if (-not $actual) { throw "cannot identify the server process on port $port" }
    if ([IO.Path]::GetFullPath($actual) -ne [IO.Path]::GetFullPath($expected)) {
        throw "the server on port $port is not the Windows SDK adb ($actual, expected $expected)"
    }

    # Raw streams only; the PowerShell pipeline would decode them as text.
    $network = $client.GetStream()
    $output = [Console]::OpenStandardOutput()
    $buffer = [byte[]]::new(65536)
    $up = [Console]::OpenStandardInput().CopyToAsync($network, 65536)
    $down = $network.ReadAsync($buffer, 0, $buffer.Length)
    while ($true) {
        if ($up) {
            [void][Threading.Tasks.Task]::WaitAny($up, $down)
            if ($up.IsCompleted) {
                # The client sent everything; the answer may still be coming.
                $up = $null
                try { $client.Client.Shutdown([Net.Sockets.SocketShutdown]::Send) } catch { }
            }
        } elseif ([Threading.Tasks.Task]::WaitAny(@($down), $IdleMilliseconds) -lt 0) {
            break # silent for too long; a killed WSL side looks the same
        }
        if ($down.IsCompleted) {
            if ($down.IsFaulted -or $down.Result -eq 0) { break }
            $output.Write($buffer, 0, $down.Result)
            $down = $network.ReadAsync($buffer, 0, $buffer.Length)
        }
    }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
}
# Everything is written, the streams have no buffer. A normal exit would wait
# for the pending read of stdin and [Environment]::Exit takes two seconds.
[Diagnostics.Process]::GetCurrentProcess().Kill()
