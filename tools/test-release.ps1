# Release checks without real keys and without touching GitHub: gh is replaced by a function.
# -BuildDirectory (android with the unsigned APK, windows with ZIP and MSI of -Version)
# also runs signing end to end with throwaway keys; it needs ANDROID_HOME, a JDK and openssl.
[CmdletBinding()]
param([string]$BuildDirectory, [string]$Version = '0.0.2')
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
$global:fakeGitHub = @{ Store = "$root\store"; Releases = @(); Calls = [Collections.Generic.List[string]]::new(); Corrupt = $false; Push = $true }
function global:gh {
    $state = $global:fakeGitHub
    $global:LASTEXITCODE = 0
    $state.Calls.Add($args[0] + ' ' + $args[1])
    if ($args[0] -eq 'api') {
        if ($args[1] -like '*/releases') { return ('[' + (ConvertTo-Json -InputObject @($state.Releases) -Compress) + ']') }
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
        }
        'edit' { }
        default { $global:LASTEXITCODE = 1 }
    }
}
function Reset-FakeGitHub {
    $global:fakeGitHub.Calls.Clear()
    $global:fakeGitHub.Corrupt = $false
    $global:fakeGitHub.Push = $true
    $global:fakeGitHub.Releases = @()
    Get-ChildItem -LiteralPath $global:fakeGitHub.Store | Remove-Item
}

try {
    $changelog = "## [Nevydáno]`n`n## [0.1.1] – 2026-11-08`n`nShrnutí.`n"
    Assert-Release ((Assert-ReleaseChangelog $changelog '0.1.1') -eq 'Shrnutí.') 'Finished changelog must yield the version notes.'
    Assert-Rejected { Assert-ReleaseChangelog $changelog '0.1.2' } '*musí obsahovat část*' 'A missing section must be refused.'
    Assert-Rejected { Assert-ReleaseChangelog ($changelog -replace 'Nevydáno\]', "Nevydáno]`n- Zbytek") '0.1.1' } '*z části Nevydáno*' 'Unreleased notes must be refused.'

    $global:fakeGitHub.Releases = @(@{tag_name='v0.2.0'; draft=$false}, @{tag_name='v0.3.0'; draft=$true})
    Assert-NewerThanReleases 'o/r' (Get-ReleaseCode '0.3.1')
    Assert-Release $true 'A higher version passes.'
    foreach ($old in @('0.3.0', '0.2.9')) { Assert-Rejected { Assert-NewerThanReleases 'o/r' (Get-ReleaseCode $old) } '*vyšší než všechna*' "Version $old must be refused (drafts count)." }

    $commit = 'a' * 40
    foreach ($bad in @('1.0', '1.2.3 ', '1.2.3;x', '256.0.0', "1.2.3`n")) {
        $rejected = $false
        try { & "$PSScriptRoot\release-ci.ps1" -Step Check -Version $bad } catch { $rejected = $true }
        Assert-Release $rejected "Invalid version accepted: $bad"
    }
    Assert-Rejected { & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version 0.1.0 -SourceCommit $commit -InputDirectory $root -PublicKey x } '*jen pro zkoušku*' 'A real run must not replace the public key.'

    if ($BuildDirectory) {
        $openssl = (Get-Command openssl -ErrorAction Stop).Source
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
            Invoke-Checked $openssl @('genpkey', '-algorithm', 'RSA', '-pkeyopt', 'rsa_keygen_bits:3072', '-out', "$root\$name.pem") -Step "Throwaway feed key $name"
            Invoke-Checked $openssl @('pkey', '-in', "$root\$name.pem", '-pubout', '-out', "$root\$name.public.pem") -Step "Throwaway public key $name"
            $keys[$name] = @{
                Keystore = [Convert]::ToBase64String([IO.File]::ReadAllBytes($store))
                Fingerprint = (Get-FileHash -LiteralPath $certificate -Algorithm SHA256).Hash.ToLowerInvariant()
                Feed = [IO.File]::ReadAllText("$root\$name.pem")
                Public = "$root\$name.public.pem"
            }
        }
        Remove-Item Env:\VLACKY_TEST_PASSWORD
        function Invoke-TestSign([string]$Output, [string]$Fingerprint, [string]$Public) {
            $env:ANDROID_KEYSTORE_BASE64 = $keys.good.Keystore
            $env:ANDROID_KEYSTORE_PASSWORD = $password
            $env:FEED_PRIVATE_KEY = $keys.good.Feed
            & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version $Version -SourceCommit $commit -InputDirectory $BuildDirectory -OutputDirectory $Output -Rehearsal -PublicKey $Public -CertificateSha256 $Fingerprint
        }
        $keyDirectories = { @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter 'vlacky-release-keys-*').Count }
        $before = & $keyDirectories

        Assert-Rejected { Invoke-TestSign "$root\wrong-certificate" $keys.other.Fingerprint $keys.good.Public } 'Certifikát APK neodpovídá*' 'A different certificate must stop the release.'
        Assert-Rejected { Invoke-TestSign "$root\wrong-feed-key" $keys.good.Fingerprint $keys.other.Public } '*openssl*' 'A manifest key not matching the game must stop the release.'
        # Without overrides the real certificate and key apply, so throwaway keys must fail.
        $env:ANDROID_KEYSTORE_BASE64 = $keys.good.Keystore
        $env:ANDROID_KEYSTORE_PASSWORD = $password
        $env:FEED_PRIVATE_KEY = $keys.good.Feed
        Assert-Rejected { & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version $Version -SourceCommit $commit -InputDirectory $BuildDirectory -OutputDirectory "$root\real-identity" -Rehearsal } 'Certifikát APK neodpovídá*' 'The published certificate is the default.'
        Assert-Rejected { & "$PSScriptRoot\release-ci.ps1" -Step Sign -Version $Version -SourceCommit $commit -InputDirectory $BuildDirectory -OutputDirectory "$root\no-secrets" -Rehearsal } 'Chybí secret ANDROID_KEYSTORE_BASE64*' 'Missing secrets must be named.'

        $signed = "$root\signed"
        Invoke-TestSign $signed $keys.good.Fingerprint $keys.good.Public
        Assert-Release (-not $env:ANDROID_KEYSTORE_BASE64 -and -not $env:ANDROID_KEYSTORE_PASSWORD -and -not $env:FEED_PRIVATE_KEY -and -not $env:VLACKY_KEY_PASSWORD) 'Signing must clear the secret variables.'
        Assert-Release ((& $keyDirectories) -eq $before) 'Temporary key files must be deleted, also after failures.'
        $names = @(Get-ChildItem -LiteralPath $signed | ForEach-Object Name | Sort-Object)
        $wanted = @("Vlacky-$Version.apk", "Vlacky-$Version-windows-x64.msi", "Vlacky-$Version-windows-x64.zip", 'latest.json', 'latest.json.sig', 'SHA256SUMS.txt', 'source-commit.txt') | Sort-Object
        Assert-Release (($names -join ',') -eq ($wanted -join ',')) "Unexpected release files: $($names -join ', ')"
        $feed = [IO.File]::ReadAllText("$signed\latest.json") | ConvertFrom-Json
        Assert-Release ($feed.sha256 -eq (Get-FileHash -LiteralPath "$signed\Vlacky-$Version.apk").Hash.ToLowerInvariant() -and $feed.size -eq (Get-Item -LiteralPath "$signed\Vlacky-$Version.apk").Length -and $feed.windows.sha256 -eq (Get-FileHash -LiteralPath "$signed\Vlacky-$Version-windows-x64.msi").Hash.ToLowerInvariant()) 'The manifest must describe the signed APK and the MSI.'

        function Invoke-TestPublish([switch]$Publish) {
            $env:GH_TOKEN = 'test-token'
            & "$PSScriptRoot\release-ci.ps1" -Step Publish -Version $Version -SourceCommit $commit -InputDirectory $signed -Rehearsal -PublicKey $keys.good.Public -Publish:$Publish
        }
        $previousToken = $env:GH_TOKEN
        # Pretend publishing must not appear in the summary of a real run.
        $previousSummary = $env:GITHUB_STEP_SUMMARY
        $env:GITHUB_STEP_SUMMARY = $null
        try {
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
            $fakeGitHub.Releases = @(@{tag_name="v$Version"; draft=$true})
            Assert-Rejected { Invoke-TestPublish -Publish } '*draft*' 'An existing draft of the version must stop publishing.'
            Assert-Release ($fakeGitHub.Calls -notcontains 'release create') 'Nothing may be created over an existing release.'
            Reset-FakeGitHub
            $fakeGitHub.Push = $false
            Assert-Rejected { Invoke-TestPublish } '*nemá zápis*' 'A read-only token must be refused.'
            Reset-FakeGitHub
            Add-Content -LiteralPath "$signed\latest.json" -Value ' '
            Assert-Rejected { Invoke-TestPublish } 'SHA256SUMS*' 'Changed files must be refused before upload.'
            Assert-Release ($fakeGitHub.Calls.Count -eq 0) 'Refused files must never reach GitHub.'
        } finally { $env:GH_TOKEN = $previousToken; $env:GITHUB_STEP_SUMMARY = $previousSummary }
    }
} finally {
    Remove-Item Function:\gh -ErrorAction SilentlyContinue
    Remove-Variable fakeGitHub -Scope Global -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $root -Recurse -Force
}
Write-Output "Release tools: $checks checks passed."
$global:LASTEXITCODE = 0
