[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Version, [string]$NotesFile,
    [switch]$Publish, [switch]$Install, [switch]$AndroidOnly,
    [string]$Godot=$env:GODOT_CONSOLE, [string]$Jdk, [string]$Sdk, [string]$Device,
    [string]$OutputDirectory=(Join-Path ([IO.Path]::GetTempPath()) 'vlacky-releases')
)
. "$PSScriptRoot\android-common.ps1"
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
    $changelog = [IO.File]::ReadAllText((Join-Path $projectRoot 'CHANGELOG.md'))
    $changelogNotes = Get-ChangelogSection $changelog $Version
    if ($Publish -and -not $changelogNotes) { throw "CHANGELOG.md musí obsahovat část ## [$Version] s novinkami vydání." }
    if ($Publish -and (Get-ChangelogSection $changelog 'Nevydáno')) { throw 'Před publikováním přesuňte novinky z části Nevydáno pod vydávanou verzi.' }
    $notes = if ($NotesFile) { [IO.File]::ReadAllText([IO.Path]::GetFullPath($NotesFile)) } elseif ($changelogNotes) { $changelogNotes } else { "Vláčky $Version" }
    if ($notes.Length -gt 2000) { throw 'Poznámky mohou mít nejvýše 2000 znaků.' }
    if ($Publish) {
        $repositoryInfo = & gh repo view $repo --json nameWithOwner,isPrivate,viewerPermission
        if ($LASTEXITCODE) { throw 'Cílový repozitář neexistuje nebo není přístupný.' }
        $repositoryInfo = $repositoryInfo | ConvertFrom-Json
        if ($repositoryInfo.isPrivate -or $repositoryInfo.viewerPermission -ne 'ADMIN') { throw 'Vydávací repozitář musí být veřejný a spravovaný tímto účtem.' }
        # Never replace a published release or advertise a downgrade.
        $existingJson = & gh api "repos/$repo/releases" --paginate --slurp
        if ($LASTEXITCODE) { throw 'Nelze ověřit dosavadní vydání.' }
        foreach ($page in ($existingJson | ConvertFrom-Json)) {
            foreach ($existing in $page) {
                if ($existing.tag_name -match '^v\d+\.\d+\.\d+$' -and (Get-ReleaseCode $existing.tag_name.Substring(1)) -ge $code) { throw 'Verze musí být vyšší než všechna dosavadní vydání.' }
            }
        }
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
            $import = Start-Process -FilePath $importEngine -ArgumentList $importArguments -NoNewWindow -PassThru -RedirectStandardOutput $importLog -RedirectStandardError "$importLog.err"
            $null = $import.Handle
            Write-BuildTiming 'WAIT' 'Project import attempt' "attempt=$attempt/3 pid=$($import.Id) timeout=300s"
            if ($import.WaitForExit(300000)) {
                $importExit = $import.ExitCode
                Write-BuildTiming $(if ($importExit -eq 0) { 'DONE' } else { 'FAILED' }) 'Project import attempt' ('attempt={0}/3 elapsed={1:0.000}s exit={2}' -f $attempt, $attemptWatch.Elapsed.TotalSeconds, $importExit)
            } else {
                Write-BuildTiming 'TIMEOUT' 'Project import attempt' ('attempt={0}/3 pid={1} elapsed={2:0.000}s' -f $attempt, $import.Id, $attemptWatch.Elapsed.TotalSeconds)
                Stop-Process -Id $import.Id -Force
                $importExit = -1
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
    $feed = [ordered]@{version=$Version; version_code=$code; package=$config.package; url="https://github.com/$repo/releases/download/v$Version/$apkName"; size=(Get-Item -LiteralPath $apk).Length; sha256=(Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash.ToLowerInvariant(); notes=$notes}
    if ($windowsMsi) { $feed['windows'] = Get-WindowsUpdateArtifact $windowsMsi $Version $repo }
    $feedPath = Join-Path $directory 'latest.json'
    Write-Utf8 $feedPath ($feed | ConvertTo-Json)
    $signaturePath = Join-Path $directory 'signature.bin'
    Invoke-Checked 'openssl' @('dgst','-sha256','-sign',(Join-Path (Get-SigningDirectory) 'feed.private.pem'),'-out',$signaturePath,$feedPath) -Step 'Sign update manifest'
    Write-Utf8 "$feedPath.sig" ([Convert]::ToBase64String([IO.File]::ReadAllBytes($signaturePath)))
    Invoke-Checked 'openssl' @('dgst','-sha256','-verify',"$projectRoot\updates\release_public.pem",'-signature',$signaturePath,$feedPath) -Step 'Verify update signature'
    Remove-Item -LiteralPath $signaturePath
    $commit = $sourceCommit
    Write-Utf8 (Join-Path $directory 'source-commit.txt') $commit
    $artifacts = @($apk, $feedPath, "$feedPath.sig", (Join-Path $directory 'source-commit.txt'))
    if ($windowsZip) { $artifacts += @($windowsZip,$windowsMsi) }
    $checksums = Join-Path $directory 'SHA256SUMS.txt'
    $hashLines = foreach ($artifact in $artifacts) { (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant() + '  ' + [IO.Path]::GetFileName($artifact) }
    Write-Utf8 $checksums (($hashLines -join "`n") + "`n")
    $artifacts += $checksums
    if ($Publish) {
        if ((& git -C $projectRoot status --porcelain) -or (& git -C $projectRoot rev-parse HEAD).Trim() -ne $sourceCommit) { throw 'Zdrojový commit se během sestavení změnil; publikování se zastavilo.' }
        $bodyPath = Join-Path $directory 'release-notes.txt'
        $downloads = "`n`nAndroid: stáhněte APK. Windows x64: spusťte instalátor MSI; ZIP slouží jako přenosná varianta."
        if ($AndroidOnly) { $downloads = "`n`nAndroid: stáhněte APK." }
        Write-Utf8 $bodyPath ($notes + $downloads + "`n`nSource commit: $commit")
        # Draft keeps incomplete uploads out of the update feed; publish only when all assets exist.
        Invoke-Checked 'gh' @('release','create',"v$Version",'--repo',$repo,'--draft','--title',"Vláčky $Version",'--notes-file',$bodyPath) -Step 'Create draft release'
        Invoke-Checked 'gh' (@('release','upload',"v$Version",'--repo',$repo) + $artifacts) -Step 'Upload release artifacts'
        $downloaded = Join-Path $directory 'verify-upload'
        Invoke-Checked 'gh' @('release','download',"v$Version",'--repo',$repo,'--dir',$downloaded) -Step 'Download uploaded artifacts'
        Invoke-TimedStep 'Verify uploaded checksums' {
            foreach ($artifact in $artifacts) {
                $copy = Join-Path $downloaded ([IO.Path]::GetFileName($artifact))
                if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash) { throw 'Kontrola nahraných artefaktů selhala; vydání zůstává jako draft.' }
            }
        }
        if ((& git -C $projectRoot status --porcelain) -or (& git -C $projectRoot rev-parse HEAD).Trim() -ne $sourceCommit) { throw 'Zdrojový commit se během nahrávání změnil; vydání zůstává jako draft.' }
        Invoke-Checked 'gh' @('release','edit',"v$Version",'--repo',$repo,'--draft=false','--latest') -Step 'Publish release'
    }
    if ($Install) { Invoke-TimedStep 'Install Android release' { & "$PSScriptRoot\install-android.ps1" -Apk $apk -Device $Device -Sdk $Sdk } }
    Write-Output "Vydání připravené: $directory"
    $releaseState = 'DONE'
} finally {
    Write-BuildTiming $releaseState "Release $Version" ('total={0:0.000}s' -f $releaseWatch.Elapsed.TotalSeconds)
}
