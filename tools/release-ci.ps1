# GitHub Actions release steps (.github/workflows/release.yml). Windows PowerShell on the runner.
# Check needs no secret. Sign reads the keys only from its environment, Publish only GH_TOKEN.
# Without -Publish the verified release stays a draft.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Check','Sign','Publish')][string]$Step,
    [Parameter(Mandatory)][string]$Version,
    [string]$InputDirectory, [string]$OutputDirectory, [string]$SourceCommit,
    [switch]$Publish,
    # Verification without real keys: no changelog or version checks, throwaway identities.
    [switch]$Rehearsal, [string]$PublicKey, [string]$CertificateSha256
)
. "$PSScriptRoot\android-common.ps1"
. "$PSScriptRoot\release-common.ps1"
$projectRoot = Split-Path -Parent $PSScriptRoot
$repository = 'radimdvorak/vlacky-releases'
# SHA-256 of the signing certificate of the published APK (v0.27.0, apksigner verify --print-certs).
# Installed games accept an update only from this certificate. It is public information.
$publishedCertificate = 'e67e8f7cdbd742d08951886babc13d96c27c84c5ad7e6a734e1b2461ba55af41'

if (-not $Rehearsal -and ($PublicKey -or $CertificateSha256)) { throw 'Vlastní klíč a otisk jsou jen pro zkoušku (-Rehearsal).' }
if ($Rehearsal -and $Step -eq 'Publish' -and (Get-Command gh -ErrorAction SilentlyContinue).CommandType -ne 'Function') { throw 'Zkouška nikdy nepublikuje na skutečný GitHub.' }
if (-not $PublicKey) { $PublicKey = Join-Path $projectRoot 'updates\release_public.pem' }
if (-not $CertificateSha256) { $CertificateSha256 = $publishedCertificate }

if ($Version -notmatch '\A[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\z') { throw 'Verze musí být x.y.z.' }
$code = Get-ReleaseCode $Version
$parts = $Version.Split('.')
if ([int]$parts[0] -gt 255 -or [int]$parts[1] -gt 255) { throw 'MSI podporuje hlavní a vedlejší verzi nejvýše 255.' }
$config = Get-Content -LiteralPath "$projectRoot\updates\release.json" -Raw -Encoding UTF8 | ConvertFrom-Json
if ($config.repository -ne $repository) { throw 'Neočekávaný cílový repozitář vydání.' }

function Get-RepositoryInfo {
    $json = & gh api "repos/$repository"
    if ($LASTEXITCODE) { throw 'Cílový repozitář neexistuje nebo není přístupný.' }
    $info = $json | ConvertFrom-Json
    if ($info.private) { throw 'Vydávací repozitář musí být veřejný.' }
    return $info
}

function Get-Notes {
    if ($Rehearsal) { return "Zkouška vydání $Version" }
    $notes = Assert-ReleaseChangelog ([IO.File]::ReadAllText((Join-Path $projectRoot 'CHANGELOG.md'))) $Version
    if ($notes.Length -gt 2000) { throw 'Poznámky mohou mít nejvýše 2000 znaků.' }
    return $notes
}

function Get-ArtifactNames {
    return @("Vlacky-$Version.apk", 'latest.json', 'latest.json.sig', 'source-commit.txt', "Vlacky-$Version-windows-x64.zip", "Vlacky-$Version-windows-x64.msi")
}

function Get-RequiredFile([string]$Directory, [string]$Name) {
    $path = Join-Path $Directory $Name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Chybí soubor: $Name" }
    return (Resolve-Path -LiteralPath $path).Path
}

if ($Step -eq 'Check') {
    $null = Get-RepositoryInfo
    if (-not $Rehearsal) {
        if ($env:GITHUB_ACTIONS -and $env:GITHUB_REF -cne 'refs/heads/main') { throw 'Vydávat lze jen z větve main.' }
        $null = Get-Notes
        Assert-NewerThanReleases $repository $code
    }
    Write-Output "Verze $Version (kód $code) prošla kontrolou."
    return
}

if ($SourceCommit -notmatch '\A[0-9a-f]{40}\z') { throw 'Chybí -SourceCommit (celé SHA).' }
if (-not $InputDirectory) { throw 'Chybí -InputDirectory.' }
$InputDirectory = (Resolve-Path -LiteralPath $InputDirectory).Path

if ($Step -eq 'Sign') {
    if (-not $OutputDirectory) { throw 'Chybí -OutputDirectory.' }
    $OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
    if (Test-Path -LiteralPath $OutputDirectory) { throw "Výstup už existuje: $OutputDirectory" }
    $secrets = @{}
    foreach ($name in @('ANDROID_KEYSTORE_BASE64', 'ANDROID_KEYSTORE_PASSWORD', 'FEED_PRIVATE_KEY')) {
        $value = [Environment]::GetEnvironmentVariable($name)
        if (-not $value -or -not $value.Trim()) { throw "Chybí secret $name v prostředí release (work/release-actions.md)." }
        $secrets[$name] = $value.Trim([char[]]@([char]0xFEFF, ' ', "`r", "`n", "`t"))
        # Only this script holds the values; tools started below inherit none of them.
        Remove-Item -LiteralPath "Env:\$name"
    }
    $notes = Get-Notes

    $java = Join-Path $(if ($env:JAVA_HOME_17_X64) { $env:JAVA_HOME_17_X64 } else { $env:JAVA_HOME }) 'bin\java.exe'
    if (-not (Test-Path -LiteralPath $java)) { throw 'Chybí JDK (JAVA_HOME_17_X64 nebo JAVA_HOME).' }
    # Preinstalled SDK of the runner; zipalign -P needs build-tools 35 or newer.
    $buildTools = Get-ChildItem -LiteralPath (Join-Path $env:ANDROID_HOME 'build-tools') -Directory |
        Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' -and [version]$_.Name -ge [version]'35.0.0' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'lib\apksigner.jar')) } |
        Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    if (-not $buildTools) { throw 'Chybí Android build-tools 35 nebo novější.' }
    $apksigner = Join-Path $buildTools.FullName 'lib\apksigner.jar'

    # Each build job has its own folder, so one artifact cannot replace the other's file.
    $unsigned = Get-RequiredFile (Join-Path $InputDirectory 'android') "Vlacky-$Version-unsigned.apk"
    $builtZip = Get-RequiredFile (Join-Path $InputDirectory 'windows') "Vlacky-$Version-windows-x64.zip"
    $builtMsi = Get-RequiredFile (Join-Path $InputDirectory 'windows') "Vlacky-$Version-windows-x64.msi"
    # The APK comes from a job without keys; sign only the game of this version.
    $badging = (& (Join-Path $buildTools.FullName 'aapt2.exe') dump badging $unsigned) -join "`n"
    if ($LASTEXITCODE) { throw 'Nelze přečíst APK.' }
    if ($badging -notmatch "(?m)^package: name='$([regex]::Escape($config.package))' versionCode='$code' versionName='$([regex]::Escape($Version))'" -or $badging -match '(?m)^application-debuggable') { throw 'APK nemá očekávaný balíček a verzi, nebo je ladicí.' }

    New-Item -ItemType Directory -Path $OutputDirectory | Out-Null
    $apk = Join-Path $OutputDirectory "Vlacky-$Version.apk"
    $keys = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-release-keys-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $keys | Out-Null
    try {
        $keystore = Join-Path $keys 'release.keystore'
        $feedKey = Join-Path $keys 'feed.private.pem'
        try { [IO.File]::WriteAllBytes($keystore, [Convert]::FromBase64String($secrets['ANDROID_KEYSTORE_BASE64'])) }
        catch { throw 'Secret ANDROID_KEYSTORE_BASE64 není platné base64.' }
        Write-Utf8 $feedKey ($secrets['FEED_PRIVATE_KEY'] + "`n")
        $env:VLACKY_KEY_PASSWORD = $secrets['ANDROID_KEYSTORE_PASSWORD']
        try {
            # Same schemes as the published APK (v2 only).
            Invoke-Checked $java @('-jar', $apksigner, 'sign', '--ks', $keystore, '--ks-key-alias', 'vlacky', '--ks-pass', 'env:VLACKY_KEY_PASSWORD', '--key-pass', 'env:VLACKY_KEY_PASSWORD', '--v1-signing-enabled', 'false', '--v2-signing-enabled', 'true', '--v3-signing-enabled', 'false', '--v4-signing-enabled', 'false', '--out', $apk, $unsigned) -Step 'Sign APK'
        } finally { Remove-Item Env:\VLACKY_KEY_PASSWORD -ErrorAction SilentlyContinue }
        $report = (& $java -jar $apksigner verify --verbose --print-certs $apk) -join "`n"
        if ($LASTEXITCODE) { throw 'Podpis APK neprošel ověřením.' }
        $digests = @([regex]::Matches($report, 'certificate SHA-256 digest: ([0-9a-f]{64})') | ForEach-Object { $_.Groups[1].Value })
        if ($digests.Count -ne 1 -or $digests[0] -cne $CertificateSha256) { throw "Certifikát APK neodpovídá dosavadnímu (otisk $($digests -join ', ')). S jiným klíčem by se hra na zařízeních neaktualizovala." }
        if ($report -notmatch 'APK Signature Scheme v2\): true') { throw 'APK nemá podpis v2.' }
        Invoke-Checked (Join-Path $buildTools.FullName 'zipalign.exe') @('-c', '-P', '16', '4', $apk) -Step 'Verify APK alignment'

        $zip = Join-Path $OutputDirectory "Vlacky-$Version-windows-x64.zip"
        $msi = Join-Path $OutputDirectory "Vlacky-$Version-windows-x64.msi"
        Copy-Item -LiteralPath $builtZip -Destination $zip
        Copy-Item -LiteralPath $builtMsi -Destination $msi
        $feedPath = Join-Path $OutputDirectory 'latest.json'
        Write-UpdateFeed $feedPath $Version $repository $config.package $apk $msi $notes
        Write-FeedSignature $feedPath $feedKey $PublicKey
    } finally {
        $secrets.Clear()
        Remove-Item -LiteralPath $keys -Recurse -Force
    }
    Write-Utf8 (Join-Path $OutputDirectory 'source-commit.txt') $SourceCommit
    $artifacts = @(Get-ArtifactNames | ForEach-Object { Join-Path $OutputDirectory $_ })
    Write-ReleaseChecksums (Join-Path $OutputDirectory 'SHA256SUMS.txt') $artifacts
    Write-Output "Podepsané vydání: $OutputDirectory"
    return
}

# Publish
if (-not $env:GH_TOKEN) { throw 'Chybí secret RELEASES_TOKEN v prostředí release (work/release-actions.md).' }
$artifacts = @(Get-ArtifactNames | ForEach-Object { Get-RequiredFile $InputDirectory $_ })
$checksums = Get-RequiredFile $InputDirectory 'SHA256SUMS.txt'
$expected = $checksums + '.expected'
Write-ReleaseChecksums $expected $artifacts
$same = [IO.File]::ReadAllText($expected) -ceq [IO.File]::ReadAllText($checksums)
Remove-Item -LiteralPath $expected
if (-not $same) { throw 'SHA256SUMS.txt neodpovídá souborům vydání.' }
$feedPath = Join-Path $InputDirectory 'latest.json'
Test-FeedSignature $feedPath $PublicKey
$feed = [IO.File]::ReadAllText($feedPath) | ConvertFrom-Json
if ($feed.version -cne $Version -or [IO.File]::ReadAllText((Join-Path $InputDirectory 'source-commit.txt')) -cne $SourceCommit) { throw 'Podepsané soubory patří k jiné verzi nebo commitu.' }
if (-not (Get-RepositoryInfo).permissions.push) { throw 'RELEASES_TOKEN nemá zápis do vydávacího repozitáře.' }
# Repeated here: this token also sees drafts, and approval can take days.
try { Assert-NewerThanReleases $repository $code }
catch { throw "$($_.Exception.Message) Zbyl-li draft v$Version z dřívějšího běhu, zveřejněte ho nebo smažte." }
$work = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-publish-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
Publish-GitHubRelease -Repository $repository -Version $Version -WorkDirectory $work -Artifacts ($artifacts + $checksums) -Notes $feed.notes -Commit $SourceCommit -DraftOnly:(-not $Publish)
# Written here, not in the workflow: Windows PowerShell garbles Czech in inline run blocks.
if ($env:GITHUB_STEP_SUMMARY) {
    $state = if ($Publish) { 'zveřejněno' } else { 'draft (zveřejněte ho ručně na GitHubu)' }
    [IO.File]::AppendAllText($env:GITHUB_STEP_SUMMARY, "Vláčky ${Version}: $state — https://github.com/$repository/releases`n", [Text.UTF8Encoding]::new($false))
}
