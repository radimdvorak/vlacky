# Offline positive and negative checks for tools/test-manifest.ps1.
# The synthetic manifests use the same vlacky-check-manifest/1 JSON format as the stored ones.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$script:checks = 0
$script:manifestScript = Join-Path $PSScriptRoot 'test-manifest.ps1'
$script:powershell = (Get-Command powershell.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
function Assert-ManifestTest([bool]$Condition, [string]$Message) {
    $script:checks++
    if (-not $Condition) { throw $Message }
}

function New-Fixture([string]$Stage, [string]$Group, [string]$World) {
    return [ordered]@{ stage = $Stage; group = $Group; world = $World }
}

function New-SuiteDoc {
    param(
        [string]$Mode = 'full',
        [string[]]$Groups = @(),
        [string[]]$Labels = @(),
        $Checks = @(),
        $Fixtures = @()
    )
    $checkList = [Collections.ArrayList]::new()
    $passed = 0
    foreach ($check in @($Checks)) {
        $parts = ([string]$check) -split ','
        $values = [int[]]@([int]$parts[0], [int]$parts[1], [int]$parts[2], -1)
        $null = $checkList.Add($values)
        if ([int]$parts[2] -eq 0) { $passed++ }
    }
    $fixtureList = [Collections.ArrayList]::new()
    foreach ($fixture in @($Fixtures)) { $null = $fixtureList.Add($fixture) }
    return [ordered]@{
        mode = $Mode
        count = $checkList.Count
        passed = $passed
        failed = $checkList.Count - $passed
        groups = @($Groups)
        labels = @($Labels)
        rawLabels = @()
        checks = $checkList
        fixtures = $fixtureList
    }
}

function Write-Manifest([string]$Path, $Suites, [string]$Commit = 'test') {
    $suiteMap = [ordered]@{}
    $total = 0
    $passed = 0
    $failed = 0
    $names = @()
    foreach ($name in $Suites.Keys) {
        $suiteDoc = $Suites[$name]
        $suiteMap[$name] = $suiteDoc
        $names += $name
        $total += [int]$suiteDoc.count
        $passed += [int]$suiteDoc.passed
        $failed += [int]$suiteDoc.failed
    }
    $document = [ordered]@{
        format = 'vlacky-check-manifest/1'
        version = 1
        commit = $Commit
        profiles = [ordered]@{ Full = @($names) }
        totals = [ordered]@{ checks = $total; passed = $passed; failed = $failed }
        suites = $suiteMap
    }
    [IO.File]::WriteAllText($Path, ($document | ConvertTo-Json -Depth 20 -Compress), [Text.UTF8Encoding]::new($false))
}

function Invoke-ManifestTool([string]$Before, [string]$After, [string[]]$Extra = @()) {
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script:manifestScript, '-Before', $Before, '-After', $After) + $Extra
    $output = & $script:powershell @arguments 2>&1 | Out-String
    return [pscustomobject]@{ Code = $LASTEXITCODE; Output = $output }
}

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('vlacky-manifest-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot | Out-Null
$failedTest = $false
try {
    # 1. Positive: identical manifests with duplicate labels in two groups and two fixtures.
    $groups = @('g1', 'g2')
    $labels = @('same', 'other')
    $fixtures = @(
        (New-Fixture 'suite-start' 's1' 'suite-world'),
        (New-Fixture 'group-start' 'g1' 'world-g1'),
        (New-Fixture 'group-start' 'g2' 'world-g2')
    )
    $suiteDuplicate = New-SuiteDoc -Groups $groups -Labels $labels -Checks @(
        '0,0,0',
        '0,1,0',
        '1,0,0'
    ) -Fixtures $fixtures
    $before = Join-Path $tempRoot 'dup-before.json'
    $after = Join-Path $tempRoot 'dup-after.json'
    Write-Manifest $before @{ s1 = $suiteDuplicate }
    Write-Manifest $after @{ s1 = New-SuiteDoc -Groups $groups -Labels $labels -Checks @(
        '0,0,0',
        '0,1,0',
        '1,0,0'
    ) -Fixtures $fixtures }
    $result = Invoke-ManifestTool $before $after
    Assert-ManifestTest ($result.Code -eq 0) ("Identical duplicate-label manifests must compare equal (exit {0}): {1}" -f $result.Code, $result.Output)
    Write-Output 'PASS 1: identical duplicate labels in different groups/fixtures'

    # 2. Negative: one duplicate label moves from g1 to g2; totals and group presence stay the same.
    $before = Join-Path $tempRoot 'move-count-before.json'
    $after = Join-Path $tempRoot 'move-count-after.json'
    Write-Manifest $before @{ s1 = New-SuiteDoc -Groups $groups -Labels $labels -Checks @(
        '0,0,0',
        '0,0,0',
        '1,0,0'
    ) -Fixtures $fixtures }
    Write-Manifest $after @{ s1 = New-SuiteDoc -Groups $groups -Labels $labels -Checks @(
        '0,0,0',
        '1,0,0',
        '1,0,0'
    ) -Fixtures $fixtures }
    $result = Invoke-ManifestTool $before $after
    Assert-ManifestTest ($result.Code -eq 1) ("Moving a duplicate label between groups must fail (exit {0})." -f $result.Code)
    Assert-ManifestTest ($result.Output -match 'g1:2' -and $result.Output -match 'g2:1' -and $result.Output -match 'g1:1' -and $result.Output -match 'g2:2') 'The group redistribution must be reported with both group counts.'
    $result = Invoke-ManifestTool $before $after @('-AllowMoves')
    Assert-ManifestTest ($result.Code -eq 1) 'A group change must still fail with -AllowMoves (only suite moves are allowed).'
    Write-Output 'PASS 2: duplicate label moved between groups is reported'

    # 3. Negative: two identical labels exchange pass/fail between groups; aggregate pass/fail is unchanged.
    $before = Join-Path $tempRoot 'result-swap-before.json'
    $after = Join-Path $tempRoot 'result-swap-after.json'
    $fixturesTwoStates = @(
        (New-Fixture 'suite-start' 's1' 'suite-world'),
        (New-Fixture 'group-start' 'g1' 'world-g1'),
        (New-Fixture 'group-start' 'g2' 'world-g2')
    )
    Write-Manifest $before @{ s1 = New-SuiteDoc -Groups @('g1', 'g2') -Labels @('same') -Checks @(
        '0,0,0',
        '1,0,1'
    ) -Fixtures $fixturesTwoStates }
    Write-Manifest $after @{ s1 = New-SuiteDoc -Groups @('g1', 'g2') -Labels @('same') -Checks @(
        '0,0,1',
        '1,0,0'
    ) -Fixtures $fixturesTwoStates }
    $result = Invoke-ManifestTool $before $after
    Assert-ManifestTest ($result.Code -eq 1) ("Pass/fail exchange between two groups with the same label must fail (exit {0})." -f $result.Code)
    Assert-ManifestTest ($result.Output -match 'g1' -and $result.Output -match 'g2' -and $result.Output -match 'skupina') 'Both groups and fixture state must appear in the difference report.'
    Write-Output 'PASS 3: duplicate labels in different groups/fixtures are not conflated by pass/fail totals'

    # 4. Negative: a check label moved from g1 to g2 (different label) is always reported.
    $before = Join-Path $tempRoot 'moved-check-before.json'
    $after = Join-Path $tempRoot 'moved-check-after.json'
    Write-Manifest $before @{ s1 = New-SuiteDoc -Groups @('g1', 'g2') -Labels @('A', 'B', 'C') -Checks @(
        '0,0,0',
        '0,1,0',
        '1,2,0'
    ) -Fixtures $fixturesTwoStates }
    Write-Manifest $after @{ s1 = New-SuiteDoc -Groups @('g1', 'g2') -Labels @('A', 'B', 'C') -Checks @(
        '0,0,0',
        '1,1,0',
        '1,2,0'
    ) -Fixtures $fixturesTwoStates }
    $result = Invoke-ManifestTool $before $after @('-AllowMoves')
    Assert-ManifestTest ($result.Code -eq 1) 'A moved check between groups must fail even with -AllowMoves.'
    Assert-ManifestTest ($result.Output -match 'B' -and $result.Output -match 'g1' -and $result.Output -match 'g2') 'The moved check must be reported under both groups.'
    Write-Output 'PASS 4: moved check between groups is reported'

    # 5. Positive: a check moved from suite s1 to suite s2 keeps group+fixture identity and is allowed by -AllowMoves.
    $before = Join-Path $tempRoot 'suite-move-before.json'
    $after = Join-Path $tempRoot 'suite-move-after.json'
    $sharedFixtures = @(
        (New-Fixture 'suite-start' 's1' 'suite-world'),
        (New-Fixture 'group-start' 'g1' 'world-g1')
    )
    Write-Manifest $before @{ s1 = New-SuiteDoc -Groups @('g1') -Labels @('X') -Checks @('0,0,0') -Fixtures $sharedFixtures }
    Write-Manifest $after @{ s2 = New-SuiteDoc -Groups @('g1') -Labels @('X') -Checks @('0,0,0') -Fixtures @(
        (New-Fixture 'suite-start' 's2' 'suite-world'),
        (New-Fixture 'group-start' 'g1' 'world-g1')
    ) }
    $result = Invoke-ManifestTool $before $after
    Assert-ManifestTest ($result.Code -eq 1) 'A suite move must fail without -AllowMoves.'
    $result = Invoke-ManifestTool $before $after @('-AllowMoves', '-AllowFixtureChanges', '-AllowProfileChanges')
    Assert-ManifestTest ($result.Code -eq 0) ("A pure suite move with matching group fixture state must pass with -AllowMoves -AllowFixtureChanges -AllowProfileChanges (exit {0}): {1}" -f $result.Code, $result.Output)
    Write-Output 'PASS 5: suite move with matching group fixture passes with -AllowMoves'

    # 6. Negative: a missing group-start fixture must fail even with -AllowFixtureChanges and -AllowMoves.
    $before = Join-Path $tempRoot 'missing-fixture-before.json'
    $after = Join-Path $tempRoot 'missing-fixture-after.json'
    $completeFixtures = @(
        (New-Fixture 'suite-start' 's1' 'suite-world'),
        (New-Fixture 'group-start' 'g1' 'world-g1'),
        (New-Fixture 'group-start' 'g2' 'world-g2')
    )
    Write-Manifest $before @{ s1 = New-SuiteDoc -Groups @('g1', 'g2') -Labels @('A', 'B') -Checks @(
        '0,0,0',
        '1,1,0'
    ) -Fixtures $completeFixtures }
    Write-Manifest $after @{ s1 = New-SuiteDoc -Groups @('g1', 'g2') -Labels @('A', 'B') -Checks @(
        '0,0,0',
        '1,1,0'
    ) -Fixtures @(
        $completeFixtures[0],
        $completeFixtures[1]
    ) }
    $result = Invoke-ManifestTool $before $after @('-AllowFixtureChanges', '-AllowMoves')
    Assert-ManifestTest ($result.Code -eq 1) 'A missing group-start fixture must fail even with -AllowFixtureChanges and -AllowMoves.'
    Assert-ManifestTest ($result.Output -match 'Fixtura' -and $result.Output -match 's1\|group-start\|g2') 'The missing fixture must be named with its suite and group.'
    Write-Output 'PASS 6: missing group fixture is reported'

    # 7. Negative: same-named fixtures in different suites must not share a key or cancel out.
    $before = Join-Path $tempRoot 'same-name-before.json'
    $after = Join-Path $tempRoot 'same-name-after.json'
    $sharedStartS1 = (New-Fixture 'suite-start' 's1' 'suite-world')
    $sharedStartS2 = (New-Fixture 'suite-start' 's2' 'suite-world')
    $groupStartShared = (New-Fixture 'group-start' 'shared' 'world-shared')
    Write-Manifest $before @{
        s1 = New-SuiteDoc -Groups @('shared') -Labels @('X') -Checks @('0,0,0') -Fixtures @($sharedStartS1, $groupStartShared)
        s2 = New-SuiteDoc -Groups @('other') -Labels @('Y') -Checks @('0,0,0') -Fixtures @($sharedStartS2, (New-Fixture 'group-start' 'other' 'world-other'))
    }
    Write-Manifest $after @{
        s1 = New-SuiteDoc -Groups @('shared') -Labels @('X') -Checks @('0,0,0') -Fixtures @($sharedStartS1)
        s2 = New-SuiteDoc -Groups @('other') -Labels @('Y') -Checks @('0,0,0') -Fixtures @($sharedStartS2, $groupStartShared, (New-Fixture 'group-start' 'other' 'world-other'))
    }
    $result = Invoke-ManifestTool $before $after
    Assert-ManifestTest ($result.Code -eq 1) 'Removing a fixture from s1 and adding the same-named fixture to s2 must fail without -AllowMoves.'
    Assert-ManifestTest ($result.Output -match 's1\|group-start\|shared' -and $result.Output -match 's2\|group-start\|shared') 'Both suites must be reported separately for the same-named fixture.'
    Write-Output 'PASS 7: same-named fixtures in different suites are not conflated'

    # 8. Negative: changing a group fixture state must fail even with -AllowFixtureChanges.
    $before = Join-Path $tempRoot 'fixture-state-before.json'
    $after = Join-Path $tempRoot 'fixture-state-after.json'
    Write-Manifest $before @{ s1 = New-SuiteDoc -Groups @('g1') -Labels @('A') -Checks @('0,0,0') -Fixtures @(
        (New-Fixture 'suite-start' 's1' 'suite-world'),
        (New-Fixture 'group-start' 'g1' 'world-g1')
    ) }
    Write-Manifest $after @{ s1 = New-SuiteDoc -Groups @('g1') -Labels @('A') -Checks @('0,0,0') -Fixtures @(
        (New-Fixture 'suite-start' 's1' 'suite-world'),
        (New-Fixture 'group-start' 'g1' 'world-changed')
    ) }
    $result = Invoke-ManifestTool $before $after @('-AllowFixtureChanges')
    Assert-ManifestTest ($result.Code -eq 1) 'A changed group-start fixture must fail even with -AllowFixtureChanges.'
    Assert-ManifestTest ($result.Output -match 's1\|group-start\|g1' -and $result.Output -match 'world') 'The changed group fixture must be reported.'
    Write-Output 'PASS 8: changed group fixture state is reported'

    # 9. Positive: new check allowed with -AllowNewChecks; missing check still fails with it.
    $before = Join-Path $tempRoot 'new-check-before.json'
    $after = Join-Path $tempRoot 'new-check-after.json'
    Write-Manifest $before @{ s1 = New-SuiteDoc -Groups @('g1') -Labels @('A') -Checks @('0,0,0') -Fixtures $sharedFixtures }
    Write-Manifest $after @{ s1 = New-SuiteDoc -Groups @('g1') -Labels @('A', 'B') -Checks @('0,0,0', '0,1,0') -Fixtures $sharedFixtures }
    $result = Invoke-ManifestTool $before $after
    Assert-ManifestTest ($result.Code -eq 1) 'A new check must fail without -AllowNewChecks.'
    $result = Invoke-ManifestTool $before $after @('-AllowNewChecks')
    Assert-ManifestTest ($result.Code -eq 0) ("A new check must pass with -AllowNewChecks (exit {0}): {1}" -f $result.Code, $result.Output)
    $result = Invoke-ManifestTool $after $before @('-AllowNewChecks')
    Assert-ManifestTest ($result.Code -eq 1) 'A missing check must still fail with -AllowNewChecks.'
    Write-Output 'PASS 9: new check allowed, missing check still rejected'

    # 10. Old/partial manifests without fixtures remain readable (fallback fixture state none).
    $oldDoc = [ordered]@{
        format = 'vlacky-check-manifest/1'
        version = 1
        commit = 'old'
        profiles = [ordered]@{ Full = @('s1') }
        totals = [ordered]@{ checks = 1; passed = 1; failed = 0 }
        suites = [ordered]@{
            s1 = [ordered]@{
                mode = 'full'
                count = 1
                passed = 1
                failed = 0
                groups = @('g1')
                labels = @('A')
                rawLabels = @()
                checks = @(@(0, 0, 0, -1))
            }
        }
    }
    $oldPath = Join-Path $tempRoot 'old-no-fixtures.json'
    [IO.File]::WriteAllText($oldPath, ($oldDoc | ConvertTo-Json -Depth 20 -Compress), [Text.UTF8Encoding]::new($false))
    $result = Invoke-ManifestTool $oldPath $oldPath
    Assert-ManifestTest ($result.Code -eq 0) ("A manifest without fixtures must still be readable and compare equal to itself (exit {0}): {1}" -f $result.Code, $result.Output)
    Write-Output 'PASS 10: manifest without fixtures remains readable'

    # 11. Negative: moving only a group-end fixture record between suites with zero check moves
    # must fail even with -AllowMoves (fixture relocation is tied to the whole group move).
    $before = Join-Path $tempRoot 'fixture-move-only-before.json'
    $after = Join-Path $tempRoot 'fixture-move-only-after.json'
    $s1Start = New-Fixture 'suite-start' 's1' 'suite-world'
    $s2Start = New-Fixture 'suite-start' 's2' 'suite-world'
    $gStart = New-Fixture 'group-start' 'g1' 'world-g1'
    $gEnd = New-Fixture 'group-end' 'g1' 'world-g1'
    $hStart = New-Fixture 'group-start' 'h1' 'world-h1'
    $hEnd = New-Fixture 'group-end' 'h1' 'world-h1'
    Write-Manifest $before @{
        s1 = New-SuiteDoc -Groups @('g1') -Labels @('A') -Checks @('0,0,0') -Fixtures @($s1Start, $gStart, $gEnd)
        s2 = New-SuiteDoc -Groups @('h1') -Labels @('B') -Checks @('0,0,0') -Fixtures @($s2Start, $hStart, $hEnd)
    }
    Write-Manifest $after @{
        s1 = New-SuiteDoc -Groups @('g1') -Labels @('A') -Checks @('0,0,0') -Fixtures @($s1Start, $gStart)
        s2 = New-SuiteDoc -Groups @('h1') -Labels @('B') -Checks @('0,0,0') -Fixtures @($s2Start, $hStart, $hEnd, $gEnd)
    }
    $result = Invoke-ManifestTool $before $after @('-AllowMoves', '-AllowFixtureChanges', '-AllowProfileChanges')
    Assert-ManifestTest ($result.Code -eq 1) ("Moving only a group-end fixture record with zero check moves must fail (exit {0})." -f $result.Code)
    Assert-ManifestTest ($result.Output -match 's1\|group-end\|g1' -or $result.Output -match 's2\|group-end\|g1') 'The untied group-end relocation must be reported.'
    Write-Output 'PASS 11: untied group-end fixture relocation is rejected'

    # 12. Negative: two suites exchanging pass/fail outcomes at unchanged locations (same group,
    # fixture and label) must stay fatal even with -AllowMoves.
    $before = Join-Path $tempRoot 'result-exchange-before.json'
    $after = Join-Path $tempRoot 'result-exchange-after.json'
    $exchangeFixturesS1 = @($s1Start, $gStart, $gEnd)
    $exchangeFixturesS2 = @($s2Start, $gStart, $gEnd)
    Write-Manifest $before @{
        s1 = New-SuiteDoc -Groups @('g1') -Labels @('same') -Checks @('0,0,0') -Fixtures $exchangeFixturesS1
        s2 = New-SuiteDoc -Groups @('g1') -Labels @('same') -Checks @('0,0,1') -Fixtures $exchangeFixturesS2
    }
    Write-Manifest $after @{
        s1 = New-SuiteDoc -Groups @('g1') -Labels @('same') -Checks @('0,0,1') -Fixtures $exchangeFixturesS1
        s2 = New-SuiteDoc -Groups @('g1') -Labels @('same') -Checks @('0,0,0') -Fixtures $exchangeFixturesS2
    }
    $result = Invoke-ManifestTool $before $after @('-AllowMoves')
    Assert-ManifestTest ($result.Code -eq 1) ("Exchanging pass/fail outcomes between suites with unchanged locations must fail even with -AllowMoves (exit {0})." -f $result.Code)
    Assert-ManifestTest ($result.Output -match 's1:' -and $result.Output -match 's2:' -and $result.Output -match 'pass' -and $result.Output -match 'fail') 'Result changes at unchanged locations must be reported for both suites.'
    Write-Output 'PASS 12: pass/fail exchange at unchanged locations stays fatal'

    # 13. Negative: a lone empty-group group-end fixture cannot move between suites under
    # -AllowMoves without a corresponding check move or a complete group-start/group-end block.
    $before = Join-Path $tempRoot 'empty-group-before.json'
    $after = Join-Path $tempRoot 'empty-group-after.json'
    $emptyEnd = New-Fixture 'group-end' 'empty' 'world-empty'
    Write-Manifest $before @{
        s1 = New-SuiteDoc -Groups @('g1') -Labels @('A') -Checks @('0,0,0') -Fixtures @($s1Start, $gStart, $gEnd, $emptyEnd)
        s2 = New-SuiteDoc -Groups @('h1') -Labels @('B') -Checks @('0,0,0') -Fixtures @($s2Start, $hStart, $hEnd)
    }
    Write-Manifest $after @{
        s1 = New-SuiteDoc -Groups @('g1') -Labels @('A') -Checks @('0,0,0') -Fixtures @($s1Start, $gStart, $gEnd)
        s2 = New-SuiteDoc -Groups @('h1') -Labels @('B') -Checks @('0,0,0') -Fixtures @($s2Start, $hStart, $hEnd, $emptyEnd)
    }
    $result = Invoke-ManifestTool $before $after @('-AllowMoves', '-AllowFixtureChanges', '-AllowProfileChanges')
    Assert-ManifestTest ($result.Code -eq 1) ("A lone empty-group group-end relocation must fail even with -AllowMoves (exit {0})." -f $result.Code)
    Assert-ManifestTest ($result.Output -match 'group-end\|empty') 'The lone empty-group group-end relocation must be reported.'
    Write-Output 'PASS 13: lone empty-group group-end relocation is rejected'

    Write-Output ('Manifest tool checks passed: {0} assertions.' -f $script:checks)
} catch {
    $failedTest = $true
    Write-Output ('FAIL: ' + $_.Exception.Message)
} finally {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failedTest) { exit 1 }
exit 0
