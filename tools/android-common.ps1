# Shared by export, release and adb entry points. Never prints credentials.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$AndroidPackage = 'cz.vlacky.hra'
. "$PSScriptRoot\provenance-common.ps1"
. "$PSScriptRoot\adb-lock-common.ps1"
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'tests\godot-import.ps1')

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

# Godot 4.7.2 crashes at random while importing on several threads on a CI runner (92 of 302
# clean imports, with and without Sentry; 0 of 64 on one thread). Staged builds use one thread.
$singleThreadImport = "`n[editor]`n`nimport/use_multiple_threads=false`n"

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

# Whether the engine log named by --log-file holds build errors (the same rule as windows.ps1).
function Test-GodotLogErrors([string[]]$Arguments) {
    $index = [Array]::IndexOf($Arguments, '--log-file')
    if ($index -lt 0 -or -not (Test-Path -LiteralPath $Arguments[$index + 1])) { return $false }
    $lines = @(Get-Content -LiteralPath $Arguments[$index + 1] -Encoding UTF8 -ErrorAction Stop) -replace '\x1b\[[0-9;]*m', ''
    return @($lines -match '^\s*(SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store\.))').Count -gt 0
}

function Invoke-Checked([string]$File, [string[]]$Arguments, [string]$Step = '') {
    # The engine occasionally fails to exit after finishing an import or export.
    # Such a call is stopped after a generous limit and repeated once; every call
    # is idempotent. A native crash (0xC0000005, 0xC0000374: seen on the CI runner
    # during a multi-threaded import) is repeated once as well, unless the crashed
    # attempt logged an error (a warm repeat could skip it) or its log cannot be read.
    # Other tools run in place with no limit.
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
                $tracked = $null
                $stopped = $false
                try {
                    $tracked = Start-TrackedProcess @{ FilePath = $processFile; ArgumentList = $quoted; NoNewWindow = $true }
                    $process = $tracked.Process
                    Write-BuildTiming 'WAIT' $Step "attempt=$attempt/$attempts pid=$($process.Id) timeout=1200s"
                    if ($process.WaitForExit(1200000)) {
                        $exitCode = $process.ExitCode
                        $stopped = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
                        if (-not $stopped) { Write-Warning ("Could not confirm cleanup of the process tree for {0} (PID {1})." -f $Step, $process.Id) }
                        $state = if ($exitCode -eq 0) { 'DONE' } else { 'FAILED' }
                        $result += " pid=$($process.Id) exit=$exitCode"
                        # NTSTATUS errors 0xC0000000-0xCFFFFFFF as a signed exit code.
                        $crashed = $exitCode -ge -1073741824 -and $exitCode -lt -805306368
                        if (-not $crashed -or $attempt -ge $attempts -or -not $stopped -or (Test-GodotLogErrors $Arguments)) { break }
                        $state = 'CRASHED'
                        Write-Warning ("{0} crashed (0x{1:X8}); repeating it (attempt {2} of {3})." -f $Step, $exitCode, $attempt, $attempts)
                    } else {
                        $state = 'TIMEOUT'
                        $result += " pid=$($process.Id)"
                        Write-Warning "Engine se po 20 minutách neukončil; zastavuji ho (pokus $attempt z $attempts)."
                        $stopped = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000
                        if (-not $stopped) { Write-Warning ("Process tree of {0} (PID {1}) could not be confirmed stopped after timeout." -f $Step, $process.Id) }
                        $exitCode = -1
                    }
                } finally {
                    if ($null -ne $tracked) {
                        if (-not $stopped) { $null = Stop-TrackedProcess $tracked -TimeoutMilliseconds 5000 }
                        try { $tracked.Process.Dispose() } catch { }
                    }
                }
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

# Body of one "## [Heading]" section of CHANGELOG.md or CHANGELOG.en.md, without the heading; empty when missing.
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

function ConvertFrom-AaptBadging {
    param([string]$Text)
    if (-not $Text) { return $null }
    if ($Text -match "(?m)^package: name='([^']+)' versionCode='([^']*)' versionName='([^']*)'") {
        return [ordered]@{ Package = $Matches[1]; VersionCode = $Matches[2]; VersionName = $Matches[3] }
    }
    return $null
}

function New-ApkIdentity {
    param([string]$Apk, $Badging)
    $result = [ordered]@{
        Status = 'unverified'
        Reason = $null
        Sha256 = $null
        Package = $null
        VersionCode = $null
        VersionName = $null
        SizeBytes = $null
        Build = $null
    }
    if (-not $Apk -or -not [IO.File]::Exists($Apk)) {
        $result.Reason = "APK file not found: $Apk"
        $result.Build = Get-ApkBuildProvenance -Apk $Apk -Identity $result
        return $result
    }
    try {
        $result.SizeBytes = [long](Get-Item -LiteralPath $Apk).Length
        $result.Sha256 = (Get-FileHash -LiteralPath $Apk -Algorithm SHA256).Hash.ToLowerInvariant()
    } catch {
        $result.Reason = "APK hash failed: $($_.Exception.Message)"
        $result.Build = Get-ApkBuildProvenance -Apk $Apk -Identity $result
        return $result
    }
    $result.Build = Get-ApkBuildProvenance -Apk $Apk -Identity $result
    $package = [string](Get-ProvenanceField $Badging 'Package')
    $versionCode = [string](Get-ProvenanceField $Badging 'VersionCode')
    $versionName = [string](Get-ProvenanceField $Badging 'VersionName')
    if (-not $package -or -not $versionCode -or -not $versionName) {
        $result.Reason = 'APK badging identity is incomplete (package/versionCode/versionName)'
        return $result
    }
    $result.Package = $package
    $result.VersionCode = $versionCode
    $result.VersionName = $versionName
    $result.Status = 'verified'
    $result.Reason = $null
    return $result
}

function Get-ApkIdentity {
    param([string]$Apk, [string]$Aapt)
    $result = [ordered]@{
        Status = 'unverified'
        Reason = $null
        Sha256 = $null
        Package = $null
        VersionCode = $null
        VersionName = $null
        SizeBytes = $null
    }
    if (-not $Aapt -or -not (Test-Path -LiteralPath $Aapt -PathType Leaf)) {
        $result.Reason = "aapt not found: $Aapt"
        return $result
    }
    if (-not $Apk -or -not [IO.File]::Exists($Apk)) {
        $result.Reason = "APK file not found: $Apk"
        return $result
    }
    $previous = $ErrorActionPreference
    $badging = @()
    $code = 1
    try {
        $ErrorActionPreference = 'Continue'
        $badging = @(& $Aapt dump badging $Apk 2>&1 | ForEach-Object { "$_" })
        $code = $LASTEXITCODE
    } catch {
        $result.Reason = "aapt dump badging failed: $($_.Exception.Message)"
        return $result
    } finally {
        $ErrorActionPreference = $previous
    }
    if ($code -ne 0) {
        $result.Reason = "aapt dump badging failed (exit $code)"
        return $result
    }
    $parsed = ConvertFrom-AaptBadging ($badging -join "`n")
    if ($null -eq $parsed) {
        $result.Reason = 'aapt badging has no package identity'
        return $result
    }
    return (New-ApkIdentity -Apk $Apk -Badging $parsed)
}

function ConvertFrom-PmPathOutput {
    param([string[]]$Lines)
    $paths = [Collections.Generic.List[string]]::new()
    foreach ($line in @($Lines)) {
        $text = ([string]$line).Trim()
        if ($text -match '^package:(.+)$') {
            $path = $Matches[1].Trim()
            if ($path -and -not $paths.Contains($path)) { $paths.Add($path) }
        }
    }
    return @($paths.ToArray())
}

function ConvertFrom-Sha256SumOutput {
    param([string[]]$Lines)
    foreach ($line in @($Lines)) {
        if (([string]$line).Trim() -match '^([0-9a-fA-F]{64})\s+\*?(.+)$') { return $Matches[1].ToLowerInvariant() }
    }
    return ''
}

function ConvertFrom-DumpsysPackageVersion {
    param([string[]]$Lines)
    $text = (@($Lines) | ForEach-Object { [string]$_ }) -join "`n"
    $result = [ordered]@{ VersionCode = ''; VersionName = '' }
    if ($text -match '(?m)\bversionCode=(\d+)\b') { $result.VersionCode = $Matches[1] }
    if ($text -match '(?m)\bversionName=([^\s]+)') { $result.VersionName = $Matches[1] }
    return $result
}

function ConvertFrom-AndroidGetpropOutput {
    param([string[]]$Lines)
    $all = @{}
    foreach ($line in @($Lines)) {
        if (([string]$line) -match '^\[([^\]]+)\]: \[(.*)\]\s*$') { $all[$Matches[1]] = $Matches[2] }
    }
    return [ordered]@{
        Manufacturer = [string]$all['ro.product.manufacturer']
        Model = [string]$all['ro.product.model']
        Device = [string]$all['ro.product.device']
        AndroidRelease = [string]$all['ro.build.version.release']
        AndroidSdk = [string]$all['ro.build.version.sdk']
        Abi = [string]$all['ro.product.cpu.abi']
        Hardware = [string]$all['ro.hardware']
    }
}

function ConvertFrom-SurfaceFlingerGlesOutput {
    param([string[]]$Lines)
    foreach ($line in @($Lines)) {
        if (([string]$line) -match '^GLES:\s*(.+)$') {
            $raw = $Matches[1].Trim()
            $parts = @($raw -split ',\s*', 3)
            $result = [ordered]@{ Raw = $raw; Vendor = ''; Gpu = ''; Api = '' }
            if ($parts.Count -ge 2) { $result.Vendor = $parts[0]; $result.Gpu = $parts[1] }
            if ($parts.Count -ge 3) { $result.Api = $parts[2] }
            return $result
        }
    }
    return $null
}

# Pure decision for -ReuseInstalled: identical SHA-256 -> reuse; hash mismatch or not installed -> safe
# in-place install of the supplied APK (-r keeps app data); unverifiable identity or split APKs -> refusal.
# versionCode/versionName are supplementary diagnostics only, never proof of identity.
function Get-ApkReuseDecision {
    param(
        [string]$SuppliedSha256,
        [string]$SuppliedVersionCode = '',
        [string]$SuppliedVersionName = '',
        [string[]]$InstalledPaths = @(),
        [string]$InstalledSha256 = '',
        [string]$HashSource = '',
        [string]$InstalledVersionCode = '',
        [string]$InstalledVersionName = '',
        [bool]$PmPathFailed = $false,
        [string]$PmPathError = '',
        [string]$HashError = ''
    )
    $supplied = if ($SuppliedSha256) { $SuppliedSha256.Trim().ToLowerInvariant() } else { '' }
    $installed = if ($InstalledSha256) { $InstalledSha256.Trim().ToLowerInvariant() } else { '' }
    $paths = @($InstalledPaths | Where-Object { $_ -and ([string]$_).Trim() } | ForEach-Object { ([string]$_).Trim() } | Select-Object -Unique)
    $result = [ordered]@{
        Action = 'Fail'
        Reason = ''
        Message = ''
        SuppliedSha256 = $(if ($supplied -match '^[0-9a-f]{64}$') { $supplied } else { $null })
        InstalledSha256 = $(if ($installed -match '^[0-9a-f]{64}$') { $installed } else { $null })
        InstalledPaths = @($paths)
        HashSource = $(if ($HashSource) { $HashSource } else { $null })
        SuppliedVersionCode = $SuppliedVersionCode
        SuppliedVersionName = $SuppliedVersionName
        InstalledVersionCode = $InstalledVersionCode
        InstalledVersionName = $InstalledVersionName
    }
    if ($PmPathFailed) {
        $detail = if ($PmPathError) { $PmPathError } else { 'adb pm path failed without detail' }
        $result.Reason = 'pm-path-failed'
        $result.Message = "Installed APK identity cannot be verified: adb pm path failed ($detail). Refusing to continue."
        return [pscustomobject]$result
    }
    if ($supplied -notmatch '^[0-9a-f]{64}$') {
        $result.Reason = 'supplied-hash-unavailable'
        $result.Message = 'Installed APK identity cannot be verified: the supplied APK SHA-256 is missing or invalid. Refusing to continue.'
        return [pscustomobject]$result
    }
    if ($paths.Count -eq 0) {
        $result.Action = 'Install'
        $result.Reason = 'not-installed'
        $result.Message = 'Benchmark package is not installed; safely installing the supplied APK with adb install --no-incremental -r.'
        return [pscustomobject]$result
    }
    if ($paths.Count -gt 1) {
        $result.Reason = 'split-apk'
        $result.Message = "Installed benchmark package is split across $($paths.Count) APKs, so -ReuseInstalled cannot verify it matches the single supplied APK. Refusing to reuse or replace the split installation (no install/uninstall attempted). Installed paths: $($paths -join ', ')"
        return [pscustomobject]$result
    }
    if ($installed -notmatch '^[0-9a-f]{64}$') {
        $detail = if ($HashError) { $HashError } else { 'no SHA-256 source available' }
        $result.Reason = 'hash-unavailable'
        $result.Message = "Installed APK identity is unverifiable: SHA-256 of $($paths[0]) could not be read ($detail). Refusing to continue without identity verification."
        return [pscustomobject]$result
    }
    if ($supplied -eq $installed) {
        $result.Action = 'Reuse'
        $result.Reason = 'identical'
        $result.Message = "Installed benchmark APK matches the supplied APK (SHA-256 $supplied); reusing the installed package."
        if ($SuppliedVersionCode -and $InstalledVersionCode -and $SuppliedVersionCode -ne $InstalledVersionCode) {
            $result.Message += " Diagnostic: versionCode differs (supplied $SuppliedVersionCode, installed $InstalledVersionCode); SHA-256 is authoritative."
        }
        return [pscustomobject]$result
    }
    $result.Action = 'Install'
    $result.Reason = 'hash-mismatch'
    $diagnostic = ''
    if ($SuppliedVersionCode -and $InstalledVersionCode -and $SuppliedVersionCode -eq $InstalledVersionCode) {
        $diagnostic = " VersionCode is equal ($SuppliedVersionCode) but SHA-256 differs; versionCode is only a diagnostic, never proof of identity."
    }
    $result.Message = "Installed benchmark APK SHA-256 ($installed) differs from the supplied APK ($supplied); safely installing the supplied APK in place with adb install --no-incremental -r (user data kept).$diagnostic"
    return [pscustomobject]$result
}

# Gather installed APK identity without root: pm path, then shell sha256sum, falling back to
# adb pull to %TEMP%\vlacky-* and a local SHA-256. Split APKs and missing packages are returned
# as facts for Get-ApkReuseDecision; adb failures are reported as unverified evidence.
function Get-InstalledApkEvidence {
    param(
        [string]$Adb,
        [string[]]$Target,
        [string]$Package,
        [string]$TempRoot = ''
    )
    $evidence = [ordered]@{
        PmPathOk = $false
        PmPathError = ''
        Paths = @()
        InstalledVersionCode = ''
        InstalledVersionName = ''
        Sha256 = ''
        HashSource = ''
        HashError = ''
    }
    $pm = Invoke-AdbRetry $Adb $Target @('shell', 'pm', 'path', $Package)
    if ($pm.Code -ne 0) {
        $evidence.PmPathError = Format-AdbFailure @('shell', 'pm', 'path', $Package) $pm
        return [pscustomobject]$evidence
    }
    $evidence.PmPathOk = $true
    $paths = @(ConvertFrom-PmPathOutput -Lines $pm.Output)
    $evidence.Paths = @($paths)
    if ($paths.Count -gt 0) {
        $dump = Invoke-AdbRetry $Adb $Target @('shell', 'dumpsys', 'package', $Package)
        if ($dump.Code -eq 0) {
            $versions = ConvertFrom-DumpsysPackageVersion -Lines $dump.Output
            $evidence.InstalledVersionCode = $versions.VersionCode
            $evidence.InstalledVersionName = $versions.VersionName
        }
    }
    if ($paths.Count -ne 1) { return [pscustomobject]$evidence }
    $path = $paths[0]
    $errors = [Collections.Generic.List[string]]::new()
    $shell = Invoke-AdbRetry $Adb $Target @('shell', 'sha256sum', $path)
    if ($shell.Code -eq 0) {
        $hash = ConvertFrom-Sha256SumOutput -Lines $shell.Output
        if ($hash -match '^[0-9a-f]{64}$') {
            $evidence.Sha256 = $hash
            $evidence.HashSource = 'adb-shell-sha256sum'
            return [pscustomobject]$evidence
        }
        $errors.Add("adb shell sha256sum returned no SHA-256: $($shell.Output -join ' ')")
    } else {
        $errors.Add((Format-AdbFailure @('shell', 'sha256sum', $path) $shell))
    }
    $root = if ($TempRoot) { $TempRoot } else { [IO.Path]::GetTempPath() }
    $local = Join-Path $root ('vlacky-installed-apk-' + [guid]::NewGuid().ToString('N') + '.apk')
    try {
        $pull = Invoke-AdbRetry $Adb $Target @('pull', $path, $local)
        if ($pull.Code -eq 0 -and [IO.File]::Exists($local) -and (Get-Item -LiteralPath $local).Length -gt 0) {
            try {
                $localHash = (Get-FileHash -LiteralPath $local -Algorithm SHA256).Hash.ToLowerInvariant()
                if ($localHash -match '^[0-9a-f]{64}$') {
                    $evidence.Sha256 = $localHash
                    $evidence.HashSource = 'adb-pull-sha256'
                    return [pscustomobject]$evidence
                }
                $errors.Add('local SHA-256 of the pulled APK was invalid')
            } catch {
                $errors.Add("local SHA-256 failed: $($_.Exception.Message)")
            }
        } elseif ($pull.Code -ne 0) {
            $errors.Add((Format-AdbFailure @('pull', $path, $local) $pull))
        } else {
            $errors.Add('adb pull produced no APK file')
        }
    } finally {
        try { if ([IO.File]::Exists($local)) { Remove-Item -LiteralPath $local -Force -ErrorAction Stop } } catch { }
    }
    $evidence.HashError = ($errors -join '; ')
    return [pscustomobject]$evidence
}

function Get-AndroidDeviceParameters {
    param([string]$Adb, [string[]]$Target)
    $device = [ordered]@{
        Status = 'unverified'
        Reason = $null
        Manufacturer = $null
        Model = $null
        Device = $null
        AndroidRelease = $null
        AndroidSdk = $null
        Abi = $null
        Hardware = $null
        GlesVendor = $null
        Gpu = $null
        GlesApi = $null
    }
    if (-not $Adb) {
        $device.Reason = 'adb path unavailable'
        return $device
    }
    $result = Invoke-AdbRetry $Adb $Target @('shell', 'getprop')
    if ($result.Code -ne 0) {
        $device.Reason = "getprop failed: $(Format-AdbFailure @('shell', 'getprop') $result)"
        return $device
    }
    $parsed = ConvertFrom-AndroidGetpropOutput -Lines $result.Output
    foreach ($key in @('Manufacturer', 'Model', 'Device', 'AndroidRelease', 'AndroidSdk', 'Abi', 'Hardware')) { $device[$key] = $parsed[$key] }
    $missing = @()
    if (-not $parsed.Model) { $missing += 'model' }
    if (-not $parsed.AndroidRelease) { $missing += 'Android release' }
    if (-not $parsed.AndroidSdk) { $missing += 'Android SDK' }
    $surface = Invoke-AdbRetry $Adb $Target @('shell', 'dumpsys', 'SurfaceFlinger')
    $gles = $null
    if ($surface.Code -eq 0) { $gles = ConvertFrom-SurfaceFlingerGlesOutput -Lines $surface.Output }
    if ($null -ne $gles) {
        $device['GlesVendor'] = $gles.Vendor
        $device['Gpu'] = $gles.Gpu
        $device['GlesApi'] = $gles.Api
    } else {
        $missing += 'GPU/renderer (SurfaceFlinger GLES)'
    }
    if ($missing.Count -gt 0) {
        $device.Reason = "device parameters incomplete: missing $($missing -join ', ')"
        return $device
    }
    $device.Status = 'verified'
    $device.Reason = $null
    return $device
}

function Get-AndroidBenchmarkProvenance {
    param(
        [string]$ProjectRoot,
        [string]$Godot,
        [DateTime]$StartedAt,
        [DateTime]$FinishedAt,
        [string]$Kind,
        $Configuration,
        $Device,
        $Apk,
        [string]$GitCommand = '',
        $Source = $null
    )
    $sourceProvenance = if ($null -ne $Source) { $Source } else { Get-SourceProvenance -ProjectRoot $ProjectRoot -GitCommand $GitCommand }
    $version = Get-GodotVersionText $Godot
    $launcher = [ordered]@{
        Status = if ($null -ne $sourceProvenance) { [string]$sourceProvenance.Status } else { 'unverified' }
        Reason = if ($null -ne $sourceProvenance) { $sourceProvenance.Reason } else { 'source provenance unavailable' }
        Commit = if ($null -ne $sourceProvenance) { $sourceProvenance.Commit } else { $null }
        Dirty = if ($null -ne $sourceProvenance) { $sourceProvenance.Dirty } else { $null }
        DiffHash = if ($null -ne $sourceProvenance) { $sourceProvenance.DiffHash } else { $null }
        GodotVersion = $version
    }
    return New-BenchmarkProvenance -Kind $Kind -Source $sourceProvenance -StartedAt (Format-ProvenanceTimestamp $StartedAt) -FinishedAt (Format-ProvenanceTimestamp $FinishedAt) -GodotVersion $version -Launcher $launcher -Configuration $Configuration -Device $Device -Apk $Apk -RequireDevice -RequireApk
}
