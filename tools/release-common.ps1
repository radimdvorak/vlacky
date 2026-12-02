# Release steps shared by the local release.ps1 and GitHub Actions (release-ci.ps1).
# Dot-source after android-common.ps1. Never prints keys or passwords.

# CHANGELOG notes of the version being published; refuses an unfinished changelog.
function Assert-ReleaseChangelog([string]$Changelog, [string]$Version) {
    $notes = Get-ChangelogSection $Changelog $Version
    if (-not $notes) { throw "CHANGELOG.md musí obsahovat část ## [$Version] s novinkami vydání." }
    if (Get-ChangelogSection $Changelog 'Nevydáno') { throw 'Před publikováním přesuňte novinky z části Nevydáno pod vydávanou verzi.' }
    return $notes
}

# Never replace a published release or advertise a downgrade. Drafts count when the token sees them.
function Assert-NewerThanReleases([string]$Repository, [int]$Code) {
    $existingJson = & gh api "repos/$Repository/releases" --paginate --slurp
    if ($LASTEXITCODE) { throw 'Nelze ověřit dosavadní vydání.' }
    foreach ($page in ($existingJson | ConvertFrom-Json)) {
        foreach ($existing in $page) {
            if ($existing.tag_name -match '^v\d+\.\d+\.\d+$' -and (Get-ReleaseCode $existing.tag_name.Substring(1)) -ge $Code) { throw 'Verze musí být vyšší než všechna dosavadní vydání.' }
        }
    }
}

function Write-UpdateFeed([string]$Path, [string]$Version, [string]$Repository, [string]$Package, [string]$Apk, [string]$Msi, [string]$Notes) {
    $apkName = "Vlacky-$Version.apk"
    $feed = [ordered]@{version=$Version; version_code=(Get-ReleaseCode $Version); package=$Package; url="https://github.com/$Repository/releases/download/v$Version/$apkName"; size=(Get-Item -LiteralPath $Apk).Length; sha256=(Get-FileHash -LiteralPath $Apk -Algorithm SHA256).Hash.ToLowerInvariant(); notes=$Notes}
    if ($Msi) { $feed['windows'] = Get-WindowsUpdateArtifact $Msi $Version $Repository }
    Write-Utf8 $Path ($feed | ConvertTo-Json)
}

function Test-FeedSignature([string]$FeedPath, [string]$PublicKey) {
    $signaturePath = "$FeedPath.sig.bin"
    try {
        [IO.File]::WriteAllBytes($signaturePath, [Convert]::FromBase64String([IO.File]::ReadAllText("$FeedPath.sig").Trim()))
        Invoke-Checked 'openssl' @('dgst','-sha256','-verify',$PublicKey,'-signature',$signaturePath,$FeedPath) -Step 'Verify update signature'
    } finally { if (Test-Path -LiteralPath $signaturePath) { Remove-Item -LiteralPath $signaturePath } }
}

# Writes <feed>.sig and checks it against the public key shipped in the game.
function Write-FeedSignature([string]$FeedPath, [string]$PrivateKey, [string]$PublicKey) {
    $signaturePath = "$FeedPath.signature.bin"
    try {
        Invoke-Checked 'openssl' @('dgst','-sha256','-sign',$PrivateKey,'-out',$signaturePath,$FeedPath) -Step 'Sign update manifest'
        Write-Utf8 "$FeedPath.sig" ([Convert]::ToBase64String([IO.File]::ReadAllBytes($signaturePath)))
    } finally { if (Test-Path -LiteralPath $signaturePath) { Remove-Item -LiteralPath $signaturePath } }
    Test-FeedSignature $FeedPath $PublicKey
}

function Write-ReleaseChecksums([string]$Path, [string[]]$Artifacts) {
    $hashLines = foreach ($artifact in $Artifacts) { (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant() + '  ' + [IO.Path]::GetFileName($artifact) }
    Write-Utf8 $Path (($hashLines -join "`n") + "`n")
}

# Draft keeps incomplete uploads out of the update feed; publish only when all assets exist
# and what GitHub returns matches what was built.
function Publish-GitHubRelease {
    param(
        [Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Version,
        [Parameter(Mandatory)][string]$WorkDirectory, [Parameter(Mandatory)][string[]]$Artifacts,
        [Parameter(Mandatory)][string]$Notes, [Parameter(Mandatory)][string]$Commit,
        [switch]$AndroidOnly, [switch]$DraftOnly, [scriptblock]$BeforePublish
    )
    $bodyPath = Join-Path $WorkDirectory 'release-notes.txt'
    $downloads = "`n`nAndroid: stáhněte APK. Windows x64: spusťte instalátor MSI; ZIP slouží jako přenosná varianta."
    if ($AndroidOnly) { $downloads = "`n`nAndroid: stáhněte APK." }
    Write-Utf8 $bodyPath ($Notes + $downloads + "`n`nSource commit: $Commit")
    Invoke-Checked 'gh' @('release','create',"v$Version",'--repo',$Repository,'--draft','--title',"Vláčky $Version",'--notes-file',$bodyPath) -Step 'Create draft release'
    Invoke-Checked 'gh' (@('release','upload',"v$Version",'--repo',$Repository) + $Artifacts) -Step 'Upload release artifacts'
    $downloaded = Join-Path $WorkDirectory 'verify-upload'
    Invoke-Checked 'gh' @('release','download',"v$Version",'--repo',$Repository,'--dir',$downloaded) -Step 'Download uploaded artifacts'
    Invoke-TimedStep 'Verify uploaded checksums' {
        foreach ($artifact in $Artifacts) {
            $copy = Join-Path $downloaded ([IO.Path]::GetFileName($artifact))
            if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash) { throw 'Kontrola nahraných artefaktů selhala; vydání zůstává jako draft.' }
        }
    }
    if ($BeforePublish) { & $BeforePublish }
    if ($DraftOnly) { Write-Host "Draft v$Version je nahraný a ověřený, nezveřejněný."; return }
    Invoke-Checked 'gh' @('release','edit',"v$Version",'--repo',$Repository,'--draft=false','--latest') -Step 'Publish release'
}
