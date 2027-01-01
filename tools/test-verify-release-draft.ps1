# Offline checks for tools/verify-release-draft.ps1 and release-verify-common.ps1.
# No network: gh is replaced by a function, apksigner/aapt/openssl by tiny .cmd stubs.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\release-verify-common.ps1"
$script:checks = 0
$script:failed = $false
function Assert-VerifyTool([bool]$Condition, [string]$Message) {
    $script:checks++
    if (-not $Condition) { throw $Message }
}
function Assert-VerifyRejected([scriptblock]$Action, [string]$Pattern, [string]$Message) {
    $caught = ''
    try { $null = & $Action } catch { $caught = $_.Exception.Message }
    Assert-VerifyTool ($caught -like $Pattern) "$Message (got: '$caught')"
}

# --- Deterministic pure helper checks ---
$fp = 'e67e8f7cdbd742d08951886babc13d96c27c84c5ad7e6a734e1b2461ba55af41'
$version = '1.2.3'
$code = Get-ReleaseVerifyVersionCode $version
Assert-VerifyTool ($code -eq 1002003) 'release version code formula must match Get-ReleaseCode.'
Assert-VerifyTool ($null -eq (Get-ReleaseVerifyVersionCode '1.2')) 'invalid version must have no release code.'
$notesFixture = "Shrnutí vydání $version.`n`n- Novinka jedna.`n- Novinka dvě."
$changelogFixture = "# Novinky`n`n## [Nevydáno]`n`n## [$version] - 2026-12-16`n`n$notesFixture`n`n## [0.9.0] - 2026-12-01`n`nStarší.`n"
$expectedNotes = Get-ReleaseVerifyChangelogNotes $changelogFixture $version
Assert-VerifyTool ($expectedNotes -eq $notesFixture) 'CHANGELOG section extraction must match Get-ChangelogSection semantics.'
$notesEnFixture = "Summary of release $version.`n`n- News one.`n- News two."
$changelogEnFixture = "# What's new`n`n## [Unreleased]`n`n## [$version] - 2026-12-16`n`n$notesEnFixture`n`n## [0.9.0] - 2026-12-01`n`nOlder.`n"
$downloads = "`n`nAndroid: stáhněte APK. Windows x64: spusťte instalátor MSI; ZIP slouží jako přenosná varianta."
$downloadsEn = "`n`nAndroid: download the APK. Windows x64: run the MSI installer; the ZIP is a portable version."
$linuxSentence = "`nLinux x86_64: experimentální archiv; rozbalte a spusťte ``./Vlacky.sh``, aktualizuje se ručně."
$linuxSentenceEn = "`nLinux x86_64: experimental archive; extract it and run ``./Vlacky.sh``, updates are manual."
# Body of releases made before the English notes (up to 0.58.3).
$linuxSentenceOld = "`nLinux x86_64: experimentální archiv; rozbalte a spusťte ``./Vlacky.x86_64``, aktualizuje se ručně."
$commit = 'a' * 40
function New-BodyFixture([string]$Czech = $notesFixture, [string]$English = $notesEnFixture, [switch]$Linux, [string]$Sha = $commit) {
    $czechLines = $downloads; $englishLines = $downloadsEn
    if ($Linux) { $czechLines += $linuxSentence; $englishLines += $linuxSentenceEn }
    return $Czech + $czechLines + "`n`n## English`n`n" + $English + $englishLines + "`n`nSource commit: $Sha"
}
function Test-NotesFixture([string]$Body, [string]$Changelog = $changelogFixture, [string]$ChangelogEn = $changelogEnFixture, [string]$LatestNotes = '', [string]$LatestNotesEn = '', [bool]$HasLinuxTar = $false, [bool]$HasWindows = $true, [switch]$Legacy) {
    return Test-ReleaseVerifyNotes -Changelog $Changelog -ChangelogEn $ChangelogEn -Version $version -Body $Body -LatestNotes $LatestNotes -LatestNotesEn $LatestNotesEn -HasLinuxTar $HasLinuxTar -HasWindows $HasWindows -Legacy:$Legacy
}
$bodyFixture = New-BodyFixture
$notesResult = Test-NotesFixture $bodyFixture -LatestNotes $notesFixture -LatestNotesEn $notesEnFixture
Assert-VerifyTool ($notesResult.Check.Status -eq 'PASS' -and $notesResult.SourceCommit -eq $commit) 'Consistent notes/body/footer must pass.'
$r = Test-NotesFixture (New-BodyFixture -Linux) -LatestNotes $notesFixture -LatestNotesEn $notesEnFixture -HasLinuxTar $true
Assert-VerifyTool ($r.Check.Status -eq 'PASS') ('Body with the Linux download sentences must pass for the eight-file set: ' + $r.Check.Detail)
$r = Test-NotesFixture ($bodyFixture -replace "`n", "`r`n")
Assert-VerifyTool ($r.Check.Status -eq 'PASS') 'CRLF line ends returned by GitHub must pass.'
$androidBody = $bodyFixture.Replace(' Windows x64: spusťte instalátor MSI; ZIP slouží jako přenosná varianta.', '').Replace(' Windows x64: run the MSI installer; the ZIP is a portable version.', '')
$r = Test-NotesFixture $androidBody -HasWindows $false
Assert-VerifyTool ($r.Check.Status -eq 'PASS') ('Android-only download lines must pass without Windows files: ' + $r.Check.Detail)
$longSummary = ('x' * 141) + "`n`n- item"
$longSection = 'y' * 2001
foreach ($case in @(
    @{ Body = (New-BodyFixture -Linux); Match = 'release body has the Linux.*no linux_tar.*English part of the release body has the Linux.*no linux_tar'; Why = 'Linux sentences on a seven-file set' },
    @{ Body = $bodyFixture; Linux = $true; Match = 'release body lacks the Linux download sentence.*English part of the release body lacks the Linux download sentence'; Why = 'Missing Linux sentences on an eight-file set' },
    @{ Body = (New-BodyFixture -Linux).Replace($linuxSentenceEn, ''); Linux = $true; Match = '^English part of the release body lacks the Linux download sentence'; Why = 'A Linux sentence missing only in English' },
    @{ Body = (New-BodyFixture -Linux).Replace($linuxSentence, $linuxSentenceOld); Linux = $true; Match = '^release body lacks the expected download footer'; Why = 'The old ./Vlacky.x86_64 sentence in a new release' },
    @{ Body = (New-BodyFixture $longSummary); Changelog = "## [$version] - 2026-12-16`n`n$longSummary`n"; Match = '^CHANGELOG\.md summary.*limit 140'; Why = 'A summary over 140 chars' },
    @{ Body = (New-BodyFixture $longSection); Changelog = "## [$version] - 2026-12-16`n`n$longSection`n"; Match = 'CHANGELOG\.md section.*limit 2000'; Why = 'A section over 2000 chars' },
    @{ Body = (New-BodyFixture -English $longSummary); ChangelogEn = "## [$version] - 2026-12-16`n`n$longSummary`n"; Match = '^CHANGELOG\.en\.md summary.*limit 140'; Why = 'An English summary over 140 chars' },
    @{ Body = (New-BodyFixture -English $longSection); ChangelogEn = "## [$version] - 2026-12-16`n`n$longSection`n"; Match = 'CHANGELOG\.en\.md section.*limit 2000'; Why = 'An English section over 2000 chars' },
    @{ Body = ($bodyFixture -replace "`n`nSource commit: .*$", ''); Match = 'Source commit'; Why = 'A missing body footer' },
    @{ Body = ($bodyFixture + ' extra'); Match = 'Source commit'; Why = 'Text after the footer' },
    @{ Body = (New-BodyFixture 'Jiné poznámky'); Match = '^release body notes differ from CHANGELOG\.md'; Why = 'Czech body notes differing from CHANGELOG.md' },
    @{ Body = (New-BodyFixture -English 'Other notes'); Match = '^English part of the release body notes differ from CHANGELOG\.en\.md'; Why = 'English body notes differing from CHANGELOG.en.md' },
    @{ Body = (New-BodyFixture -English $notesFixture); Match = '^English part of the release body notes differ'; Why = 'Czech notes in the English part' },
    @{ Body = $bodyFixture.Replace($downloadsEn, ''); Match = '^English part of the release body lacks the expected download footer'; Why = 'Missing English download lines' },
    @{ Body = $bodyFixture.Replace(' Windows x64: run the MSI installer; the ZIP is a portable version.', ''); Match = '^English part of the release body lacks the Windows download sentence'; Why = 'An English Android-only line next to Windows files' },
    @{ Body = $androidBody; Match = '^release body lacks the Windows.*English part of the release body lacks the Windows'; Why = 'Android-only lines of a set with MSI and ZIP' },
    @{ Body = $bodyFixture; Windows = $false; Match = '^release body has the Windows.*English part of the release body has the Windows'; Why = 'Windows lines without Windows files' },
    @{ Body = ($notesFixture + $downloads + "`n`nSource commit: $commit"); Match = "^release body lacks the '## English' part"; Why = 'A new release without the English part' },
    @{ Body = $bodyFixture; ChangelogEn = ''; Match = '^CHANGELOG\.en\.md unavailable'; Why = 'A new release without CHANGELOG.en.md' },
    @{ Body = $bodyFixture; ChangelogEn = "## [$version] - 2026-12-16`n`n## [0.9.0]`n`nOlder.`n"; Match = '^CHANGELOG\.en\.md has no non-empty section'; Why = 'An empty English section' },
    @{ Body = $bodyFixture; LatestNotes = 'Jiné'; Match = '^latest\.json notes differ'; Why = 'A latest.json notes mismatch' },
    @{ Body = $bodyFixture; LatestNotesEn = 'Other'; Match = '^latest\.json notes_en differ'; Why = 'A latest.json notes_en mismatch' })) {
    $arguments = @{ Body = $case.Body }
    foreach ($name in @('Changelog', 'ChangelogEn', 'LatestNotes', 'LatestNotesEn')) { if ($case.ContainsKey($name)) { $arguments[$name] = $case[$name] } }
    if ($case.ContainsKey('Linux')) { $arguments['HasLinuxTar'] = $true }
    if ($case.ContainsKey('Windows')) { $arguments['HasWindows'] = $case.Windows }
    $r = Test-NotesFixture @arguments
    Assert-VerifyTool ($r.Check.Status -eq 'FAIL' -and $r.Check.Detail -match $case.Match) "$($case.Why) must fail with its reason (got: $($r.Check.Detail))"
}
# Releases published before the English notes: Czech only, with the old Linux sentence.
$oldBody = $notesFixture + $downloads + "`n`nSource commit: $commit"
$oldBodyLinux = $notesFixture + $downloads + $linuxSentenceOld + "`n`nSource commit: $commit"
$r = Test-NotesFixture $oldBody -ChangelogEn '' -LatestNotes $notesFixture -Legacy
Assert-VerifyTool ($r.Check.Status -eq 'PASS' -and $r.Check.Detail -match 'Czech only') ('An old seven-file release must still verify: ' + $r.Check.Detail)
$r = Test-NotesFixture $oldBodyLinux -ChangelogEn '' -LatestNotes $notesFixture -HasLinuxTar $true -Legacy
Assert-VerifyTool ($r.Check.Status -eq 'PASS') ('An old eight-file release must still verify: ' + $r.Check.Detail)
$r = Test-NotesFixture ($oldBody.Replace(' Windows x64: spusťte instalátor MSI; ZIP slouží jako přenosná varianta.', '')) -ChangelogEn '' -Legacy
Assert-VerifyTool ($r.Check.Status -eq 'FAIL' -and $r.Check.Detail -match 'lacks the Windows') 'An old release with Windows files must have the Windows sentence.'
$r = Test-NotesFixture $bodyFixture -ChangelogEn '' -Legacy
Assert-VerifyTool ($r.Check.Status -eq 'FAIL') 'An English part without CHANGELOG.en.md in an old release must fail.'
$r = Test-NotesFixture ($oldBody.Replace('Novinka jedna', 'Jiná novinka')) -ChangelogEn '' -Legacy
Assert-VerifyTool ($r.Check.Status -eq 'FAIL' -and $r.Check.Detail -match 'differ') 'Changed Czech notes of an old release must fail.'

$expectedAssets = @(Get-ReleaseVerifyExpectedAssets $version)
Assert-VerifyTool ($expectedAssets.Count -eq 7 -and $expectedAssets -contains 'SHA256SUMS.txt' -and $expectedAssets -contains "Vlacky-$version.apk") 'Expected asset list must contain seven release files.'
Assert-VerifyTool (@(Get-ReleaseVerifyExpectedAssetsForManifest $version $false).Count -eq 7) 'Without linux_tar the complete set has seven files.'
$withLinuxAssets = @(Get-ReleaseVerifyExpectedAssetsForManifest $version $true)
Assert-VerifyTool ($withLinuxAssets.Count -eq 8 -and $withLinuxAssets -contains "Vlacky-$version-linux-x86_64.tar.gz") 'With linux_tar the complete set has eight files.'
$r = Test-ReleaseVerifyAssets $expectedAssets $expectedAssets
Assert-VerifyTool ($r.Status -eq 'PASS') 'Exact expected assets must pass.'
$r = Test-ReleaseVerifyAssets $expectedAssets @($expectedAssets | Where-Object { $_ -ne 'SHA256SUMS.txt' })
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'missing: SHA256SUMS.txt') 'Missing asset must fail with its name.'
$r = Test-ReleaseVerifyAssets $expectedAssets (@($expectedAssets) + 'extra.exe')
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'unexpected: extra.exe') 'Unexpected asset must fail with its name.'
$r = Test-ReleaseVerifyIdentity $version "v$version" "Vláčky $version"
Assert-VerifyTool ($r.Status -eq 'PASS') 'Matching identity must pass.'
$r = Test-ReleaseVerifyIdentity $version 'v9.9.9' "Vláčky $version"
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'tag') 'Wrong tag must fail.'
$r = Test-ReleaseVerifyIdentity $version "v$version" "Vláčky 9.9.9"
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'name') 'Wrong release name must fail.'

$fileHashes = @{
    'a.bin' = [pscustomobject]@{ Size = '3'; Sha256 = ('1' * 64) }
    'b.bin' = [pscustomobject]@{ Size = '4'; Sha256 = ('2' * 64) }
}
$sums = ('1' * 64) + "  a.bin`n" + ('2' * 64) + "  b.bin`n"
$r = Test-ReleaseVerifyChecksums $sums @('a.bin', 'b.bin') $fileHashes
Assert-VerifyTool ($r.Status -eq 'PASS') 'Matching SHA256SUMS must pass.'
$r = Test-ReleaseVerifyChecksums (('3' * 64) + "  a.bin`n" + ('2' * 64) + "  b.bin`n") @('a.bin', 'b.bin') $fileHashes
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'hash mismatch: a.bin') 'Checksum mismatch must fail with its name.'
$r = Test-ReleaseVerifyChecksums (('1' * 64) + "  a.bin`n") @('a.bin', 'b.bin') $fileHashes
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'missing entries: b.bin') 'Missing checksum entry must fail.'
$r = Test-ReleaseVerifyChecksums (('1' * 64) + "  a.bin`nnot a checksum`n") @('a.bin') $fileHashes
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'malformed') 'Malformed checksum line must fail.'
$r = Test-ReleaseVerifyChecksums (('1' * 64) + "  a.bin`n" + ('2' * 64) + "  b.bin`n" + ('3' * 64) + "  extra.bin`n") @('a.bin', 'b.bin') $fileHashes
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'unexpected entries: extra.bin') 'Unexpected checksum entry must fail.'

$r = Test-ReleaseVerifySourceCommit $commit $commit $commit
Assert-VerifyTool ($r.Check.Status -eq 'PASS' -and $r.Commit -eq $commit) 'Matching source commit metadata must pass.'
$r = Test-ReleaseVerifySourceCommit $commit ('b' * 40) $commit
Assert-VerifyTool ($r.Check.Status -eq 'FAIL' -and $r.Check.Detail -match 'body') 'Body/source-commit mismatch must fail.'
$r = Test-ReleaseVerifySourceCommit 'not-a-sha' $commit $commit
Assert-VerifyTool ($r.Check.Status -eq 'FAIL') 'Invalid source-commit.txt must fail.'

# linux_tar in the manifest must describe the tar exactly; both complete sets pass on their own terms.
function New-ManifestFixture([bool]$WithLinux, [string]$LinuxUrl = '', [int]$LinuxSize = 21, [string]$LinuxHash = '') {
    $feedObj = [ordered]@{
        version = $version; version_code = $code; package = 'cz.vlacky.hra'
        url = "https://github.com/radimdvorak/vlacky-releases/releases/download/v$version/Vlacky-$version.apk"
        size = 18; sha256 = ('1' * 64); notes = $notesFixture; notes_en = $notesEnFixture
        windows = [ordered]@{ url = "https://github.com/radimdvorak/vlacky-releases/releases/download/v$version/Vlacky-$version-windows-x64.msi"; size = 19; sha256 = ('2' * 64) }
        windows_zip = [ordered]@{ url = "https://github.com/radimdvorak/vlacky-releases/releases/download/v$version/Vlacky-$version-windows-x64.zip"; size = 20; sha256 = ('3' * 64) }
        source_commit = $commit
    }
    if ($WithLinux) {
        $feedObj['linux_tar'] = [ordered]@{
            url = $(if ($LinuxUrl) { $LinuxUrl } else { "https://github.com/radimdvorak/vlacky-releases/releases/download/v$version/Vlacky-$version-linux-x86_64.tar.gz" })
            size = $LinuxSize; sha256 = $(if ($LinuxHash) { $LinuxHash } else { 'c' * 64 })
        }
    }
    return ($feedObj | ConvertTo-Json -Depth 6)
}
$tarNameFixture = "Vlacky-$version-linux-x86_64.tar.gz"
$manifestFiles7 = @{
    "Vlacky-$version.apk" = [pscustomobject]@{ Size = '18'; Sha256 = ('1' * 64) }
    "Vlacky-$version-windows-x64.msi" = [pscustomobject]@{ Size = '19'; Sha256 = ('2' * 64) }
    "Vlacky-$version-windows-x64.zip" = [pscustomobject]@{ Size = '20'; Sha256 = ('3' * 64) }
}
$manifestFiles8 = $manifestFiles7.Clone()
$manifestFiles8[$tarNameFixture] = [pscustomobject]@{ Size = '21'; Sha256 = ('c' * 64) }
function Invoke-ManifestFixture([bool]$WithLinux, $Files, [string]$LinuxUrl = '', [int]$LinuxSize = 21, [string]$LinuxHash = '') {
    return Test-ReleaseVerifyLatestManifest -LatestJsonText (New-ManifestFixture $WithLinux $LinuxUrl $LinuxSize $LinuxHash) -Version $version -Repository 'radimdvorak/vlacky-releases' -Package 'cz.vlacky.hra' -SourceCommit $commit -Notes $notesFixture -NotesEn $notesEnFixture -FileInfo $Files
}
$r = Invoke-ManifestFixture $true $manifestFiles8
Assert-VerifyTool ($r.Status -eq 'PASS') 'Eight-file manifest with a matching linux_tar must pass.'
$r = Invoke-ManifestFixture $false $manifestFiles7
Assert-VerifyTool ($r.Status -eq 'PASS') 'Seven-file manifest without linux_tar must pass.'
$r = Invoke-ManifestFixture $false $manifestFiles8
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'linux tar present without') 'A tar without a linux_tar entry must fail.'
$r = Invoke-ManifestFixture $true $manifestFiles7
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match [regex]::Escape($tarNameFixture)) 'A linux_tar entry without the tar file must fail.'
$r = Invoke-ManifestFixture $true $manifestFiles8 -LinuxHash ('0' * 64)
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'linux_tar sha256 mismatch') 'A linux_tar hash mismatch must fail.'
$r = Invoke-ManifestFixture $true $manifestFiles8 -LinuxSize 1
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'linux_tar size mismatch') 'A linux_tar size mismatch must fail.'
$r = Invoke-ManifestFixture $true $manifestFiles8 -LinuxUrl 'https://example.com/Vlacky-1.2.3-linux-x86_64.tar.gz'
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'linux_tar url mismatch') 'A linux_tar url mismatch must fail.'
foreach ($case in @(@{ Value = 'Other.'; Match = 'notes_en differ' }, @{ Value = $null; Match = 'notes_en is missing or not a string' }, @{ Value = 5; Match = 'notes_en is missing or not a string' })) {
    $feedEnObj = (New-ManifestFixture $false | ConvertFrom-Json)
    $feedEnObj.notes_en = $case.Value
    $r = Test-ReleaseVerifyLatestManifest -LatestJsonText ($feedEnObj | ConvertTo-Json -Depth 6) -Version $version -Repository 'radimdvorak/vlacky-releases' -Package 'cz.vlacky.hra' -SourceCommit $commit -Notes $notesFixture -NotesEn $notesEnFixture -FileInfo $manifestFiles7
    Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match $case.Match) "Wrong notes_en '$($case.Value)' in the manifest must fail."
}
# A one-element array must not be unwrapped to its text; the game would not accept it.
foreach ($name in @('notes', 'notes_en')) {
    $feedEnObj = (New-ManifestFixture $false | ConvertFrom-Json)
    $feedEnObj.$name = @($(if ($name -eq 'notes') { $notesFixture } else { $notesEnFixture }))
    $feedArrayText = ConvertTo-Json -InputObject $feedEnObj -Depth 6
    Assert-VerifyTool ($feedArrayText -match "`"$name`":\s*\[") 'The fixture must hold a JSON array.'
    foreach ($english in @($notesEnFixture, '')) {
        $r = Test-ReleaseVerifyLatestManifest -LatestJsonText $feedArrayText -Version $version -Repository 'radimdvorak/vlacky-releases' -Package 'cz.vlacky.hra' -SourceCommit $commit -Notes $notesFixture -NotesEn $english -FileInfo $manifestFiles7
        Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match "(^|; )$name is missing or not a string") "An array in $name must fail (got: $($r.Detail))."
    }
}
$feedEnObj = (New-ManifestFixture $false | ConvertFrom-Json)
$feedEnObj.PSObject.Properties.Remove('notes_en')
$feedOldText = $feedEnObj | ConvertTo-Json -Depth 6
$r = Test-ReleaseVerifyLatestManifest -LatestJsonText $feedOldText -Version $version -Repository 'radimdvorak/vlacky-releases' -Package 'cz.vlacky.hra' -SourceCommit $commit -Notes $notesFixture -NotesEn $notesEnFixture -FileInfo $manifestFiles7
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'notes_en is missing') 'A manifest without notes_en must fail when the English section exists.'
$r = Test-ReleaseVerifyLatestManifest -LatestJsonText $feedOldText -Version $version -Repository 'radimdvorak/vlacky-releases' -Package 'cz.vlacky.hra' -SourceCommit $commit -Notes $notesFixture -FileInfo $manifestFiles7
Assert-VerifyTool ($r.Status -eq 'PASS') 'An old manifest without notes_en must pass when there is no English section.'
$feedNullObj = (New-ManifestFixture $true | ConvertFrom-Json)
$feedNullObj.linux_tar = $null
$r = Test-ReleaseVerifyLatestManifest -LatestJsonText ($feedNullObj | ConvertTo-Json -Depth 6) -Version $version -Repository 'radimdvorak/vlacky-releases' -Package 'cz.vlacky.hra' -SourceCommit $commit -Notes $notesFixture -NotesEn $notesEnFixture -FileInfo $manifestFiles8
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'linux_tar entry is null') 'A null linux_tar entry must fail, not look absent.'
$feedTextObj = (New-ManifestFixture $true | ConvertFrom-Json)
$feedTextObj.linux_tar = 'junk'
$r = Test-ReleaseVerifyLatestManifest -LatestJsonText ($feedTextObj | ConvertTo-Json -Depth 6) -Version $version -Repository 'radimdvorak/vlacky-releases' -Package 'cz.vlacky.hra' -SourceCommit $commit -Notes $notesFixture -NotesEn $notesEnFixture -FileInfo $manifestFiles8
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'linux_tar entry is null') 'A non-object linux_tar entry must fail.'

function New-CiCheckRun([string]$Name, [string]$Conclusion = 'success', [string]$Status = 'completed', [string]$Head = $commit) {
    return @{ name = $Name; status = $Status; conclusion = $Conclusion; head_sha = $Head }
}
function New-CiReleaseRun([string]$Sha = $commit, [string]$Conclusion = 'success', [string]$EventName = 'workflow_dispatch', [string]$Path = '.github/workflows/release.yml', [int]$Id = 7, [int]$Attempt = 1) {
    return @{ id = $Id; run_attempt = $Attempt; name = 'Vydání 1.2.3'; path = $Path; event = $EventName; status = 'completed'; conclusion = $Conclusion; head_sha = $Sha }
}
function New-CiJob([string]$Name, [string]$Conclusion = 'success', [string]$Sha = $commit, [int]$RunId = 7, [int]$Attempt = 1) {
    return @{ run_id = $RunId; run_attempt = $Attempt; name = $Name; status = 'completed'; conclusion = $Conclusion; head_sha = $Sha }
}
function New-CiJobPage([object[]]$Items, [int]$Total = -1) {
    if ($Total -lt 0) { $Total = $Items.Count }
    return @{ total_count = $Total; jobs = $Items }
}
function New-CiCheckPage([object[]]$Items, [int]$Total = -1) {
    if ($Total -lt 0) { $Total = $Items.Count }
    return @{ total_count = $Total; check_runs = $Items }
}
function New-CiRunPage([object[]]$Items, [int]$Total = -1) {
    if ($Total -lt 0) { $Total = $Items.Count }
    return @{ total_count = $Total; workflow_runs = $Items }
}
$requiredJobs = @('Podepsat a publikovat', 'Sestavit Linux x86_64 (bez klíčů)', 'Testy / Hra (Godot, Windows)', 'Testy / Upload worker (Ubuntu)')
$okJobs = @($requiredJobs | ForEach-Object { New-CiCheckRun $_ }) + (New-CiCheckRun 'Rehearsal' 'skipped')
$okChecks = New-CiCheckPage $okJobs
$okRuns = New-CiRunPage @((New-CiReleaseRun))
$okReleaseJobs = @($requiredJobs | ForEach-Object { New-CiJob $_ }) + (New-CiJob 'Ověřit a zveřejnit draft' 'skipped')
$okJobPages = @{ '7/1' = @((New-CiJobPage $okReleaseJobs)) }
function Get-CiFixtureResult($Checks = $okChecks, $Runs = $okRuns, $Jobs = $okJobPages) {
    return Test-ReleaseVerifyCiResults -CheckRunPages $Checks -WorkflowRunPages $Runs -ReleaseJobPages $Jobs -SourceCommit $commit
}
$r = Get-CiFixtureResult
Assert-VerifyTool ($r.Status -eq 'PASS' -and $r.Detail -match 'run 7 attempt 1') ('Release run with all required jobs must pass: ' + $r.Detail)
$r = Get-CiFixtureResult -Runs (New-CiRunPage @((New-CiReleaseRun -Conclusion 'failure')))
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'failing' -and $r.Detail -match 'Vydání') 'Failing CI must be named.'
$r = Get-CiFixtureResult -Checks (New-CiCheckPage ($okJobs + (New-CiCheckRun 'Build APK' $null 'in_progress')))
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'pending' -and $r.Detail -match 'Build APK') 'Pending CI must be named.'
$r = Get-CiFixtureResult -Checks (New-CiCheckPage @()) -Runs (New-CiRunPage @())
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'release\.yml') 'Missing CI results must be UNVERIFIED.'
$r = Get-CiFixtureResult -Runs (New-CiRunPage @())
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'release\.yml') 'Check names without the release.yml run must not pass.'
foreach ($wrong in @((New-CiReleaseRun -Path '.github/workflows/build.yml'), (New-CiReleaseRun -EventName 'pull_request'), (New-CiReleaseRun -Sha ('e' * 40)))) {
    $r = Get-CiFixtureResult -Runs (New-CiRunPage @($wrong))
    Assert-VerifyTool ($r.Status -eq 'UNVERIFIED') 'Wrong workflow, event or SHA must not satisfy the release run.'
}
# A successful publish-draft run plus same-named successful checks from another suite.
$publishDraft = @((New-CiJob 'Ověřit a zveřejnit draft'), (New-CiJob 'Podepsat a publikovat' 'skipped'), (New-CiJob 'Testy' 'skipped'))
$r = Get-CiFixtureResult -Jobs @{ '7/1' = @((New-CiJobPage $publishDraft)) }
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match "no successful job 'Podepsat a publikovat'") ('Same-named checks must not complete a publish-draft run: ' + $r.Detail)
foreach ($job in $requiredJobs) {
    $without = @($okReleaseJobs | Where-Object { $_.name -ne $job })
    $r = Get-CiFixtureResult -Jobs @{ '7/1' = @((New-CiJobPage ($without + (New-CiJob $job 'skipped')))) }
    Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match [regex]::Escape($job)) "A skipped required job must not pass: $job"
}
# Required jobs split over two release runs are not one run.
$twoRuns = New-CiRunPage @((New-CiReleaseRun), (New-CiReleaseRun -Id 8))
$r = Get-CiFixtureResult -Runs $twoRuns -Jobs @{
    '7/1' = @((New-CiJobPage @((New-CiJob 'Podepsat a publikovat'))))
    '8/1' = @((New-CiJobPage @((New-CiJob 'Testy / Hra (Godot, Windows)' -RunId 8), (New-CiJob 'Testy / Upload worker (Ubuntu)' -RunId 8))))
}
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED') 'Jobs of different runs must not be combined.'
$r = Get-CiFixtureResult -Runs $twoRuns -Jobs @{ '7/1' = $okJobPages['7/1']; '8/1' = @((New-CiJobPage $publishDraft)) }
Assert-VerifyTool ($r.Status -eq 'PASS') 'One complete release run is enough next to a publish-draft run.'
$r = Get-CiFixtureResult -Runs (New-CiRunPage @((New-CiReleaseRun -Attempt 2)))
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'attempt 2 unavailable') 'Jobs of an earlier attempt must not count.'
foreach ($foreign in @((New-CiJob 'x' -RunId 8), (New-CiJob 'x' -Attempt 2), (New-CiJob 'x' -Sha ('e' * 40)))) {
    $r = Get-CiFixtureResult -Jobs @{ '7/1' = @((New-CiJobPage ($okReleaseJobs + $foreign))) }
    Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'another run') 'A job of another run, attempt or commit must not pass.'
}
# GitHub may omit run_attempt on jobs of the attempt-scoped endpoint.
$noAttempt = @($requiredJobs | ForEach-Object { $item = New-CiJob $_; $item.Remove('run_attempt'); $item })
$r = Get-CiFixtureResult -Jobs @{ '7/1' = @((New-CiJobPage $noAttempt)) }
Assert-VerifyTool ($r.Status -eq 'PASS') ('Jobs without run_attempt must pass: ' + $r.Detail)
$conflicting = @($requiredJobs | ForEach-Object { New-CiJob $_ -Attempt 2 })
$r = Get-CiFixtureResult -Jobs @{ '7/1' = @((New-CiJobPage $conflicting)) }
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'another run, attempt') 'Jobs with a conflicting run_attempt must not pass.'
$r = Get-CiFixtureResult -Jobs @{ '7/1' = @((New-CiJobPage $okReleaseJobs 101)) }
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'retrieved only 5 of 101') 'Truncated job list must not pass.'
$r = Get-CiFixtureResult -Jobs @{}
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'unavailable') 'Unreadable jobs must not pass.'
$r = Get-CiFixtureResult -Checks (New-CiCheckPage $okJobs 150)
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'retrieved only 5 of 150') 'Truncated check runs must not pass.'
$r = Get-CiFixtureResult -Runs (New-CiRunPage @((New-CiReleaseRun)) 101)
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'retrieved only 1 of 101') 'Truncated workflow runs must not pass.'
$r = Get-CiFixtureResult -Checks @{ check_runs = $okJobs }
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'total_count') 'Missing total_count must not pass.'
$r = Get-CiFixtureResult -Checks @{ total_count = 0 }
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match "without 'check_runs'") 'Missing list must not pass.'
$r = Get-CiFixtureResult -Checks @((New-CiCheckPage @($okJobs[0], $okJobs[1]) 5), (New-CiCheckPage @($okJobs[2], $okJobs[3], $okJobs[4]) 5)) -Jobs @{
    '7/1' = @((New-CiJobPage @($okReleaseJobs[0], $okReleaseJobs[1]) 5), (New-CiJobPage @($okReleaseJobs[2], $okReleaseJobs[3], $okReleaseJobs[4]) 5))
}
Assert-VerifyTool ($r.Status -eq 'PASS') ('All pages must be merged: ' + $r.Detail)

# Required names must still exist in the workflows they are derived from.
$workflowDir = Join-Path (Split-Path -Parent $PSScriptRoot) '.github\workflows'
$releaseYml = [IO.File]::ReadAllText((Join-Path $workflowDir 'release.yml'), [Text.Encoding]::UTF8)
$testsYml = [IO.File]::ReadAllText((Join-Path $workflowDir 'tests.yml'), [Text.Encoding]::UTF8)
Assert-VerifyTool ($releaseYml -match '(?m)^    name: Podepsat a publikovat\r?$' -and $releaseYml -match '(?m)^    name: Sestavit Linux x86_64 \(bez klíčů\)\r?$' -and $releaseYml -match '(?m)^    name: Testy\r?\n    needs: check\r?\n    uses: \./\.github/workflows/tests\.yml') 'release.yml job names changed; update Get-ReleaseVerifyRequiredCi.'
Assert-VerifyTool ($testsYml -match '(?m)^    name: Hra \(Godot, Windows\)\r?$' -and $testsYml -match '(?m)^    name: Upload worker \(Ubuntu\)\r?$') 'tests.yml job names changed; update Get-ReleaseVerifyRequiredCi.'

# The release.yml tool-test step must fail when any script leaves a non-zero exit code.
$stepMatch = [regex]::Match($releaseYml, '(?s)- name: Testy nástrojů.*?run: \|\r?\n(.*?)\r?\n\r?\n')
Assert-VerifyTool $stepMatch.Success 'release.yml must contain the tool test step.'
$stepRoot = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-verify-step-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path (Join-Path $stepRoot 'tools') | Out-Null
try {
    $toolTests = @('test-android-tools', 'test-benchmark-tools', 'test-preflight-tools', 'test-verify-release-draft', 'test-release')
    $stepScript = "`$env:RUNNER_TEMP = `$env:TEMP`r`n`$ErrorActionPreference = 'stop'`r`n" + ($stepMatch.Groups[1].Value -replace '(?m)^ {10}', '')
    [IO.File]::WriteAllText((Join-Path $stepRoot 'step.ps1'), $stepScript, [Text.UTF8Encoding]::new($true))
    foreach ($broken in @('') + $toolTests) {
        foreach ($name in $toolTests) {
            $body = if ($name -eq $broken) { 'cmd /c exit 3' } else { '$global:LASTEXITCODE = 0' }
            [IO.File]::WriteAllText((Join-Path $stepRoot "tools\$name.ps1"), $body, [Text.Encoding]::ASCII)
        }
        Push-Location $stepRoot
        $previous = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            $null = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $stepRoot 'step.ps1') 2>&1
            $stepCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previous
            Pop-Location
        }
        if ($broken) { Assert-VerifyTool ($stepCode -ne 0) "A failing $broken.ps1 must fail the workflow step." }
        else { Assert-VerifyTool ($stepCode -eq 0) 'The workflow step must succeed when every script succeeds.' }
    }
} finally { Remove-Item -LiteralPath $stepRoot -Recurse -Force -ErrorAction SilentlyContinue }

$sigOut = "Verifies`nVerified using v2 scheme (APK Signature Scheme v2): true`ncertificate SHA-256 digest: $fp"
$sigResult = Test-ReleaseVerifyApkSignature -ExitCode 0 -Output $sigOut
Assert-VerifyTool ($sigResult.Check.Status -eq 'PASS' -and $sigResult.Digest -eq $fp) 'Valid apksigner report must pass.'
$r = Test-ReleaseVerifyApkSignature -ExitCode 1 -Output 'DOES NOT VERIFY'
Assert-VerifyTool ($r.Check.Status -eq 'FAIL') 'apksigner failure must fail.'
$r = Test-ReleaseVerifyApkSignature -ExitCode 0 -Output ($sigOut -replace 'v2\): true', 'v2): false')
Assert-VerifyTool ($r.Check.Status -eq 'FAIL' -and $r.Check.Detail -match 'v2') 'Missing v2 signature must fail.'
$r = Test-ReleaseVerifyApkCertificate -Digest $fp -ExpectedFingerprint $fp -ExpectedSource 'fixture'
Assert-VerifyTool ($r.Status -eq 'PASS') 'Matching certificate must pass.'
$r = Test-ReleaseVerifyApkCertificate -Digest $fp -ExpectedFingerprint ('0' * 64) -ExpectedSource 'fixture'
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'does not match') 'Wrong certificate must fail.'
$r = Test-ReleaseVerifyApkCertificate -Digest $fp -ExpectedFingerprint '' -ExpectedSource 'no documented fingerprint'
Assert-VerifyTool ($r.Status -eq 'UNVERIFIED' -and $r.Detail -match 'unverified: no expected fingerprint') 'Missing expected fingerprint must be UNVERIFIED, never PASS.'
$badging = "package: name='cz.vlacky.hra' versionCode='1002003' versionName='1.2.3' platformBuildVersionName='16'`napplication-label:'Vlacky'"
$r = Test-ReleaseVerifyBadging -ExitCode 0 -Output $badging -Version $version -Package 'cz.vlacky.hra'
Assert-VerifyTool ($r.Status -eq 'PASS') 'Matching APK badging must pass.'
$r = Test-ReleaseVerifyBadging -ExitCode 0 -Output ($badging -replace "versionName='1.2.3'", "versionName='1.2.4'") -Version $version -Package 'cz.vlacky.hra'
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'versionName') 'Wrong APK versionName must fail.'
$r = Test-ReleaseVerifyBadging -ExitCode 0 -Output ($badging + "`napplication-debuggable") -Version $version -Package 'cz.vlacky.hra'
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'debuggable') 'Debuggable APK must fail.'

$r = Resolve-ReleaseVerifyFingerprint -Explicit $fp
Assert-VerifyTool ($r.Fingerprint -eq $fp -and $r.Source -eq '-ExpectedCertificateSha256') 'Explicit fingerprint must win.'
$r = Resolve-ReleaseVerifyFingerprint -ReleaseCiPath 'Z:\definitely-missing-release-ci.ps1'
Assert-VerifyTool (-not $r.Fingerprint -and $r.Reason -match 'no expected fingerprint') 'Missing documented fingerprint must return an explicit reason.'

$r = Test-ReleaseVerifyDraft @{ draft = $true } $false
Assert-VerifyTool ($r.Status -eq 'PASS') 'Draft must pass the draft check.'
$r = Test-ReleaseVerifyDraft @{ draft = $false } $false
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'draft') 'Published release without -AllowPublished must fail.'
$r = Test-ReleaseVerifyDraft @{ draft = $false } $true
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'NOT a draft verification') 'Published release in diagnostic mode must not claim draft PASS.'

$releaseMain = 'b' * 40
$sourceMain = 'c' * 40
$r = Test-ReleaseVerifyTarget -Repository 'r/r' -SourceRepository 's/s' -SourceCommit $commit -TargetCommitish 'main' -TargetCommitSha $releaseMain -TagExists $false -TagCommitSha '' -IsDraft $true
Assert-VerifyTool ($r.Status -eq 'PASS' -and $r.Detail -match 'draft tag ref not created') 'Draft without tag ref must pass target check.'
$r = Test-ReleaseVerifyTarget -Repository 'r/r' -SourceRepository 's/s' -SourceCommit $commit -TargetCommitish 'main' -TargetCommitSha $releaseMain -TagExists $true -TagCommitSha ('d' * 40) -IsDraft $true
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'tag commit') 'Tag commit differing from target must fail.'
$r = Test-ReleaseVerifyTarget -Repository 'r/r' -SourceRepository 's/s' -SourceCommit $commit -TargetCommitish 'main' -TargetCommitSha $releaseMain -TagExists $false -TagCommitSha '' -IsDraft $false
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'no tag ref') 'Published release without tag ref must fail.'
$r = Test-ReleaseVerifySourceOnMain $commit $sourceMain 'ahead'
Assert-VerifyTool ($r.Status -eq 'PASS') 'Ancestor commit on main must pass.'
$r = Test-ReleaseVerifySourceOnMain $commit $sourceMain 'behind'
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'not an ancestor') 'Non-ancestor source commit must fail.'
$r = Test-ReleaseVerifyProjectFiles -ReleaseJsonText '{"repository":"r/r","package":"p","version":"0.22.1","version_code":22001}' -ProjectGodotText 'config/version="0.22.1"' -ExportPresetsText 'version/name="0.6.2"' -Version $version -Repository 'r/r' -ExpectedPackage 'p'
Assert-VerifyTool ($r.Status -eq 'PASS' -and $r.Detail -match 'rewrite') 'Project metadata with build-overridden defaults must pass with an explicit note.'
$r = Test-ReleaseVerifyProjectFiles -ReleaseJsonText '{"repository":"other/repo","package":"p","version":"0.22.1","version_code":22001}' -ProjectGodotText 'config/version="0.22.1"' -ExportPresetsText 'version/name="0.6.2"' -Version $version -Repository 'r/r' -ExpectedPackage 'p'
Assert-VerifyTool ($r.Status -eq 'FAIL' -and $r.Detail -match 'repository') 'Wrong repository in project metadata must fail.'

# --- CLI end-to-end fixtures with stubbed gh, apksigner, aapt and openssl ---
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-verify-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot | Out-Null
$projectRoot = Join-Path $tempRoot 'project'
$assetStore = Join-Path $tempRoot 'assets'
New-Item -ItemType Directory -Path (Join-Path $projectRoot 'updates'), (Join-Path $projectRoot 'tools'), $assetStore | Out-Null
[IO.File]::WriteAllText((Join-Path $projectRoot 'CHANGELOG.md'), $changelogFixture, [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $projectRoot 'CHANGELOG.en.md'), $changelogEnFixture, [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $projectRoot 'updates\release.json'), '{"repository":"radimdvorak/vlacky-releases","package":"cz.vlacky.hra","version":"0.22.1","version_code":22001}', [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $projectRoot 'project.godot'), '[application]' + "`n" + 'config/version="0.22.1"' + "`n", [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $projectRoot 'export_presets.cfg'), '[preset.0]' + "`n" + 'version/name="0.6.2"' + "`n", [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $projectRoot 'updates\release_public.pem'), "-----BEGIN PUBLIC KEY-----`nFIXTURE`n-----END PUBLIC KEY-----`n", [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $projectRoot 'tools\release-ci.ps1'), "`$publishedCertificate = '$fp'`n", [Text.UTF8Encoding]::new($false))
function Invoke-FixtureGit {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $output = & git -C $projectRoot -c user.name=fixture -c user.email=fixture@example.invalid -c core.autocrlf=false -c commit.gpgsign=false -c core.hooksPath=no-hooks @args 2>$null }
    finally { $ErrorActionPreference = $previous }
    if ($LASTEXITCODE -ne 0) { throw "fixture git failed: $args" }
    return $output
}
function Save-FixtureCommit([string]$Message) {
    $null = Invoke-FixtureGit add -A
    $null = Invoke-FixtureGit commit -q -m $Message
    return [string](Invoke-FixtureGit rev-parse HEAD)
}
$null = Invoke-FixtureGit init -q
$commit = Save-FixtureCommit 'fixture'

$stubDir = Join-Path $tempRoot 'stubs'
New-Item -ItemType Directory -Path $stubDir | Out-Null
$apksignerStub = Join-Path $stubDir 'apksigner.cmd'
$aaptStub = Join-Path $stubDir 'aapt2.cmd'
$opensslStub = Join-Path $stubDir 'openssl.cmd'
[IO.File]::WriteAllText($apksignerStub, "@echo off`r`nif `"%VLACKY_TEST_APKSIGNER_MODE%`"==`"fail`" exit /b 1`r`necho Verified using v2 scheme (APK Signature Scheme v2): true`r`necho certificate SHA-256 digest: %VLACKY_TEST_CERT_DIGEST%`r`nexit /b 0`r`n", [Text.Encoding]::ASCII)
[IO.File]::WriteAllText($aaptStub, "@echo off`r`nif `"%VLACKY_TEST_AAPT_MODE%`"==`"fail`" exit /b 1`r`necho package: name='%VLACKY_TEST_AAPT_PACKAGE%' versionCode='%VLACKY_TEST_AAPT_CODE%' versionName='%VLACKY_TEST_AAPT_VERSION%' platformBuildVersionName='16'`r`nif `"%VLACKY_TEST_AAPT_MODE%`"==`"debug`" echo application-debuggable`r`nexit /b 0`r`n", [Text.Encoding]::ASCII)
[IO.File]::WriteAllText($opensslStub, "@echo off`r`nif `"%VLACKY_TEST_OPENSSL_FAIL%`"==`"1`" exit /b 1`r`necho Verified OK`r`nexit /b 0`r`n", [Text.Encoding]::ASCII)

# Build default release assets with known hashes.
$apkBytes = [Text.Encoding]::UTF8.GetBytes("APK fixture $version")
$zipBytes = [Text.Encoding]::UTF8.GetBytes("ZIP fixture $version")
$msiBytes = [Text.Encoding]::UTF8.GetBytes("MSI fixture $version")
$apkPathStore = Join-Path $assetStore "Vlacky-$version.apk"
$zipPathStore = Join-Path $assetStore "Vlacky-$version-windows-x64.zip"
$msiPathStore = Join-Path $assetStore "Vlacky-$version-windows-x64.msi"
[IO.File]::WriteAllBytes($apkPathStore, $apkBytes)
[IO.File]::WriteAllBytes($zipPathStore, $zipBytes)
[IO.File]::WriteAllBytes($msiPathStore, $msiBytes)
[IO.File]::WriteAllText((Join-Path $assetStore 'source-commit.txt'), $commit, [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $assetStore 'latest.json.sig'), [Convert]::ToBase64String([byte[]](New-Object byte[] 384)), [Text.Encoding]::ASCII)
function Get-FixtureHash([string]$Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
$feedFixture = [ordered]@{
    version = $version
    version_code = $code
    package = 'cz.vlacky.hra'
    url = "https://github.com/radimdvorak/vlacky-releases/releases/download/v$version/Vlacky-$version.apk"
    size = $apkBytes.Length
    sha256 = Get-FixtureHash $apkPathStore
    notes = $notesFixture
    notes_en = $notesEnFixture
    windows = [ordered]@{ url = "https://github.com/radimdvorak/vlacky-releases/releases/download/v$version/Vlacky-$version-windows-x64.msi"; size = $msiBytes.Length; sha256 = Get-FixtureHash $msiPathStore }
    windows_zip = [ordered]@{ url = "https://github.com/radimdvorak/vlacky-releases/releases/download/v$version/Vlacky-$version-windows-x64.zip"; size = $zipBytes.Length; sha256 = Get-FixtureHash $zipPathStore }
    source_commit = $commit
}
[IO.File]::WriteAllText((Join-Path $assetStore 'latest.json'), ($feedFixture | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))
$sumNames = @($expectedAssets | Where-Object { $_ -ne 'SHA256SUMS.txt' })
$sumText = (@($sumNames | ForEach-Object { (Get-FixtureHash (Join-Path $assetStore $_)) + '  ' + $_ }) -join "`n") + "`n"
[IO.File]::WriteAllText((Join-Path $assetStore 'SHA256SUMS.txt'), $sumText, [Text.UTF8Encoding]::new($false))

# The complete eight-file store: the tar, a linux_tar entry and its checksum line.
$assetStoreLinux = Join-Path $tempRoot 'assets-linux'
New-Item -ItemType Directory -Path $assetStoreLinux | Out-Null
Copy-Item -Path (Join-Path $assetStore '*') -Destination $assetStoreLinux
$tarBytesFixture = [Text.Encoding]::UTF8.GetBytes("TAR fixture $version")
$tarPathStore = Join-Path $assetStoreLinux "Vlacky-$version-linux-x86_64.tar.gz"
[IO.File]::WriteAllBytes($tarPathStore, $tarBytesFixture)
$feedLinuxObj = [IO.File]::ReadAllText((Join-Path $assetStoreLinux 'latest.json')) | ConvertFrom-Json
$feedLinuxObj | Add-Member -NotePropertyName 'linux_tar' -NotePropertyValue ([ordered]@{ url = "https://github.com/radimdvorak/vlacky-releases/releases/download/v$version/Vlacky-$version-linux-x86_64.tar.gz"; size = $tarBytesFixture.Length; sha256 = Get-FixtureHash $tarPathStore })
[IO.File]::WriteAllText((Join-Path $assetStoreLinux 'latest.json'), ($feedLinuxObj | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))
$sumNamesLinux = @((Get-ReleaseVerifyExpectedAssetsForManifest $version $true) | Where-Object { $_ -ne 'SHA256SUMS.txt' })
$sumTextLinux = (@($sumNamesLinux | ForEach-Object { (Get-FixtureHash (Join-Path $assetStoreLinux $_)) + '  ' + $_ }) -join "`n") + "`n"
[IO.File]::WriteAllText((Join-Path $assetStoreLinux 'SHA256SUMS.txt'), $sumTextLinux, [Text.UTF8Encoding]::new($false))

function New-FixtureState {
    $releaseBody = New-BodyFixture
    return @{
        Calls = [Collections.Generic.List[string]]::new()
        Releases = @([ordered]@{
            id = 42; tag_name = "v$version"; name = "Vláčky $version"; draft = $true; prerelease = $false
            target_commitish = 'main'; body = $releaseBody
            assets = @($expectedAssets | ForEach-Object { [ordered]@{ name = $_; state = 'uploaded'; size = 1 } })
        })
        ReleaseMain = 'b' * 40
        SourceMain = 'c' * 40
        CompareStatus = 'ahead'
        TagRef = $null
        # Arrays of pages, as gh api --paginate --slurp returns them.
        CheckRuns = @(
            (New-CiCheckPage @((New-CiCheckRun 'Podepsat a publikovat' -Head $commit), (New-CiCheckRun 'Zkouška podpisu' 'skipped' -Head $commit)) 4),
            (New-CiCheckPage @((New-CiCheckRun 'Testy / Hra (Godot, Windows)' -Head $commit), (New-CiCheckRun 'Testy / Upload worker (Ubuntu)' -Head $commit)) 4)
        )
        WorkflowRuns = @((New-CiRunPage @((New-CiReleaseRun -Sha $commit))))
        ReleaseJobs = @((New-CiJobPage @($requiredJobs | ForEach-Object { New-CiJob $_ -Sha $commit })))
        Mode = 'normal'
        DownloadFail = $false
        MissingTag = $true
        AssetStore = $assetStore
    }
}
$global:fakeVerifyGh = New-FixtureState
function global:gh {
    $state = $global:fakeVerifyGh
    $state.Calls.Add(($args -join ' '))
    $global:LASTEXITCODE = 0
    if ($state.Mode -eq 'unauthenticated') {
        $global:LASTEXITCODE = 1
        Write-Output 'gh: not logged in to any GitHub hosts. Run gh auth login.'
        return
    }
    if ($args.Count -ge 1 -and $args[0] -eq 'api') {
        $endpoint = [string]$args[1]
        if ($endpoint -eq 'repos/radimdvorak/vlacky-releases/releases') {
            return (ConvertTo-Json -InputObject @($state.Releases) -Depth 10 -Compress)
        }
        if ($endpoint -eq 'repos/radimdvorak/vlacky/branches/main') {
            return (ConvertTo-Json -InputObject @{ commit = @{ sha = $state.SourceMain } } -Depth 5 -Compress)
        }
        if ($endpoint -eq 'repos/radimdvorak/vlacky-releases/branches/main') {
            return (ConvertTo-Json -InputObject @{ commit = @{ sha = $state.ReleaseMain } } -Depth 5 -Compress)
        }
        if ($endpoint -like 'repos/radimdvorak/vlacky/compare/*') {
            return (ConvertTo-Json -InputObject @{ status = $state.CompareStatus; ahead_by = 1; behind_by = 0 } -Depth 4 -Compress)
        }
        if ($endpoint -like 'repos/radimdvorak/vlacky-releases/git/ref/tags/*') {
            if ($null -eq $state.TagRef) {
                $global:LASTEXITCODE = 1
                Write-Output 'gh: Not Found (HTTP 404)'
                return
            }
            return (ConvertTo-Json -InputObject @{ object = @{ sha = $state.TagRef; type = 'commit' } } -Depth 5 -Compress)
        }
        if ($endpoint -like 'repos/radimdvorak/vlacky/commits/*/check-runs*') {
            if ($args -notcontains '--paginate' -or $args -notcontains '--slurp') { throw 'check-runs must be fully paginated' }
            return (ConvertTo-Json -InputObject @($state.CheckRuns) -Depth 8 -Compress)
        }
        if ($endpoint -like 'repos/radimdvorak/vlacky/actions/runs/7/attempts/1/jobs*') {
            if ($args -notcontains '--paginate' -or $args -notcontains '--slurp') { throw 'jobs must be fully paginated' }
            return (ConvertTo-Json -InputObject @($state.ReleaseJobs) -Depth 8 -Compress)
        }
        if ($endpoint -like 'repos/radimdvorak/vlacky/actions/runs[?]*') {
            if ($args -notcontains '--paginate' -or $args -notcontains '--slurp') { throw 'actions/runs must be fully paginated' }
            return (ConvertTo-Json -InputObject @($state.WorkflowRuns) -Depth 8 -Compress)
        }
        $global:LASTEXITCODE = 1
        Write-Output 'gh: Not Found (HTTP 404)'
        return
    }
    if ($args.Count -ge 2 -and $args[0] -eq 'release' -and $args[1] -eq 'download') {
        if ($state.DownloadFail) {
            $global:LASTEXITCODE = 1
            Write-Output 'gh: network error'
            return
        }
        $dirIndex = [array]::IndexOf($args, '--dir')
        $directoryTarget = [string]$args[$dirIndex + 1]
        New-Item -ItemType Directory -Path $directoryTarget -Force | Out-Null
        Copy-Item -Path (Join-Path $state.AssetStore '*') -Destination $directoryTarget -Force
        return
    }
    throw "unexpected gh command in fixture: $($args -join ' ')"
}

$env:VLACKY_TEST_APKSIGNER_MODE = 'ok'
$env:VLACKY_TEST_CERT_DIGEST = $fp
$env:VLACKY_TEST_AAPT_MODE = 'ok'
$env:VLACKY_TEST_AAPT_PACKAGE = 'cz.vlacky.hra'
$env:VLACKY_TEST_AAPT_CODE = [string]$code
$env:VLACKY_TEST_AAPT_VERSION = $version
$env:VLACKY_TEST_OPENSSL_FAIL = '0'
function Invoke-VerifyFixture {
    param([object[]]$ExtraArguments = @())
    $params = @{
        Version = $version
        ProjectRoot = $projectRoot
        ReleaseCiPath = (Join-Path $projectRoot 'tools\release-ci.ps1')
        ApkSigner = $apksignerStub
        Aapt = $aaptStub
        OpenSsl = $opensslStub
    }
    foreach ($pair in @($ExtraArguments)) { }
    if ($ExtraArguments.Count -gt 0) {
        # ExtraArguments is an alternating name/value list.
        for ($i = 0; $i -lt $ExtraArguments.Count; $i += 2) { $params[$ExtraArguments[$i]] = $ExtraArguments[$i + 1] }
    }
    $lines = @(& "$PSScriptRoot\verify-release-draft.ps1" @params 2>&1 | ForEach-Object { "$_" })
    $exitCode = $LASTEXITCODE
    return [pscustomobject]@{ Code = $exitCode; Output = $lines; Text = ($lines -join "`n") }
}
function Get-CheckLine([string]$Text, [string]$Name) {
    return (@($Text -split "`r?`n") | Where-Object { $_ -match ('^\[(PASS|FAIL|UNVERIFIED)\] ' + [regex]::Escape($Name) + ':') } | Select-Object -First 1)
}

try {
    $global:fakeVerifyGh = New-FixtureState
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 0 -and $result.Text -match '(?m)^RESULT: PASS$') ("Valid draft fixture must PASS: " + $result.Text)
    Assert-VerifyTool ($result.Text -notmatch '^\[FAIL\]' -and $result.Text -notmatch '^\[UNVERIFIED\]') 'Valid draft fixture must not contain FAIL or UNVERIFIED.'
    Assert-VerifyTool (@($global:fakeVerifyGh.Calls | Where-Object { $_ -notmatch '^api ' -and $_ -notmatch '^release download ' }).Count -eq 0) 'Verifier must call only read-only gh api / release download operations.'

    # Missing asset
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].assets = @($global:fakeVerifyGh.Releases[0].assets | Where-Object { $_.name -ne "Vlacky-$version-windows-x64.msi" })
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'expected-assets') -match 'FAIL.*missing: Vlacky-1.2.3-windows-x64.msi') 'Missing asset must be reported.'
    # Unexpected asset
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].assets += [ordered]@{ name = 'extra.bin'; state = 'uploaded'; size = 1 }
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'expected-assets') -match 'FAIL.*unexpected: extra.bin') 'Unexpected asset must be reported.'
    # Complete eight-file draft (with linux_tar) passes end to end; the seven-file fixture above is the local fallback.
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.AssetStore = $assetStoreLinux
    $global:fakeVerifyGh.Releases[0].assets = @((Get-ReleaseVerifyExpectedAssetsForManifest $version $true) | ForEach-Object { [ordered]@{ name = $_; state = 'uploaded'; size = 1 } })
    $global:fakeVerifyGh.Releases[0].body = New-BodyFixture -Linux
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 0 -and $result.Text -match '(?m)^RESULT: PASS$') ("Complete eight-file draft fixture must PASS: " + $result.Text)
    # Eight-file manifest but the draft misses the tar asset.
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.AssetStore = $assetStoreLinux
    $global:fakeVerifyGh.Releases[0].assets = @((Get-ReleaseVerifyExpectedAssets $version) | ForEach-Object { [ordered]@{ name = $_; state = 'uploaded'; size = 1 } })
    $global:fakeVerifyGh.Releases[0].body = New-BodyFixture -Linux
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'expected-assets') -match ('FAIL.*missing: ' + [regex]::Escape("Vlacky-$version-linux-x86_64.tar.gz"))) 'A draft missing the Linux tar must fail.'
    # Tar asset without a linux_tar entry (seven-file manifest plus a stray tar).
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].assets += [ordered]@{ name = "Vlacky-$version-linux-x86_64.tar.gz"; state = 'uploaded'; size = 1 }
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'expected-assets') -match ('FAIL.*unexpected: ' + [regex]::Escape("Vlacky-$version-linux-x86_64.tar.gz"))) 'A tar without a manifest entry must fail.'
    # linux_tar hash mismatch against the downloaded tar.
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.AssetStore = $assetStoreLinux
    $global:fakeVerifyGh.Releases[0].assets = @((Get-ReleaseVerifyExpectedAssetsForManifest $version $true) | ForEach-Object { [ordered]@{ name = $_; state = 'uploaded'; size = 1 } })
    $global:fakeVerifyGh.Releases[0].body = New-BodyFixture -Linux
    $oldFeedLinux = [IO.File]::ReadAllText((Join-Path $assetStoreLinux 'latest.json'))
    try {
        $feedBad = $oldFeedLinux | ConvertFrom-Json
        $feedBad.linux_tar.sha256 = '0' * 64
        [IO.File]::WriteAllText((Join-Path $assetStoreLinux 'latest.json'), ($feedBad | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))
        $result = Invoke-VerifyFixture
        Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'latest-manifest') -match 'FAIL.*linux_tar sha256 mismatch') 'A linux_tar hash mismatch must fail.'
    } finally { [IO.File]::WriteAllText((Join-Path $assetStoreLinux 'latest.json'), $oldFeedLinux, [Text.UTF8Encoding]::new($false)) }
    # linux_tar: null still selects the eight-file set and must fail the manifest check.
    $assetStoreNull = Join-Path $tempRoot 'assets-linux-null'
    New-Item -ItemType Directory -Path $assetStoreNull | Out-Null
    Copy-Item -Path (Join-Path $assetStoreLinux '*') -Destination $assetStoreNull
    $feedNullCli = [IO.File]::ReadAllText((Join-Path $assetStoreNull 'latest.json')) | ConvertFrom-Json
    $feedNullCli.linux_tar = $null
    [IO.File]::WriteAllText((Join-Path $assetStoreNull 'latest.json'), ($feedNullCli | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.AssetStore = $assetStoreNull
    $global:fakeVerifyGh.Releases[0].assets = @((Get-ReleaseVerifyExpectedAssetsForManifest $version $true) | ForEach-Object { [ordered]@{ name = $_; state = 'uploaded'; size = 1 } })
    $global:fakeVerifyGh.Releases[0].body = New-BodyFixture -Linux
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'latest-manifest') -match 'FAIL.*linux_tar entry is null') 'A null linux_tar entry must fail end to end.'
    # Eight-file manifest but the body lacks the Linux sentence.
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.AssetStore = $assetStoreLinux
    $global:fakeVerifyGh.Releases[0].assets = @((Get-ReleaseVerifyExpectedAssetsForManifest $version $true) | ForEach-Object { [ordered]@{ name = $_; state = 'uploaded'; size = 1 } })
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-notes') -match 'FAIL.*lacks the Linux download sentence') 'An eight-file draft without the Linux sentence must fail.'
    # Seven-file manifest but the body carries the Linux sentence.
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].body = New-BodyFixture -Linux
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-notes') -match 'FAIL.*no linux_tar') 'A seven-file draft with the Linux sentence must fail.'
    # Android-only download lines although the draft has the MSI and ZIP.
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].body = $global:fakeVerifyGh.Releases[0].body.Replace(' Windows x64: spusťte instalátor MSI; ZIP slouží jako přenosná varianta.', '').Replace(' Windows x64: run the MSI installer; the ZIP is a portable version.', '')
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-notes') -match 'FAIL.*lacks the Windows download sentence.*English part.*lacks the Windows download sentence') 'A seven-file draft with Android-only download lines must fail.'
    # Wrong name/version
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].name = 'Vláčky 1.2.4'
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-identity') -match 'FAIL') 'Wrong release name/version must fail.'
    # Wrong latest.json version
    $global:fakeVerifyGh = New-FixtureState
    $oldFeed = [IO.File]::ReadAllText((Join-Path $assetStore 'latest.json'))
    try { [IO.File]::WriteAllText((Join-Path $assetStore 'latest.json'), ($oldFeed -replace '"version":\s*"1\.2\.3"', '"version": "1.2.4"'), [Text.UTF8Encoding]::new($false))
        $result = Invoke-VerifyFixture
        Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'latest-manifest') -match 'FAIL.*version') 'Wrong version in latest.json must fail.'
    } finally { [IO.File]::WriteAllText((Join-Path $assetStore 'latest.json'), $oldFeed, [Text.UTF8Encoding]::new($false)) }
    # Checksum mismatch
    $global:fakeVerifyGh = New-FixtureState
    $oldSums = [IO.File]::ReadAllText((Join-Path $assetStore 'SHA256SUMS.txt'))
    try { [IO.File]::WriteAllText((Join-Path $assetStore 'SHA256SUMS.txt'), (('0' * 64) + "  Vlacky-$version.apk`n" + (($oldSums -split "`n") | Where-Object { $_ -and $_ -notmatch "Vlacky-$version.apk$" } ) -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
        $result = Invoke-VerifyFixture
        Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'checksums') -match 'FAIL.*hash mismatch: Vlacky-1.2.3.apk') 'Checksum mismatch must fail.'
    } finally { [IO.File]::WriteAllText((Join-Path $assetStore 'SHA256SUMS.txt'), $oldSums, [Text.UTF8Encoding]::new($false)) }
    # Wrong certificate fingerprint
    $global:fakeVerifyGh = New-FixtureState
    $env:VLACKY_TEST_CERT_DIGEST = ('0' * 64)
    $result = Invoke-VerifyFixture
    $env:VLACKY_TEST_CERT_DIGEST = $fp
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'apk-certificate') -match 'FAIL.*does not match') 'Wrong certificate fingerprint must fail.'
    # Missing expected fingerprint
    $global:fakeVerifyGh = New-FixtureState
    $result = Invoke-VerifyFixture @('ReleaseCiPath', (Join-Path $tempRoot 'no-release-ci.ps1'))
    Assert-VerifyTool ($result.Code -eq 2 -and $result.Text -match '(?m)^RESULT: INCOMPLETE$' -and (Get-CheckLine $result.Text 'apk-certificate') -match 'UNVERIFIED.*unverified: no expected fingerprint') 'Missing fingerprint must be UNVERIFIED and INCOMPLETE, never PASS.'
    # apksigner unavailable
    $global:fakeVerifyGh = New-FixtureState
    $result = Invoke-VerifyFixture @('ApkSigner', (Join-Path $tempRoot 'missing-apksigner.exe'))
    Assert-VerifyTool ($result.Code -eq 2 -and (Get-CheckLine $result.Text 'apk-signature') -match 'UNVERIFIED.*apksigner unavailable') 'apksigner unavailable must be UNVERIFIED and INCOMPLETE.'
    # CI failing
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.WorkflowRuns = @((New-CiRunPage @((New-CiReleaseRun -Sha $commit -Conclusion 'failure'))))
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'ci-results') -match 'FAIL.*Vydání 1\.2\.3') 'Failing CI must be named.'
    # CI pending
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.CheckRuns = @((New-CiCheckPage @((New-CiCheckRun 'Sestavit Android APK' $null 'in_progress' $commit))))
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'ci-results') -match 'FAIL.*pending.*Sestavit Android APK') 'Pending CI must be named.'
    # CI missing
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.CheckRuns = @((New-CiCheckPage @()))
    $global:fakeVerifyGh.WorkflowRuns = @((New-CiRunPage @()))
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 2 -and (Get-CheckLine $result.Text 'ci-results') -match 'UNVERIFIED.*release\.yml') 'Missing CI must be UNVERIFIED.'
    # Only the first page retrieved
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.CheckRuns = @($global:fakeVerifyGh.CheckRuns[0])
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 2 -and (Get-CheckLine $result.Text 'ci-results') -match 'UNVERIFIED.*retrieved only 2 of 4') 'A missing page must be UNVERIFIED.'
    # Publish-draft run with same-named successful checks elsewhere (end to end).
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.ReleaseJobs = @((New-CiJobPage @((New-CiJob 'Podepsat a publikovat' 'skipped' -Sha $commit))))
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 2 -and (Get-CheckLine $result.Text 'ci-results') -match "UNVERIFIED.*no successful job 'Podepsat a publikovat'") 'A publish-draft run must not pass with checks of another suite.'
    # Source commit absent locally: the matching working copy must not be used instead.
    $absentStore = Join-Path $tempRoot 'assets-absent'
    New-Item -ItemType Directory -Path $absentStore | Out-Null
    Copy-Item -Path (Join-Path $assetStore '*') -Destination $absentStore
    foreach ($name in @('source-commit.txt', 'latest.json')) {
        $path = Join-Path $absentStore $name
        [IO.File]::WriteAllText($path, [IO.File]::ReadAllText($path).Replace($commit, ('a' * 40)), [Text.UTF8Encoding]::new($false))
    }
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.AssetStore = $absentStore
    $global:fakeVerifyGh.Releases[0].body = New-BodyFixture -Sha ('a' * 40)
    $result = Invoke-VerifyFixture
    foreach ($name in @('release-notes', 'project-files', 'manifest-signature')) {
        Assert-VerifyTool ((Get-CheckLine $result.Text $name) -match '^\[UNVERIFIED\]') "Absent source commit must leave $name UNVERIFIED: $($result.Text)"
    }
    Assert-VerifyTool ((Get-CheckLine $result.Text 'latest-manifest') -notmatch '^\[PASS\]') 'latest-manifest must not pass without the CHANGELOG of the source commit.'
    # A modified working copy is ignored; the files of the source commit are read.
    $global:fakeVerifyGh = New-FixtureState
    $projectJson = Join-Path $projectRoot 'updates\release.json'
    $oldJson = [IO.File]::ReadAllText($projectJson)
    try {
        [IO.File]::WriteAllText($projectJson, '{"repository":"other/repo"}', [Text.UTF8Encoding]::new($false))
        $result = Invoke-VerifyFixture
        Assert-VerifyTool ($result.Code -eq 0) ('Working copy changes must not affect verification: ' + $result.Text)
    } finally { [IO.File]::WriteAllText($projectJson, $oldJson, [Text.UTF8Encoding]::new($false)) }
    # git show fails for the public key, although the working copy has it.
    $keyFile = Join-Path $projectRoot 'updates\release_public.pem'
    $keyText = [IO.File]::ReadAllText($keyFile)
    $sourceFile = Join-Path $assetStore 'source-commit.txt'
    try {
        Remove-Item -LiteralPath $keyFile
        $noKeyCommit = Save-FixtureCommit 'without key'
        [IO.File]::WriteAllText($keyFile, $keyText, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText($sourceFile, $noKeyCommit, [Text.UTF8Encoding]::new($false))
        $global:fakeVerifyGh = New-FixtureState
        $result = Invoke-VerifyFixture
        Assert-VerifyTool ((Get-CheckLine $result.Text 'manifest-signature') -match '^\[UNVERIFIED\].*release_public\.pem') 'Public key must come from the source commit only.'
    } finally {
        [IO.File]::WriteAllText($sourceFile, $commit, [Text.UTF8Encoding]::new($false))
        $null = Invoke-FixtureGit reset -q --hard $commit
    }
    # Notes inconsistent body
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].body = New-BodyFixture 'Jiné poznámky'
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-notes') -match 'FAIL.*differ') 'Inconsistent release notes must fail.'
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].body = New-BodyFixture -English 'Other notes'
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-notes') -match 'FAIL.*English part of the release body notes differ') 'Inconsistent English release notes must fail.'
    # Notes too long (CHANGELOG of a second fixture commit)
    $global:fakeVerifyGh = New-FixtureState
    $changelogFile = Join-Path $projectRoot 'CHANGELOG.md'
    $oldChangelog = [IO.File]::ReadAllText($changelogFile)
    try {
        [IO.File]::WriteAllText($changelogFile, ($oldChangelog -replace [regex]::Escape($notesFixture), (('x' * 141) + "`n`n- item")), [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText($sourceFile, (Save-FixtureCommit 'long notes'), [Text.UTF8Encoding]::new($false))
        $result = Invoke-VerifyFixture
        Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-notes') -match 'FAIL.*limit 140') 'Notes summary over 140 chars must fail.'
    } finally {
        [IO.File]::WriteAllText($sourceFile, $commit, [Text.UTF8Encoding]::new($false))
        $null = Invoke-FixtureGit reset -q --hard $commit
    }
    # A source commit from before CHANGELOG.en.md, with the Czech-only manifest and body: accepted
    # only for a published release in diagnostic mode, never for a draft.
    $oldStore = Join-Path $tempRoot 'assets-old'
    New-Item -ItemType Directory -Path $oldStore | Out-Null
    Copy-Item -Path (Join-Path $assetStore '*') -Destination $oldStore
    try {
        Remove-Item -LiteralPath (Join-Path $projectRoot 'CHANGELOG.en.md')
        $oldCommit = Save-FixtureCommit 'before English notes'
        # The working copy has the file again; only the source commit counts.
        [IO.File]::WriteAllText((Join-Path $projectRoot 'CHANGELOG.en.md'), $changelogEnFixture, [Text.UTF8Encoding]::new($false))
        $oldFeedObj = [IO.File]::ReadAllText((Join-Path $oldStore 'latest.json')) | ConvertFrom-Json
        $oldFeedObj.PSObject.Properties.Remove('notes_en')
        $oldFeedObj.source_commit = $oldCommit
        [IO.File]::WriteAllText((Join-Path $oldStore 'latest.json'), ($oldFeedObj | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $oldStore 'source-commit.txt'), $oldCommit, [Text.UTF8Encoding]::new($false))
        foreach ($published in @($true, $false)) {
            $global:fakeVerifyGh = New-FixtureState
            $global:fakeVerifyGh.AssetStore = $oldStore
            $global:fakeVerifyGh.Releases[0].draft = -not $published
            $global:fakeVerifyGh.Releases[0].body = $notesFixture + $downloads + "`n`nSource commit: $oldCommit"
            $result = Invoke-VerifyFixture @('AllowPublished', $true)
            if ($published) {
                foreach ($name in @('release-notes', 'latest-manifest', 'source-commit')) { Assert-VerifyTool ((Get-CheckLine $result.Text $name) -match '^\[PASS\]') "An old published release must still pass ${name}: $($result.Text)" }
            } else {
                Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-notes') -match 'FAIL.*CHANGELOG\.en\.md unavailable') "A draft without English notes must fail: $($result.Text)"
            }
        }
    } finally { $null = Invoke-FixtureGit reset -q --hard $commit }
    # Tag/commit mismatch in body
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].body = New-BodyFixture -Sha ('b' * 40)
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'source-commit') -match 'FAIL.*differs') 'Source commit footer mismatch must fail.'
    # Release target tag object mismatch (draft with an existing tag ref pointing elsewhere)
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.TagRef = 'd' * 40
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-target') -match 'FAIL.*tag commit') 'Tag commit mismatch must fail.'
    # Source commit not on main
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.CompareStatus = 'behind'
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'source-main') -match 'FAIL.*not an ancestor') 'Source commit not on main must fail.'
    # Manifest signature failure
    $global:fakeVerifyGh = New-FixtureState
    $env:VLACKY_TEST_OPENSSL_FAIL = '1'
    $result = Invoke-VerifyFixture
    $env:VLACKY_TEST_OPENSSL_FAIL = '0'
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'manifest-signature') -match 'FAIL.*signature verification failed') 'Manifest signature failure must fail.'
    # Release published without AllowPublished: refused, no download
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].draft = $false
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-draft') -match 'FAIL.*draft' -and @($global:fakeVerifyGh.Calls | Where-Object { $_ -match '^release download' }).Count -eq 0) 'Published release must be refused without downloading.'
    # Published release in -AllowPublished diagnostic mode: clearly marked, still FAIL draft check, other checks evaluated.
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases[0].draft = $false
    $global:fakeVerifyGh.TagRef = $global:fakeVerifyGh.ReleaseMain
    $result = Invoke-VerifyFixture @('AllowPublished', $true)
    Assert-VerifyTool ($result.Code -eq 1 -and $result.Text -match 'DIAGNOSTIC MODE \(-AllowPublished\): published release; this is NOT a draft verification' -and $result.Text -match '(?m)^RESULT: FAIL$') 'Diagnostic published mode must be clearly marked and not pass.'
    Assert-VerifyTool ((Get-CheckLine $result.Text 'checksums') -match '^\[PASS\]' -and (Get-CheckLine $result.Text 'release-target') -match '^\[PASS\]') 'Diagnostic published mode must still validate real checks.'
    # gh unauthenticated/offline
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Mode = 'unauthenticated'
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 2 -and $result.Text -match '(?m)^RESULT: INCOMPLETE$' -and (Get-CheckLine $result.Text 'github-api') -match 'UNVERIFIED.*unauthenticated/offline') 'gh unauthenticated/offline must be INCOMPLETE with clear cause.'
    # Release not found
    $global:fakeVerifyGh = New-FixtureState
    $global:fakeVerifyGh.Releases = @()
    $result = Invoke-VerifyFixture
    Assert-VerifyTool ($result.Code -eq 1 -and (Get-CheckLine $result.Text 'release-selection') -match 'FAIL.*no release') 'Missing release must fail clearly.'

    Write-Output "Release draft verification tools: $script:checks checks passed."
} catch {
    $script:failed = $true
    Write-Output ('FAIL: ' + $_.Exception.Message)
} finally {
    Remove-Item Function:\gh -ErrorAction SilentlyContinue
    Remove-Variable fakeVerifyGh -Scope Global -ErrorAction SilentlyContinue
    foreach ($name in @('VLACKY_TEST_APKSIGNER_MODE', 'VLACKY_TEST_CERT_DIGEST', 'VLACKY_TEST_AAPT_MODE', 'VLACKY_TEST_AAPT_PACKAGE', 'VLACKY_TEST_AAPT_CODE', 'VLACKY_TEST_AAPT_VERSION', 'VLACKY_TEST_OPENSSL_FAIL')) {
        Remove-Item "Env:\$name" -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failed) { exit 1 }
$global:LASTEXITCODE = 0
exit 0
