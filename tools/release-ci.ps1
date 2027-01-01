# GitHub Actions release steps (.github/workflows/release.yml). Windows PowerShell on the runner.
# Check needs no secret. Sign reads the keys only from its environment, Publish and PublishDraft
# only GH_TOKEN. Publish without -Publish leaves a verified draft; PublishDraft finishes one.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Check','Sign','Publish','PublishDraft')][string]$Step,
    [Parameter(Mandatory)][string]$Version,
    [string]$InputDirectory, [string]$OutputDirectory, [string]$SourceCommit,
    # Sign: SHA-256 reported by the build jobs for their own files.
    [string]$ApkSha256, [string]$MsiSha256, [string]$ZipSha256, [string]$LinuxSha256,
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
if ($Rehearsal -and $Step -like 'Publish*' -and (Get-Command gh -ErrorAction SilentlyContinue).CommandType -ne 'Function') { throw 'Zkouška nikdy nepublikuje na skutečný GitHub.' }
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

function Get-Notes([switch]$English) {
    if ($Rehearsal) { return $(if ($English) { "Release rehearsal $Version" } else { "Zkouška vydání $Version" }) }
    return Get-ReleaseNotes $projectRoot $Version -English:$English
}

function Get-ArtifactNames {
    return @("Vlacky-$Version.apk", 'latest.json', 'latest.json.sig', 'source-commit.txt', "Vlacky-$Version-windows-x64.zip", "Vlacky-$Version-windows-x64.msi")
}

function Get-LinuxArtifactName { return "Vlacky-$Version-linux-x86_64.tar.gz" }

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
        $null = Get-Notes -English
        Assert-NewerThanReleases $repository $code
    }
    Write-Output "Verze $Version (kód $code) prošla kontrolou."
    return
}

# Written here, not in the workflow: Windows PowerShell garbles Czech in inline run blocks.
function Write-Summary([string]$Text) {
    if ($env:GITHUB_STEP_SUMMARY) { [IO.File]::AppendAllText($env:GITHUB_STEP_SUMMARY, "$Text — https://github.com/$repository/releases`n", [Text.UTF8Encoding]::new($false)) }
}

# Everything must follow from the signature over latest.json: the seven described files plus the
# Linux tar are exactly those present and SHA256SUMS.txt is exactly their list. Both Actions
# publication steps (Publish and PublishDraft) use this, so the complete eight-file set with
# linux_tar in the manifest is always required here; the local tools/release.ps1 fallback does
# not use this script and stays a seven-file release.
function Assert-SignedReleaseSet([string]$Directory) {
    $checksums = Get-RequiredFile $Directory 'SHA256SUMS.txt'
    $feedPath = Join-Path $Directory 'latest.json'
    $null = Get-RequiredFile $Directory 'latest.json'
    Test-FeedSignature $feedPath $PublicKey | Out-Host
    $feed = [IO.File]::ReadAllText($feedPath) | ConvertFrom-Json
    $base = "https://github.com/$repository/releases/download/v$Version"
    if ($feed.version -cne $Version -or $feed.version_code -ne $code -or $feed.package -cne $config.package) { throw 'Manifest patří k jiné verzi nebo balíčku.' }
    $linuxName = Get-LinuxArtifactName
    if ($null -eq $feed.PSObject.Properties['linux_tar']) { throw "Podepsané vydání nemá linux_tar; publikovat lze jen úplných osm souborů včetně Linux tar.gz: $linuxName" }
    if (-not (Test-Path -LiteralPath (Join-Path $Directory $linuxName) -PathType Leaf)) { throw "Soubor neodpovídá podepsanému manifestu: $linuxName" }
    $names = @(Get-ArtifactNames) + @($linuxName)
    $artifacts = @($names | ForEach-Object { Get-RequiredFile $Directory $_ })
    $entries = @(
            @{Name="Vlacky-$Version.apk"; Data=$feed},
            @{Name="Vlacky-$Version-windows-x64.msi"; Data=$feed.windows},
            @{Name="Vlacky-$Version-windows-x64.zip"; Data=$feed.windows_zip},
            @{Name=$linuxName; Data=$feed.linux_tar})
    foreach ($entry in $entries) {
        $file = Get-Item -LiteralPath (Join-Path $Directory $entry.Name)
        if ($entry.Data.url -cne "$base/$($entry.Name)" -or $entry.Data.size -ne $file.Length -or $entry.Data.sha256 -cne (Get-FileHash -LiteralPath $file.FullName).Hash.ToLowerInvariant()) { throw "Soubor neodpovídá podepsanému manifestu: $($entry.Name)" }
    }
    $commit = [IO.File]::ReadAllText((Join-Path $Directory 'source-commit.txt'))
    if ($commit -cnotmatch '\A[0-9a-f]{40}\z' -or $feed.source_commit -cne $commit) { throw 'Soubor neodpovídá podepsanému manifestu: source-commit.txt' }
    $expected = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-sums-' + [guid]::NewGuid().ToString('N'))
    try {
        Write-ReleaseChecksums $expected $artifacts
        if ([IO.File]::ReadAllText($expected) -cne [IO.File]::ReadAllText($checksums)) { throw 'SHA256SUMS.txt neodpovídá souborům vydání.' }
    } finally { if (Test-Path -LiteralPath $expected) { Remove-Item -LiteralPath $expected } }
    $notesEn = if ($feed.PSObject.Properties['notes_en']) { $feed.notes_en } else { $null }
    if ($notesEn -isnot [string] -or -not $notesEn.Trim()) { throw 'Podepsaný manifest nemá anglické poznámky (notes_en); sestavte vydání znovu s CHANGELOG.en.md.' }
    return @{ Files = $artifacts + $checksums; Notes = $feed.notes; NotesEn = $notesEn; Commit = $commit }
}

function Assert-WriteToken {
    if (-not $env:GH_TOKEN) { throw 'Chybí secret RELEASES_TOKEN v prostředí release (work/release-actions.md).' }
    if (-not (Get-RepositoryInfo).permissions.push) { throw 'RELEASES_TOKEN nemá zápis do vydávacího repozitáře.' }
}

if ($Step -eq 'PublishDraft') {
    if (-not $Rehearsal -and $env:GITHUB_ACTIONS -and $env:GITHUB_REF -cne 'refs/heads/main') { throw 'Vydávat lze jen z větve main.' }
    Assert-WriteToken
    # Exactly one draft of this version, with exactly the eight files, newer than everything published.
    function Get-Draft {
        $found = Get-DraftRelease $repository $Version
        Assert-NewerThanReleases $repository $code -PublishedOnly
        $names = @($found.assets | ForEach-Object { $_.name } | Sort-Object)
        $wanted = @((Get-ArtifactNames) + (Get-LinuxArtifactName) + 'SHA256SUMS.txt' | Sort-Object)
        if (($names -join '|') -cne ($wanted -join '|')) { throw "Draft nemá právě těchto osm souborů: $($wanted -join ', '). Má: $($names -join ', ')." }
        return $found
    }
    $draft = Get-Draft
    $work = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-draft-' + [guid]::NewGuid().ToString('N'))
    Invoke-Checked 'gh' @('release','download',"v$Version",'--repo',$repository,'--dir',$work) -Step 'Download draft'
    $set = Assert-SignedReleaseSet $work
    # Checked again just before publishing: nothing may have changed while downloading.
    Publish-VerifiedRelease $repository $Version $set.Files -Identity (Get-DraftIdentity $draft)
    Write-Summary "Vláčky ${Version}: draft ověřen a zveřejněn (commit $($set.Commit))"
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
    $notesEn = Get-Notes -English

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
    $builtLinux = Get-RequiredFile (Join-Path $InputDirectory 'linux') (Get-LinuxArtifactName)
    # Sign only the bytes the build jobs reported, not whatever the artifact store returned.
    foreach ($built in @(@($unsigned, $ApkSha256), @($builtMsi, $MsiSha256), @($builtZip, $ZipSha256), @($builtLinux, $LinuxSha256))) {
        if ($built[1] -cnotmatch '\A[0-9a-f]{64}\z' -or (Get-FileHash -LiteralPath $built[0]).Hash.ToLowerInvariant() -cne $built[1]) { throw "Otisk nesouhlasí se sestavením: $([IO.Path]::GetFileName($built[0]))" }
    }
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
        $linux = Join-Path $OutputDirectory (Get-LinuxArtifactName)
        Copy-Item -LiteralPath $builtZip -Destination $zip
        Copy-Item -LiteralPath $builtMsi -Destination $msi
        Copy-Item -LiteralPath $builtLinux -Destination $linux
        $feedPath = Join-Path $OutputDirectory 'latest.json'
        Write-UpdateFeed $feedPath $Version $repository $config.package $apk $msi $zip $linux $SourceCommit $notes $notesEn
        Write-FeedSignature $feedPath $feedKey $PublicKey
    } finally {
        $secrets.Clear()
        Remove-Item -LiteralPath $keys -Recurse -Force
    }
    Write-Utf8 (Join-Path $OutputDirectory 'source-commit.txt') $SourceCommit
    $artifacts = @(@(Get-ArtifactNames) + @(Get-LinuxArtifactName) | ForEach-Object { Join-Path $OutputDirectory $_ })
    Write-ReleaseChecksums (Join-Path $OutputDirectory 'SHA256SUMS.txt') $artifacts
    Write-Output "Podepsané vydání: $OutputDirectory"
    return
}

# Publish
$set = Assert-SignedReleaseSet $InputDirectory
if ($set.Commit -cne $SourceCommit) { throw 'Podepsané soubory patří k jinému commitu.' }
Assert-WriteToken
# Repeated here: this token also sees drafts, and approval can take days.
try { Assert-NewerThanReleases $repository $code }
catch { throw "$($_.Exception.Message) Zbyl-li draft v$Version z dřívějšího běhu, dokončete ho akcí publish-draft, nebo ho smažte." }
$work = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-publish-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
Publish-GitHubRelease -Repository $repository -Version $Version -WorkDirectory $work -Artifacts $set.Files -Notes $set.Notes -NotesEn $set.NotesEn -Commit $SourceCommit -DraftOnly:(-not $Publish)
$state = if ($Publish) { 'zveřejněno' } else { 'draft (zveřejněte ho akcí publish-draft)' }
Write-Summary "Vláčky ${Version}: $state"
