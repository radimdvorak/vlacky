# Release checks without real keys and without touching GitHub: gh is replaced by a function.
# Needs openssl. -BuildDirectory (android\ with the unsigned APK, windows\ with ZIP and MSI of
# -Version) also runs signing end to end with throwaway keys; it needs ANDROID_HOME and a JDK.
# The hashes default to the files themselves; CI passes the ones reported by the build jobs.
[CmdletBinding()]
param([string]$BuildDirectory, [string]$Version = '0.0.2', [string]$ApkSha256, [string]$MsiSha256, [string]$ZipSha256)
. "$PSScriptRoot\android-common.ps1"
. "$PSScriptRoot\release-common.ps1"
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
$global:fakeGitHub = @{ Store = "$root\store"; Releases = @(); Calls = [Collections.Generic.List[string]]::new(); Edit = ''; Corrupt = $false; Push = $true; OnDownload = $null }
function global:gh {
    $state = $global:fakeGitHub
    $global:LASTEXITCODE = 0
    $state.Calls.Add($args[0] + ' ' + $args[1])
    if ($args[0] -eq 'api') {
        if ($args[1] -like '*/releases') { return ('[' + (ConvertTo-Json -InputObject @($state.Releases) -Depth 5 -Compress) + ']') }
        return (@{private=$false; permissions=@{push=$state.Push}} | ConvertTo-Json -Compress)
    }
    switch ($args[1]) {
        'create' { }
        'upload' { foreach ($file in $args[5..($args.Count - 1)]) { Copy-Item -LiteralPath $file -Destination $state.Store } }
        'download' {
            $directory = $args[[array]::IndexOf($args, '--dir') + 1]
            New-Item -ItemType Directory -Path $directory | Out-Null
            Copy-Item -Path "$($state.Store)\*" -Destination $directory
            if ($state.Corrupt) { Add-Content -LiteralPath "$directory\latest.json" -Value 'x' }
            if ($state.OnDownload) { & $state.OnDownload }
        }
        'edit' { $state.Edit = $args -join ' ' }
        default { $global:LASTEXITCODE = 1 }
    }
}
function Reset-FakeGitHub {
    $global:fakeGitHub.Calls.Clear()
    $global:fakeGitHub.Edit = ''
    $global:fakeGitHub.Corrupt = $false
    $global:fakeGitHub.Push = $true
    $global:fakeGitHub.OnDownload = $null
    $global:fakeGitHub.Releases = @()
    Get-ChildItem -LiteralPath $global:fakeGitHub.Store | Remove-Item
}
function New-FakeRelease([string]$Tag, [bool]$Draft, [string[]]$Assets = @(), [int]$Id = 1) {
    $number = 100
    return @{ id = $Id; tag_name = $Tag; draft = $Draft; assets = @($Assets | ForEach-Object { @{ id = ($number++); name = $_ } }) }
}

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
    function Get-SetNames([string]$Of) { return @("Vlacky-$Of.apk", 'latest.json', 'latest.json.sig', 'source-commit.txt', "Vlacky-$Of-windows-x64.zip", "Vlacky-$Of-windows-x64.msi", 'SHA256SUMS.txt') }
    function Update-Checksums([string]$Directory, [string]$Of) {
        Write-ReleaseChecksums "$Directory\SHA256SUMS.txt" @(Get-SetNames $Of | Where-Object { $_ -ne 'SHA256SUMS.txt' } | ForEach-Object { "$Directory\$_" })
    }
    function New-SignedSet([string]$Directory, [string]$Of) {
        New-Item -ItemType Directory -Path $Directory | Out-Null
        $apk = "$Directory\Vlacky-$Of.apk"
        $zip = "$Directory\Vlacky-$Of-windows-x64.zip"
        $msi = "$Directory\Vlacky-$Of-windows-x64.msi"
        foreach ($file in @($apk, $zip, $msi)) { [IO.File]::WriteAllText($file, "fixture $Of " + [IO.Path]::GetExtension($file)) }
        Write-UpdateFeed "$Directory\latest.json" $Of 'radimdvorak/vlacky-releases' $package $apk $msi $zip $commit 'Poznámky.'
        Write-FeedSignature "$Directory\latest.json" "$root\good.pem" $publicKey | Out-Null
        Write-Utf8 "$Directory\source-commit.txt" $commit
        Update-Checksums $Directory $Of
    }
    $set = "$root\set"
    New-SignedSet $set $release
    New-SignedSet "$root\other-version" '1.2.4'

    function Invoke-TestPublish([switch]$Publish, [string]$Directory = $set, [string]$Of = $release) {
        & "$PSScriptRoot\release-ci.ps1" -Step Publish -Version $Of -SourceCommit $commit -InputDirectory $Directory -Rehearsal -PublicKey $publicKey -Publish:$Publish
    }
    Reset-FakeGitHub
    Invoke-TestPublish
    Assert-Release ($fakeGitHub.Calls -contains 'release upload' -and $fakeGitHub.Calls -contains 'release download' -and $fakeGitHub.Calls -notcontains 'release edit') 'The default keeps a verified draft.'
    Assert-Release (@(Get-ChildItem -LiteralPath $fakeGitHub.Store).Count -eq 7) 'All seven files must be uploaded.'
    Reset-FakeGitHub
    Invoke-TestPublish -Publish
    Assert-Release ($fakeGitHub.Calls[-1] -eq 'release edit') '-Publish must publish after the download check.'
    Reset-FakeGitHub
    $fakeGitHub.Corrupt = $true
    Assert-Rejected { Invoke-TestPublish -Publish } '*zůstává jako draft*' 'A differing download must not be published.'
    Assert-Release ($fakeGitHub.Calls -notcontains 'release edit') 'A corrupted upload stays a draft.'
    Reset-FakeGitHub
    $fakeGitHub.OnDownload = { $global:fakeGitHub.Releases = @(@{ id = 9; tag_name = 'v9.0.0'; draft = $false; assets = @() }) }
    Assert-Rejected { Invoke-TestPublish -Publish } '*vyšší než všechna*' 'A higher version published during upload must stay latest.'
    Assert-Release ($fakeGitHub.Calls -notcontains 'release edit') 'The older build stays a draft.'
    Reset-FakeGitHub
    $fakeGitHub.Releases = @(New-FakeRelease "v$release" $true)
    Assert-Rejected { Invoke-TestPublish -Publish } '*publish-draft*' 'An existing draft of the version must stop publishing.'
    Assert-Release ($fakeGitHub.Calls -notcontains 'release create') 'Nothing may be created over an existing release.'
    Reset-FakeGitHub
    $fakeGitHub.Push = $false
    Assert-Rejected { Invoke-TestPublish } '*nemá zápis*' 'A read-only token must be refused.'

    # Finishing an existing draft: the store holds what GitHub would serve.
    function Set-Draft([string]$Source = $set) {
        Reset-FakeGitHub
        Copy-Item -Path "$Source\*" -Destination $fakeGitHub.Store
        $fakeGitHub.Releases = @((New-FakeRelease 'v1.2.2' $false), (New-FakeRelease "v$release" $true (Get-SetNames $release) 2))
    }
    function Invoke-TestDraft([string]$Key = $publicKey) {
        & "$PSScriptRoot\release-ci.ps1" -Step PublishDraft -Version $release -Rehearsal -PublicKey $Key
    }
    function Assert-DraftRefused([string]$Pattern, [string]$Message, [string]$Key = $publicKey) {
        Assert-Rejected { Invoke-TestDraft $Key } $Pattern $Message
        Assert-Release ($fakeGitHub.Calls -notcontains 'release edit') "Nothing may be published: $Message"
    }

    Set-Draft
    Invoke-TestDraft
    Assert-Release ($fakeGitHub.Edit -eq "release edit v$release --repo radimdvorak/vlacky-releases --draft=false --latest") "A verified draft must be published as latest: $($fakeGitHub.Edit)"
    Assert-Release ($fakeGitHub.Calls -notcontains 'release upload' -and $fakeGitHub.Calls -notcontains 'release create') 'Finishing a draft must not upload anything.'
    Set-Draft
    $fakeGitHub.Releases += New-FakeRelease 'v9.0.0' $true @() 3
    Invoke-TestDraft
    Assert-Release ($fakeGitHub.Edit -ne '') 'A higher unpublished draft does not block publishing.'

    foreach ($published in @('v1.2.4', 'v2.0.0')) {
        Set-Draft
        $fakeGitHub.Releases += New-FakeRelease $published $false @() 3
        Assert-DraftRefused '*vyšší než všechna*' "Publishing must not move latest back below $published."
        Assert-Release ($fakeGitHub.Calls -notcontains 'release download') 'The version is checked before downloading.'
    }
    Set-Draft
    $fakeGitHub.OnDownload = { $global:fakeGitHub.Releases += @{ id = 3; tag_name = 'v1.3.0'; draft = $false; assets = @() } }
    Assert-DraftRefused '*vyšší než všechna*' 'A higher version published during verification must stop publishing.'
    Set-Draft
    $fakeGitHub.OnDownload = { $global:fakeGitHub.Releases[1].assets[0].id = 999 }
    Assert-DraftRefused '*během ověřování změnil*' 'An asset replaced during verification must stop publishing.'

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
    Assert-DraftRefused '*právě těchto sedm souborů*' 'A draft with a missing file.'
    Set-Draft
    $fakeGitHub.Releases[1] = New-FakeRelease "v$release" $true (@(Get-SetNames $release) + 'extra.exe') 2
    Assert-DraftRefused '*právě těchto sedm souborů*' 'A draft with an extra file.'

    # Every file replaced consistently with SHA256SUMS.txt must still contradict the signature.
    foreach ($name in @("Vlacky-$release.apk", "Vlacky-$release-windows-x64.msi", "Vlacky-$release-windows-x64.zip")) {
        Set-Draft
        Add-Content -LiteralPath "$($fakeGitHub.Store)\$name" -Value 'changed'
        Update-Checksums $fakeGitHub.Store $release
        Assert-DraftRefused "Soubor neodpovídá podepsanému manifestu: $name" "Replaced $name."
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
        function Set-Secrets {
            $env:ANDROID_KEYSTORE_BASE64 = $keys.good.Keystore
            $env:ANDROID_KEYSTORE_PASSWORD = $password
            $env:FEED_PRIVATE_KEY = [IO.File]::ReadAllText("$root\good.pem")
        }
        function Invoke-TestSign([string]$Output, [string]$Fingerprint = $keys.good.Fingerprint, [string]$Public = $publicKey, [string]$Apk = $ApkSha256, [string]$Msi = $MsiSha256, [string]$Zip = $ZipSha256) {
            Set-Secrets
            & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version $Version -SourceCommit $commit -InputDirectory $BuildDirectory -OutputDirectory $Output -ApkSha256 $Apk -MsiSha256 $Msi -ZipSha256 $Zip -Rehearsal -PublicKey $Public -CertificateSha256 $Fingerprint
        }
        $keyDirectories = { @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter 'vlacky-release-keys-*').Count }
        $before = & $keyDirectories

        $wrong = '0' * 64
        Assert-Rejected { Invoke-TestSign "$root\wrong-apk" -Apk $wrong } 'Otisk nesouhlasí*unsigned.apk' 'An APK differing from the build must not be signed.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-msi" -Msi $wrong } 'Otisk nesouhlasí*.msi' 'A differing MSI must stop the release.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-zip" -Zip $wrong } 'Otisk nesouhlasí*.zip' 'A differing ZIP must stop the release.'
        Assert-Rejected { Invoke-TestSign "$root\no-hash" -Apk '' } 'Otisk nesouhlasí*' 'A missing job output must stop the release.'
        Assert-Release (-not (Test-Path -LiteralPath "$root\wrong-apk")) 'Nothing may be produced from refused inputs.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-certificate" -Fingerprint $keys.other.Fingerprint } 'Certifikát APK neodpovídá*' 'A different certificate must stop the release.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-feed-key" -Public "$root\other.public.pem" } '*openssl*' 'A manifest key not matching the game must stop the release.'
        # Without overrides the real certificate and key apply, so throwaway keys must fail.
        Set-Secrets
        Assert-Rejected { & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version $Version -SourceCommit $commit -InputDirectory $BuildDirectory -OutputDirectory "$root\real-identity" -ApkSha256 $ApkSha256 -MsiSha256 $MsiSha256 -ZipSha256 $ZipSha256 -Rehearsal } 'Certifikát APK neodpovídá*' 'The published certificate is the default.'
        Assert-Rejected { & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version $Version -SourceCommit $commit -InputDirectory $BuildDirectory -OutputDirectory "$root\no-secrets" -Rehearsal } 'Chybí secret ANDROID_KEYSTORE_BASE64*' 'Missing secrets must be named.'

        $signed = "$root\signed"
        Invoke-TestSign $signed
        Assert-Release (-not $env:ANDROID_KEYSTORE_BASE64 -and -not $env:ANDROID_KEYSTORE_PASSWORD -and -not $env:FEED_PRIVATE_KEY -and -not $env:VLACKY_KEY_PASSWORD) 'Signing must clear the secret variables.'
        Assert-Release ((& $keyDirectories) -eq $before) 'Temporary key files must be deleted, also after failures.'
        $names = @(Get-ChildItem -LiteralPath $signed | ForEach-Object Name | Sort-Object)
        $wanted = @(Get-SetNames $Version | Sort-Object)
        Assert-Release (($names -join ',') -eq ($wanted -join ',')) "Unexpected release files: $($names -join ', ')"
        $feed = [IO.File]::ReadAllText("$signed\latest.json") | ConvertFrom-Json
        Assert-Release ($feed.sha256 -eq (Get-FileHash -LiteralPath "$signed\Vlacky-$Version.apk").Hash.ToLowerInvariant() -and $feed.windows.sha256 -eq $MsiSha256 -and $feed.windows_zip.sha256 -eq $ZipSha256 -and $feed.source_commit -eq $commit) 'The manifest must describe the signed APK, the built MSI and ZIP and the commit.'

        # The really signed set goes through both publishing steps.
        Reset-FakeGitHub
        Invoke-TestPublish -Directory $signed -Of $Version
        Assert-Release ($fakeGitHub.Calls -notcontains 'release edit') 'The signed set stays a draft.'
        $fakeGitHub.Releases = @(New-FakeRelease "v$Version" $true (Get-SetNames $Version) 2)
        & "$PSScriptRoot\release-ci.ps1" -Step PublishDraft -Version $Version -Rehearsal -PublicKey $publicKey
        Assert-Release ($fakeGitHub.Edit -like "release edit v$Version *--draft=false --latest") 'The draft of the signed set must pass the later verification.'
    }
} finally {
    $env:GH_TOKEN = $previousToken
    $env:GITHUB_STEP_SUMMARY = $previousSummary
    Remove-Item Function:\gh -ErrorAction SilentlyContinue
    Remove-Variable fakeGitHub -Scope Global -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $root -Recurse -Force
}
Write-Output "Release tools: $checks checks passed."
$global:LASTEXITCODE = 0
