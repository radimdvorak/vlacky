# Release steps shared by the local release.ps1 and GitHub Actions (release-ci.ps1).
# Dot-source after android-common.ps1. Never prints keys or passwords.

# The game shows the first 140 characters (the summary paragraph) and rejects Czech notes over 2000.
function Assert-ReleaseNotes([string]$Notes, [string]$Source) {
    if (-not $Notes.Trim()) { throw "${Source}: poznámky k vydání jsou prázdné." }
    if ($Notes.Length -gt 2000) { throw "${Source}: poznámky mohou mít nejvýše 2000 znaků (mají $($Notes.Length))." }
    $summary = ($Notes.Trim() -split "\r?\n\s*\r?\n")[0].Trim()
    if ($summary.Length -gt 140) { throw "${Source}: shrnutí (první odstavec) může mít nejvýše 140 znaků (má $($summary.Length))." }
}

# Notes of the version being published; refuses an unfinished changelog. -English checks
# CHANGELOG.en.md, which has the same structure with the heading [Unreleased].
function Assert-ReleaseChangelog([string]$Changelog, [string]$Version, [switch]$English) {
    $file = if ($English) { 'CHANGELOG.en.md' } else { 'CHANGELOG.md' }
    $unreleased = if ($English) { 'Unreleased' } else { 'Nevydáno' }
    $notes = Get-ChangelogSection $Changelog $Version
    if (-not $notes) { throw "$file musí obsahovat část ## [$Version] s novinkami vydání." }
    if (Get-ChangelogSection $Changelog $unreleased) { throw "Před publikováním přesuňte v $file novinky z části $unreleased pod vydávanou verzi." }
    Assert-ReleaseNotes $notes "$file [$Version]"
    return $notes
}

function Get-ReleaseNotes([string]$ProjectRoot, [string]$Version, [switch]$English) {
    $file = if ($English) { 'CHANGELOG.en.md' } else { 'CHANGELOG.md' }
    $path = Join-Path $ProjectRoot $file
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Chybí $file s novinkami vydání." }
    return Assert-ReleaseChangelog ([IO.File]::ReadAllText($path)) $Version -English:$English
}

# Text of -NotesFile / -NotesFileEn with the line ends of a changelog section (LF only).
function Read-ReleaseNotesFile([string]$Path) {
    return ([IO.File]::ReadAllText([IO.Path]::GetFullPath($Path)) -replace "`r`n?", "`n").Trim()
}

# Notes of a signed manifest, under the limits of the changelog. The value is tested in place:
# passing it through a pipeline, an if expression or return would unwrap ["text"] to a string,
# which the game does not accept.
function Assert-FeedNotes($Feed, [string]$Name, [string]$Language) {
    $property = $Feed.PSObject.Properties[$Name]
    if ($null -eq $property -or $property.Value -isnot [string] -or -not $property.Value.Trim()) { throw "Podepsaný manifest nemá $Language poznámky ($Name) jako neprázdný text; sestavte vydání znovu." }
    Assert-ReleaseNotes $property.Value "latest.json ($Name)"
}

# All releases the token sees; drafts only with write access. One base64 line per release: Windows
# PowerShell decodes the output of gh in the console code page, which would garble Czech bodies.
function Get-Releases([string]$Repository) {
    $lines = @(& gh api "repos/$Repository/releases" --paginate --jq '.[] | @base64')
    if ($LASTEXITCODE) { throw 'Nelze ověřit dosavadní vydání.' }
    foreach ($line in $lines) {
        if ($line) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line)) | ConvertFrom-Json }
    }
}

# Never replace a published release or advertise a downgrade. Drafts count unless -PublishedOnly.
function Assert-NewerThanReleases([string]$Repository, [int]$Code, [switch]$PublishedOnly) {
    foreach ($existing in @(Get-Releases $Repository)) {
        if ($PublishedOnly -and $existing.draft) { continue }
        if ($existing.tag_name -match '^v\d+\.\d+\.\d+$' -and (Get-ReleaseCode $existing.tag_name.Substring(1)) -ge $Code) { throw 'Verze musí být vyšší než všechna dosavadní vydání.' }
    }
}

# windows_zip, linux_tar and source_commit are ignored by the game; they let a draft be verified later
# against the signature, not only against the unsigned SHA256SUMS.txt. notes_en is optional for the
# game (a build without it offers the update without notes outside Czech); older games ignore it.
function Write-UpdateFeed([string]$Path, [string]$Version, [string]$Repository, [string]$Package, [string]$Apk, [string]$Msi, [string]$Zip, [string]$LinuxTar, [string]$Commit, [string]$Notes, [string]$NotesEn) {
    $apkName = "Vlacky-$Version.apk"
    $feed = [ordered]@{version=$Version; version_code=(Get-ReleaseCode $Version); package=$Package; url="https://github.com/$Repository/releases/download/v$Version/$apkName"; size=(Get-Item -LiteralPath $Apk).Length; sha256=(Get-FileHash -LiteralPath $Apk -Algorithm SHA256).Hash.ToLowerInvariant(); notes=$Notes}
    if ($NotesEn) { $feed['notes_en'] = $NotesEn }
    if ($Msi) { $feed['windows'] = Get-WindowsUpdateArtifact $Msi $Version $Repository }
    if ($Zip) { $feed['windows_zip'] = [ordered]@{url="https://github.com/$Repository/releases/download/v$Version/$([IO.Path]::GetFileName($Zip))"; size=(Get-Item -LiteralPath $Zip).Length; sha256=(Get-FileHash -LiteralPath $Zip -Algorithm SHA256).Hash.ToLowerInvariant()} }
    if ($LinuxTar) { $feed['linux_tar'] = [ordered]@{url="https://github.com/$Repository/releases/download/v$Version/$([IO.Path]::GetFileName($LinuxTar))"; size=(Get-Item -LiteralPath $LinuxTar).Length; sha256=(Get-FileHash -LiteralPath $LinuxTar -Algorithm SHA256).Hash.ToLowerInvariant()} }
    $feed['source_commit'] = $Commit
    Write-Utf8 $Path ($feed | ConvertTo-Json)
}

function Test-FeedSignature([string]$FeedPath, [string]$PublicKey) {
    $signaturePath = "$FeedPath.sig.bin"
    try {
        $bytes = [Convert]::FromBase64String([IO.File]::ReadAllText("$FeedPath.sig").Trim())
        # openssl ignores bytes after the signature, the game rejects them (RSA 3072 = 384 bytes).
        if ($bytes.Length -ne 384) { throw 'Podpis manifestu nemá délku klíče RSA 3072.' }
        [IO.File]::WriteAllBytes($signaturePath, $bytes)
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

function Get-DraftRelease([string]$Repository, [string]$Version) {
    $found = @(Get-Releases $Repository | Where-Object { $_.tag_name -ceq "v$Version" })
    if ($found.Count -ne 1 -or -not $found[0].draft) { throw "Čekám právě jeden draft v$Version (nalezeno vydání s tímto tagem: $($found.Count), zveřejněná se znovu nezveřejňují)." }
    return $found[0]
}

# Name and ID of every asset, so swapped names change the identity too.
function Get-DraftIdentity($Draft) { return "$($Draft.id):" + (@($Draft.assets | ForEach-Object { "$($_.name)=$($_.id)" } | Sort-Object) -join ',') }

function Get-FileDigests([string[]]$Files) {
    $digests = @{}
    foreach ($file in $Files) { $digests[[IO.Path]::GetFileName($file)] = 'sha256:' + (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() }
    return $digests
}

# GitHub keeps a SHA-256 of every asset: each name must hold exactly the verified file.
function Assert-AssetDigests($Release, [hashtable]$Digests) {
    $assets = @($Release.assets)
    if ($assets.Count -ne $Digests.Count) { throw 'Draft nemá právě ověřené soubory.' }
    foreach ($name in $Digests.Keys) {
        $same = @($assets | Where-Object { $_.name -ceq $name })
        if ($same.Count -ne 1 -or $same[0].digest -cne $Digests[$name]) { throw "Soubor v draftu neodpovídá ověřenému: $name" }
    }
}

# The release page must say exactly what the signed manifest does. Only line ends and whitespace at
# the very end may differ; ordinal, because -cne ignores some invisible characters.
function Assert-DraftBody($Release, [string]$Body) {
    $actual = ([string]$Release.body -replace "`r`n?", "`n").TrimEnd()
    $wanted = ($Body -replace "`r`n?", "`n").TrimEnd()
    if (-not $actual) { throw 'Draft nemá na GitHubu žádný text s novinkami; vydání zůstává jako draft. Smažte ho a sestavte vydání znovu.' }
    if (-not [string]::Equals($actual, $wanted, [StringComparison]::Ordinal)) { throw 'Text draftu na GitHubu neodpovídá podepsaným poznámkám (české novinky, část ## English, řádky ke stažení, Source commit); vydání zůstává jako draft. Vraťte původní text, nebo draft smažte a sestavte vydání znovu.' }
}

# By ID: gh release edit would look the tag up again.
function Set-LatestRelease([string]$Repository, $Release) {
    Invoke-Checked 'gh' @('api','--method','PATCH',"repos/$Repository/releases/$($Release.id)",'-f',"tag_name=$($Release.tag_name)",'-F','draft=false','-f','make_latest=true','--silent') -Step "Publish $($Release.tag_name) as latest"
}

# GitHub has no conditional update, so another publisher can slip in between the checks and the
# request. This only reads: a repairing write could itself move "latest" back.
function Confirm-LatestRelease([string]$Repository, [string]$Version) {
    # "latest" is read before the list, so the list is never older than what it is compared with.
    $json = & gh api "repos/$Repository/releases/latest"
    if ($LASTEXITCODE) { throw 'Nelze zjistit, které vydání je latest.' }
    $latest = ($json | ConvertFrom-Json).tag_name
    $published = @(Get-Releases $Repository | Where-Object { -not $_.draft -and -not $_.prerelease -and $_.tag_name -match '^v\d+\.\d+\.\d+$' })
    if (@($published | Where-Object { $_.tag_name -ceq "v$Version" }).Count -ne 1) { throw "v$Version zatím není mezi zveřejněnými vydáními." }
    $highest = ($published | Sort-Object { [version]$_.tag_name.Substring(1) } -Descending | Select-Object -First 1).tag_name
    if ($latest -cne $highest) { throw "latest ukazuje na $latest, ale nejvyšší zveřejněná verze je $highest. Nic se samo neopravuje; po kontrole stránky vydání spusťte: gh release edit $highest --repo $Repository --latest" }
    if ($highest -cne "v$Version") { throw "Současně vyšla vyšší verze $highest; latest ukazuje na ni a zůstává. Zkontrolujte obě vydání." }
}

# Publishes exactly the draft holding these files and this text; -Identity also pins its ID and asset IDs.
function Publish-VerifiedRelease([string]$Repository, [string]$Version, [string[]]$Files, [string]$Body, [string]$Identity) {
    # Hashed first, so nothing slow lies between reading the draft and publishing it.
    $digests = Get-FileDigests $Files
    Assert-NewerThanReleases $Repository (Get-ReleaseCode $Version) -PublishedOnly
    $draft = Get-DraftRelease $Repository $Version
    if ($Identity -and (Get-DraftIdentity $draft) -cne $Identity) { throw 'Draft se během ověřování změnil; spusťte zveřejnění znovu.' }
    Assert-AssetDigests $draft $digests
    Assert-DraftBody $draft $Body
    Set-LatestRelease $Repository $draft
    try { Confirm-LatestRelease $Repository $Version }
    catch { throw "v$Version už je zveřejněná, ale kontrola latest neprošla: $($_.Exception.Message) Zkontrolujte https://github.com/$Repository/releases (work/release-actions.md)." }
}

# Release page: Czech notes and downloads, the same in English, then the source commit.
# release-verify-common.ps1 checks exactly this text; change both together.
function Get-ReleaseBody([string]$Notes, [string]$NotesEn, [string]$Commit, [switch]$AndroidOnly, [switch]$WithLinux) {
    $downloads = "`n`nAndroid: stáhněte APK."
    $downloadsEn = "`n`nAndroid: download the APK."
    if (-not $AndroidOnly) {
        $downloads += ' Windows x64: spusťte instalátor MSI; ZIP slouží jako přenosná varianta.'
        $downloadsEn += ' Windows x64: run the MSI installer; the ZIP is a portable version.'
    }
    if ($WithLinux) {
        $downloads += "`nLinux x86_64: experimentální archiv; rozbalte a spusťte ``./Vlacky.sh``, aktualizuje se ručně."
        $downloadsEn += "`nLinux x86_64: experimental archive; extract it and run ``./Vlacky.sh``, updates are manual."
    }
    return $Notes.Trim() + $downloads + "`n`n## English`n`n" + $NotesEn.Trim() + $downloadsEn + "`n`nSource commit: $Commit"
}

# Draft keeps incomplete uploads out of the update feed; publish only when all assets exist
# and what GitHub returns matches what was built.
function Publish-GitHubRelease {
    param(
        [Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$Version,
        [Parameter(Mandatory)][string]$WorkDirectory, [Parameter(Mandatory)][string[]]$Artifacts,
        [Parameter(Mandatory)][string]$Notes, [Parameter(Mandatory)][string]$NotesEn, [Parameter(Mandatory)][string]$Commit,
        [switch]$AndroidOnly, [switch]$DraftOnly, [scriptblock]$BeforePublish
    )
    $bodyPath = Join-Path $WorkDirectory 'release-notes.txt'
    $withLinux = @($Artifacts | Where-Object { [IO.Path]::GetFileName($_) -like '*-linux-x86_64.tar.gz' }).Count -gt 0
    $body = Get-ReleaseBody $Notes $NotesEn $Commit -AndroidOnly:$AndroidOnly -WithLinux:$withLinux
    Write-Utf8 $bodyPath $body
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
    if ($DraftOnly) {
        $draft = Get-DraftRelease $Repository $Version
        Assert-AssetDigests $draft (Get-FileDigests $Artifacts)
        Assert-DraftBody $draft $body
        Write-Host "Draft v$Version je nahraný a ověřený, nezveřejněný."
        return
    }
    Publish-VerifiedRelease $Repository $Version $Artifacts $body
}
