[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Version,
    [string]$Repository = 'radimdvorak/vlacky-releases',
    [string]$SourceRepository = 'radimdvorak/vlacky',
    # Diagnostic only, read-only: evaluate a published release WITHOUT claiming draft verification.
    [switch]$AllowPublished,
    [string]$ExpectedCertificateSha256 = '',
    [string]$CertificateFingerprintFile = '',
    [string]$ExpectedPackage = 'cz.vlacky.hra',
    [string]$ProjectRoot = '',
    [string]$ReleaseCiPath = '',
    [string]$ApkSigner = '',
    [string]$Aapt = '',
    [string]$OpenSsl = 'openssl'
)
# Verifies a GitHub release DRAFT using only read-only operations (gh api GET, gh release download).
# Never creates, edits, uploads, deletes or publishes a release and never creates tags or downloads secrets.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\release-verify-common.ps1"

if (-not $ProjectRoot) { $ProjectRoot = Split-Path -Parent $PSScriptRoot }
$ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot -ErrorAction Stop).Path
if (-not $ReleaseCiPath) { $ReleaseCiPath = Join-Path $ProjectRoot 'tools\release-ci.ps1' }

$script:VerifyChecks = [ordered]@{}
$script:VerifySkipReason = 'verification stopped before this check'
$script:VerifyDownloadDir = ''
$script:VerifyCheckOrder = @(
    'github-api', 'release-selection', 'release-draft', 'expected-assets', 'release-identity',
    'download', 'checksums', 'latest-manifest', 'manifest-signature',
    'apk-signature', 'apk-certificate', 'apk-badging',
    'source-commit', 'source-main', 'release-target', 'project-files', 'release-notes', 'ci-results'
)

function Set-VerifyCheck {
    param([string]$Name, [string]$Status, [string]$Detail)
    $script:VerifyChecks[$Name] = New-ReleaseVerifyCheck $Name $Status $Detail
}

function Stop-VerifyWithReason {
    param([string]$Reason)
    $script:VerifySkipReason = $Reason
}

function Get-VerifyBrief {
    param([string]$Text, [int]$Max = 260)
    $flat = (($Text -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -First 3) -join ' / '
    if ($flat.Length -gt $Max) { $flat = $flat.Substring(0, $Max) + '...' }
    return $flat
}

function ConvertTo-VerifyArgument {
    param([string]$Value)
    if ($null -eq $Value -or $Value -eq '') { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }
    $escaped = $Value -replace '(\\*)"', '$1$1\"'
    $escaped = $escaped -replace '(\\+)$', '$1$1'
    return '"' + $escaped + '"'
}

function Invoke-VerifyCommand {
    param([string]$FilePath, [string[]]$Arguments)
    $previous = $ErrorActionPreference
    $lines = @()
    $code = -1
    try {
        $ErrorActionPreference = 'Continue'
        $resolved = Get-Command $FilePath -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $resolved -and $resolved.CommandType -in @('Function', 'Alias', 'Cmdlet')) {
            # Test stubs and PowerShell commands already produce .NET strings.
            $lines = @(& $FilePath @Arguments 2>&1 | ForEach-Object { "$_" })
            $code = $LASTEXITCODE
        } else {
            $exe = ''
            if (Test-Path -LiteralPath $FilePath -PathType Leaf) { $exe = (Resolve-Path -LiteralPath $FilePath).Path }
            elseif ($null -ne $resolved -and $resolved.Source) { $exe = $resolved.Source }
            if (-not $exe) { throw "command not found: $FilePath" }
            $argumentLine = (@($Arguments) | ForEach-Object { ConvertTo-VerifyArgument ([string]$_) }) -join ' '
            $psi = New-Object System.Diagnostics.ProcessStartInfo
            if ($exe -match '\.(cmd|bat)$') {
                $psi.FileName = $env:ComSpec
                $psi.Arguments = '/d /s /c "' + (ConvertTo-VerifyArgument $exe) + $(if ($argumentLine) { ' ' + $argumentLine } else { '' }) + '"'
            } else {
                $psi.FileName = $exe
                $psi.Arguments = $argumentLine
            }
            $psi.UseShellExecute = $false
            $psi.RedirectStandardOutput = $true
            $psi.RedirectStandardError = $true
            $psi.CreateNoWindow = $true
            $process = [System.Diagnostics.Process]::Start($psi)
            $outStream = New-Object System.IO.MemoryStream
            $errStream = New-Object System.IO.MemoryStream
            try {
                $outTask = $process.StandardOutput.BaseStream.CopyToAsync($outStream)
                $errTask = $process.StandardError.BaseStream.CopyToAsync($errStream)
                $process.WaitForExit()
                $outTask.Wait()
                $errTask.Wait()
                $code = $process.ExitCode
                $outText = [Text.Encoding]::UTF8.GetString($outStream.ToArray())
                $errText = [Text.Encoding]::UTF8.GetString($errStream.ToArray())
                $combined = (@($outText.TrimEnd("`r", "`n"), $errText.TrimEnd("`r", "`n")) | Where-Object { $_ -ne '' }) -join "`n"
                $lines = @($combined -split "`r?`n" | Where-Object { $_ -ne '' })
            } finally {
                $outStream.Dispose()
                $errStream.Dispose()
                $process.Dispose()
            }
        }
    } catch {
        $lines = @($_.Exception.Message)
        $code = -1
    } finally {
        $ErrorActionPreference = $previous
    }
    return [pscustomobject]@{ Ok = ($code -eq 0); Code = $code; Output = $lines; Text = ($lines -join "`n") }
}

function Invoke-GhRead {
    param([string[]]$Arguments)
    return Invoke-VerifyCommand -FilePath 'gh' -Arguments $Arguments
}

function Test-GhNotFound {
    param($Result)
    if ($null -eq $Result) { return $false }
    return ([string]$Result.Text -match 'HTTP 404|\bNot Found\b')
}

function ConvertFrom-ReleasePages {
    param($Parsed)
    $flat = [Collections.Generic.List[object]]::new()
    foreach ($entry in @($Parsed)) {
        if ($null -eq $entry) { continue }
        if ($entry -is [System.Array]) {
            foreach ($inner in $entry) { if ($null -ne $inner) { $flat.Add($inner) } }
        } elseif ($null -ne $entry.PSObject.Properties['tag_name']) {
            $flat.Add($entry)
        } else {
            foreach ($inner in @($entry)) {
                if ($null -ne $inner -and $null -ne $inner.PSObject.Properties['tag_name']) { $flat.Add($inner) }
            }
        }
    }
    return @($flat.ToArray())
}

function Get-FirstJsonProperty {
    param($Object, [string[]]$Names)
    foreach ($name in $Names) {
        $value = Get-ReleaseVerifyProp $Object $name
        if ($null -ne $value) { return $value }
    }
    return $null
}

function Resolve-VerifyCommand {
    param([string]$Command)
    if (-not $Command) { return '' }
    if (Test-Path -LiteralPath $Command -PathType Leaf) { return (Resolve-Path -LiteralPath $Command).Path }
    $found = Get-Command $Command -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { return $found.Source }
    return ''
}

function Find-SdkTool {
    param([string]$Explicit, [string[]]$Names)
    if ($Explicit) {
        if (Test-Path -LiteralPath $Explicit -PathType Leaf) { return (Resolve-Path -LiteralPath $Explicit).Path }
        return ''
    }
    $sdks = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android\Sdk')) | Where-Object { $_ } | Select-Object -Unique
    foreach ($sdk in $sdks) {
        $buildTools = Join-Path $sdk 'build-tools'
        if (-not (Test-Path -LiteralPath $buildTools -PathType Container)) { continue }
        $versions = @(Get-ChildItem -LiteralPath $buildTools -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } | Sort-Object { [version]$_.Name } -Descending)
        foreach ($directory in $versions) {
            foreach ($name in $Names) {
                $candidate = Join-Path $directory.FullName $name
                if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
            }
        }
    }
    return ''
}

# Reads strictly from the source commit; $null when it cannot be read there. The working copy is
# never used instead, it may differ from what was released.
function Read-ProjectFile {
    param([string]$RelativePath, [string]$SourceCommit)
    if ($SourceCommit -cnotmatch '^[0-9a-f]{40}$') { return $null }
    $git = Resolve-VerifyCommand 'git'
    if (-not $git) { return $null }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $git
    $psi.Arguments = "--no-replace-objects -C `"$ProjectRoot`" show `"${SourceCommit}:$($RelativePath.Replace('\', '/'))`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $process = $null
    try {
        $process = [System.Diagnostics.Process]::Start($psi)
        $memory = New-Object System.IO.MemoryStream
        try {
            $process.StandardOutput.BaseStream.CopyTo($memory)
            $null = $process.StandardError.ReadToEnd()
            $process.WaitForExit()
            if ($process.ExitCode -ne 0) { return $null }
            return [Text.Encoding]::UTF8.GetString($memory.ToArray()).TrimStart([char]0xFEFF)
        } finally { $memory.Dispose() }
    } catch { return $null }
    finally { if ($null -ne $process) { $process.Dispose() } }
}

function Remove-VerifyDownload {
    param([string]$Path)
    if (-not $Path) { return }
    $full = [IO.Path]::GetFullPath($Path)
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not $full.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase)) { return }
    if ([IO.Path]::GetFileName($full) -notmatch '^vlacky-release-verify-[a-f0-9]{32}$') { return }
    if (Test-Path -LiteralPath $full) { Remove-Item -LiteralPath $full -Recurse -Force -ErrorAction SilentlyContinue }
}

function Invoke-ReleaseVerification {
    if ($null -eq (Get-ReleaseVerifyVersionCode $Version)) {
        Set-VerifyCheck 'release-identity' 'FAIL' "invalid version '$Version' (expected x.y.z)"
        Stop-VerifyWithReason "invalid version '$Version'"
        return
    }

    $releasesResult = Invoke-GhRead @('api', "repos/$Repository/releases", '--paginate', '--slurp')
    if (-not $releasesResult.Ok) {
        Set-VerifyCheck 'github-api' 'UNVERIFIED' ("GitHub API read failed (unauthenticated/offline?): " + (Get-VerifyBrief $releasesResult.Text))
        Stop-VerifyWithReason 'GitHub API unavailable (unauthenticated/offline)'
        return
    }
    Set-VerifyCheck 'github-api' 'PASS' 'read-only GitHub API access succeeded'
    try { $parsedPages = $releasesResult.Text | ConvertFrom-Json } catch {
        Set-VerifyCheck 'github-api' 'UNVERIFIED' ("GitHub API returned invalid JSON: " + $_.Exception.Message)
        Stop-VerifyWithReason 'GitHub API returned invalid JSON'
        return
    }
    $releases = @(ConvertFrom-ReleasePages $parsedPages)
    $matched = @($releases | Where-Object { [string](Get-ReleaseVerifyProp $_ 'tag_name') -ceq "v$Version" })
    if ($matched.Count -eq 0) {
        Set-VerifyCheck 'release-selection' 'FAIL' "no release with tag v$Version in $Repository"
        Stop-VerifyWithReason 'release not found'
        return
    }
    if ($matched.Count -gt 1) {
        Set-VerifyCheck 'release-selection' 'FAIL' "$($matched.Count) releases share tag v$Version in $Repository"
        Stop-VerifyWithReason 'ambiguous release tag'
        return
    }
    $release = $matched[0]
    $releaseId = Get-ReleaseVerifyProp $release 'id'
    Set-VerifyCheck 'release-selection' 'PASS' "one release found for v$Version (id $releaseId)"
    $isDraft = [bool](Get-ReleaseVerifyProp $release 'draft')
    $script:VerifyChecks['release-draft'] = Test-ReleaseVerifyDraft $release ([bool]$AllowPublished)
    if (-not $isDraft -and -not $AllowPublished) {
        Stop-VerifyWithReason 'release is published; draft verification refused'
        return
    }

    $assetObjects = @(Get-ReleaseVerifyProp $release 'assets')
    $actualAssets = @($assetObjects | ForEach-Object { [string](Get-ReleaseVerifyProp $_ 'name') })
    $expectedAssets = @(Get-ReleaseVerifyExpectedAssets $Version)
    $linuxAssetName = Get-ReleaseVerifyLinuxAssetName $Version
    # The expected-assets check runs after the download: the signed manifest decides whether the
    # complete set has seven files (no linux_tar) or eight (with linux_tar).
    $script:VerifyChecks['release-identity'] = Test-ReleaseVerifyIdentity $Version ([string](Get-ReleaseVerifyProp $release 'tag_name')) ([string](Get-ReleaseVerifyProp $release 'name'))

    $downloadDir = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-release-verify-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $downloadDir | Out-Null
    $script:VerifyDownloadDir = $downloadDir
    $downloadResult = Invoke-GhRead @('release', 'download', "v$Version", '--repo', $Repository, '--dir', $downloadDir)
    $downloadOk = $downloadResult.Ok
    if (-not $downloadOk) {
        Set-VerifyCheck 'download' 'UNVERIFIED' ("read-only gh release download failed: " + (Get-VerifyBrief $downloadResult.Text))
    } else {
        Set-VerifyCheck 'download' 'PASS' 'assets downloaded into a new empty %TEMP%\vlacky-release-verify-* directory'
    }

    $fileInfo = @{}
    $fileTexts = @{}
    if ($downloadOk) {
        foreach ($name in (@($expectedAssets) + $linuxAssetName | Select-Object -Unique)) {
            $path = Join-Path $downloadDir $name
            if (Test-Path -LiteralPath $path -PathType Leaf) {
                $item = Get-Item -LiteralPath $path
                $fileInfo[$name] = [pscustomobject]@{
                    Path = $path
                    Size = [string]$item.Length
                    Sha256 = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
                }
                if ($name -in @('latest.json', 'latest.json.sig', 'source-commit.txt', 'SHA256SUMS.txt')) {
                    $fileTexts[$name] = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
                }
            }
        }
    }

    $latestObj = $null
    $latestNotes = ''
    $latestNotesEn = ''
    $hasNotesEn = $false
    $latestSourceCommit = ''
    $effectiveAssets = $expectedAssets
    if ($downloadOk -and $fileTexts.ContainsKey('latest.json')) {
        try { $latestObj = $fileTexts['latest.json'] | ConvertFrom-Json } catch { }
        if ($null -ne $latestObj) {
            $latestNotes = [string](Get-ReleaseVerifyProp $latestObj 'notes')
            $hasNotesEn = $null -ne $latestObj.PSObject.Properties['notes_en']
            $latestNotesEn = [string](Get-ReleaseVerifyProp $latestObj 'notes_en')
            $latestSourceCommit = [string](Get-ReleaseVerifyProp $latestObj 'source_commit')
            $effectiveAssets = @(Get-ReleaseVerifyExpectedAssetsForManifest $Version (Test-ReleaseVerifyLinuxTarPresent $latestObj))
        }
    }
    $script:VerifyChecks['expected-assets'] = Test-ReleaseVerifyAssets $effectiveAssets $actualAssets

    if ($downloadOk) {
        $checksumFiles = @($effectiveAssets | Where-Object { $_ -cne 'SHA256SUMS.txt' })
        if ($fileTexts.ContainsKey('SHA256SUMS.txt')) {
            $script:VerifyChecks['checksums'] = Test-ReleaseVerifyChecksums $fileTexts['SHA256SUMS.txt'] $checksumFiles $fileInfo
        } else {
            $script:VerifyChecks['checksums'] = New-ReleaseVerifyCheck 'checksums' 'UNVERIFIED' 'no SHA256SUMS.txt in the release; checksums could not be compared'
        }
    } else {
        $script:VerifyChecks['checksums'] = New-ReleaseVerifyCheck 'checksums' 'UNVERIFIED' 'download failed; checksums not evaluated'
    }

    $bodyText = [string](Get-ReleaseVerifyProp $release 'body')
    $footerMatch = [regex]::Match(($bodyText -replace "`r`n", "`n"), '(?s)\n\nSource commit: ([0-9a-f]{40})\s*$')
    $bodyCommit = if ($footerMatch.Success) { $footerMatch.Groups[1].Value } else { '' }
    $sourceCommitText = if ($fileTexts.ContainsKey('source-commit.txt')) { $fileTexts['source-commit.txt'] } else { '' }
    $candidateCommit = if ($sourceCommitText.Trim() -match '^[0-9a-f]{40}$') { $sourceCommitText.Trim() } elseif ($bodyCommit) { $bodyCommit } else { '' }

    $changelogText = Read-ProjectFile 'CHANGELOG.md' $candidateCommit
    $changelogEnText = Read-ProjectFile 'CHANGELOG.en.md' $candidateCommit
    # Only a published release whose source commit has no CHANGELOG.en.md may lack the English notes.
    $legacyNotes = [bool]$AllowPublished -and -not $isDraft -and $null -eq $changelogEnText -and -not $hasNotesEn
    $hasWindows = @($actualAssets | Where-Object { $_ -like '*-windows-x64.msi' -or $_ -like '*-windows-x64.zip' }).Count -gt 0
    if ($null -eq $changelogText) {
        $script:VerifyChecks['release-notes'] = New-ReleaseVerifyCheck 'release-notes' 'UNVERIFIED' "CHANGELOG.md not readable at source commit '$candidateCommit' (git show; no working-copy fallback)"
    } else {
        $notesResult = Test-ReleaseVerifyNotes -Changelog $changelogText -ChangelogEn $changelogEnText -Version $Version -Body $bodyText -LatestNotes $latestNotes -LatestNotesEn $latestNotesEn -Legacy:$legacyNotes -HasWindows $hasWindows -HasLinuxTar (Test-ReleaseVerifyLinuxTarPresent $latestObj)
        $script:VerifyChecks['release-notes'] = $notesResult.Check
    }
    if (-not $downloadOk) {
        $script:VerifyChecks['source-commit'] = New-ReleaseVerifyCheck 'source-commit' 'UNVERIFIED' 'download failed; source-commit.txt and latest.json unavailable'
    } else {
        $sourceResult = Test-ReleaseVerifySourceCommit -SourceCommitText $sourceCommitText -BodyCommit $bodyCommit -LatestCommit $latestSourceCommit
        $script:VerifyChecks['source-commit'] = $sourceResult.Check
        $candidateCommit = if ($sourceResult.Commit -match '^[0-9a-f]{40}$') { $sourceResult.Commit } else { '' }
    }
    $effectiveSourceCommit = if ($script:VerifyChecks.Contains('source-commit') -and $script:VerifyChecks['source-commit'].Status -eq 'PASS') { $candidateCommit } else { '' }
    if (-not $effectiveSourceCommit -and $candidateCommit -match '^[0-9a-f]{40}$' -and $script:VerifyChecks.Contains('source-commit') -and $script:VerifyChecks['source-commit'].Status -ne 'PASS') {
        # Keep using source-commit.txt only as a lookup hint for project files; source-commit check stays failed.
        $effectiveSourceCommit = $candidateCommit
    }

    $projectReleaseJson = Read-ProjectFile 'updates\release.json' $effectiveSourceCommit
    $projectGodot = Read-ProjectFile 'project.godot' $effectiveSourceCommit
    $projectPresets = Read-ProjectFile 'export_presets.cfg' $effectiveSourceCommit
    if ($null -eq $projectReleaseJson -or $null -eq $projectGodot -or $null -eq $projectPresets) {
        $script:VerifyChecks['project-files'] = New-ReleaseVerifyCheck 'project-files' 'UNVERIFIED' "project metadata not readable at source commit '$effectiveSourceCommit' (git show; no working-copy fallback)"
    } else {
        $script:VerifyChecks['project-files'] = Test-ReleaseVerifyProjectFiles -ReleaseJsonText $projectReleaseJson -ProjectGodotText $projectGodot -ExportPresetsText $projectPresets -Version $Version -Repository $Repository -ExpectedPackage $ExpectedPackage
    }

    if ($downloadOk -and $fileTexts.ContainsKey('latest.json')) {
        $manifestSource = if ($effectiveSourceCommit) { $effectiveSourceCommit } else { '' }
        $notesForManifest = ''
        if ($null -ne $changelogText) {
            $section = Get-ReleaseVerifyChangelogNotes $changelogText $Version
            if ($null -ne $section) { $notesForManifest = $section }
        }
        $notesEnForManifest = ''
        if ($null -ne $changelogEnText) { $notesEnForManifest = [string](Get-ReleaseVerifyChangelogNotes $changelogEnText $Version) }
        $script:VerifyChecks['latest-manifest'] = Test-ReleaseVerifyLatestManifest -LatestJsonText $fileTexts['latest.json'] -Version $Version -Repository $Repository -Package $ExpectedPackage -SourceCommit $manifestSource -Notes $notesForManifest -NotesEn $notesEnForManifest -FileInfo $fileInfo
        if ($null -eq $changelogText -and $script:VerifyChecks['latest-manifest'].Status -eq 'PASS') {
            $script:VerifyChecks['latest-manifest'] = New-ReleaseVerifyCheck 'latest-manifest' 'UNVERIFIED' 'notes not compared: CHANGELOG.md not readable at the source commit'
        }
    } elseif ($downloadOk) {
        $script:VerifyChecks['latest-manifest'] = New-ReleaseVerifyCheck 'latest-manifest' 'FAIL' 'latest.json is missing'
    } else {
        $script:VerifyChecks['latest-manifest'] = New-ReleaseVerifyCheck 'latest-manifest' 'UNVERIFIED' 'download failed; latest.json not evaluated'
    }

    if ($downloadOk -and $fileTexts.ContainsKey('latest.json') -and $fileTexts.ContainsKey('latest.json.sig')) {
        $signatureInfo = Get-ReleaseVerifySignatureBytes $fileTexts['latest.json.sig']
        if (-not $signatureInfo.Ok) {
            $script:VerifyChecks['manifest-signature'] = New-ReleaseVerifyCheck 'manifest-signature' 'FAIL' $signatureInfo.Reason
        } else {
            $publicKeyText = Read-ProjectFile 'updates\release_public.pem' $effectiveSourceCommit
            $opensslPath = Resolve-VerifyCommand $OpenSsl
            if (-not $opensslPath) {
                $script:VerifyChecks['manifest-signature'] = New-ReleaseVerifyCheck 'manifest-signature' 'UNVERIFIED' "openssl unavailable: '$OpenSsl'"
            } elseif ([string]::IsNullOrWhiteSpace($publicKeyText)) {
                $script:VerifyChecks['manifest-signature'] = New-ReleaseVerifyCheck 'manifest-signature' 'UNVERIFIED' "updates/release_public.pem not readable at source commit '$effectiveSourceCommit'"
            } else {
                $keyPath = Join-Path $downloadDir '.release_public.pem'
                $sigPath = Join-Path $downloadDir '.latest.json.sig.bin'
                [IO.File]::WriteAllText($keyPath, $publicKeyText, [Text.UTF8Encoding]::new($false))
                [IO.File]::WriteAllBytes($sigPath, $signatureInfo.Bytes)
                $verifyResult = Invoke-VerifyCommand $opensslPath @('dgst', '-sha256', '-verify', $keyPath, '-signature', $sigPath, (Join-Path $downloadDir 'latest.json'))
                if ($verifyResult.Code -eq 0) {
                    $script:VerifyChecks['manifest-signature'] = New-ReleaseVerifyCheck 'manifest-signature' 'PASS' 'latest.json signature verifies against updates/release_public.pem (decoded 384-byte RSA-3072 signature)'
                } else {
                    $script:VerifyChecks['manifest-signature'] = New-ReleaseVerifyCheck 'manifest-signature' 'FAIL' ("latest.json signature verification failed: " + (Get-VerifyBrief $verifyResult.Text))
                }
            }
        }
    } elseif ($downloadOk) {
        $script:VerifyChecks['manifest-signature'] = New-ReleaseVerifyCheck 'manifest-signature' 'FAIL' 'latest.json or latest.json.sig missing'
    } else {
        $script:VerifyChecks['manifest-signature'] = New-ReleaseVerifyCheck 'manifest-signature' 'UNVERIFIED' 'download failed; manifest signature not evaluated'
    }

    $apkPath = Join-Path $downloadDir "Vlacky-$Version.apk"
    if ($downloadOk -and (Test-Path -LiteralPath $apkPath -PathType Leaf)) {
        $apksignerPath = Find-SdkTool $ApkSigner @('apksigner.bat', 'apksigner')
        $fingerprint = Resolve-ReleaseVerifyFingerprint -Explicit $ExpectedCertificateSha256 -FilePath $CertificateFingerprintFile -ReleaseCiPath $ReleaseCiPath
        $expectedSource = if ($fingerprint.Fingerprint) { $fingerprint.Source } else { $fingerprint.Reason }
        if (-not $apksignerPath) {
            $cause = if ($ApkSigner) { "apksigner unavailable: '$ApkSigner' not found" } else { 'apksigner unavailable (Android SDK build-tools not found)' }
            $script:VerifyChecks['apk-signature'] = New-ReleaseVerifyCheck 'apk-signature' 'UNVERIFIED' $cause
            $script:VerifyChecks['apk-certificate'] = New-ReleaseVerifyCheck 'apk-certificate' 'UNVERIFIED' "unverified: no expected fingerprint or apksigner unavailable ($cause)"
        } else {
            $signatureResult = Invoke-VerifyCommand $apksignerPath @('verify', '--verbose', '--print-certs', $apkPath)
            $signatureCheck = Test-ReleaseVerifyApkSignature -ExitCode $signatureResult.Code -Output $signatureResult.Text
            $script:VerifyChecks['apk-signature'] = $signatureCheck.Check
            $script:VerifyChecks['apk-certificate'] = Test-ReleaseVerifyApkCertificate -Digest $signatureCheck.Digest -ExpectedFingerprint $fingerprint.Fingerprint -ExpectedSource $expectedSource
        }
        $aaptPath = Find-SdkTool $Aapt @('aapt2.exe', 'aapt2', 'aapt.exe', 'aapt')
        if (-not $aaptPath) {
            $cause = if ($Aapt) { "aapt/aapt2 unavailable: '$Aapt' not found" } else { 'aapt/aapt2 unavailable (Android SDK build-tools not found)' }
            $script:VerifyChecks['apk-badging'] = New-ReleaseVerifyCheck 'apk-badging' 'UNVERIFIED' $cause
        } else {
            $badgingResult = Invoke-VerifyCommand $aaptPath @('dump', 'badging', $apkPath)
            $script:VerifyChecks['apk-badging'] = Test-ReleaseVerifyBadging -ExitCode $badgingResult.Code -Output $badgingResult.Text -Version $Version -Package $ExpectedPackage
        }
    } elseif ($downloadOk) {
        $script:VerifyChecks['apk-signature'] = New-ReleaseVerifyCheck 'apk-signature' 'UNVERIFIED' 'APK asset was not downloaded'
        $script:VerifyChecks['apk-certificate'] = New-ReleaseVerifyCheck 'apk-certificate' 'UNVERIFIED' 'APK asset was not downloaded'
        $script:VerifyChecks['apk-badging'] = New-ReleaseVerifyCheck 'apk-badging' 'UNVERIFIED' 'APK asset was not downloaded'
    } else {
        $script:VerifyChecks['apk-signature'] = New-ReleaseVerifyCheck 'apk-signature' 'UNVERIFIED' 'download failed; APK signature not evaluated'
        $script:VerifyChecks['apk-certificate'] = New-ReleaseVerifyCheck 'apk-certificate' 'UNVERIFIED' 'download failed; APK certificate not evaluated'
        $script:VerifyChecks['apk-badging'] = New-ReleaseVerifyCheck 'apk-badging' 'UNVERIFIED' 'download failed; APK badging not evaluated'
    }

    $sourceForApi = if ($effectiveSourceCommit) { $effectiveSourceCommit } else { '' }
    if ($sourceForApi) {
        $branchResult = Invoke-GhRead @('api', "repos/$SourceRepository/branches/main")
        if (-not $branchResult.Ok) {
            $script:VerifyChecks['source-main'] = New-ReleaseVerifyCheck 'source-main' 'UNVERIFIED' ("cannot read source repository main branch: " + (Get-VerifyBrief $branchResult.Text))
        } else {
            $branchObj = $null
            try { $branchObj = $branchResult.Text | ConvertFrom-Json } catch { }
            $mainSha = [string](Get-ReleaseVerifyProp (Get-ReleaseVerifyProp $branchObj 'commit') 'sha')
            if ($mainSha -cnotmatch '^[0-9a-f]{40}$') {
                $script:VerifyChecks['source-main'] = New-ReleaseVerifyCheck 'source-main' 'UNVERIFIED' 'source repository main branch SHA unavailable'
            } else {
                $compareResult = Invoke-GhRead @('api', "repos/$SourceRepository/compare/$sourceForApi...$mainSha")
                if (-not $compareResult.Ok) {
                    if (Test-GhNotFound $compareResult) {
                        $script:VerifyChecks['source-main'] = New-ReleaseVerifyCheck 'source-main' 'FAIL' "source commit $sourceForApi is not present on origin/main ($mainSha)"
                    } else {
                        $script:VerifyChecks['source-main'] = New-ReleaseVerifyCheck 'source-main' 'UNVERIFIED' ("GitHub compare API failed: " + (Get-VerifyBrief $compareResult.Text))
                    }
                } else {
                    $compareObj = $null
                    try { $compareObj = $compareResult.Text | ConvertFrom-Json } catch { }
                    $script:VerifyChecks['source-main'] = Test-ReleaseVerifySourceOnMain -SourceCommit $sourceForApi -MainSha $mainSha -CompareStatus ([string](Get-ReleaseVerifyProp $compareObj 'status'))
                }
            }
        }
    } else {
        $script:VerifyChecks['source-main'] = New-ReleaseVerifyCheck 'source-main' 'UNVERIFIED' 'source commit unavailable for origin/main ancestry check'
    }

    $targetCommitish = [string](Get-ReleaseVerifyProp $release 'target_commitish')
    $targetSha = ''
    if (-not $sourceForApi) {
        $script:VerifyChecks['release-target'] = New-ReleaseVerifyCheck 'release-target' 'UNVERIFIED' 'source commit unavailable for release target/tag consistency check'
    } elseif (-not $targetCommitish) {
        $script:VerifyChecks['release-target'] = New-ReleaseVerifyCheck 'release-target' 'FAIL' 'release target_commitish is empty'
    } else {
        $targetResult = $null
        if ($targetCommitish -match '^[0-9a-fA-F]{40}$') {
            $targetResult = Invoke-GhRead @('api', "repos/$Repository/commits/$($targetCommitish.ToLowerInvariant())")
            if ($targetResult.Ok) {
                $targetObj = $null
                try { $targetObj = $targetResult.Text | ConvertFrom-Json } catch { }
                $targetSha = [string](Get-ReleaseVerifyProp $targetObj 'sha')
                if ($targetSha -cnotmatch '^[0-9a-f]{40}$') { $targetSha = $targetCommitish.ToLowerInvariant() }
            }
        } else {
            $targetResult = Invoke-GhRead @('api', "repos/$Repository/branches/$targetCommitish")
            if ($targetResult.Ok) {
                $targetObj = $null
                try { $targetObj = $targetResult.Text | ConvertFrom-Json } catch { }
                $targetSha = [string](Get-ReleaseVerifyProp (Get-ReleaseVerifyProp $targetObj 'commit') 'sha')
            }
        }
        if (-not $targetSha) {
            if ($targetResult -and (Test-GhNotFound $targetResult)) {
                $script:VerifyChecks['release-target'] = New-ReleaseVerifyCheck 'release-target' 'FAIL' "target_commitish '$targetCommitish' not found in release repository $Repository"
            } elseif ($targetResult) {
                $script:VerifyChecks['release-target'] = New-ReleaseVerifyCheck 'release-target' 'UNVERIFIED' ("cannot resolve target_commitish '$targetCommitish': " + (Get-VerifyBrief $targetResult.Text))
            } else {
                $script:VerifyChecks['release-target'] = New-ReleaseVerifyCheck 'release-target' 'UNVERIFIED' 'target_commitish could not be resolved'
            }
        } else {
            $tagResult = Invoke-GhRead @('api', "repos/$Repository/git/ref/tags/v$Version")
            $tagKnown = $false
            $tagExists = $false
            $tagCommit = ''
            $tagError = ''
            if ($tagResult.Ok) {
                $tagKnown = $true
                $tagObj = $null
                try { $tagObj = $tagResult.Text | ConvertFrom-Json } catch { $tagError = 'invalid tag ref JSON' }
                $tagObject = Get-ReleaseVerifyProp $tagObj 'object'
                $objectSha = [string](Get-ReleaseVerifyProp $tagObject 'sha')
                $objectType = [string](Get-ReleaseVerifyProp $tagObject 'type')
                if ($objectSha -cnotmatch '^[0-9a-f]{40}$') {
                    $tagError = 'tag ref has no object SHA'
                } elseif ($objectType -ceq 'commit') {
                    $tagExists = $true
                    $tagCommit = $objectSha
                } elseif ($objectType -ceq 'tag') {
                    $annotated = Invoke-GhRead @('api', "repos/$Repository/git/tags/$objectSha")
                    if ($annotated.Ok) {
                        $annotatedObj = $null
                        try { $annotatedObj = $annotated.Text | ConvertFrom-Json } catch { }
                        $tagCommit = [string](Get-ReleaseVerifyProp (Get-ReleaseVerifyProp $annotatedObj 'object') 'sha')
                        if ($tagCommit -cnotmatch '^[0-9a-f]{40}$') { $tagError = 'annotated tag has no target commit SHA' }
                        else { $tagExists = $true }
                    } elseif (Test-GhNotFound $annotated) {
                        $tagExists = $false
                    } else {
                        $tagError = "annotated tag read failed: " + (Get-VerifyBrief $annotated.Text)
                    }
                } else {
                    $tagError = "unexpected tag object type '$objectType'"
                }
            } elseif (Test-GhNotFound $tagResult) {
                $tagKnown = $true
                $tagExists = $false
            } else {
                $tagError = "tag ref read failed: " + (Get-VerifyBrief $tagResult.Text)
            }
            if (-not $tagKnown -or $tagError) {
                $script:VerifyChecks['release-target'] = New-ReleaseVerifyCheck 'release-target' 'UNVERIFIED' ("cannot verify release tag v${Version}: $tagError")
            } else {
                $script:VerifyChecks['release-target'] = Test-ReleaseVerifyTarget -Repository $Repository -SourceRepository $SourceRepository -SourceCommit $sourceForApi -TargetCommitish $targetCommitish -TargetCommitSha $targetSha -TagExists $tagExists -TagCommitSha $tagCommit -IsDraft $isDraft
            }
        }
    }

    if ($sourceForApi) {
        $checkRunsResult = Invoke-GhRead @('api', "repos/$SourceRepository/commits/$sourceForApi/check-runs?per_page=100", '--paginate', '--slurp')
        $runsResult = Invoke-GhRead @('api', "repos/$SourceRepository/actions/runs?head_sha=$sourceForApi&per_page=100", '--paginate', '--slurp')
        if (-not $checkRunsResult.Ok -or -not $runsResult.Ok) {
            $failure = if (-not $checkRunsResult.Ok) { 'check-runs: ' + (Get-VerifyBrief $checkRunsResult.Text) } else { 'actions/runs: ' + (Get-VerifyBrief $runsResult.Text) }
            $script:VerifyChecks['ci-results'] = New-ReleaseVerifyCheck 'ci-results' 'UNVERIFIED' ("GitHub CI API read failed: $failure")
        } else {
            $checkRunsObj = $null
            $runsObj = $null
            $ciParseError = ''
            try { $checkRunsObj = $checkRunsResult.Text | ConvertFrom-Json } catch { $ciParseError = 'invalid check-runs JSON' }
            if (-not $ciParseError) { try { $runsObj = $runsResult.Text | ConvertFrom-Json } catch { $ciParseError = 'invalid actions/runs JSON' } }
            if ($ciParseError) {
                $script:VerifyChecks['ci-results'] = New-ReleaseVerifyCheck 'ci-results' 'UNVERIFIED' ("GitHub CI API returned $ciParseError")
            } else {
                # Jobs of each candidate release run; a failed read leaves its key out (UNVERIFIED).
                $jobPages = @{}
                foreach ($run in @(Get-ReleaseVerifyReleaseRuns $runsObj $sourceForApi)) {
                    if (-not $run.Key) { continue }
                    $jobsResult = Invoke-GhRead @('api', "repos/$SourceRepository/actions/runs/$($run.Id)/attempts/$($run.Attempt)/jobs?per_page=100", '--paginate', '--slurp')
                    if (-not $jobsResult.Ok) { continue }
                    try { $parsedJobs = $jobsResult.Text | ConvertFrom-Json; $jobPages[$run.Key] = @($parsedJobs) } catch { }
                }
                $script:VerifyChecks['ci-results'] = Test-ReleaseVerifyCiResults -CheckRunPages $checkRunsObj -WorkflowRunPages $runsObj -ReleaseJobPages $jobPages -SourceCommit $sourceForApi
            }
        }
    } else {
        $script:VerifyChecks['ci-results'] = New-ReleaseVerifyCheck 'ci-results' 'UNVERIFIED' 'source commit unavailable for CI result check'
    }
}

$unexpectedError = ''
try {
    Invoke-ReleaseVerification
} catch {
    $unexpectedError = $_.Exception.Message
    if (-not $script:VerifyChecks.Contains('verifier')) {
        $script:VerifyChecks['verifier'] = New-ReleaseVerifyCheck 'verifier' 'UNVERIFIED' ("verifier error: $unexpectedError")
    }
} finally {
    Remove-VerifyDownload $script:VerifyDownloadDir
}

$ordered = [Collections.Generic.List[object]]::new()
foreach ($name in $script:VerifyCheckOrder) {
    if ($script:VerifyChecks.Contains($name)) {
        $ordered.Add($script:VerifyChecks[$name])
    } else {
        $ordered.Add((New-ReleaseVerifyCheck $name 'UNVERIFIED' ("not evaluated: " + $script:VerifySkipReason)))
    }
}
foreach ($name in $script:VerifyChecks.Keys) {
    if ($script:VerifyCheckOrder -notcontains $name) { $ordered.Add($script:VerifyChecks[$name]) }
}

Write-Output "Release verification: v$Version"
Write-Output "Release repository: $Repository; source repository: $SourceRepository"
if ($AllowPublished) { Write-Output 'DIAGNOSTIC MODE (-AllowPublished): published release; this is NOT a draft verification.' }
foreach ($check in $ordered) {
    Write-Output ('[{0}] {1}: {2}' -f $check.Status, $check.Name, $check.Detail)
}
$result = Get-ReleaseVerifyResult $ordered
Write-Output ('RESULT: ' + $result.Result)
exit $result.ExitCode
