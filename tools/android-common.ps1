# Shared by export, release and adb entry points. Never prints credentials.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$AndroidPackage = 'cz.vlacky.hra'

function Remove-AndroidExportStage([string]$Path) {
    $resolvedStage = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not $resolvedStage.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFileName($resolvedStage) -notmatch '^vlacky-export-[a-f0-9]{32}$') { throw 'Odmítnut nečekaný cíl úklidu exportu.' }
    if (-not (Test-Path -LiteralPath $resolvedStage)) { return $true }
    try {
        Remove-Item -LiteralPath $resolvedStage -Recurse -Force -ErrorAction Stop
        return $true
    } catch [IO.IOException] {
        # Gradle can retain its working directory after the signed APK is done.
        # Cleanup must not turn a verified build into a failed release.
        Write-Warning "Dočasný export je stále používaný jiným procesem; sestavení je hotové. Složka zůstává: $resolvedStage"
        return $false
    }
}

function Get-GodotConsolePreference([string]$Explicit = '', [string]$ProcessValue = $env:GODOT_CONSOLE, [string]$UserValue = [Environment]::GetEnvironmentVariable('GODOT_CONSOLE', 'User')) {
    if ($Explicit) { return $Explicit }
    if ($ProcessValue) { return $ProcessValue }
    if ($UserValue) { return $UserValue }
    return ''
}

function Resolve-GodotDirectEngine([string]$File) {
    # On Windows the console launcher can survive its engine after import.
    # Monitor the actual engine when its sibling is present.
    if ($File -match '_console\.exe$') {
        $directEngine = $File -replace '_console\.exe$', '.exe'
        if (Test-Path -LiteralPath $directEngine) { return $directEngine }
    }
    return $File
}

function Resolve-AndroidTools([string]$Godot, [string]$Jdk, [string]$Sdk) {
    $Godot = Get-GodotConsolePreference $Godot
    $machineConfig = Join-Path $env:LOCALAPPDATA 'Vlacky\android-tools.json'
    if (Test-Path -LiteralPath $machineConfig) {
        $savedTools = Get-Content -LiteralPath $machineConfig -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not $Godot) { $Godot = $savedTools.Godot }
        if (-not $Jdk -and -not $env:JAVA_HOME) { $Jdk = $savedTools.Jdk }
        if (-not $Sdk -and -not $env:ANDROID_HOME -and -not $env:ANDROID_SDK_ROOT) { $Sdk = $savedTools.Sdk }
    }
    if (-not $Godot) { $Godot = Get-Command godot, godot4 -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source }
    if (-not $Godot) { throw 'Předejte -Godot nebo nastavte GODOT_CONSOLE.' }
    $Godot = (Get-Command $Godot -ErrorAction Stop).Source
    $versionOutput = & $Godot --version
    $engineVersion = @($versionOutput)[0].Trim()
    if ($LASTEXITCODE) { throw 'Godot --version selhal.' }
    if ($engineVersion -notmatch '^(\d+\.\d+\.\d+)\.stable') { throw 'Android vydání vyžaduje stabilní Godot s verzí x.y.z.' }
    $shortVersion = $Matches[1]
    $jdkCandidates = @($Jdk, $env:JAVA_HOME, "$env:LOCALAPPDATA\Vlacky\tools\jdk-17")
    foreach ($jdkParent in @("$env:ProgramFiles\Eclipse Adoptium", "$env:ProgramFiles\Microsoft", "$env:ProgramFiles\Java")) {
        if (Test-Path -LiteralPath $jdkParent) { $jdkCandidates += @(Get-ChildItem -LiteralPath $jdkParent -Directory -Filter '*17*' | Select-Object -ExpandProperty FullName) }
    }
    $java = $jdkCandidates | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'bin\javac.exe')) -and (Select-String -LiteralPath (Join-Path $_ 'release') -Pattern '^JAVA_VERSION="17\.' -Quiet) } | Select-Object -First 1
    if (-not $java) { throw 'Chybí JDK 17. winget install EclipseAdoptium.Temurin.17.JDK nebo -Jdk.' }
    $sdkHome = @($Sdk, $env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk") | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'platform-tools\adb.exe')) } | Select-Object -First 1
    if (-not $sdkHome) { throw 'Chybí Android SDK; předejte -Sdk nebo nastavte ANDROID_HOME.' }
    $platform = Get-ChildItem -LiteralPath (Join-Path $sdkHome 'platforms') -Directory | Where-Object { $_.Name -match '^android-\d+$' } | Sort-Object { [int]($_.Name -replace '^android-', '') } -Descending | Select-Object -First 1
    $build = Get-ChildItem -LiteralPath (Join-Path $sdkHome 'build-tools') -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'apksigner.bat') } | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    if (-not $platform -or -not $build) { throw 'Chybí Android SDK platform nebo build-tools.' }
    return @{ Godot=$Godot; Version=$shortVersion; Jdk=$java; Sdk=$sdkHome; Platform=$platform.FullName; BuildTools=$build.FullName; Adb=(Join-Path $sdkHome 'platform-tools\adb.exe'); Templates=(Join-Path $env:APPDATA "Godot\export_templates\$shortVersion.stable") }
}

function Write-BuildTiming([string]$Event, [string]$Step, [string]$Detail = '') {
    # Host output keeps timing out of captured tool results. Never log arguments:
    # signing commands can contain passwords and paths to private keys.
    Write-Host ('[{0}] {1} {2}{3}' -f (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss.fffK'), $Event, $Step, $(if ($Detail) { ' | ' + $Detail } else { '' }))
}

function Invoke-TimedStep([string]$Step, [scriptblock]$Action) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $state = 'FAILED'
    Write-BuildTiming 'START' $Step
    try {
        & $Action
        $state = 'DONE'
    } finally {
        Write-BuildTiming $state $Step ('elapsed={0:0.000}s' -f $watch.Elapsed.TotalSeconds)
    }
}

function Invoke-Checked([string]$File, [string[]]$Arguments, [string]$Step = '') {
    # The engine occasionally fails to exit after finishing an import or export.
    # Such a call is stopped after a generous limit and repeated once; every call
    # is idempotent. Other tools run in place with no limit.
    $guarded = [IO.Path]::GetFileName($File) -like 'Godot*'
    if (-not $Step) { $Step = [IO.Path]::GetFileName($File) }
    $attempts = if ($guarded) { 2 } else { 1 }
    $previousPreference = $ErrorActionPreference
    try {
        # Windows PowerShell represents native stderr as ErrorRecords when redirected.
        # Warnings on stderr are not build failures; the process exit code decides.
        $ErrorActionPreference = 'Continue'
        for ($attempt = 1; $attempt -le $attempts; $attempt++) {
            $watch = [Diagnostics.Stopwatch]::StartNew()
            $state = 'FAILED'
            $result = "attempt=$attempt/$attempts"
            Write-BuildTiming 'START' $Step "attempt=$attempt/$attempts"
            try {
                if (-not $guarded) {
                    & $File @Arguments
                    $exitCode = $LASTEXITCODE
                    $state = if ($exitCode -eq 0) { 'DONE' } else { 'FAILED' }
                    $result += " exit=$exitCode"
                    break
                }
                $quoted = ($Arguments | ForEach-Object { if ($_ -match '[\s"]' -or $_ -eq '') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
                $processFile = Resolve-GodotDirectEngine $File
                $process = Start-Process -FilePath $processFile -ArgumentList $quoted -NoNewWindow -PassThru
                $null = $process.Handle
                Write-BuildTiming 'WAIT' $Step "attempt=$attempt/$attempts pid=$($process.Id) timeout=1200s"
                if ($process.WaitForExit(1200000)) {
                    $exitCode = $process.ExitCode
                    $state = if ($exitCode -eq 0) { 'DONE' } else { 'FAILED' }
                    $result += " pid=$($process.Id) exit=$exitCode"
                    break
                }
                $state = 'TIMEOUT'
                $result += " pid=$($process.Id)"
                Write-Warning "Engine se po 20 minutách neukončil; zastavuji ho (pokus $attempt z $attempts)."
                Stop-Process -Id $process.Id -Force
                $exitCode = -1
            } finally {
                Write-BuildTiming $state $Step ('{0} elapsed={1:0.000}s' -f $result, $watch.Elapsed.TotalSeconds)
            }
            if ($attempt -lt $attempts) { Write-BuildTiming 'RETRY' $Step ('next_attempt={0}/{1}' -f ($attempt + 1), $attempts) }
        }
    } finally { $ErrorActionPreference = $previousPreference }
    if ($exitCode -ne 0) { throw "Selhal nástroj $([IO.Path]::GetFileName($File)) (kód $exitCode)." }
}

function Write-Utf8([string]$Path, [string]$Text) { [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false)) }

function Get-ReleaseCode([string]$Version) {
    if ($Version -notmatch '^(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})$') { throw 'Verze musí být x.y.z; každá část 0–999 bez úvodních nul.' }
    $code = [int]$Matches[1] * 1000000 + [int]$Matches[2] * 1000 + [int]$Matches[3]
    if ($code -le 1) { throw 'Použijte verzi nejméně 0.0.2 (původní ladicí APK mělo kód 1).' }
    return $code
}

# Body of one "## [Heading]" section of CHANGELOG.md, without the heading; empty when missing.
function Get-ChangelogSection([string]$Text, [string]$Heading) {
    $lines = $Text -split "`r?`n"
    $body = $null
    foreach ($line in $lines) {
        if ($line -match '^## \[([^\]]+)\]') {
            if ($null -ne $body) { break }
            if ($Matches[1] -eq $Heading) { $body = [Collections.Generic.List[string]]::new() }
            continue
        }
        if ($null -ne $body) { $body.Add($line) }
    }
    if ($null -eq $body) { return '' }
    return ($body -join "`n").Trim()
}

function Get-SigningDirectory { return (Join-Path $env:LOCALAPPDATA 'Vlacky\signing') }

# Windows metadata shares the signed feed with Android; clients verify before launch.
function Get-WindowsUpdateArtifact([string]$Path, [string]$Version, [string]$Repository) {
    $null = Get-ReleaseCode $Version
    $file = Get-Item -LiteralPath $Path
    $name = "Vlacky-$Version-windows-x64.msi"
    if ($file.Name -ne $name -or $file.Length -le 0 -or $file.Length -gt 512MB) { throw 'Neplatný instalátor pro podepsaný manifest.' }
    return [ordered]@{
        url = "https://github.com/$Repository/releases/download/v$Version/$name"
        size = $file.Length
        sha256 = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
}

function Get-SigningConfig {
    $path = Join-Path (Get-SigningDirectory) 'credentials.xml'
    if (-not (Test-Path -LiteralPath $path)) { throw 'Chybí vydávací klíče. Nejprve tools/android.ps1 -InitializeSigning.' }
    return Import-Clixml -LiteralPath $path
}

function Get-PlainPassword($Secure) {
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
}

function Get-AdbTarget([string]$Adb, [string]$Device) {
    $previousPreference = $ErrorActionPreference
    try {
        # ADB reports a normal daemon startup on stderr. Treat its exit code,
        # not PowerShell's native stderr ErrorRecord, as the failure signal.
        $ErrorActionPreference = 'Continue'
        $output = @(& $Adb devices 2>&1)
        $exitCode = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previousPreference }
    if ($exitCode -ne 0) { throw 'ADB nedokázalo vypsat připojená zařízení.' }
    $rows = @($output | Where-Object { "$_" -match '^\S+\s+device$' })
    if ($Device) {
        if (-not ($rows | Where-Object { ($_ -split '\s+')[0] -eq $Device })) { throw 'Vybrané zařízení není autorizované. Odemkněte tablet a povolte ladění USB.' }
        return @('-s', $Device)
    }
    if ($rows.Count -ne 1) { throw 'Musí být připojen právě jeden autorizovaný tablet; případně předejte -Device. Povolte ladění USB na tabletu.' }
    return @('-s', ($rows[0] -split '\s+')[0])
}

# One ADB command for the chosen device (`-s <serial>` from Get-AdbTarget). A wireless device or
# the adb daemon may drop between two polls; the command is then reconnected and repeated. A
# wireless `host:port` is connected again by address, a USB serial through `adb -s <serial> reconnect`.
# Code is the command's own exit code (never the reconnect's); Reconnect describes the last reconnect.
function Invoke-AdbRetry([string]$Adb, [string[]]$Target, [string[]]$Arguments, [int]$Attempts = 3, [int]$DelayMilliseconds = 700) {
    $previous = $ErrorActionPreference
    $output = @()
    $code = 0
    $reconnect = ''
    $attempt = 1
    try {
        # ADB writes daemon startup messages (e.g. "* daemon not running; starting now")
        # to stderr; evaluate $LASTEXITCODE instead of letting PowerShell abort on stderr,
        # including during reconnect/connect retries.
        $ErrorActionPreference = 'Continue'
        for (; $attempt -le $Attempts; $attempt++) {
            $output = @(& $Adb @Target @Arguments 2>&1 | ForEach-Object { "$_" })
            $code = $LASTEXITCODE
            if ($code -eq 0 -or $attempt -ge $Attempts -or -not (($output -join ' ') -match 'daemon not running|failed to start daemon|device offline|device .* not found|connection reset')) { break }
            Start-Sleep -Milliseconds $DelayMilliseconds
            $device = if ($Target.Count -ge 2) { $Target[1] } else { '' }
            $command = if ($device -match ':\d+$') { @('connect', $device) } elseif ($device) { @('-s', $device, 'reconnect') } else { @('reconnect') }
            $answer = @(& $Adb @command 2>&1 | ForEach-Object { "$_" })
            $reconnect = "adb $($command -join ' ') (exit $LASTEXITCODE): $(($answer | Where-Object { $_ }) -join ' ')"
        }
    } finally { $ErrorActionPreference = $previous }
    return [pscustomobject]@{ Code = $code; Output = $output; Attempts = [Math]::Min($attempt, $Attempts); Reconnect = $reconnect }
}

# The error of a failed ADB command: its exit code, arguments and output, and when reconnects
# were tried, the last one, so an exhausted retry says why the device did not come back.
function Format-AdbFailure([string[]]$Arguments, $Result) {
    $message = "ADB failed ($($Result.Code)) after $($Result.Attempts) attempt(s): $($Arguments -join ' ') / $($Result.Output -join ' ')"
    if ($Result.Reconnect) { $message += " / last reconnect: $($Result.Reconnect)" }
    return $message
}
