# Pure comparison/decision helpers for tools/verify-release-draft.ps1.
# Dot-source only; no network or GitHub calls in this file. All checks return
# PASS, FAIL or UNVERIFIED with a concrete detail. UNVERIFIED never counts as PASS.
Set-StrictMode -Version Latest

function New-ReleaseVerifyCheck {
    param([string]$Name, [ValidateSet('PASS', 'FAIL', 'UNVERIFIED')][string]$Status, [string]$Detail)
    return [pscustomobject]@{ Name = $Name; Status = $Status; Detail = $Detail }
}

function Get-ReleaseVerifyProp {
    param($Object, [string]$Name)
    if ($null -eq $Object) { return $null }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { return $Object[$Name] }
        return $null
    }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -ne $property) { return $property.Value }
    return $null
}

function Get-ReleaseVerifyResult {
    param($Checks)
    $list = @($Checks)
    $failed = @($list | Where-Object { $_.Status -eq 'FAIL' })
    $unverified = @($list | Where-Object { $_.Status -eq 'UNVERIFIED' })
    if ($failed.Count -gt 0) { return [pscustomobject]@{ Result = 'FAIL'; ExitCode = 1 } }
    if ($unverified.Count -gt 0 -or $list.Count -eq 0) { return [pscustomobject]@{ Result = 'INCOMPLETE'; ExitCode = 2 } }
    foreach ($check in $list) { if ($check.Status -ne 'PASS') { return [pscustomobject]@{ Result = 'INCOMPLETE'; ExitCode = 2 } } }
    return [pscustomobject]@{ Result = 'PASS'; ExitCode = 0 }
}

function Get-ReleaseVerifyVersionCode {
    param([string]$Version)
    if (-not $Version) { return $null }
    if ($Version -notmatch '^(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})$') { return $null }
    $code = [int]$Matches[1] * 1000000 + [int]$Matches[2] * 1000 + [int]$Matches[3]
    if ($code -le 1) { return $null }
    return $code
}

function Get-ReleaseVerifyLinuxAssetName {
    param([string]$Version)
    return "Vlacky-$Version-linux-x86_64.tar.gz"
}

# Presence, not value: a manifest with "linux_tar": null (or a non-object entry) still selects
# the eight-file set at the callers and then fails validation there instead of looking absent.
function Test-ReleaseVerifyLinuxTarPresent {
    param($Object)
    if ($null -eq $Object) { return $false }
    if ($Object -is [System.Collections.IDictionary]) { return $Object.Contains('linux_tar') }
    return $null -ne $Object.PSObject.Properties['linux_tar']
}

# The seven-file set without the Linux tar (local fallback release, manifest without linux_tar).
function Get-ReleaseVerifyExpectedAssets {
    param([string]$Version)
    return @(
        "Vlacky-$Version.apk",
        'latest.json',
        'latest.json.sig',
        'source-commit.txt',
        "Vlacky-$Version-windows-x64.zip",
        "Vlacky-$Version-windows-x64.msi",
        'SHA256SUMS.txt'
    )
}

# Exactly two complete sets exist: eight files when the signed manifest has linux_tar, else seven.
function Get-ReleaseVerifyExpectedAssetsForManifest {
    param([string]$Version, [bool]$HasLinuxTar)
    $assets = @(Get-ReleaseVerifyExpectedAssets $Version)
    if ($HasLinuxTar) { $assets += Get-ReleaseVerifyLinuxAssetName $Version }
    return $assets
}

function Get-ReleaseVerifyChangelogNotes {
    param([string]$Changelog, [string]$Version)
    $body = $null
    foreach ($line in ($Changelog -split "`r?`n")) {
        if ($line -match '^## \[([^\]]+)\]') {
            if ($null -ne $body) { break }
            if ($Matches[1] -ceq $Version) { $body = [Collections.Generic.List[string]]::new() }
            continue
        }
        if ($null -ne $body) { $body.Add($line) }
    }
    if ($null -eq $body) { return $null }
    return ($body -join "`n").Trim()
}

# Download lines of the release body, as written by Get-ReleaseBody in release-common.ps1. Releases
# made before CHANGELOG.en.md existed (-Legacy) have only the Czech ones, with the Linux binary itself.
function Get-ReleaseVerifyDownloads {
    param([switch]$English, [switch]$Legacy)
    if ($English) {
        $android = "`n`nAndroid: download the APK."
        $windows = ' Windows x64: run the MSI installer; the ZIP is a portable version.'
        $linux = "`nLinux x86_64: experimental archive; extract it and run ``./Vlacky.sh``, updates are manual."
    } else {
        $program = if ($Legacy) { './Vlacky.x86_64' } else { './Vlacky.sh' }
        $android = "`n`nAndroid: stáhněte APK."
        $windows = ' Windows x64: spusťte instalátor MSI; ZIP slouží jako přenosná varianta.'
        $linux = "`nLinux x86_64: experimentální archiv; rozbalte a spusťte ``$program``, aktualizuje se ručně."
    }
    return [pscustomobject]@{ Android = $android; Windows = $android + $windows; WindowsLinux = $android + $windows + $linux }
}

# One version section of one changelog, with the 140/2000 limits; problems go to $Issues.
function Get-ReleaseVerifySection {
    param([string]$Changelog, [string]$Version, [string]$File, $Issues)
    $notes = ''
    if ([string]::IsNullOrEmpty($Changelog)) {
        $Issues.Add("$File unavailable")
    } else {
        $notes = [string](Get-ReleaseVerifyChangelogNotes $Changelog $Version)
        if (-not $notes) { $Issues.Add("$File has no non-empty section ## [$Version]") }
    }
    $summary = (($notes -split "\r?\n\s*\r?\n")[0]).Trim()
    if ($notes.Length -gt 2000) { $Issues.Add("$File section has $($notes.Length) chars (limit 2000)") }
    if ($summary.Length -gt 140) { $Issues.Add("$File summary paragraph has $($summary.Length) chars (limit 140)") }
    return [pscustomobject]@{ Notes = $notes; SectionLength = $notes.Length; SummaryLength = $summary.Length }
}

# One language part of the body: notes of the changelog section followed by its download lines.
# $Kind is the only accepted form of the lines, given by the files of the release.
function Test-ReleaseVerifyBodyPart {
    param([string]$Text, [string]$Notes, $Downloads, [ValidateSet('WindowsLinux', 'Windows', 'Android')][string]$Kind, [string]$File, [string]$Label, $Issues)
    $found = ''
    foreach ($candidate in @('WindowsLinux', 'Windows', 'Android')) {
        if ($Text.EndsWith($Downloads.$candidate, [StringComparison]::Ordinal)) { $found = $candidate; break }
    }
    if (-not $found) {
        $Issues.Add("$Label lacks the expected download footer")
    } else {
        $Text = $Text.Substring(0, $Text.Length - $Downloads.$found.Length)
        if ($found -ne $Kind) {
            if ($Kind -eq 'WindowsLinux') { $Issues.Add("$Label lacks the Linux download sentence required for the eight-file set") }
            elseif ($found -eq 'WindowsLinux') { $Issues.Add("$Label has the Linux download sentence but the manifest has no linux_tar (seven-file set)") }
            elseif ($Kind -eq 'Windows') { $Issues.Add("$Label lacks the Windows download sentence although the release has Windows files") }
            else { $Issues.Add("$Label has the Windows download sentence but the release has no Windows files") }
        }
    }
    if ($Notes -and $Text.Trim() -cne $Notes) { $Issues.Add("$Label notes differ from $File section") }
}

# -Legacy: a release published before English notes existed (Czech-only body and manifest). The
# caller decides that; a draft is never legacy. -HasLinuxTar comes from the manifest, -HasWindows
# from the files of the release; together they decide the download lines of both languages.
function Test-ReleaseVerifyNotes {
    param([string]$Changelog, [string]$ChangelogEn, [string]$Version, [string]$Body, [string]$LatestNotes = '', [string]$LatestNotesEn = '', [bool]$HasLinuxTar = $false, [bool]$HasWindows = $true, [switch]$Legacy)
    $kind = if ($HasLinuxTar) { 'WindowsLinux' } elseif ($HasWindows) { 'Windows' } else { 'Android' }
    $issues = [Collections.Generic.List[string]]::new()
    $czech = Get-ReleaseVerifySection $Changelog $Version 'CHANGELOG.md' $issues
    $english = $null
    if (-not $Legacy) { $english = Get-ReleaseVerifySection $ChangelogEn $Version 'CHANGELOG.en.md' $issues }
    $bodyCommit = ''
    if ($LatestNotes -and $czech.Notes -and $LatestNotes.Trim() -cne $czech.Notes) { $issues.Add('latest.json notes differ from CHANGELOG.md section') }
    if (-not $Legacy -and $LatestNotesEn -and $english.Notes -and $LatestNotesEn.Trim() -cne $english.Notes) { $issues.Add('latest.json notes_en differ from CHANGELOG.en.md section') }
    if ([string]::IsNullOrEmpty($Body)) {
        $issues.Add('release body is empty')
    } else {
        $normalized = ($Body -replace "`r`n", "`n").TrimEnd()
        $footer = [regex]::Match($normalized, '(?s)^(.*?)\n\nSource commit: ([0-9a-f]{40})$')
        if (-not $footer.Success) {
            $issues.Add("release body lacks 'Source commit: <40 hex>' footer")
        } else {
            $bodyCommit = $footer.Groups[2].Value
            $czechText = $footer.Groups[1].Value
            $englishText = $null
            if (-not $Legacy) {
                $heading = "`n`n## English`n`n"
                $at = $czechText.IndexOf($heading, [StringComparison]::Ordinal)
                if ($at -lt 0) {
                    $issues.Add("release body lacks the '## English' part")
                } else {
                    $englishText = $czechText.Substring($at + $heading.Length)
                    $czechText = $czechText.Substring(0, $at)
                }
            }
            Test-ReleaseVerifyBodyPart $czechText $czech.Notes (Get-ReleaseVerifyDownloads -Legacy:$Legacy) $kind 'CHANGELOG.md' 'release body' $issues
            if ($null -ne $englishText) {
                Test-ReleaseVerifyBodyPart $englishText $english.Notes (Get-ReleaseVerifyDownloads -English) $kind 'CHANGELOG.en.md' 'English part of the release body' $issues
            }
        }
    }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    $detail = if ($issues.Count -gt 0) { $issues -join '; ' } else {
        $englishDetail = if ($Legacy) { 'Czech only: released before English notes existed' } else { "CHANGELOG.en.md section ($($english.SectionLength) chars, summary $($english.SummaryLength) chars)" }
        "body matches CHANGELOG.md section ($($czech.SectionLength) chars, summary $($czech.SummaryLength) chars); $englishDetail; Source commit footer $bodyCommit"
    }
    return [pscustomobject]@{
        Check = New-ReleaseVerifyCheck 'release-notes' $status $detail
        Notes = $czech.Notes
        SourceCommit = $bodyCommit
        SummaryLength = $czech.SummaryLength
        SectionLength = $czech.SectionLength
    }
}

function Test-ReleaseVerifyIdentity {
    param([string]$Version, [string]$TagName, [string]$ReleaseName)
    $issues = [Collections.Generic.List[string]]::new()
    if ($null -eq (Get-ReleaseVerifyVersionCode $Version)) { $issues.Add("invalid version '$Version' (expected x.y.z)") }
    if ($TagName -cne "v$Version") { $issues.Add("tag '$TagName' does not match expected 'v$Version'") }
    if ($ReleaseName -cne "Vláčky $Version") { $issues.Add("release name '$ReleaseName' does not match expected 'Vláčky $Version'") }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    $detail = if ($issues.Count -gt 0) { $issues -join '; ' } else { "tag v$Version and name 'Vláčky $Version' match" }
    return New-ReleaseVerifyCheck 'release-identity' $status $detail
}

function Test-ReleaseVerifyAssets {
    param([string[]]$ExpectedAssets, [string[]]$ActualAssets)
    $expected = @($ExpectedAssets | Where-Object { $_ } | Sort-Object -Unique)
    $actual = @($ActualAssets | Where-Object { $_ })
    $issues = [Collections.Generic.List[string]]::new()
    $duplicates = @($actual | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    $missing = @($expected | Where-Object { $actual -cnotcontains $_ })
    $unexpected = @($actual | Where-Object { $expected -cnotcontains $_ })
    if ($duplicates.Count -gt 0) { $issues.Add('duplicate assets: ' + (($duplicates | Sort-Object) -join ', ')) }
    if ($missing.Count -gt 0) { $issues.Add('missing: ' + (($missing | Sort-Object) -join ', ')) }
    if ($unexpected.Count -gt 0) { $issues.Add('unexpected: ' + (($unexpected | Sort-Object) -join ', ')) }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    $detail = if ($issues.Count -gt 0) { $issues -join '; ' } else { "exactly $($expected.Count) expected assets present" }
    return New-ReleaseVerifyCheck 'expected-assets' $status $detail
}

function Test-ReleaseVerifySourceCommit {
    param([string]$SourceCommitText, [string]$BodyCommit, [string]$LatestCommit)
    $issues = [Collections.Generic.List[string]]::new()
    $commit = if ($null -ne $SourceCommitText) { $SourceCommitText.Trim() } else { '' }
    if ($commit -cnotmatch '^[0-9a-f]{40}$') {
        $issues.Add("source-commit.txt is not a 40-char lowercase SHA (got '$commit')")
    }
    if ($BodyCommit -cnotmatch '^[0-9a-f]{40}$') {
        $issues.Add('release body Source commit footer missing or invalid')
    } elseif ($commit -cne $BodyCommit) {
        $issues.Add("body Source commit $BodyCommit differs from source-commit.txt $commit")
    }
    if ($LatestCommit -cnotmatch '^[0-9a-f]{40}$') {
        $issues.Add('latest.json source_commit missing or invalid')
    } elseif ($commit -cne $LatestCommit) {
        $issues.Add("latest.json source_commit $LatestCommit differs from source-commit.txt $commit")
    }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    $detail = if ($issues.Count -gt 0) { $issues -join '; ' } else { "source-commit.txt, body footer and latest.json agree on $commit" }
    return [pscustomobject]@{
        Check = New-ReleaseVerifyCheck 'source-commit' $status $detail
        Commit = $commit
    }
}

function Test-ReleaseVerifyChecksums {
    param([string]$ChecksumText, [string[]]$ExpectedFileNames, $FileHashes)
    if ([string]::IsNullOrWhiteSpace($ChecksumText)) {
        return New-ReleaseVerifyCheck 'checksums' 'FAIL' 'SHA256SUMS.txt is empty or missing'
    }
    $entries = @{}
    $malformed = [Collections.Generic.List[string]]::new()
    $duplicates = [Collections.Generic.List[string]]::new()
    foreach ($line in ($ChecksumText -split "`r?`n")) {
        if (-not $line.Trim()) { continue }
        $match = [regex]::Match($line, '^([0-9a-f]{64})  (.+)$')
        if (-not $match.Success) {
            $malformed.Add($line)
            continue
        }
        $name = $match.Groups[2].Value
        if ($entries.ContainsKey($name)) { $duplicates.Add($name); continue }
        $entries[$name] = $match.Groups[1].Value
    }
    $issues = [Collections.Generic.List[string]]::new()
    if ($malformed.Count -gt 0) { $issues.Add("malformed lines: $($malformed.Count)") }
    if ($duplicates.Count -gt 0) { $issues.Add('duplicate entries: ' + (($duplicates | Sort-Object -Unique) -join ', ')) }
    $expected = @($ExpectedFileNames | Sort-Object -Unique)
    $missing = @($expected | Where-Object { -not $entries.ContainsKey($_) })
    $extra = @($entries.Keys | Where-Object { $expected -cnotcontains $_ } | Sort-Object)
    if ($missing.Count -gt 0) { $issues.Add('missing entries: ' + ($missing -join ', ')) }
    if ($extra.Count -gt 0) { $issues.Add('unexpected entries: ' + ($extra -join ', ')) }
    $mismatched = @()
    foreach ($name in $expected) {
        if (-not $entries.ContainsKey($name)) { continue }
        $file = Get-ReleaseVerifyProp $FileHashes $name
        $actual = if ($null -ne $file) { [string](Get-ReleaseVerifyProp $file 'Sha256') } else { '' }
        if ($actual -cne $entries[$name]) { $mismatched += $name }
    }
    if ($mismatched.Count -gt 0) { $issues.Add('hash mismatch: ' + ($mismatched -join ', ')) }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    $detail = if ($issues.Count -gt 0) { $issues -join '; ' } else { "all $($expected.Count) artifact hashes match SHA256SUMS.txt" }
    return New-ReleaseVerifyCheck 'checksums' $status $detail
}

# A real JSON string, as the game requires. Tested in place: returning the value (as in
# Get-ReleaseVerifyProp) would unwrap the array ["text"] to a string.
function Test-ReleaseVerifyStringProp {
    param($Object, [string]$Name)
    $property = $Object.PSObject.Properties[$Name]
    return ($null -ne $property -and $property.Value -is [string])
}

function Test-ReleaseVerifyLatestManifest {
    param([string]$LatestJsonText, [string]$Version, [string]$Repository, [string]$Package, [string]$SourceCommit, [string]$Notes, [string]$NotesEn, $FileInfo)
    if ([string]::IsNullOrWhiteSpace($LatestJsonText)) { return New-ReleaseVerifyCheck 'latest-manifest' 'FAIL' 'latest.json is missing or empty' }
    try { $feed = $LatestJsonText | ConvertFrom-Json } catch { return New-ReleaseVerifyCheck 'latest-manifest' 'FAIL' ("latest.json is invalid JSON: " + $_.Exception.Message) }
    $issues = [Collections.Generic.List[string]]::new()
    $code = Get-ReleaseVerifyVersionCode $Version
    $baseUrl = "https://github.com/$Repository/releases/download/v$Version"
    if ([string](Get-ReleaseVerifyProp $feed 'version') -cne $Version) { $issues.Add("version is '$(Get-ReleaseVerifyProp $feed 'version')', expected '$Version'") }
    if ([string](Get-ReleaseVerifyProp $feed 'version_code') -cne [string]$code) { $issues.Add("version_code is '$(Get-ReleaseVerifyProp $feed 'version_code')', expected '$code'") }
    if ([string](Get-ReleaseVerifyProp $feed 'package') -cne $Package) { $issues.Add("package is '$(Get-ReleaseVerifyProp $feed 'package')', expected '$Package'") }
    if ([string](Get-ReleaseVerifyProp $feed 'source_commit') -cne $SourceCommit) { $issues.Add("source_commit is '$(Get-ReleaseVerifyProp $feed 'source_commit')', expected '$SourceCommit'") }
    if (-not (Test-ReleaseVerifyStringProp $feed 'notes')) { $issues.Add('notes is missing or not a string') }
    elseif ($Notes -and $feed.notes.Trim() -cne $Notes.Trim()) { $issues.Add('notes differ from CHANGELOG.md section') }
    if ($NotesEn -or $null -ne $feed.PSObject.Properties['notes_en']) {
        if (-not (Test-ReleaseVerifyStringProp $feed 'notes_en')) { $issues.Add('notes_en is missing or not a string') }
        elseif ($NotesEn -and $feed.notes_en.Trim() -cne $NotesEn.Trim()) { $issues.Add('notes_en differ from CHANGELOG.en.md section') }
    }
    $entries = @(
        @{ Name = "Vlacky-$Version.apk"; Data = $feed; Label = 'APK' },
        @{ Name = "Vlacky-$Version-windows-x64.msi"; Data = (Get-ReleaseVerifyProp $feed 'windows'); Label = 'windows MSI' },
        @{ Name = "Vlacky-$Version-windows-x64.zip"; Data = (Get-ReleaseVerifyProp $feed 'windows_zip'); Label = 'windows_zip' }
    )
    $linuxPresent = Test-ReleaseVerifyLinuxTarPresent $feed
    $linuxData = Get-ReleaseVerifyProp $feed 'linux_tar'
    $linuxName = Get-ReleaseVerifyLinuxAssetName $Version
    if ($linuxPresent -and ($null -eq $linuxData -or $linuxData -is [string] -or $linuxData -is [System.Array])) {
        $issues.Add('linux_tar entry is null or not an object')
    } elseif ($linuxPresent) {
        $entries += @{ Name = $linuxName; Data = $linuxData; Label = 'linux_tar' }
    }
    foreach ($entry in $entries) {
        $data = $entry.Data
        if ($null -eq $data) { $issues.Add("missing $($entry.Label) section"); continue }
        $expectedUrl = "$baseUrl/$($entry.Name)"
        if ([string](Get-ReleaseVerifyProp $data 'url') -cne $expectedUrl) { $issues.Add("$($entry.Label) url mismatch") }
        $file = Get-ReleaseVerifyProp $FileInfo $entry.Name
        if ($null -eq $file) { $issues.Add("$($entry.Name) file unavailable for manifest comparison"); continue }
        $expectedSize = [string](Get-ReleaseVerifyProp $file 'Size')
        $expectedHash = [string](Get-ReleaseVerifyProp $file 'Sha256')
        if ([string](Get-ReleaseVerifyProp $data 'size') -cne $expectedSize) { $issues.Add("$($entry.Label) size mismatch (manifest $(Get-ReleaseVerifyProp $data 'size'), file $expectedSize)") }
        if ([string](Get-ReleaseVerifyProp $data 'sha256') -cne $expectedHash) { $issues.Add("$($entry.Label) sha256 mismatch") }
    }
    if (-not $linuxPresent -and $null -ne (Get-ReleaseVerifyProp $FileInfo $linuxName)) { $issues.Add('linux tar present without linux_tar manifest entry') }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    $detail = if ($issues.Count -gt 0) { $issues -join '; ' } else { 'latest.json version, package, URLs, sizes, hashes, source_commit and notes match the artifacts' }
    return New-ReleaseVerifyCheck 'latest-manifest' $status $detail
}

# CI evidence required for the source commit (derived from .github/workflows): one completed successful
# release.yml run (workflow_dispatch) whose latest attempt itself contains all of these successful jobs:
# - 'Podepsat a publikovat' creates the draft; a publish-draft run of the same file skips it.
# - 'Sestavit Linux x86_64 (bez klíčů)' builds the eighth release file of that run.
# - the two 'Testy / ...' jobs are tests.yml as called by that run; same-named checks of other runs or
#   suites prove nothing about the draft.
# build.yml and nightly.yml are not release gates; their failures still fail the check.
function Get-ReleaseVerifyRequiredCi {
    return [pscustomobject]@{
        Path = '.github/workflows/release.yml'
        Event = 'workflow_dispatch'
        Jobs = @('Podepsat a publikovat', 'Sestavit Linux x86_64 (bez klíčů)', 'Testy / Hra (Godot, Windows)', 'Testy / Upload worker (Ubuntu)')
    }
}

# Successful release.yml runs of the commit whose jobs have to be fetched, keyed 'run id/attempt'.
function Get-ReleaseVerifyReleaseRuns {
    param($WorkflowRunPages, [string]$SourceCommit)
    $required = Get-ReleaseVerifyRequiredCi
    foreach ($item in @((Merge-ReleaseVerifyCiPages $WorkflowRunPages 'workflow_runs').Items)) {
        if ($null -eq $item) { continue }
        if ([string](Get-ReleaseVerifyProp $item 'head_sha') -cne $SourceCommit) { continue }
        if ((([string](Get-ReleaseVerifyProp $item 'path')) -replace '@.*$', '') -cne $required.Path) { continue }
        if ([string](Get-ReleaseVerifyProp $item 'event') -cne $required.Event) { continue }
        if ([string](Get-ReleaseVerifyProp $item 'status') -cne 'completed' -or [string](Get-ReleaseVerifyProp $item 'conclusion') -cne 'success') { continue }
        $id = [string](Get-ReleaseVerifyProp $item 'id')
        $attempt = [string](Get-ReleaseVerifyProp $item 'run_attempt')
        $valid = $id -match '^\d+$' -and $attempt -match '^\d+$'
        [pscustomobject]@{ Id = $id; Attempt = $attempt; Key = $(if ($valid) { "$id/$attempt" } else { '' }) }
    }
}

# Reasons why this run attempt is not the required evidence; nothing returned means it is.
function Test-ReleaseVerifyReleaseJobs {
    param($Run, $JobPages, [string]$SourceCommit)
    $label = "release.yml run $($Run.Id) attempt $($Run.Attempt)"
    if (-not $Run.Key) { return "$label lacks a numeric id or run_attempt" }
    if ($null -eq $JobPages) { return "jobs of $label unavailable" }
    $jobs = Merge-ReleaseVerifyCiPages $JobPages 'jobs'
    if ($jobs.Problems.Count -gt 0) { return "jobs of ${label}: $($jobs.Problems -join ', ')" }
    $passed = @{}
    foreach ($job in @($jobs.Items)) {
        # The attempt is bound by the endpoint; GitHub may omit run_attempt on jobs, so only a conflicting one is rejected.
        $jobAttempt = [string](Get-ReleaseVerifyProp $job 'run_attempt')
        if ([string](Get-ReleaseVerifyProp $job 'run_id') -cne $Run.Id -or ($jobAttempt -and $jobAttempt -cne $Run.Attempt) -or
            [string](Get-ReleaseVerifyProp $job 'head_sha') -cne $SourceCommit) { return "jobs of $label contain an item of another run, attempt or commit" }
        if ([string](Get-ReleaseVerifyProp $job 'status') -ceq 'completed' -and [string](Get-ReleaseVerifyProp $job 'conclusion') -ceq 'success') {
            $passed[[string](Get-ReleaseVerifyProp $job 'name')] = $true
        }
    }
    foreach ($name in (Get-ReleaseVerifyRequiredCi).Jobs) {
        if (-not $passed.ContainsKey($name)) { "$label has no successful job '$name'" }
    }
}

# Merges all pages of a list endpoint (gh api --paginate --slurp) and reports missing data.
function Merge-ReleaseVerifyCiPages {
    param($Pages, [string]$Property)
    $items = [Collections.Generic.List[object]]::new()
    $problems = [Collections.Generic.List[string]]::new()
    $seen = @{}
    $total = -1
    $pageList = @($Pages | Where-Object { $null -ne $_ })
    if ($pageList.Count -eq 0) { $problems.Add("no $Property response") }
    foreach ($page in $pageList) {
        $hasList = if ($page -is [System.Collections.IDictionary]) { $page.Contains($Property) } else { $null -ne $page.PSObject.Properties[$Property] }
        if (-not $hasList -or $null -eq $page.$Property) { $problems.Add("response page without '$Property'"); continue }
        $count = [string](Get-ReleaseVerifyProp $page 'total_count')
        if ($count -notmatch '^\d{1,9}$') { $problems.Add("$Property page without total_count") }
        else { $total = [Math]::Max($total, [int]$count) }
        foreach ($item in @($page.$Property)) {
            if ($null -eq $item) { continue }
            $id = [string](Get-ReleaseVerifyProp $item 'id')
            if ($id) {
                if ($seen.ContainsKey($id)) { continue }
                $seen[$id] = $true
            }
            $items.Add($item)
        }
    }
    if ($total -gt $items.Count) { $problems.Add("retrieved only $($items.Count) of $total $Property") }
    return [pscustomobject]@{ Items = $items.ToArray(); Problems = $problems.ToArray() }
}

function Test-ReleaseVerifyCiResults {
    # ReleaseJobPages: @{ 'run id/attempt' = pages of actions/runs/{id}/attempts/{attempt}/jobs }.
    param($CheckRunPages, $WorkflowRunPages, $ReleaseJobPages, [string]$SourceCommit)
    $checks = Merge-ReleaseVerifyCiPages $CheckRunPages 'check_runs'
    $runs = Merge-ReleaseVerifyCiPages $WorkflowRunPages 'workflow_runs'
    $missing = [Collections.Generic.List[string]]::new()
    foreach ($problem in (@($checks.Problems) + @($runs.Problems))) { $missing.Add($problem) }
    $success = 0
    $skipped = 0
    $failedNames = [Collections.Generic.List[string]]::new()
    $pendingNames = [Collections.Generic.List[string]]::new()
    foreach ($source in @(
            @{ Kind = 'check'; Items = @($checks.Items) },
            @{ Kind = 'workflow'; Items = @($runs.Items) })) {
        foreach ($item in $source.Items) {
            if ($null -eq $item) { continue }
            $head = [string](Get-ReleaseVerifyProp $item 'head_sha')
            if ($head -and $head -cne $SourceCommit) { continue }
            $name = [string](Get-ReleaseVerifyProp $item 'name')
            if (-not $name) { $name = [string](Get-ReleaseVerifyProp $item 'display_title') }
            if (-not $name) { $name = '(unnamed)' }
            if (-not $head) { $missing.Add("$($source.Kind) '$name' has no head_sha") }
            $status = [string](Get-ReleaseVerifyProp $item 'status')
            $conclusion = [string](Get-ReleaseVerifyProp $item 'conclusion')
            if ($conclusion -ceq 'skipped') { $skipped++; continue }
            if ($conclusion -ceq 'success' -and $status -ceq 'completed') { $success++; continue }
            if (-not $conclusion -or $status -cne 'completed') { $pendingNames.Add("$name [$status/$conclusion]"); continue }
            $failedNames.Add("$name [$conclusion]")
        }
    }
    $required = Get-ReleaseVerifyRequiredCi
    $candidates = @(Get-ReleaseVerifyReleaseRuns $WorkflowRunPages $SourceCommit)
    $reasons = [Collections.Generic.List[string]]::new()
    $evidence = $null
    foreach ($run in $candidates) {
        $pages = if ($run.Key) { Get-ReleaseVerifyProp $ReleaseJobPages $run.Key } else { $null }
        $problems = @(Test-ReleaseVerifyReleaseJobs $run $pages $SourceCommit)
        if ($problems.Count -eq 0) { $evidence = $run; break }
        foreach ($problem in $problems) { $reasons.Add($problem) }
    }
    if ($candidates.Count -eq 0) { $missing.Add("no completed successful $($required.Event) run of $($required.Path)") }
    elseif ($null -eq $evidence) { foreach ($reason in $reasons) { $missing.Add($reason) } }
    if ($failedNames.Count -gt 0 -or $pendingNames.Count -gt 0) {
        $issues = [Collections.Generic.List[string]]::new()
        if ($failedNames.Count -gt 0) { $issues.Add('failing: ' + (($failedNames | Select-Object -Unique) -join ', ')) }
        if ($pendingNames.Count -gt 0) { $issues.Add('pending: ' + (($pendingNames | Select-Object -Unique) -join ', ')) }
        return New-ReleaseVerifyCheck 'ci-results' 'FAIL' ($issues -join '; ')
    }
    if ($missing.Count -gt 0) {
        return New-ReleaseVerifyCheck 'ci-results' 'UNVERIFIED' ("CI evidence incomplete for commit ${SourceCommit}: " + (($missing | Select-Object -Unique) -join '; '))
    }
    return New-ReleaseVerifyCheck 'ci-results' 'PASS' "release.yml run $($evidence.Id) attempt $($evidence.Attempt) has the required jobs for $SourceCommit ($success successful CI results, $skipped skipped), no failing or pending"
}

function Test-ReleaseVerifyDraft {
    param($Release, [bool]$AllowPublished)
    $isDraft = [bool](Get-ReleaseVerifyProp $Release 'draft')
    if ($isDraft) { return New-ReleaseVerifyCheck 'release-draft' 'PASS' 'release is a draft' }
    if ($AllowPublished) {
        return New-ReleaseVerifyCheck 'release-draft' 'FAIL' 'release is published; -AllowPublished is a read-only diagnostic, NOT a draft verification'
    }
    return New-ReleaseVerifyCheck 'release-draft' 'FAIL' 'release is published; a draft is required (refusing verification without -AllowPublished)'
}

function Test-ReleaseVerifyApkSignature {
    param([int]$ExitCode, [string]$Output)
    if ($ExitCode -ne 0) {
        $first = (($Output -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -First 2) -join ' / '
        return [pscustomobject]@{
            Check = New-ReleaseVerifyCheck 'apk-signature' 'FAIL' "apksigner verify failed (exit $ExitCode): $first"
            Digest = ''
        }
    }
    $digests = @([regex]::Matches($Output, '(?im)certificate SHA-256 digest:\s*([0-9a-f]{64})') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() } | Select-Object -Unique)
    $issues = [Collections.Generic.List[string]]::new()
    if ($Output -notmatch '(?i)APK Signature Scheme v2\):\s*true') { $issues.Add('APK Signature Scheme v2 is not reported as true') }
    if ($digests.Count -eq 0) { $issues.Add('no certificate SHA-256 digest in apksigner output') }
    if ($digests.Count -gt 1) { $issues.Add('multiple signer certificates: ' + ($digests -join ', ')) }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    $detail = if ($issues.Count -gt 0) { $issues -join '; ' } else { "apksigner verified v2; certificate SHA-256 $($digests[0])" }
    return [pscustomobject]@{
        Check = New-ReleaseVerifyCheck 'apk-signature' $status $detail
        Digest = $(if ($digests.Count -eq 1) { $digests[0] } else { '' })
    }
}

function Test-ReleaseVerifyApkCertificate {
    param([string]$Digest, [string]$ExpectedFingerprint, [string]$ExpectedSource)
    if ([string]::IsNullOrWhiteSpace($ExpectedFingerprint) -or $ExpectedFingerprint -notmatch '^[0-9a-fA-F]{64}$') {
        $reason = if ($ExpectedSource) { $ExpectedSource } else { 'no expected fingerprint documented or provided' }
        return New-ReleaseVerifyCheck 'apk-certificate' 'UNVERIFIED' "unverified: no expected fingerprint ($reason)"
    }
    if ([string]::IsNullOrWhiteSpace($Digest)) {
        return New-ReleaseVerifyCheck 'apk-certificate' 'UNVERIFIED' 'certificate digest unavailable (apksigner failed or no digest)'
    }
    $expected = $ExpectedFingerprint.ToLowerInvariant()
    if ($Digest.ToLowerInvariant() -cne $expected) {
        return New-ReleaseVerifyCheck 'apk-certificate' 'FAIL' "APK signer certificate $($Digest.ToLowerInvariant()) does not match expected $expected ($ExpectedSource)"
    }
    return New-ReleaseVerifyCheck 'apk-certificate' 'PASS' "APK signer certificate SHA-256 matches expected $expected ($ExpectedSource)"
}

function Resolve-ReleaseVerifyFingerprint {
    param([string]$Explicit = '', [string]$FilePath = '', [string]$ReleaseCiPath = '')
    if ($Explicit) {
        $value = $Explicit.Trim().ToLowerInvariant()
        if ($value -match '^[0-9a-f]{64}$') { return [pscustomobject]@{ Fingerprint = $value; Source = '-ExpectedCertificateSha256'; Reason = '' } }
        return [pscustomobject]@{ Fingerprint = ''; Source = ''; Reason = 'invalid -ExpectedCertificateSha256 (expected 64 hex characters)' }
    }
    if ($FilePath) {
        if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
            return [pscustomobject]@{ Fingerprint = ''; Source = ''; Reason = "certificate fingerprint file not found: $FilePath" }
        }
        $value = ([IO.File]::ReadAllText($FilePath)).Trim().ToLowerInvariant()
        if ($value -match '^[0-9a-f]{64}$') { return [pscustomobject]@{ Fingerprint = $value; Source = $FilePath; Reason = '' } }
        return [pscustomobject]@{ Fingerprint = ''; Source = ''; Reason = "certificate fingerprint file is not 64 hex characters: $FilePath" }
    }
    if ($ReleaseCiPath -and (Test-Path -LiteralPath $ReleaseCiPath -PathType Leaf)) {
        $text = [IO.File]::ReadAllText($ReleaseCiPath)
        $match = [regex]::Match($text, '\$publishedCertificate\s*=\s*''([0-9a-fA-F]{64})''')
        if ($match.Success) {
            return [pscustomobject]@{ Fingerprint = $match.Groups[1].Value.ToLowerInvariant(); Source = "$ReleaseCiPath (`$publishedCertificate)"; Reason = '' }
        }
        return [pscustomobject]@{ Fingerprint = ''; Source = ''; Reason = "no `$publishedCertificate constant found in $ReleaseCiPath" }
    }
    return [pscustomobject]@{ Fingerprint = ''; Source = ''; Reason = 'no expected fingerprint documented in release-ci.ps1 or provided by parameter' }
}

function Test-ReleaseVerifyBadging {
    param([int]$ExitCode, [string]$Output, [string]$Version, [string]$Package)
    if ($ExitCode -ne 0) {
        $first = (($Output -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -First 2) -join ' / '
        return New-ReleaseVerifyCheck 'apk-badging' 'FAIL' "aapt dump badging failed (exit $ExitCode): $first"
    }
    $match = [regex]::Match($Output, "(?m)^package: name='([^']+)' versionCode='([^']*)' versionName='([^']*)'")
    if (-not $match.Success) { return New-ReleaseVerifyCheck 'apk-badging' 'FAIL' 'aapt badging has no package identity' }
    $issues = [Collections.Generic.List[string]]::new()
    $code = Get-ReleaseVerifyVersionCode $Version
    if ($match.Groups[1].Value -cne $Package) { $issues.Add("package '$($match.Groups[1].Value)' != '$Package'") }
    if ($match.Groups[2].Value -cne [string]$code) { $issues.Add("versionCode '$($match.Groups[2].Value)' != '$code'") }
    if ($match.Groups[3].Value -cne $Version) { $issues.Add("versionName '$($match.Groups[3].Value)' != '$Version'") }
    if ($Output -match '(?m)^application-debuggable') { $issues.Add('APK is debuggable') }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    $detail = if ($issues.Count -gt 0) { $issues -join '; ' } else { "APK badging: package $Package, versionName $Version, versionCode $code, not debuggable" }
    return New-ReleaseVerifyCheck 'apk-badging' $status $detail
}

function Test-ReleaseVerifyTarget {
    param(
        [string]$Repository, [string]$SourceRepository, [string]$SourceCommit,
        [string]$TargetCommitish, [string]$TargetCommitSha,
        [bool]$TagExists, [string]$TagCommitSha, [bool]$IsDraft
    )
    $issues = [Collections.Generic.List[string]]::new()
    if ($SourceCommit -cnotmatch '^[0-9a-f]{40}$') { $issues.Add('source commit is not a 40-char SHA') }
    if ([string]::IsNullOrWhiteSpace($TargetCommitish)) { $issues.Add('target_commitish is empty') }
    if ($TargetCommitSha -cnotmatch '^[0-9a-f]{40}$') { $issues.Add('target_commitish does not resolve to a commit in the release repository') }
    $sameRepo = ($Repository -ceq $SourceRepository)
    if ($sameRepo) {
        if ($TargetCommitSha -cne $SourceCommit) { $issues.Add("target commit $TargetCommitSha differs from source commit $SourceCommit") }
        if ($TagExists) {
            if ($TagCommitSha -cne $SourceCommit) { $issues.Add("tag commit $TagCommitSha differs from source commit $SourceCommit") }
        } elseif (-not $IsDraft) {
            $issues.Add('published release has no tag ref')
        }
    } else {
        if ($TagExists) {
            if ($TagCommitSha -cnotmatch '^[0-9a-f]{40}$') { $issues.Add('release tag does not resolve to a commit') }
            elseif ($TagCommitSha -cne $TargetCommitSha) { $issues.Add("tag commit $TagCommitSha differs from target_commitish commit $TargetCommitSha") }
        } elseif (-not $IsDraft) {
            $issues.Add('published release has no tag ref')
        }
    }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    if ($issues.Count -gt 0) {
        $detail = $issues -join '; '
    } elseif ($sameRepo) {
        $detail = "source commit $SourceCommit equals release target/tag commit"
    } elseif ($TagExists) {
        $detail = "release repository target_commitish '$TargetCommitish' resolves to $TargetCommitSha and tag v$Version points to the same commit; source commit $SourceCommit is tracked in release metadata (separate release repository)"
    } else {
        $detail = "draft tag ref not created yet (expected before publish); release repository target_commitish '$TargetCommitish' resolves to $TargetCommitSha; source commit $SourceCommit is tracked in release metadata (separate release repository)"
    }
    return New-ReleaseVerifyCheck 'release-target' $status $detail
}

function Test-ReleaseVerifySourceOnMain {
    param([string]$SourceCommit, [string]$MainSha, [string]$CompareStatus)
    if ($SourceCommit -cnotmatch '^[0-9a-f]{40}$') { return New-ReleaseVerifyCheck 'source-main' 'FAIL' 'source commit is not a 40-char SHA' }
    if ($MainSha -cnotmatch '^[0-9a-f]{40}$') { return New-ReleaseVerifyCheck 'source-main' 'UNVERIFIED' 'source repository main branch SHA unavailable' }
    if ($CompareStatus -in @('ahead', 'identical')) {
        return New-ReleaseVerifyCheck 'source-main' 'PASS' "source commit $SourceCommit exists on origin/main (ancestor/equal of $MainSha; compare $CompareStatus)"
    }
    return New-ReleaseVerifyCheck 'source-main' 'FAIL' "source commit $SourceCommit is not an ancestor of origin/main $MainSha (compare status '$CompareStatus')"
}

function Test-ReleaseVerifyProjectFiles {
    param(
        [string]$ReleaseJsonText, [string]$ProjectGodotText, [string]$ExportPresetsText,
        [string]$Version, [string]$Repository, [string]$ExpectedPackage
    )
    $issues = [Collections.Generic.List[string]]::new()
    $config = $null
    try {
        if (-not [string]::IsNullOrWhiteSpace($ReleaseJsonText)) { $config = $ReleaseJsonText | ConvertFrom-Json }
    } catch { $issues.Add('updates/release.json is invalid JSON') }
    if ($null -eq $config) { $issues.Add('updates/release.json is missing or unreadable') }
    $configVersion = ''
    if ($null -ne $config) {
        if ([string](Get-ReleaseVerifyProp $config 'repository') -cne $Repository) { $issues.Add("updates/release.json repository '$(Get-ReleaseVerifyProp $config 'repository')' != '$Repository'") }
        if ($ExpectedPackage -and ([string](Get-ReleaseVerifyProp $config 'package') -cne $ExpectedPackage)) { $issues.Add("updates/release.json package '$(Get-ReleaseVerifyProp $config 'package')' != '$ExpectedPackage'") }
        if (-not [string](Get-ReleaseVerifyProp $config 'package')) { $issues.Add('updates/release.json package is empty') }
        $configVersion = [string](Get-ReleaseVerifyProp $config 'version')
        $configCode = Get-ReleaseVerifyVersionCode $configVersion
        if ($null -eq $configCode -or [string](Get-ReleaseVerifyProp $config 'version_code') -cne [string]$configCode) {
            $issues.Add("updates/release.json version/version_code mismatch ($configVersion / $(Get-ReleaseVerifyProp $config 'version_code'))")
        }
    }
    $projectVersion = ''
    if ([string]::IsNullOrWhiteSpace($ProjectGodotText)) { $issues.Add('project.godot missing') }
    else {
        $m = [regex]::Match($ProjectGodotText, '(?m)^config/version="([^"]+)"')
        if ($m.Success) { $projectVersion = $m.Groups[1].Value } else { $issues.Add('project.godot lacks config/version') }
    }
    $presetVersion = ''
    if ([string]::IsNullOrWhiteSpace($ExportPresetsText)) { $issues.Add('export_presets.cfg missing') }
    else {
        $m = [regex]::Match($ExportPresetsText, '(?m)^version/name="([^"]+)"')
        if ($m.Success) { $presetVersion = $m.Groups[1].Value } else { $issues.Add('export_presets.cfg lacks version/name') }
    }
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    if ($issues.Count -gt 0) {
        $detail = $issues -join '; '
    } else {
        $detail = "source metadata repository/package match; checked-in build defaults project.godot=$projectVersion, updates/release.json=$configVersion, export_presets=$presetVersion (release build scripts rewrite them to $Version in the staged build; released version is checked through APK badging and latest.json)"
    }
    return New-ReleaseVerifyCheck 'project-files' $status $detail
}

function Get-ReleaseVerifySignatureBytes {
    param([string]$SignatureText)
    if ([string]::IsNullOrWhiteSpace($SignatureText)) { return [pscustomobject]@{ Ok = $false; Bytes = $null; Reason = 'latest.json.sig is empty' } }
    try { $bytes = [Convert]::FromBase64String($SignatureText.Trim()) } catch { return [pscustomobject]@{ Ok = $false; Bytes = $null; Reason = 'latest.json.sig is not valid base64' } }
    if ($bytes.Length -ne 384) { return [pscustomobject]@{ Ok = $false; Bytes = $bytes; Reason = "latest.json.sig decodes to $($bytes.Length) bytes (expected 384 for RSA 3072)" } }
    return [pscustomobject]@{ Ok = $true; Bytes = $bytes; Reason = '' }
}
