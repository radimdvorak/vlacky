# Release checks without real keys and without touching GitHub: gh is replaced by a function.
# Needs openssl. -BuildDirectory (android\ with the unsigned APK, windows\ with ZIP and MSI,
# linux\ with the tar.gz of -Version) also runs signing end to end with throwaway keys; it needs ANDROID_HOME and a JDK.
# The hashes default to the files themselves; CI passes the ones reported by the build jobs.
[CmdletBinding()]
param([string]$BuildDirectory, [string]$Version = '0.0.2', [string]$ApkSha256, [string]$MsiSha256, [string]$ZipSha256, [string]$LinuxSha256)
. "$PSScriptRoot\android-common.ps1"
. "$PSScriptRoot\release-common.ps1"
. "$PSScriptRoot\release-verify-common.ps1"
$checks = 0
function Assert-Release($Condition, [string]$Message) {
    $script:checks++
    if (-not $Condition) { throw $Message }
}
function Assert-Rejected([scriptblock]$Action, [string]$Pattern, [string]$Message) {
    $caught = ''
    try { $null = & $Action } catch { $caught = $_.Exception.Message }
    Assert-Release ($caught -like $Pattern) "$Message (chyba: '$caught')"
}

$root = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-release-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root, "$root\store" | Out-Null
$global:fakeGitHub = @{ Store = "$root\store" }
function global:gh {
    $state = $global:fakeGitHub
    $global:LASTEXITCODE = 0
    $state.Calls.Add($args[0] + ' ' + $args[1])
    if ($args[0] -eq 'api') {
        if ($args[1] -eq '--method') {
            $id = [int]($args[3] -split '/')[-1]
            $state.Patches.Add($args -join ' ')
            $state.ListsBeforePatch = $state.Lists
            # Another publisher acting right before or after the first request.
            $before = $state.BeforePatch; $state.BeforePatch = $null
            if ($before) { & $before }
            $target = @($state.Releases | Where-Object { $_.id -eq $id })
            if ($target.Count -ne 1) { $global:LASTEXITCODE = 1; return }
            if (-not $state.HidePublished) { $target[0].draft = $false }
            $state.Latest = $target[0].tag_name
            $after = $state.AfterPatch; $state.AfterPatch = $null
            if ($after) { & $after }
            return
        }
        if ($args[1] -like '*/releases/latest') { return (@{tag_name=$state.Latest} | ConvertTo-Json -Compress) }
        if ($args[1] -like '*/releases') {
            # Like GitHub, report the SHA-256 of what each asset holds.
            foreach ($existing in $state.Releases) {
                foreach ($asset in $existing.assets) {
                    $file = Join-Path $state.Store $asset.name
                    if (-not $asset.fixed -and (Test-Path -LiteralPath $file)) { $asset.digest = 'sha256:' + (Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant() }
                }
            }
            # Only base64 keeps Czech text intact through the console code page of Windows PowerShell.
            if ($args -notcontains '.[] | @base64') { throw 'releases must be read as base64' }
            $json = @($state.Releases | ForEach-Object { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $_ -Depth 5 -Compress))) })
            # Changes made after the n-th listing was answered.
            $state.Lists++
            if ($state.AfterList -and $state.AfterList[$state.Lists]) { & $state.AfterList[$state.Lists] }
            return $json
        }
        return (@{private=$false; permissions=@{push=$state.Push}} | ConvertTo-Json -Compress)
    }
    switch ($args[1]) {
        'create' {
            $state.Body = [IO.File]::ReadAllText($args[[array]::IndexOf($args, '--notes-file') + 1])
            $created = New-FakeRelease $args[2] $true @() 50
            # GitHub may return the text with other line ends and without the last one.
            $created.body = $state.Body -replace "`n", "`r`n"
            if ($state.OnCreate) { & $state.OnCreate $created }
            $state.Releases += $created
        }
        'upload' {
            $names = foreach ($file in $args[5..($args.Count - 1)]) { Copy-Item -LiteralPath $file -Destination $state.Store; [IO.Path]::GetFileName($file) }
            $tag = $args[2]
            @($state.Releases | Where-Object { $_.tag_name -ceq $tag })[0].assets = (New-FakeRelease $tag $true $names).assets
        }
        'download' {
            $directory = $args[[array]::IndexOf($args, '--dir') + 1]
            New-Item -ItemType Directory -Path $directory | Out-Null
            Copy-Item -Path "$($state.Store)\*" -Destination $directory
            if ($state.Corrupt) { Add-Content -LiteralPath "$directory\latest.json" -Value 'x' }
            if ($state.OnDownload) { & $state.OnDownload }
        }
        default { $global:LASTEXITCODE = 1 }
    }
}
function Reset-FakeGitHub {
    $state = $global:fakeGitHub
    $state.Releases = @()
    $state.Latest = ''
    $state.Body = ''
    $state.Calls = [Collections.Generic.List[string]]::new()
    $state.Patches = [Collections.Generic.List[string]]::new()
    $state.Push = $true
    foreach ($flag in @('Corrupt', 'HidePublished')) { $state[$flag] = $false }
    foreach ($counter in @('Lists', 'ListsBeforePatch')) { $state[$counter] = 0 }
    foreach ($hook in @('OnDownload', 'BeforePatch', 'AfterPatch', 'AfterList', 'OnCreate')) { $state[$hook] = $null }
    Get-ChildItem -LiteralPath $state.Store | Remove-Item
}
function global:New-FakeRelease([string]$Tag, [bool]$Draft, [string[]]$Assets = @(), [int]$Id = 1) {
    $number = 100
    return @{ id = $Id; tag_name = $Tag; draft = $Draft; prerelease = $false; body = ''; assets = @($Assets | ForEach-Object { @{ id = ($number++); name = $_; digest = $null; fixed = $false } }) }
}
Reset-FakeGitHub

$openssl = (Get-Command openssl -ErrorAction Stop).Source
$previousToken = $env:GH_TOKEN
$previousSummary = $env:GITHUB_STEP_SUMMARY
try {
    $env:GH_TOKEN = 'test-token'
    # Pretend publishing must not appear in the summary of a real run.
    $env:GITHUB_STEP_SUMMARY = $null

    $changelog = "## [Nevydáno]`n`n## [0.1.1] – 2026-11-08`n`nShrnutí.`n"
    Assert-Release ((Assert-ReleaseChangelog $changelog '0.1.1') -eq 'Shrnutí.') 'Finished changelog must yield the version notes.'
    Assert-Rejected { Assert-ReleaseChangelog $changelog '0.1.2' } '*musí obsahovat část*' 'A missing section must be refused.'
    Assert-Rejected { Assert-ReleaseChangelog ($changelog -replace 'Nevydáno\]', "Nevydáno]`n- Zbytek") '0.1.1' } '*z části Nevydáno*' 'Unreleased notes must be refused.'

    $changelogEn = "## [Unreleased]`n`n## [0.1.1] – 2026-11-08`n`nSummary.`n`n- News.`n"
    Assert-Release ((Assert-ReleaseChangelog $changelogEn '0.1.1' -English) -eq "Summary.`n`n- News.") 'Finished English changelog must yield the version notes.'
    Assert-Rejected { Assert-ReleaseChangelog $changelogEn '0.1.2' -English } 'CHANGELOG.en.md musí obsahovat část*0.1.2*' 'A missing English section must be refused.'
    Assert-Rejected { Assert-ReleaseChangelog ($changelogEn -replace 'Summary\.\n\n- News\.', '') '0.1.1' -English } 'CHANGELOG.en.md musí obsahovat část*' 'An empty English section must be refused.'
    Assert-Rejected { Assert-ReleaseChangelog ($changelogEn -replace 'Unreleased\]', "Unreleased]`n- Rest") '0.1.1' -English } '*CHANGELOG.en.md novinky z části Unreleased*' 'Unreleased English notes must be refused.'
    foreach ($english in @($false, $true)) {
        $file = if ($english) { 'CHANGELOG.en.md' } else { 'CHANGELOG.md' }
        Assert-Release ((Assert-ReleaseChangelog "## [0.1.1]`n`n$('x' * 140)`n`n$('y' * 1858)" '0.1.1' -English:$english).Length -eq 2000) "$file at both limits must pass."
        Assert-Rejected { Assert-ReleaseChangelog "## [0.1.1]`n`n$('x' * 141)`n`n- y" '0.1.1' -English:$english } "$file *nejvýše 140 znaků (má 141)*" "$file with a long summary must be refused."
        Assert-Rejected { Assert-ReleaseChangelog "## [0.1.1]`n`nx`n`n$('y' * 1998)" '0.1.1' -English:$english } "$file *nejvýše 2000 znaků (mají 2001)*" "$file with a long section must be refused."
    }
    Assert-Rejected { Assert-ReleaseNotes " `n" 'Anglické poznámky' } 'Anglické poznámky: *prázdné*' 'Empty notes from a file must be refused.'
    $notesRoot = "$root\notes"
    New-Item -ItemType Directory -Path $notesRoot | Out-Null
    Write-Utf8 "$notesRoot\CHANGELOG.md" $changelog
    Assert-Release ((Get-ReleaseNotes $notesRoot '0.1.1') -eq 'Shrnutí.') 'Czech notes must be read from CHANGELOG.md.'
    Assert-Rejected { Get-ReleaseNotes $notesRoot '0.1.1' -English } 'Chybí CHANGELOG.en.md*' 'A missing English changelog must be named.'
    Write-Utf8 "$notesRoot\CHANGELOG.en.md" $changelogEn
    Assert-Release ((Get-ReleaseNotes $notesRoot '0.1.1' -English) -eq "Summary.`n`n- News.") 'English notes must be read from CHANGELOG.en.md.'

    # A notes file saved on Windows gives the same text as the changelog (LF, no BOM, trimmed).
    [IO.File]::WriteAllText("$notesRoot\notes.txt", "Shrnutí.`r`n`r`n- Bod.`r- Druhý.`r`n", [Text.UTF8Encoding]::new($true))
    $fromFile = Read-ReleaseNotesFile "$notesRoot\notes.txt"
    Assert-Release ($fromFile -ceq "Shrnutí.`n`n- Bod.`n- Druhý." -and $fromFile.IndexOf("`r") -lt 0) 'CRLF of a notes file must not reach the signed manifest.'

    # The body written here must be exactly what the draft verifier expects.
    foreach ($case in @(@{ Linux = $true; Android = $false }, @{ Linux = $false; Android = $false }, @{ Linux = $false; Android = $true })) {
        $body = Get-ReleaseBody 'Shrnutí.' "Summary.`n`n- News." ('a' * 40) -WithLinux:$case.Linux -AndroidOnly:$case.Android
        $verified = Test-ReleaseVerifyNotes -Changelog $changelog -ChangelogEn $changelogEn -Version '0.1.1' -Body $body -LatestNotes 'Shrnutí.' -LatestNotesEn "Summary.`n`n- News." -HasLinuxTar $case.Linux -HasWindows (-not $case.Android)
        Assert-Release ($verified.Check.Status -eq 'PASS' -and $body -notmatch '/Vlacky\.x86_64') "The release body must pass the verifier: $($verified.Check.Detail)"
    }

    $global:fakeGitHub.Releases = @((New-FakeRelease 'v0.2.0' $false), (New-FakeRelease 'v0.3.0' $true))
    Assert-NewerThanReleases 'o/r' (Get-ReleaseCode '0.3.1')
    Assert-Release $true 'A higher version passes.'
    foreach ($old in @('0.3.0', '0.2.9')) { Assert-Rejected { Assert-NewerThanReleases 'o/r' (Get-ReleaseCode $old) } '*vyšší než všechna*' "Version $old must be refused (drafts count)." }
    Assert-NewerThanReleases 'o/r' (Get-ReleaseCode '0.2.1') -PublishedOnly
    Assert-Rejected { Assert-NewerThanReleases 'o/r' (Get-ReleaseCode '0.2.0') -PublishedOnly } '*vyšší než všechna*' 'Published versions always count.'

    $commit = 'a' * 40
    foreach ($bad in @('1.0', '1.2.3 ', '1.2.3;x', '256.0.0', "1.2.3`n")) {
        $rejected = $false
        try { & "$PSScriptRoot\release-ci.ps1" -Step Check -Version $bad } catch { $rejected = $true }
        Assert-Release $rejected "Invalid version accepted: $bad"
    }
    Assert-Rejected { & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version 0.1.0 -SourceCommit $commit -InputDirectory $root -PublicKey x } '*jen pro zkoušku*' 'A real run must not replace the public key.'

    # Throwaway manifest keys and a signed release set made of placeholder files.
    foreach ($name in @('good', 'other')) {
        Invoke-Checked $openssl @('genpkey', '-algorithm', 'RSA', '-pkeyopt', 'rsa_keygen_bits:3072', '-out', "$root\$name.pem") -Step "Throwaway feed key $name"
        Invoke-Checked $openssl @('pkey', '-in', "$root\$name.pem", '-pubout', '-out', "$root\$name.public.pem") -Step "Throwaway public key $name"
    }
    $publicKey = "$root\good.public.pem"
    $package = (Get-Content -LiteralPath "$PSScriptRoot\..\updates\release.json" -Raw -Encoding UTF8 | ConvertFrom-Json).package
    $release = '1.2.3'
    function Get-SetNames([string]$Of) { return @("Vlacky-$Of.apk", 'latest.json', 'latest.json.sig', 'source-commit.txt', "Vlacky-$Of-windows-x64.zip", "Vlacky-$Of-windows-x64.msi", "Vlacky-$Of-linux-x86_64.tar.gz", 'SHA256SUMS.txt') }
    function Get-SetNames7([string]$Of) { return @("Vlacky-$Of.apk", 'latest.json', 'latest.json.sig', 'source-commit.txt', "Vlacky-$Of-windows-x64.zip", "Vlacky-$Of-windows-x64.msi", 'SHA256SUMS.txt') }
    function Update-Checksums([string]$Directory, [string]$Of) {
        Write-ReleaseChecksums "$Directory\SHA256SUMS.txt" @(Get-SetNames $Of | Where-Object { $_ -ne 'SHA256SUMS.txt' } | ForEach-Object { "$Directory\$_" })
    }
    function New-SignedSet([string]$Directory, [string]$Of, [switch]$WithoutLinux, [string]$NotesEn = 'Notes.') {
        New-Item -ItemType Directory -Path $Directory | Out-Null
        $apk = "$Directory\Vlacky-$Of.apk"
        $zip = "$Directory\Vlacky-$Of-windows-x64.zip"
        $msi = "$Directory\Vlacky-$Of-windows-x64.msi"
        $tar = "$Directory\Vlacky-$Of-linux-x86_64.tar.gz"
        $files = @($apk, $zip, $msi)
        if (-not $WithoutLinux) { $files += $tar }
        foreach ($file in $files) { [IO.File]::WriteAllText($file, "fixture $Of " + [IO.Path]::GetExtension($file)) }
        Write-UpdateFeed "$Directory\latest.json" $Of 'radimdvorak/vlacky-releases' $package $apk $msi $zip $(if ($WithoutLinux) { '' } else { $tar }) $commit 'Poznámky.' $NotesEn
        Write-FeedSignature "$Directory\latest.json" "$root\good.pem" $publicKey | Out-Null
        Write-Utf8 "$Directory\source-commit.txt" $commit
        if ($WithoutLinux) { Write-ReleaseChecksums "$Directory\SHA256SUMS.txt" @(Get-SetNames7 $Of | Where-Object { $_ -ne 'SHA256SUMS.txt' } | ForEach-Object { "$Directory\$_" }) } else { Update-Checksums $Directory $Of }
    }
    $set = "$root\set"
    New-SignedSet $set $release
    New-SignedSet "$root\set7" $release -WithoutLinux
    New-SignedSet "$root\other-version" '1.2.4'
    New-SignedSet "$root\czech-only" $release -NotesEn ''
    $feed = [IO.File]::ReadAllText("$set\latest.json") | ConvertFrom-Json
    Assert-Release ($feed.notes -ceq 'Poznámky.' -and $feed.notes_en -ceq 'Notes.') 'The manifest must hold the notes in both languages.'
    $feed = [IO.File]::ReadAllText("$root\czech-only\latest.json") | ConvertFrom-Json
    Assert-Release ($null -eq $feed.PSObject.Properties['notes_en']) 'A build without English notes must leave notes_en out.'

    function Invoke-TestPublish([switch]$Publish, [string]$Directory = $set, [string]$Of = $release) {
        & "$PSScriptRoot\release-ci.ps1" -Step Publish -Version $Of -SourceCommit $commit -InputDirectory $Directory -Rehearsal -PublicKey $publicKey -Publish:$Publish
    }
    Reset-FakeGitHub
    Invoke-TestPublish
    Assert-Release ($fakeGitHub.Calls -contains 'release upload' -and $fakeGitHub.Calls -contains 'release download' -and $fakeGitHub.Patches.Count -eq 0) 'The default keeps a verified draft.'
    Assert-Release (@(Get-ChildItem -LiteralPath $fakeGitHub.Store).Count -eq 8) 'All eight files must be uploaded.'
    Assert-Release ($fakeGitHub.Body -ceq (Get-ReleaseBody 'Poznámky.' 'Notes.' $commit -WithLinux)) "The draft must have the Czech and English notes: $($fakeGitHub.Body)"
    Reset-FakeGitHub
    Assert-Rejected { Invoke-TestPublish -Directory "$root\czech-only" } '*nemá anglické poznámky*' 'A signed set without English notes must be refused.'
    Assert-Release ($fakeGitHub.Calls.Count -eq 0) 'A refused Czech-only set must not reach GitHub.'
    Reset-FakeGitHub
    Invoke-TestPublish -Publish
    Assert-Release ($fakeGitHub.Patches.Count -eq 1 -and $fakeGitHub.Latest -ceq "v$release") '-Publish must publish after the download check.'
    Reset-FakeGitHub
    $fakeGitHub.Corrupt = $true
    Assert-Rejected { Invoke-TestPublish -Publish } '*zůstává jako draft*' 'A differing download must not be published.'
    Assert-Release ($fakeGitHub.Patches.Count -eq 0) 'A corrupted upload stays a draft.'
    Reset-FakeGitHub
    $fakeGitHub.OnDownload = { $global:fakeGitHub.Releases += New-FakeRelease 'v9.0.0' $false @() 9 }
    Assert-Rejected { Invoke-TestPublish -Publish } '*vyšší než všechna*' 'A higher version published during upload must stay latest.'
    Assert-Release ($fakeGitHub.Patches.Count -eq 0) 'The older build stays a draft.'
    Reset-FakeGitHub
    $fakeGitHub.Releases = @(New-FakeRelease "v$release" $true)
    Assert-Rejected { Invoke-TestPublish -Publish } '*publish-draft*' 'An existing draft of the version must stop publishing.'
    Assert-Release ($fakeGitHub.Calls -notcontains 'release create') 'Nothing may be created over an existing release.'
    Reset-FakeGitHub
    $fakeGitHub.Push = $false
    Assert-Rejected { Invoke-TestPublish } '*nemá zápis*' 'A read-only token must be refused.'

    # GitHub keeping another text than the one sent: neither a verified draft nor a release.
    foreach ($publish in @($false, $true)) {
        Reset-FakeGitHub
        $fakeGitHub.OnCreate = { param($created) $created.body = $created.body.Replace('Notes.', 'Other.') }
        Assert-Rejected { Invoke-TestPublish -Publish:$publish } 'Text draftu na GitHubu neodpovídá*' 'A changed body of the new draft must be refused.'
        Assert-Release ($fakeGitHub.Patches.Count -eq 0) 'A draft with another body stays a draft.'
    }

    # Finishing an existing draft: the store holds what GitHub would serve.
    $draftBody = Get-ReleaseBody 'Poznámky.' 'Notes.' $commit -WithLinux
    function Set-Draft([string]$Source = $set) {
        Reset-FakeGitHub
        Copy-Item -Path "$Source\*" -Destination $fakeGitHub.Store
        $fakeGitHub.Releases = @((New-FakeRelease 'v1.2.2' $false), (New-FakeRelease "v$release" $true (Get-SetNames $release) 2))
        $fakeGitHub.Releases[1].body = $draftBody
        $fakeGitHub.Latest = 'v1.2.2'
    }
    # Signs the manifest of the draft again with one changed field.
    function Set-DraftFeed([string]$Name, $Value) {
        $feedObj = [IO.File]::ReadAllText("$($fakeGitHub.Store)\latest.json") | ConvertFrom-Json
        $feedObj.$Name = $Value
        Write-Utf8 "$($fakeGitHub.Store)\latest.json" (ConvertTo-Json -InputObject $feedObj -Depth 6)
        Write-FeedSignature "$($fakeGitHub.Store)\latest.json" "$root\good.pem" $publicKey | Out-Null
        Update-Checksums $fakeGitHub.Store $release
    }
    function Invoke-TestDraft([string]$Key = $publicKey) {
        & "$PSScriptRoot\release-ci.ps1" -Step PublishDraft -Version $release -Rehearsal -PublicKey $Key
    }
    function Assert-DraftRefused([string]$Pattern, [string]$Message, [string]$Key = $publicKey) {
        Assert-Rejected { Invoke-TestDraft $Key } $Pattern $Message
        Assert-Release ($fakeGitHub.Patches.Count -eq 0) "Nothing may be published: $Message"
    }

    Set-Draft
    Invoke-TestDraft
    Assert-Release ($fakeGitHub.Patches.Count -eq 1 -and $fakeGitHub.Patches[0] -ceq "api --method PATCH repos/radimdvorak/vlacky-releases/releases/2 -f tag_name=v$release -F draft=false -f make_latest=true --silent") "The verified release ID must be published as latest: $($fakeGitHub.Patches -join '; ')"
    Assert-Release ($fakeGitHub.Calls -notcontains 'release upload' -and $fakeGitHub.Calls -notcontains 'release create') 'Finishing a draft must not upload anything.'
    Set-Draft
    $fakeGitHub.Releases += New-FakeRelease 'v9.0.0' $true @() 3
    Invoke-TestDraft
    Assert-Release ($fakeGitHub.Patches.Count -eq 1) 'A higher unpublished draft does not block publishing.'

    # A draft made by our own build passes, also with other line ends and whitespace at the end.
    Reset-FakeGitHub
    Invoke-TestPublish
    Invoke-TestDraft
    Assert-Release ($fakeGitHub.Patches.Count -eq 1 -and $fakeGitHub.Releases[0].body.Contains("`r`n")) 'A draft made by the publishing step must pass publish-draft.'
    Set-Draft
    $fakeGitHub.Releases[1].body = ($draftBody -replace "`n", "`r`n") + "`r`n `r`n"
    Invoke-TestDraft
    Assert-Release ($fakeGitHub.Patches.Count -eq 1) 'Line ends and trailing whitespace changed by GitHub must pass.'

    # The text of the draft must be the signed one.
    $englishAt = $draftBody.IndexOf("`n`n## English")
    $footerAt = $draftBody.IndexOf("`n`nSource commit:")
    foreach ($case in @(
        @{ Why = 'English part missing'; Body = $draftBody.Remove($englishAt, $footerAt - $englishAt) },
        @{ Why = 'English edited'; Body = $draftBody.Replace('Notes.', 'Notes!') },
        @{ Why = 'Czech edited'; Body = $draftBody.Replace('Poznámky.', 'Poznamky.') },
        @{ Why = 'invisible character added'; Body = $draftBody.Replace('Notes.', 'No' + [char]0x00AD + 'tes.') },
        @{ Why = 'download line edited'; Body = $draftBody.Replace('run the MSI installer', 'run the installer') },
        @{ Why = 'other source commit'; Body = $draftBody.Replace($commit, ('b' * 40)) },
        @{ Why = 'text added at the end'; Body = $draftBody + "`n`nMore" })) {
        Assert-Release ($case.Body.Length -gt 0 -and -not [string]::Equals($case.Body, $draftBody, [StringComparison]::Ordinal)) "The fixture must differ: $($case.Why)."
        Set-Draft
        $fakeGitHub.Releases[1].body = $case.Body
        Assert-DraftRefused 'Text draftu na GitHubu neodpovídá*' "A draft body with $($case.Why)."
        Assert-Release ($fakeGitHub.Lists -eq 2) 'A wrong body is refused before the last checks.'
    }
    foreach ($empty in @('', " `r`n", $null)) {
        Set-Draft
        $fakeGitHub.Releases[1].body = $empty
        Assert-DraftRefused 'Draft nemá na GitHubu žádný text*' 'An empty draft body.'
    }
    # Edited during the download and during the final version check.
    Set-Draft
    $fakeGitHub.OnDownload = { $global:fakeGitHub.Releases[1].body = 'Jiný text' }
    Assert-DraftRefused 'Text draftu na GitHubu neodpovídá*' 'A body edited during the download.'
    Set-Draft
    $fakeGitHub.AfterList = @{ 3 = { $global:fakeGitHub.Releases[1].body = 'Jiný text' } }
    Assert-DraftRefused 'Text draftu na GitHubu neodpovídá*' 'A body edited after the last version check.'

    # Signed notes: real strings within the limits, in both languages.
    foreach ($name in @('notes', 'notes_en')) {
        foreach ($case in @(
            @{ Value = ('x' * 141) + "`n`n- y"; Pattern = "latest.json ($name): *140 znaků (má 141)*" },
            @{ Value = "x`n`n" + ('y' * 1998); Pattern = "latest.json ($name): *2000 znaků (mají 2001)*" },
            @{ Value = @('Notes.'); Pattern = "Podepsaný manifest nemá *($name)*" },
            @{ Value = 5; Pattern = "Podepsaný manifest nemá *($name)*" },
            @{ Value = $null; Pattern = "Podepsaný manifest nemá *($name)*" },
            @{ Value = " `n"; Pattern = "Podepsaný manifest nemá *($name)*" })) {
            Set-Draft
            Set-DraftFeed $name $case.Value
            if ($case.Value -is [array]) { Assert-Release ([IO.File]::ReadAllText("$($fakeGitHub.Store)\latest.json") -match "`"$name`":\s*\[") 'The fixture must hold a JSON array.' }
            Assert-DraftRefused $case.Pattern "A signed manifest with wrong $name."
        }
    }

    foreach ($published in @('v1.2.4', 'v2.0.0')) {
        Set-Draft
        $fakeGitHub.Releases += New-FakeRelease $published $false @() 3
        Assert-DraftRefused '*vyšší než všechna*' "Publishing must not move latest back below $published."
        Assert-Release ($fakeGitHub.Calls -notcontains 'release download') 'The version is checked before downloading.'
    }
    Set-Draft
    $fakeGitHub.OnDownload = { $global:fakeGitHub.Releases += New-FakeRelease 'v1.3.0' $false @() 3 }
    Assert-DraftRefused '*vyšší než všechna*' 'A higher version published during verification must stop publishing.'
    Set-Draft
    $fakeGitHub.OnDownload = { $global:fakeGitHub.Releases[1].assets[0].id = 999 }
    Assert-DraftRefused '*během ověřování změnil*' 'An asset replaced during verification must stop publishing.'
    Set-Draft
    $fakeGitHub.OnDownload = {
        $assets = $global:fakeGitHub.Releases[1].assets
        $assets[0].name, $assets[1].name = $assets[1].name, $assets[0].name
    }
    Assert-DraftRefused '*během ověřování změnil*' 'Assets renamed during verification, same names and IDs.'
    # Same name and ID, other content than what was downloaded and verified.
    foreach ($digest in @(('sha256:' + '0' * 64), $null)) {
        Set-Draft
        $fakeGitHub.Releases[1].assets[0].fixed = $true
        $fakeGitHub.Releases[1].assets[0].digest = $digest
        Assert-DraftRefused 'Soubor v draftu neodpovídá ověřenému*' "An asset with digest '$digest'."
    }

    # Another publisher between the checks and the request. Nothing is repaired, only reported:
    # a second write could itself move latest back.
    Set-Draft
    $fakeGitHub.BeforePatch = { $global:fakeGitHub.Releases += New-FakeRelease 'v1.3.0' $false @() 3; $global:fakeGitHub.Latest = 'v1.3.0' }
    Assert-Rejected { Invoke-TestDraft } "*už je zveřejněná*latest ukazuje na v$release, ale nejvyšší zveřejněná verze je v1.3.0*gh release edit v1.3.0 --repo radimdvorak/vlacky-releases --latest*" 'A latest moved back must be reported with the manual step.'
    Assert-Release ($fakeGitHub.Latest -ceq "v$release" -and $fakeGitHub.Patches.Count -eq 1) 'Only the publishing request may write.'
    Set-Draft
    $fakeGitHub.AfterPatch = { $global:fakeGitHub.Releases += New-FakeRelease 'v1.3.0' $false @() 3; $global:fakeGitHub.Latest = 'v1.3.0' }
    Assert-Rejected { Invoke-TestDraft } '*vyšší verze v1.3.0*zůstává*' 'A version published just after ours is reported.'
    Assert-Release ($fakeGitHub.Patches.Count -eq 1) 'A correct latest is left alone.'
    Set-Draft
    $fakeGitHub.AfterPatch = { $global:fakeGitHub.Latest = 'v1.2.2' }
    Assert-Rejected { Invoke-TestDraft } "*latest ukazuje na v1.2.2*gh release edit v$release *" 'A latest left on an older version must fail.'
    Assert-Release ($fakeGitHub.Patches.Count -eq 1) 'The older latest is not rewritten.'
    Set-Draft
    $fakeGitHub.HidePublished = $true
    Assert-Rejected { Invoke-TestDraft } '*zatím není mezi zveřejněnými*' 'A list without our release must fail.'
    Reset-FakeGitHub
    $fakeGitHub.BeforePatch = { $global:fakeGitHub.Releases += New-FakeRelease 'v1.3.0' $false @() 3 }
    Assert-Rejected { Invoke-TestPublish -Publish } '*gh release edit v1.3.0 *' 'The build publishing path has the same check afterwards.'
    Assert-Release ($fakeGitHub.Patches.Count -eq 1) 'The build path does not repair either.'

    # The draft is read last: a change made during the final version check is still caught.
    Set-Draft
    $fakeGitHub.AfterList = @{ 3 = { $assets = $global:fakeGitHub.Releases[1].assets; $assets[0].name, $assets[1].name = $assets[1].name, $assets[0].name } }
    Assert-DraftRefused '*během ověřování změnil*' 'Assets renamed after the last version check.'
    Set-Draft
    Invoke-TestDraft
    $patch = $fakeGitHub.Calls.IndexOf('api --method')
    Assert-Release ($fakeGitHub.Lists -eq 5 -and $fakeGitHub.ListsBeforePatch -eq 4 -and $fakeGitHub.Calls[$patch - 1] -ceq 'api repos/radimdvorak/vlacky-releases/releases') 'The listing right before publishing is the one that verifies the draft.'

    Set-Draft
    $fakeGitHub.Releases = @(New-FakeRelease 'v1.2.2' $false)
    Assert-DraftRefused 'Čekám právě jeden draft*' 'A missing draft.'
    Set-Draft
    $fakeGitHub.Releases[1].draft = $false
    Assert-DraftRefused 'Čekám právě jeden draft*' 'An already published release.'
    Set-Draft
    $fakeGitHub.Releases += New-FakeRelease "v$release" $true (Get-SetNames $release) 3
    Assert-DraftRefused 'Čekám právě jeden draft*' 'Two drafts of one version.'
    Set-Draft
    $fakeGitHub.Releases[1] = New-FakeRelease "v$release" $true @(Get-SetNames $release | Select-Object -Skip 1) 2
    Assert-DraftRefused '*právě těchto osm souborů*' 'A draft with a missing file.'
    Set-Draft
    $fakeGitHub.Releases[1].assets = @($fakeGitHub.Releases[1].assets | Where-Object { $_.name -ne "Vlacky-$release-linux-x86_64.tar.gz" })
    Assert-DraftRefused '*právě těchto osm souborů*' 'A draft missing the Linux tar.'
    Set-Draft "$root\czech-only"
    Assert-DraftRefused '*nemá anglické poznámky*' 'A draft without English notes.'
    Set-Draft "$root\set7"
    Copy-Item -LiteralPath "$set\Vlacky-$release-linux-x86_64.tar.gz" -Destination $fakeGitHub.Store
    Assert-DraftRefused '*nemá linux_tar*osm souborů*' 'A draft Linux tar without a linux_tar entry.'
    Set-Draft
    $fakeGitHub.Releases[1] = New-FakeRelease "v$release" $true (@(Get-SetNames $release) + 'extra.exe') 2
    Assert-DraftRefused '*právě těchto osm souborů*' 'A draft with an extra file.'

    # Every file replaced consistently with SHA256SUMS.txt must still contradict the signature.
    foreach ($name in @("Vlacky-$release.apk", "Vlacky-$release-windows-x64.msi", "Vlacky-$release-windows-x64.zip", "Vlacky-$release-linux-x86_64.tar.gz")) {
        Set-Draft
        Add-Content -LiteralPath "$($fakeGitHub.Store)\$name" -Value 'changed'
        Update-Checksums $fakeGitHub.Store $release
        Assert-DraftRefused "Soubor neodpovídá podepsanému manifestu: $name" "Replaced $name."
    }
    # Every linux_tar field replaced and re-signed must still contradict the tar file.
    foreach ($change in @('sha256', 'size', 'url')) {
        Set-Draft
        $feedObj = [IO.File]::ReadAllText("$($fakeGitHub.Store)\latest.json") | ConvertFrom-Json
        if ($change -eq 'sha256') { $feedObj.linux_tar.sha256 = '0' * 64 }
        if ($change -eq 'size') { $feedObj.linux_tar.size = 1 }
        if ($change -eq 'url') { $feedObj.linux_tar.url = "https://example.com/Vlacky-$release-linux-x86_64.tar.gz" }
        Write-Utf8 "$($fakeGitHub.Store)\latest.json" ($feedObj | ConvertTo-Json -Depth 6)
        Write-FeedSignature "$($fakeGitHub.Store)\latest.json" "$root\good.pem" $publicKey | Out-Null
        Update-Checksums $fakeGitHub.Store $release
        Assert-DraftRefused "Soubor neodpovídá podepsanému manifestu: Vlacky-$release-linux-x86_64.tar.gz" "A linux_tar $change mismatch."
    }
    Set-Draft
    Write-Utf8 "$($fakeGitHub.Store)\source-commit.txt" ('b' * 40)
    Update-Checksums $fakeGitHub.Store $release
    Assert-DraftRefused '*source-commit.txt' 'A replaced source commit.'
    Set-Draft
    Add-Content -LiteralPath "$($fakeGitHub.Store)\latest.json" -Value ' '
    Update-Checksums $fakeGitHub.Store $release
    Assert-DraftRefused '*openssl*' 'An edited manifest.'
    Set-Draft
    Add-Content -LiteralPath "$($fakeGitHub.Store)\latest.json.sig" -Value 'AAAA'
    Update-Checksums $fakeGitHub.Store $release
    Assert-DraftRefused '*délku klíče*' 'A signature with trailing bytes, which the game would reject.'
    Set-Draft
    $signature = [IO.File]::ReadAllText("$($fakeGitHub.Store)\latest.json.sig").ToCharArray()
    $signature[100] = if ($signature[100] -ceq 'A') { 'B' } else { 'A' }
    Write-Utf8 "$($fakeGitHub.Store)\latest.json.sig" (-join $signature)
    Update-Checksums $fakeGitHub.Store $release
    Assert-DraftRefused '*openssl*' 'A damaged signature.'
    Set-Draft
    Assert-DraftRefused '*openssl*' 'A manifest signed by another key.' "$root\other.public.pem"
    Set-Draft
    Add-Content -LiteralPath "$($fakeGitHub.Store)\SHA256SUMS.txt" -Value 'extra'
    Assert-DraftRefused 'SHA256SUMS*' 'An edited SHA256SUMS.txt.'
    # A genuine signed set of another version, renamed to look like this one.
    Set-Draft
    Copy-Item -Path "$root\other-version\latest.json", "$root\other-version\latest.json.sig" -Destination $fakeGitHub.Store -Force
    Update-Checksums $fakeGitHub.Store $release
    Assert-DraftRefused '*jiné verzi*' 'A signed manifest of another version.'
    Set-Draft
    $fakeGitHub.Push = $false
    Assert-DraftRefused '*nemá zápis*' 'A read-only token.'

    # The complete seven-file set is refused by the Actions publication steps before any GitHub
    # call; it remains valid only through the local tools/release.ps1 fallback, which never uses
    # release-ci.ps1 (its seven-file coverage lives in the release.ps1 fixtures of the verifier).
    Reset-FakeGitHub
    Assert-Rejected { Invoke-TestPublish -Directory "$root\set7" -Of $release } '*nemá linux_tar*osm souborů*' 'The seven-file set must be refused by Actions publication.'
    Assert-Release ($fakeGitHub.Calls.Count -eq 0) 'A refused seven-file set must not reach GitHub.'
    $stray = "$root\set7-stray"
    New-Item -ItemType Directory -Path $stray | Out-Null
    Copy-Item -Path "$root\set7\*" -Destination $stray
    Copy-Item -LiteralPath "$set\Vlacky-$release-linux-x86_64.tar.gz" -Destination $stray
    Reset-FakeGitHub
    Assert-Rejected { Invoke-TestPublish -Directory $stray -Of $release } '*nemá linux_tar*osm souborů*' 'A Linux tar without a linux_tar entry must be refused before upload.'
    Assert-Release ($fakeGitHub.Calls.Count -eq 0) 'A refused stray-tar set must never reach GitHub.'
    $missingTar = "$root\set-missing-tar"
    New-Item -ItemType Directory -Path $missingTar | Out-Null
    Copy-Item -Path "$set\*" -Destination $missingTar
    Remove-Item -LiteralPath "$missingTar\Vlacky-$release-linux-x86_64.tar.gz"
    Reset-FakeGitHub
    Assert-Rejected { Invoke-TestPublish -Directory $missingTar -Of $release } "*manifestu: Vlacky-$release-linux-x86_64.tar.gz*" 'A missing Linux tar with a linux_tar entry must be refused.'
    Assert-Release ($fakeGitHub.Calls.Count -eq 0) 'A refused missing-tar set must never reach GitHub.'

    Reset-FakeGitHub
    Add-Content -LiteralPath "$set\latest.json" -Value ' '
    Assert-Rejected { Invoke-TestPublish } '*openssl*' 'Changed files must be refused before upload.'
    Assert-Release ($fakeGitHub.Calls.Count -eq 0) 'Refused files must never reach GitHub.'

    if ($BuildDirectory) {
        $jdk = if ($env:JAVA_HOME_17_X64) { $env:JAVA_HOME_17_X64 } else { $env:JAVA_HOME }
        $keytool = Join-Path $jdk 'bin\keytool.exe'
        $password = [guid]::NewGuid().ToString('N')
        $env:VLACKY_TEST_PASSWORD = $password
        $keys = @{}
        foreach ($name in @('good', 'other')) {
            $store = "$root\$name.keystore"
            Invoke-Checked $keytool @('-genkeypair', '-keystore', $store, '-alias', 'vlacky', '-keyalg', 'RSA', '-keysize', '3072', '-validity', '2', '-storepass:env', 'VLACKY_TEST_PASSWORD', '-keypass:env', 'VLACKY_TEST_PASSWORD', '-dname', 'CN=Vlacky test') -Step "Throwaway keystore $name"
            $certificate = "$root\$name.cer"
            Invoke-Checked $keytool @('-exportcert', '-keystore', $store, '-alias', 'vlacky', '-storepass:env', 'VLACKY_TEST_PASSWORD', '-file', $certificate) -Step "Throwaway certificate $name"
            $keys[$name] = @{
                Keystore = [Convert]::ToBase64String([IO.File]::ReadAllBytes($store))
                Fingerprint = (Get-FileHash -LiteralPath $certificate -Algorithm SHA256).Hash.ToLowerInvariant()
            }
        }
        Remove-Item Env:\VLACKY_TEST_PASSWORD
        function Get-Hash([string]$Path) { return (Get-FileHash -LiteralPath (Join-Path $BuildDirectory $Path)).Hash.ToLowerInvariant() }
        if (-not $ApkSha256) { $ApkSha256 = Get-Hash "android\Vlacky-$Version-unsigned.apk" }
        if (-not $MsiSha256) { $MsiSha256 = Get-Hash "windows\Vlacky-$Version-windows-x64.msi" }
        if (-not $ZipSha256) { $ZipSha256 = Get-Hash "windows\Vlacky-$Version-windows-x64.zip" }
        if (-not $LinuxSha256) { $LinuxSha256 = Get-Hash "linux\Vlacky-$Version-linux-x86_64.tar.gz" }
        function Set-Secrets {
            $env:ANDROID_KEYSTORE_BASE64 = $keys.good.Keystore
            $env:ANDROID_KEYSTORE_PASSWORD = $password
            $env:FEED_PRIVATE_KEY = [IO.File]::ReadAllText("$root\good.pem")
        }
        function Invoke-TestSign([string]$Output, [string]$Fingerprint = $keys.good.Fingerprint, [string]$Public = $publicKey, [string]$Apk = $ApkSha256, [string]$Msi = $MsiSha256, [string]$Zip = $ZipSha256, [string]$Linux = $LinuxSha256) {
            Set-Secrets
            & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version $Version -SourceCommit $commit -InputDirectory $BuildDirectory -OutputDirectory $Output -ApkSha256 $Apk -MsiSha256 $Msi -ZipSha256 $Zip -LinuxSha256 $Linux -Rehearsal -PublicKey $Public -CertificateSha256 $Fingerprint
        }
        $keyDirectories = { @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter 'vlacky-release-keys-*').Count }
        $before = & $keyDirectories

        $wrong = '0' * 64
        Assert-Rejected { Invoke-TestSign "$root\wrong-apk" -Apk $wrong } 'Otisk nesouhlasí*unsigned.apk' 'An APK differing from the build must not be signed.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-msi" -Msi $wrong } 'Otisk nesouhlasí*.msi' 'A differing MSI must stop the release.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-zip" -Zip $wrong } 'Otisk nesouhlasí*.zip' 'A differing ZIP must stop the release.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-linux" -Linux $wrong } 'Otisk nesouhlasí*.tar.gz' 'A differing Linux tar must stop the release.'
        $linuxBuilt = "$BuildDirectory\linux\Vlacky-$Version-linux-x86_64.tar.gz"
        $linuxHidden = "$linuxBuilt.hidden"
        Rename-Item -LiteralPath $linuxBuilt -NewName ([IO.Path]::GetFileName($linuxHidden))
        try { Assert-Rejected { Invoke-TestSign "$root\missing-linux" } "*Chybí soubor: Vlacky-$Version-linux-x86_64.tar.gz*" 'A missing Linux tar input must stop the Actions signing.' }
        finally { Rename-Item -LiteralPath $linuxHidden -NewName ([IO.Path]::GetFileName($linuxBuilt)) }
        Assert-Rejected { Invoke-TestSign "$root\no-hash" -Apk '' } 'Otisk nesouhlasí*' 'A missing job output must stop the release.'
        Assert-Release (-not (Test-Path -LiteralPath "$root\wrong-apk")) 'Nothing may be produced from refused inputs.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-certificate" -Fingerprint $keys.other.Fingerprint } 'Certifikát APK neodpovídá*' 'A different certificate must stop the release.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-feed-key" -Public "$root\other.public.pem" } '*openssl*' 'A manifest key not matching the game must stop the release.'
        # Without overrides the real certificate and key apply, so throwaway keys must fail.
        Set-Secrets
        Assert-Rejected { & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version $Version -SourceCommit $commit -InputDirectory $BuildDirectory -OutputDirectory "$root\real-identity" -ApkSha256 $ApkSha256 -MsiSha256 $MsiSha256 -ZipSha256 $ZipSha256 -LinuxSha256 $LinuxSha256 -Rehearsal } 'Certifikát APK neodpovídá*' 'The published certificate is the default.'
        Assert-Rejected { & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version $Version -SourceCommit $commit -InputDirectory $BuildDirectory -OutputDirectory "$root\no-secrets" -Rehearsal } 'Chybí secret ANDROID_KEYSTORE_BASE64*' 'Missing secrets must be named.'

        $signed = "$root\signed"
        Invoke-TestSign $signed
        Assert-Release (-not $env:ANDROID_KEYSTORE_BASE64 -and -not $env:ANDROID_KEYSTORE_PASSWORD -and -not $env:FEED_PRIVATE_KEY -and -not $env:VLACKY_KEY_PASSWORD) 'Signing must clear the secret variables.'
        Assert-Release ((& $keyDirectories) -eq $before) 'Temporary key files must be deleted, also after failures.'
        $names = @(Get-ChildItem -LiteralPath $signed | ForEach-Object Name | Sort-Object)
        $wanted = @(Get-SetNames $Version | Sort-Object)
        Assert-Release (($names -join ',') -eq ($wanted -join ',')) "Unexpected release files: $($names -join ', ')"
        $feed = [IO.File]::ReadAllText("$signed\latest.json") | ConvertFrom-Json
        Assert-Release ($feed.sha256 -eq (Get-FileHash -LiteralPath "$signed\Vlacky-$Version.apk").Hash.ToLowerInvariant() -and $feed.windows.sha256 -eq $MsiSha256 -and $feed.windows_zip.sha256 -eq $ZipSha256 -and $feed.linux_tar.sha256 -eq $LinuxSha256 -and $feed.source_commit -eq $commit -and $feed.notes_en -ceq "Release rehearsal $Version") 'The manifest must describe the signed APK, the built MSI and ZIP and Linux tar and the commit.'

        # The really signed set goes through both publishing steps.
        Reset-FakeGitHub
        Invoke-TestPublish -Directory $signed -Of $Version
        Assert-Release ($fakeGitHub.Patches.Count -eq 0) 'The signed set stays a draft.'
        & "$PSScriptRoot\release-ci.ps1" -Step PublishDraft -Version $Version -Rehearsal -PublicKey $publicKey
        Assert-Release ($fakeGitHub.Latest -ceq "v$Version") 'The draft of the signed set must pass the later verification.'
    }
} finally {
    $env:GH_TOKEN = $previousToken
    $env:GITHUB_STEP_SUMMARY = $previousSummary
    Remove-Item Function:\gh, Function:\New-FakeRelease -ErrorAction SilentlyContinue
    Remove-Variable fakeGitHub -Scope Global -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $root -Recurse -Force
}
Write-Output "Release tools: $checks checks passed."
$global:LASTEXITCODE = 0
