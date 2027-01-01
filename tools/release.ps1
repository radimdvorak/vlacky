[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Version, [string]$NotesFile, [string]$NotesFileEn,
    [switch]$Publish, [switch]$Install, [switch]$AndroidOnly,
    [string]$Godot=$env:GODOT_CONSOLE, [string]$Jdk, [string]$Sdk, [string]$Device,
    [string]$OutputDirectory=(Join-Path ([IO.Path]::GetTempPath()) ('vlacky-releases-' + [guid]::NewGuid().ToString('N')))
)
# The notes come from CHANGELOG.md and CHANGELOG.en.md; -NotesFile (Czech) and -NotesFileEn (English)
# replace the text of one language each. Publishing requires both finished changelogs in any case.
. "$PSScriptRoot\android-common.ps1"
. "$PSScriptRoot\release-common.ps1"
$releaseWatch = [Diagnostics.Stopwatch]::StartNew()
$releaseState = 'FAILED'
Write-BuildTiming 'START' "Release $Version"
try {
    $projectRoot = Split-Path -Parent $PSScriptRoot
    $tools = Invoke-TimedStep 'Release prerequisites' { Resolve-AndroidTools $Godot $Jdk $Sdk }
    $Godot = $tools.Godot
    $Jdk = $tools.Jdk
    $Sdk = $tools.Sdk
    $sourceCommit = (& git -C $projectRoot rev-parse HEAD).Trim()
    $code = Get-ReleaseCode $Version
    $config = Get-Content -LiteralPath "$projectRoot\updates\release.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    $repo = $config.repository
    if ($repo -ne 'radimdvorak/vlacky-releases') { throw 'Neočekávaný cílový repozitář vydání.' }
    if ($Publish -and (& git -C $projectRoot status --porcelain)) { throw 'Publikovat lze pouze čistý commit. Nejprve změny ověřte a commitněte.' }
    if ($Publish) {
        $notes = Get-ReleaseNotes $projectRoot $Version
        $notesEn = Get-ReleaseNotes $projectRoot $Version -English
    } else {
        # A local build may be made before the changelogs are finished.
        $notes = Get-ChangelogSection ([IO.File]::ReadAllText((Join-Path $projectRoot 'CHANGELOG.md'))) $Version
        if (-not $notes) { $notes = "Vláčky $Version" }
        $englishChangelog = Join-Path $projectRoot 'CHANGELOG.en.md'
        $notesEn = if (Test-Path -LiteralPath $englishChangelog -PathType Leaf) { Get-ChangelogSection ([IO.File]::ReadAllText($englishChangelog)) $Version } else { '' }
    }
    if ($NotesFile) { $notes = [IO.File]::ReadAllText([IO.Path]::GetFullPath($NotesFile)).Trim() }
    if ($NotesFileEn) { $notesEn = [IO.File]::ReadAllText([IO.Path]::GetFullPath($NotesFileEn)).Trim() }
    Assert-ReleaseNotes $notes 'České poznámky'
    if ($notesEn -or $Publish -or $NotesFileEn) { Assert-ReleaseNotes $notesEn 'Anglické poznámky' }
    if ($Publish) {
        $repositoryInfo = & gh repo view $repo --json nameWithOwner,isPrivate,viewerPermission
        if ($LASTEXITCODE) { throw 'Cílový repozitář neexistuje nebo není přístupný.' }
        $repositoryInfo = $repositoryInfo | ConvertFrom-Json
        if ($repositoryInfo.isPrivate -or $repositoryInfo.viewerPermission -ne 'ADMIN') { throw 'Vydávací repozitář musí být veřejný a spravovaný tímto účtem.' }
        Assert-NewerThanReleases $repo $code
    }
    $directory = Join-Path ([IO.Path]::GetFullPath($OutputDirectory)) "v$Version"
    if (Test-Path -LiteralPath $directory) { throw "Výstup už existuje; zvolte jiný -OutputDirectory: $directory" }
    New-Item -ItemType Directory -Path $directory | Out-Null
    # A clean checkout has no imported sounds or textures. Runtime tests cannot
    # create that cache and may never reach their summary after a preload failure.
    $probeUid = Join-Path $projectRoot 'tools\windows-updater-probe.gd.uid'
    $probeUidExisted = Test-Path -LiteralPath $probeUid
    # The engine sometimes never exits after the import; an import takes seconds, so
    # a hung attempt is stopped after five minutes and repeated (up to three times).
    Invoke-TimedStep 'Project import' {
        $importLog = Join-Path $directory 'import.log'
        $importExit = -1
        $importEngine = Resolve-GodotDirectEngine $Godot
        for ($attempt = 1; $attempt -le 3 -and $importExit -ne 0; $attempt++) {
            $attemptWatch = [Diagnostics.Stopwatch]::StartNew()
            Write-BuildTiming 'START' 'Project import attempt' "attempt=$attempt/3"
            $importArguments = "--headless --editor --path `"$projectRoot`" --import --quit --log-file `"$(Join-Path $directory 'import-engine.log')`""
            $importTracked = Start-TrackedProcess @{ FilePath = $importEngine; ArgumentList = $importArguments; NoNewWindow = $true; RedirectStandardOutput = $importLog; RedirectStandardError = "$importLog.err" }
            $import = $importTracked.Process
            $importStopped = $false
            Write-BuildTiming 'WAIT' 'Project import attempt' "attempt=$attempt/3 pid=$($import.Id) timeout=300s"
            $importExited = $false
            $importDeadline = [DateTime]::UtcNow.AddSeconds(300)
            try {
                while ($true) {
                    if ($import.HasExited) { $importExited = $true; break }
                    if ([DateTime]::UtcNow -ge $importDeadline) { break }
                    Update-TrackedProcess $importTracked
                    if ($import.WaitForExit(250)) { $importExited = $true; break }
                }
                if ($importExited) {
                    $importExit = $import.ExitCode
                    $importStopped = $true
                    $stopOk = Stop-TrackedProcess $importTracked -TimeoutMilliseconds 5000
                    if (-not $stopOk) { Write-Warning ("Import process tree (PID {0}) could not be confirmed stopped." -f $import.Id) }
                    Write-BuildTiming $(if ($importExit -eq 0) { 'DONE' } else { 'FAILED' }) 'Project import attempt' ('attempt={0}/3 elapsed={1:0.000}s exit={2}' -f $attempt, $attemptWatch.Elapsed.TotalSeconds, $importExit)
                } else {
                    Write-BuildTiming 'TIMEOUT' 'Project import attempt' ('attempt={0}/3 pid={1} elapsed={2:0.000}s' -f $attempt, $import.Id, $attemptWatch.Elapsed.TotalSeconds)
                    $importStopped = $true
                    $stopOk = Stop-TrackedProcess $importTracked -TimeoutMilliseconds 5000
                    if (-not $stopOk) { Write-Warning ("Import process tree (PID {0}) could not be confirmed stopped after timeout." -f $import.Id) }
                    $importExit = -1
                }
            } finally {
                if (-not $importStopped) { $null = Stop-TrackedProcess $importTracked -TimeoutMilliseconds 5000 }
                try { $import.Dispose() } catch { }
            }
            if ($importExit -ne 0 -and $attempt -lt 3) { Write-BuildTiming 'RETRY' 'Project import attempt' ('next_attempt={0}/3' -f ($attempt + 1)) }
        }
        $importText = [IO.File]::ReadAllText($importLog) + [IO.File]::ReadAllText("$importLog.err")
        if ($importExit -ne 0 -or $importText -match 'SCRIPT ERROR:|ERROR: (?!Failed to read the root certificate store)') { throw "Import projektu selhal: $directory" }
    }
    # The updater probe is copied into temporary exports; keep its generated UID
    # out of the source checkout, without deleting any pre-existing file.
    if (-not $probeUidExisted -and (Test-Path -LiteralPath $probeUid)) { Remove-Item -LiteralPath $probeUid }
    if ($Publish -and (& git -C $projectRoot status --porcelain)) { throw 'Import doplnil zdrojová metadata; před publikováním je zkontrolujte a commitněte.' }
    Invoke-TimedStep 'Full tests' {
        & "$PSScriptRoot\..\tests\run.ps1" -Profile Full -Godot $Godot -TimeoutSeconds 120
        if ($LASTEXITCODE) { throw 'Testy selhaly; vydání se nesestaví.' }
    }
    Invoke-TimedStep 'Build tool tests' { & "$PSScriptRoot\test-android-tools.ps1" }
    if ($Publish -and ((& git -C $projectRoot status --porcelain) -or (& git -C $projectRoot rev-parse HEAD).Trim() -ne $sourceCommit)) { throw 'Zdrojový commit se během přípravy změnil; publikování se zastavilo.' }
    $windowsZip = $null
    $windowsMsi = $null
    if (-not $AndroidOnly) {
        $windowsOutput = Join-Path $directory "Vlacky-$Version-windows-x64"
        Invoke-TimedStep 'Windows build' { & "$PSScriptRoot\windows.ps1" -Version $Version -Godot $Godot -OutputDirectory $windowsOutput }
        $windowsZip = "$windowsOutput.zip"
        $windowsMsi = "$windowsOutput.msi"
        Invoke-TimedStep 'Windows installer tests' { & "$PSScriptRoot\test-windows-installer.ps1" -SourceDirectory $windowsOutput -Godot $Godot }
    }
    $apkName = "Vlacky-$Version.apk"
    $apk = Join-Path $directory $apkName
    Invoke-TimedStep 'Android build' { & "$PSScriptRoot\android.ps1" -Release -Version $Version -Godot $Godot -Jdk $Jdk -Sdk $Sdk -Output $apk }
    $feedPath = Join-Path $directory 'latest.json'
    Write-UpdateFeed $feedPath $Version $repo $config.package $apk "$windowsMsi" "$windowsZip" '' $sourceCommit $notes $notesEn
    Write-FeedSignature $feedPath (Join-Path (Get-SigningDirectory) 'feed.private.pem') "$projectRoot\updates\release_public.pem"
    $commit = $sourceCommit
    Write-Utf8 (Join-Path $directory 'source-commit.txt') $commit
    $artifacts = @($apk, $feedPath, "$feedPath.sig", (Join-Path $directory 'source-commit.txt'))
    if ($windowsZip) { $artifacts += @($windowsZip,$windowsMsi) }
    $checksums = Join-Path $directory 'SHA256SUMS.txt'
    Write-ReleaseChecksums $checksums $artifacts
    $artifacts += $checksums
    if (-not $AndroidOnly) { Write-Output 'Poznámka: toto místní vydání má sedm souborů bez Linux tar.gz; osm souborů včetně Linuxu vzniká jen ve workflow GitHub Actions.' }
    if ($Publish) {
        if ((& git -C $projectRoot status --porcelain) -or (& git -C $projectRoot rev-parse HEAD).Trim() -ne $sourceCommit) { throw 'Zdrojový commit se během sestavení změnil; publikování se zastavilo.' }
        Publish-GitHubRelease -Repository $repo -Version $Version -WorkDirectory $directory -Artifacts $artifacts -Notes $notes -NotesEn $notesEn -Commit $commit -AndroidOnly:$AndroidOnly -BeforePublish {
            if ((& git -C $projectRoot status --porcelain) -or (& git -C $projectRoot rev-parse HEAD).Trim() -ne $sourceCommit) { throw 'Zdrojový commit se během nahrávání změnil; vydání zůstává jako draft.' }
        }
    }
    if ($Install) { Invoke-TimedStep 'Install Android release' { & "$PSScriptRoot\install-android.ps1" -Apk $apk -Device $Device -Sdk $Sdk } }
    Write-Output "Vydání připravené: $directory"
    $releaseState = 'DONE'
} finally {
    Write-BuildTiming $releaseState "Release $Version" ('total={0:0.000}s' -f $releaseWatch.Elapsed.TotalSeconds)
}
