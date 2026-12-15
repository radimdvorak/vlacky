<#
.SYNOPSIS
Sloučí manifesty kontrol ze sad nebo porovná dva manifesty kontrol (multiset, profily, fixtury).

.DESCRIPTION
Režim sloučení:
  tools/test-manifest.ps1 -Merge <adresář> -Out <soubor.json>
  Spojí soubory <sada>.json zapsané sadami přes VLACKY_CHECK_MANIFEST do jednoho manifestu.

Režim porovnání:
  tools/test-manifest.ps1 -Before <pred.json> -After <po.json> [-Remap "view=astronomy"] [-AllowMoves]
  Porovná multiset kontrol podle identity (sada, skupina, stav fixtury, normalizovaný label)
  po sadách i globálně (klíče case-sensitive/ordinal), počty kontrol, profily, podpisy fixtur
  (klíč fixtury zahrnuje sadu, fázi, skupinu a pořadí) a nahlásí kontroly, které změnily sadu.
  Změny skupiny uvnitř sady, změny podpisů group-start/group-end a změny režimu sady jsou vždy
  chybou a vždy se vypíšou. Nenulový exit při rozdílu, který není povolený přemapováním sad
  (-Remap) nebo přepínačem -AllowMoves (povolí přesun kontrol mezi sadami při shodném globálním
  multisetu a přesun fixtur skupiny jen jako celého bloku spolu s přesunem kontrol dané skupiny;
  změny výsledků na nezměněných místech a přesun jen části fixtur jsou vždy chybou). Starší manifesty formátu
  vlacky-check-manifest/1 zůstávají čitelné: bez fixtur se použije stav 'none', bez skupin
  náhradní jméno skupiny.

.PARAMETER Merge
Adresář s manifesty jednotlivých sad (JSON od VLACKY_CHECK_MANIFEST).

.PARAMETER Out
Cesta výstupního sloučeného manifestu.

.PARAMETER Before
Původní manifest (formát vlacky-check-manifest/1).

.PARAMETER After
Nový manifest (formát vlacky-check-manifest/1).

.PARAMETER Remap
Přemapování sady ve starším manifestu, např. "view=astronomy" (více oddělte středníkem nebo více hodnotami).
Používá se před porovnáním; přesuny jen části sady řeší -AllowMoves a globální multiset.

.PARAMETER AllowMoves
Povolí změnu příslušnosti kontrol k sadám, pokud globální multiset labelů a výsledků sedí.

.PARAMETER AllowFixtureChanges
Nenulový exit nezpůsobí rozdíl strukturálních suitových fixtur (suite-start); změny fixtur
group-start/group-end jsou vždy chybou a vypíšou se celé.

.PARAMETER AllowProfileChanges
Nenulový exit nezpůsobí rozdíl profilů (stále se vypíše).

.PARAMETER AllowNewChecks
Povolí nové kontroly a nové sady (stále se vypíšou). Chybějící nebo změněné kontroly
a změny fixtur/skupin/režimu jsou i s tímto přepínačem chybou.
#>
[CmdletBinding()]
param(
    [string]$Merge,
    [string]$Out,
    [string]$Before,
    [string]$After,
    [string[]]$Remap = @(),
    [switch]$AllowMoves,
    [switch]$AllowFixtureChanges,
    [switch]$AllowProfileChanges,
    [switch]$AllowNewChecks
)

$ErrorActionPreference = 'Stop'
$script:SampleLimit = 25
# Stejná pravidla jako NORMALIZATION_RULES v tests/check_manifest.gd. Aplikují se
# při čtení manifestu, takže starší uložené manifesty jde porovnat i po přidání pravidla.
$script:NormalizationRules = @(
    @('median [-+]?[0-9]+(?:\.[0-9]+)? us', 'median <num> us'),
    @('got [-+]?[0-9]+(?:\.[0-9]+)? ms', 'got <num> ms'),
    @('wall [0-9]+ ms', 'wall <num> ms'),
    @('limit [0-9]+, wall', 'limit <num>, wall'),
    @('in [-+]?[0-9]+(?:\.[0-9]+)? s real', 'in <num> s real'),
    @('bound [0-9]+, about', 'bound <num>, about'),
    @('evaluates [0-9]+ ephemeris samples', 'evaluates <num> ephemeris samples'),
    @('x100 clock runs [0-9]+ body updates', 'x100 clock runs <num> body updates'),
    @('in 60 steps \(got [0-9]+\)', 'in 60 steps (got <num>)'),
    @('rebuilds [0-9]+ times in 40 steps', 'rebuilds <num> times in 40 steps'),
    @('no new ephemeris \(got [0-9]+\)', 'no new ephemeris (got <num>)'),
    @('evaluates no ephemeris \(got [0-9]+\)', 'evaluates no ephemeris (got <num>)'),
    @('inside the real window \(got [0-9]+\)', 'inside the real window (got <num>)'),
    @('stays throttled \(got [0-9]+\)', 'stays throttled (got <num>)'),
    @('next pair \(got [0-9]+\)', 'next pair (got <num>)'),
    @('quickly \([0-9]+ ms\)', 'quickly (<num> ms)'),
    @('finishes \([0-9]+ ms\)', 'finishes (<num> ms)'),
    @('@Node2D@[0-9]+:<Node2D#[0-9]+>', '@Node2D:<Node2D>'),
    @('in place \([0-9]+ creates, [0-9]+ updates\)', 'in place (<num> creates, <num> updates)'),
    @('\(snapshot \{.*\}\)', '(snapshot <state>)'),
    @('advances with the travelled distance \([0-9.]+ -> [0-9.]+\)', 'advances with the travelled distance (<num> -> <num>)'),
    @('DTO bob \(peak [0-9.]+ m\)', 'DTO bob (peak <num> m)'),
    @('full strength \(residual [0-9.]+ m\)', 'full strength (residual <num> m)'),
    @('\(max slots seen [0-9]+\)', '(max slots seen <num>)'),
    @('JD forward \(count [0-9]+, step [0-9.]+ s\)', 'JD forward (count <num>, step <num> s)'),
    @('no synchronous sun_events \(sync count [0-9]+, warm-up [0-9]+\)', 'no synchronous sun_events (sync count <num>, warm-up <num>)'),
    @('\(@Button@[0-9]+\)', '(@Button@<num>)'),
    @('\(\[[0-9]+, [0-9]+, [0-9]+\] -> \[[0-9]+, [0-9]+, [0-9]+\]\)', '(<lods> -> <lods>)'),
    @('box-style cache stays within its limit \([0-9]+\)', 'box-style cache stays within its limit (<num>)'),
    @('\(id [0-9]+ -> [0-9]+\)', '(id <num> -> <num>)'),
    @('never the same piece twice in a row \([0-9]+ of 100\)', 'never the same piece twice in a row (<num> of 100)')
)

function Normalize-ManifestLabel([string]$label) {
    $normalized = $label
    foreach ($rule in $script:NormalizationRules) {
        $normalized = [regex]::Replace($normalized, $rule[0], $rule[1])
    }
    return $normalized
}

function New-OrdinalMap {
    return [hashtable]::new([StringComparer]::Ordinal)
}

function Write-SampleList([string]$title, $items) {
    $list = @($items)
    if ($list.Count -eq 0) { return }
    Write-Output ("--- {0} ({1}) ---" -f $title, $list.Count)
    $shown = [Math]::Min($list.Count, $script:SampleLimit)
    for ($i = 0; $i -lt $shown; $i++) { Write-Output ('  ' + [string]$list[$i]) }
    if ($list.Count -gt $shown) { Write-Output ('  ... a další ' + ($list.Count - $shown) + ' (zkráceno)') }
}

function ConvertTo-JsonString([string]$text) {
    $escaped = $text.Replace('\', '\\').Replace('"', '\"').Replace("`n", '\n').Replace("`r", '\r').Replace("`t", '\t')
    return '"' + $escaped + '"'
}

function Get-ShortTextHash([string]$text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($text)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLowerInvariant().Substring(0, 12)
    } finally {
        $sha.Dispose()
    }
}

function Get-CheckKey([string]$group, [string]$fixtureId, [string]$label) {
    return $group + [char]0 + $fixtureId + [char]0 + $label
}

function Format-CheckEntry([string]$suiteName, $entry) {
    $prefix = if ([string]::IsNullOrEmpty($suiteName)) { '' } else { $suiteName + ': ' }
    return ("{0}{1} [skupina {2}, fixtura {3}]" -f $prefix, $entry.Label, $entry.Group, $entry.Fixture)
}

function Get-CanonicalValue($value) {
    if ($null -eq $value) { return 'null' }
    if ($value -is [System.Collections.IDictionary]) {
        $parts = [Collections.Generic.List[string]]::new()
        $keys = @($value.Keys | ForEach-Object { [string]$_ } | Sort-Object -CaseSensitive)
        foreach ($key in $keys) {
            $parts.Add((ConvertTo-JsonString $key) + ':' + (Get-CanonicalValue $value[$key]))
        }
        return '{' + ($parts -join ',') + '}'
    }
    if ($value -is [System.Management.Automation.PSCustomObject]) {
        $parts = [Collections.Generic.List[string]]::new()
        $props = @($value.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object -CaseSensitive)
        foreach ($key in $props) {
            $prop = $value.PSObject.Properties[$key]
            $parts.Add((ConvertTo-JsonString $key) + ':' + (Get-CanonicalValue $prop.Value))
        }
        return '{' + ($parts -join ',') + '}'
    }
    if ($value -is [System.Collections.IEnumerable] -and -not ($value -is [string])) {
        $items = [Collections.Generic.List[string]]::new()
        foreach ($item in $value) { $items.Add((Get-CanonicalValue $item)) }
        return '[' + ($items -join ',') + ']'
    }
    if ($value -is [string]) { return (ConvertTo-JsonString $value) }
    if ($value -is [bool]) { if ($value) { return 'true' } else { return 'false' } }
    if ($value -is [int] -or $value -is [long]) { return [string]$value }
    if ($value -is [double] -or $value -is [float] -or $value -is [decimal]) {
        return ([double]$value).ToString('R', [Globalization.CultureInfo]::InvariantCulture)
    }
    return (ConvertTo-JsonString ([string]$value))
}

function Get-ProfilesCanonical($profiles) {
    if ($null -eq $profiles) { return 'null' }
    $parts = [Collections.Generic.List[string]]::new()
    $names = @($profiles.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object -CaseSensitive)
    foreach ($name in $names) {
        $suites = @($profiles.PSObject.Properties[$name].Value | ForEach-Object { [string]$_ } | Sort-Object -CaseSensitive)
        $parts.Add((ConvertTo-JsonString $name) + ':[' + (($suites | ForEach-Object { ConvertTo-JsonString $_ }) -join ',') + ']')
    }
    return '{' + ($parts -join ',') + '}'
}

function Get-ProfileDiffLines($beforeProfiles, $afterProfiles, $remap = $null) {
    $lines = [Collections.Generic.List[string]]::new()
    $beforeNames = @()
    $afterNames = @()
    if ($null -ne $beforeProfiles) { $beforeNames = @($beforeProfiles.PSObject.Properties | ForEach-Object { $_.Name }) }
    if ($null -ne $afterProfiles) { $afterNames = @($afterProfiles.PSObject.Properties | ForEach-Object { $_.Name }) }
    foreach ($name in @($beforeNames | Sort-Object -CaseSensitive)) {
        if ($afterNames -cnotcontains $name) { $lines.Add("Profil '$name' jen v před"); continue }
        $beforeSuites = @($beforeProfiles.PSObject.Properties[$name].Value | ForEach-Object {
            $suiteName = [string]$_
            if ($remap -and $remap.ContainsKey($suiteName)) { $suiteName = [string]$remap[$suiteName] }
            $suiteName
        })
        $afterSuites = @($afterProfiles.PSObject.Properties[$name].Value | ForEach-Object { [string]$_ })
        foreach ($suite in @($beforeSuites | Sort-Object -CaseSensitive)) {
            if ($afterSuites -cnotcontains $suite) { $lines.Add("Profil '$name': chybí sada '$suite'") }
        }
        foreach ($suite in @($afterSuites | Sort-Object -CaseSensitive)) {
            if ($beforeSuites -cnotcontains $suite) { $lines.Add("Profil '$name': nová sada '$suite'") }
        }
    }
    foreach ($name in @($afterNames | Sort-Object -CaseSensitive)) {
        if ($beforeNames -cnotcontains $name) { $lines.Add("Profil '$name' jen v po") }
    }
    return $lines
}

function Read-ManifestDocument([string]$path) {
    if (-not [IO.File]::Exists($path)) { throw "Soubor manifestu neexistuje: $path" }
    $text = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    $doc = $text | ConvertFrom-Json
    if ($null -eq $doc -or $null -eq $doc.format) { throw "Soubor není manifest kontrol: $path" }
    return $doc
}

function Merge-SuiteManifests([string]$directory, [string]$outputPath) {
    if (-not [IO.Directory]::Exists($directory)) { throw "Adresář manifestů neexistuje: $directory" }
    $files = @(Get-ChildItem -LiteralPath $directory -Filter '*.json' -File | Sort-Object Name)
    if ($files.Count -eq 0) { throw "V adresáři nejsou žádné manifesty sad: $directory" }
    $suites = [ordered]@{}
    $profiles = $null
    $profilesCanonical = $null
    $commit = $null
    $commitSet = $false
    $totalChecks = 0
    $totalPassed = 0
    $totalFailed = 0
    foreach ($file in $files) {
        $doc = Read-ManifestDocument $file.FullName
        if ([string]$doc.format -ne 'vlacky-check-manifest-suite/1') {
            throw ("Soubor {0} není manifest sady (format={1})" -f $file.Name, [string]$doc.format)
        }
        $suiteName = [string]$doc.suite
        if ([string]::IsNullOrEmpty($suiteName)) { throw "Manifest $($file.Name) nemá název sady" }
        if ($suites.Contains($suiteName)) { throw "Duplicitní sada v adresáři: $suiteName" }
        $fileProfiles = Get-ProfilesCanonical $doc.profiles
        if ($null -eq $profiles) {
            $profiles = $doc.profiles
            $profilesCanonical = $fileProfiles
        } elseif ($fileProfiles -ne $profilesCanonical) {
            throw "Manifesty sad mají rozdílné mapování profilů (sada $suiteName)"
        }
        if (-not $commitSet) {
            $commit = $doc.commit
            $commitSet = $true
        } elseif ([string]$doc.commit -ne [string]$commit) {
            throw "Manifesty sad mají rozdílný commit ($suiteName)"
        }
        $entry = [ordered]@{
            mode = [string]$doc.mode
            count = [int]$doc.count
            passed = [int]$doc.passed
            failed = [int]$doc.failed
            groups = @($doc.groups)
            labels = @($doc.labels)
            rawLabels = @($doc.rawLabels)
            checks = @($doc.checks)
            fixtures = @($doc.fixtures)
        }
        if ($entry.checks.Count -ne $entry.count) {
            throw ("Manifest sady {0} má count={1}, ale {2} položek checks" -f $suiteName, $entry.count, $entry.checks.Count)
        }
        $suites[$suiteName] = $entry
        $totalChecks += $entry.count
        $totalPassed += $entry.passed
        $totalFailed += $entry.failed
    }
    $orderedProfiles = [ordered]@{}
    if ($null -ne $profiles) {
        foreach ($name in @($profiles.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object -CaseSensitive)) {
            $orderedProfiles[$name] = @($profiles.PSObject.Properties[$name].Value | ForEach-Object { [string]$_ })
        }
    }
    $merged = [ordered]@{
        format = 'vlacky-check-manifest/1'
        version = 1
        commit = $commit
        profiles = $orderedProfiles
        totals = [ordered]@{ checks = $totalChecks; passed = $totalPassed; failed = $totalFailed }
        suites = $suites
    }
    $json = $merged | ConvertTo-Json -Depth 40 -Compress
    $outDir = Split-Path -Parent $outputPath
    if ($outDir -and -not [IO.Directory]::Exists($outDir)) { [IO.Directory]::CreateDirectory($outDir) | Out-Null }
    [IO.File]::WriteAllText($outputPath, $json, [Text.UTF8Encoding]::new($false))
    Write-Output ("Sloučeno {0} sad, {1} kontrol ({2} pass, {3} fail) -> {4}" -f $suites.Count, $totalChecks, $totalPassed, $totalFailed, $outputPath)
}

function Get-FixtureSignatureCanonical($fixture) {
    $signature = [ordered]@{}
    foreach ($prop in $fixture.PSObject.Properties) {
        if ($prop.Name -eq 'stage' -or $prop.Name -eq 'group') { continue }
        $signature[$prop.Name] = $prop.Value
    }
    return (Get-CanonicalValue $signature)
}

function Get-SuiteFixtureState($suiteDoc) {
    $groups = New-OrdinalMap
    $suiteId = $null
    $fixtures = @()
    if ($null -ne $suiteDoc.PSObject.Properties['fixtures']) { $fixtures = @($suiteDoc.fixtures) }
    foreach ($fixture in $fixtures) {
        if ($null -eq $fixture) { continue }
        $stage = [string]$fixture.stage
        if ($stage -eq 'suite-start' -and $null -eq $suiteId) {
            $suiteId = Get-ShortTextHash (Get-FixtureSignatureCanonical $fixture)
        } elseif ($stage -eq 'group-start') {
            $group = [string]$fixture.group
            if (-not $groups.ContainsKey($group)) {
                $groups[$group] = Get-ShortTextHash (Get-FixtureSignatureCanonical $fixture)
            }
        }
    }
    if ($null -eq $suiteId) { $suiteId = 'none' }
    return [pscustomobject]@{ Suite = $suiteId; Groups = $groups }
}

function Get-SuiteStats($suiteDoc) {
    $labels = @()
    if ($null -ne $suiteDoc.PSObject.Properties['labels']) { $labels = @($suiteDoc.labels) }
    $groups = @()
    if ($null -ne $suiteDoc.PSObject.Properties['groups']) { $groups = @($suiteDoc.groups) }
    $checks = @()
    if ($null -ne $suiteDoc.PSObject.Properties['checks']) { $checks = @($suiteDoc.checks) }
    $fixtureState = Get-SuiteFixtureState $suiteDoc
    $stats = New-OrdinalMap
    foreach ($check in $checks) {
        $groupIndex = [int]$check[0]
        $group = if ($groupIndex -ge 0 -and $groupIndex -lt $groups.Count) { [string]$groups[$groupIndex] } else { '(neznamá skupina)' }
        $labelIndex = [int]$check[1]
        $label = Normalize-ManifestLabel ([string]$labels[$labelIndex])
        $fixtureId = if ($fixtureState.Groups.ContainsKey($group)) { $fixtureState.Groups[$group] } else { $fixtureState.Suite }
        $key = Get-CheckKey $group $fixtureId $label
        $failed = ([int]$check[2] -ne 0)
        if (-not $stats.ContainsKey($key)) {
            $stats[$key] = [pscustomobject]@{ Label = $label; Group = $group; Fixture = $fixtureId; Total = 0; Pass = 0; Fail = 0 }
        }
        $entry = $stats[$key]
        $entry.Total++
        if ($failed) { $entry.Fail++ } else { $entry.Pass++ }
    }
    return $stats
}

function Merge-SuiteStats($target, $source) {
    foreach ($key in $source.Keys) {
        if (-not $target.ContainsKey($key)) {
            $target[$key] = [pscustomobject]@{ Label = $source[$key].Label; Group = $source[$key].Group; Fixture = $source[$key].Fixture; Total = 0; Pass = 0; Fail = 0 }
        }
        $entry = $target[$key]
        $entry.Total += $source[$key].Total
        $entry.Pass += $source[$key].Pass
        $entry.Fail += $source[$key].Fail
    }
}

function Get-LabelGroupCounts($stats) {
    $result = New-OrdinalMap
    foreach ($entry in $stats.Values) {
        if (-not $result.ContainsKey($entry.Label)) { $result[$entry.Label] = New-OrdinalMap }
        $groups = $result[$entry.Label]
        if (-not $groups.ContainsKey($entry.Group)) { $groups[$entry.Group] = 0 }
        $groups[$entry.Group] = [int]$groups[$entry.Group] + [int]$entry.Total
    }
    return $result
}

function Get-GroupCountString($groupsTable) {
    $parts = @()
    foreach ($name in @($groupsTable.Keys | Sort-Object -CaseSensitive)) {
        $parts += ("{0}:{1}" -f [string]$name, [int]$groupsTable[$name])
    }
    return ($parts -join ',')
}

function Get-GlobalStats($suiteStats) {
    $global = New-OrdinalMap
    foreach ($suiteName in $suiteStats.Keys) {
        $stats = $suiteStats[$suiteName]
        foreach ($key in $stats.Keys) {
            if (-not $global.ContainsKey($key)) {
                $global[$key] = [pscustomobject]@{ Label = $stats[$key].Label; Group = $stats[$key].Group; Fixture = $stats[$key].Fixture; Total = 0; Pass = 0; Fail = 0 }
            }
            $global[$key].Total += $stats[$key].Total
            $global[$key].Pass += $stats[$key].Pass
            $global[$key].Fail += $stats[$key].Fail
        }
    }
    return $global
}

function Get-SuiteMap($doc) {
    if ([string]$doc.format -ne 'vlacky-check-manifest/1') {
        throw ("Očekávám manifest formátu vlacky-check-manifest/1, dostal jsem {0}" -f [string]$doc.format)
    }
    $suites = New-OrdinalMap
    if ($null -ne $doc.suites) {
        foreach ($prop in $doc.suites.PSObject.Properties) { $suites[[string]$prop.Name] = $prop.Value }
    }
    return $suites
}

function Get-FixtureMap($doc, $remap = $null) {
    $map = New-OrdinalMap
    $suites = Get-SuiteMap $doc
    foreach ($suiteName in @($suites.Keys | Sort-Object -CaseSensitive)) {
        $suiteDoc = $suites[$suiteName]
        $effectiveSuite = $suiteName
        if ($remap -and $remap.ContainsKey($suiteName)) { $effectiveSuite = [string]$remap[$suiteName] }
        $occurrences = New-OrdinalMap
        $fixtures = @()
        if ($null -ne $suiteDoc.PSObject.Properties['fixtures']) { $fixtures = @($suiteDoc.fixtures) }
        foreach ($fixture in $fixtures) {
            if ($null -eq $fixture) { continue }
            $stage = [string]$fixture.stage
            $group = [string]$fixture.group
            if ($stage -eq 'suite-start' -and $remap -and $remap.ContainsKey($group)) { $group = [string]$remap[$group] }
            $base = $effectiveSuite + '|' + $stage + '|' + $group
            $index = 0
            if ($occurrences.ContainsKey($base)) { $index = $occurrences[$base] }
            $occurrences[$base] = $index + 1
            $key = $base + '|' + $index
            $signature = [ordered]@{}
            foreach ($prop in $fixture.PSObject.Properties) {
                if ($prop.Name -eq 'stage' -or $prop.Name -eq 'group') { continue }
                $signature[$prop.Name] = $prop.Value
            }
            $map[$key] = $signature
        }
    }
    return $map
}

function Get-FixtureRecordList($doc, $remap = $null) {
    $records = [Collections.Generic.List[object]]::new()
    $suites = Get-SuiteMap $doc
    foreach ($suiteName in @($suites.Keys | Sort-Object -CaseSensitive)) {
        $suiteDoc = $suites[$suiteName]
        $effectiveSuite = $suiteName
        if ($remap -and $remap.ContainsKey($suiteName)) { $effectiveSuite = [string]$remap[$suiteName] }
        $occurrences = New-OrdinalMap
        $fixtures = @()
        if ($null -ne $suiteDoc.PSObject.Properties['fixtures']) { $fixtures = @($suiteDoc.fixtures) }
        foreach ($fixture in $fixtures) {
            if ($null -eq $fixture) { continue }
            $stage = [string]$fixture.stage
            $group = [string]$fixture.group
            if ($stage -eq 'suite-start' -and $remap -and $remap.ContainsKey($group)) { $group = [string]$remap[$group] }
            $base = $effectiveSuite + '|' + $stage + '|' + $group
            $index = 0
            if ($occurrences.ContainsKey($base)) { $index = $occurrences[$base] }
            $occurrences[$base] = $index + 1
            $key = $base + '|' + $index
            $signature = [ordered]@{}
            foreach ($prop in $fixture.PSObject.Properties) {
                if ($prop.Name -eq 'stage' -or $prop.Name -eq 'group') { continue }
                $signature[$prop.Name] = $prop.Value
            }
            $canonical = Get-FixtureSignatureCanonical $fixture
            $records.Add([pscustomobject]@{ Key = $key; Suite = $effectiveSuite; Stage = $stage; Group = $group; Index = $index; Signature = $signature; Canonical = $canonical })
        }
    }
    return $records.ToArray()
}

function Get-GroupCheckSuites($suiteStats) {
    $result = New-OrdinalMap
    foreach ($suiteName in $suiteStats.Keys) {
        $stats = $suiteStats[$suiteName]
        foreach ($key in $stats.Keys) {
            $group = [string]$stats[$key].Group
            if (-not $result.ContainsKey($group)) { $result[$group] = New-OrdinalMap }
            if (-not $result[$group].ContainsKey($suiteName)) { $result[$group][$suiteName] = 0 }
            $result[$group][$suiteName] = [int]$result[$group][$suiteName] + [int]$stats[$key].Total
        }
    }
    return $result
}

# -AllowMoves may relocate a group's fixtures only as a whole block (all group-start/group-end
# records of that group, same stage/occurrence/signature) together with the group itself:
# if the group has checks, all its checks must have moved from the old suite to the new suite.
# Moving only a group-end record, or relocating fixtures with no corresponding group move, fails.
function Test-FixtureBlockMovedWhole($beforeRecords, $afterRecords, [string]$group, [string]$fromSuite, [string]$toSuite) {
    $before = @($beforeRecords | Where-Object { ($_.Stage -eq 'group-start' -or $_.Stage -eq 'group-end') -and $_.Group -ceq $group })
    $after = @($afterRecords | Where-Object { ($_.Stage -eq 'group-start' -or $_.Stage -eq 'group-end') -and $_.Group -ceq $group })
    if ($before.Count -eq 0 -or $after.Count -eq 0) { return $false }
    $beforeSuites = @($before | ForEach-Object { [string]$_.Suite } | Sort-Object -Unique -CaseSensitive)
    $afterSuites = @($after | ForEach-Object { [string]$_.Suite } | Sort-Object -Unique -CaseSensitive)
    if ($beforeSuites.Count -ne 1 -or $beforeSuites[0] -cne $fromSuite) { return $false }
    if ($afterSuites.Count -ne 1 -or $afterSuites[0] -cne $toSuite) { return $false }
    $beforeParts = @($before | ForEach-Object { ("{0}|{1}|{2}" -f $_.Stage, $_.Index, $_.Canonical) } | Sort-Object -CaseSensitive)
    $afterParts = @($after | ForEach-Object { ("{0}|{1}|{2}" -f $_.Stage, $_.Index, $_.Canonical) } | Sort-Object -CaseSensitive)
    if ($beforeParts.Count -ne $afterParts.Count) { return $false }
    for ($i = 0; $i -lt $beforeParts.Count; $i++) {
        if ([string]$beforeParts[$i] -cne [string]$afterParts[$i]) { return $false }
    }
    return $true
}

function Compare-FixtureMaps($beforeMap, $afterMap) {
    $lines = [Collections.Generic.List[string]]::new()
    $keys = @(@($beforeMap.Keys) + @($afterMap.Keys) | Sort-Object -Unique -CaseSensitive)
    foreach ($key in $keys) {
        if (-not $beforeMap.ContainsKey($key)) { $lines.Add("Fixtura '$key' je jen v po"); continue }
        if (-not $afterMap.ContainsKey($key)) { $lines.Add("Fixtura '$key' chybí v po"); continue }
        $beforeSig = $beforeMap[$key]
        $afterSig = $afterMap[$key]
        if ((Get-CanonicalValue $beforeSig) -eq (Get-CanonicalValue $afterSig)) { continue }
        $fields = [Collections.Generic.List[string]]::new()
        $beforeNames = @()
        if ($beforeSig -is [System.Collections.IDictionary]) { $beforeNames = @($beforeSig.Keys | ForEach-Object { [string]$_ }) }
        else { $beforeNames = @($beforeSig.PSObject.Properties | ForEach-Object { $_.Name }) }
        $afterNames = @()
        if ($afterSig -is [System.Collections.IDictionary]) { $afterNames = @($afterSig.Keys | ForEach-Object { [string]$_ }) }
        else { $afterNames = @($afterSig.PSObject.Properties | ForEach-Object { $_.Name }) }
        foreach ($name in @(@($beforeNames) + @($afterNames) | Sort-Object -Unique -CaseSensitive)) {
            $b = if ($beforeNames -ccontains $name) {
                $bv = if ($beforeSig -is [System.Collections.IDictionary]) { $beforeSig[$name] } else { $beforeSig.PSObject.Properties[$name].Value }
                Get-CanonicalValue $bv
            } else { '<chybí>' }
            $a = if ($afterNames -ccontains $name) {
                $av = if ($afterSig -is [System.Collections.IDictionary]) { $afterSig[$name] } else { $afterSig.PSObject.Properties[$name].Value }
                Get-CanonicalValue $av
            } else { '<chybí>' }
            if ($b -cne $a) { $fields.Add("$name`: $b -> $a") }
        }
        $lines.Add("Fixtura '$key' se změnila: " + ($fields -join '; '))
    }
    return $lines
}

function Compare-Manifests([string]$beforePath, [string]$afterPath, [string[]]$remapSpecs) {
    $beforeDoc = Read-ManifestDocument $beforePath
    $afterDoc = Read-ManifestDocument $afterPath
    $beforeSuites = Get-SuiteMap $beforeDoc
    $afterSuites = Get-SuiteMap $afterDoc

    $remap = New-OrdinalMap
    foreach ($spec in $remapSpecs) {
        if ([string]::IsNullOrWhiteSpace($spec)) { continue }
        foreach ($pair in ($spec -split ';')) {
            if ([string]::IsNullOrWhiteSpace($pair)) { continue }
            $parts = $pair -split '=', 2
            if ($parts.Count -ne 2 -or [string]::IsNullOrWhiteSpace($parts[0]) -or [string]::IsNullOrWhiteSpace($parts[1])) {
                throw "Neplatné -Remap '$pair' (čekám stará=nová)"
            }
            $remap[$parts[0].Trim()] = $parts[1].Trim()
        }
    }

    $beforeStats = New-OrdinalMap
    $beforeModes = New-OrdinalMap
    foreach ($name in $beforeSuites.Keys) {
        $target = $name
        if ($remap.ContainsKey($name)) { $target = $remap[$name] }
        if (-not $beforeStats.ContainsKey($target)) { $beforeStats[$target] = New-OrdinalMap }
        Merge-SuiteStats $beforeStats[$target] (Get-SuiteStats $beforeSuites[$name])
        $beforeModes[$target] = [string]$beforeSuites[$name].mode
    }
    $afterStats = New-OrdinalMap
    $afterModes = New-OrdinalMap
    foreach ($name in $afterSuites.Keys) {
        $afterStats[$name] = Get-SuiteStats $afterSuites[$name]
        $afterModes[$name] = [string]$afterSuites[$name].mode
    }

    $beforeTotal = 0
    $beforePass = 0
    $beforeFail = 0
    foreach ($name in $beforeStats.Keys) {
        foreach ($label in $beforeStats[$name].Keys) {
            $beforeTotal += $beforeStats[$name][$label].Total
            $beforePass += $beforeStats[$name][$label].Pass
            $beforeFail += $beforeStats[$name][$label].Fail
        }
    }
    $afterTotal = 0
    $afterPass = 0
    $afterFail = 0
    foreach ($name in $afterStats.Keys) {
        foreach ($label in $afterStats[$name].Keys) {
            $afterTotal += $afterStats[$name][$label].Total
            $afterPass += $afterStats[$name][$label].Pass
            $afterFail += $afterStats[$name][$label].Fail
        }
    }

    Write-Output ("Porovnání manifestů: {0} -> {1}" -f $beforePath, $afterPath)
    Write-Output ("Commity: před={0}, po={1}" -f [string]$beforeDoc.commit, [string]$afterDoc.commit)
    $countDiff = $afterTotal - $beforeTotal
    Write-Output ("Počty kontrol: před {0} ({1} pass, {2} fail), po {3} ({4} pass, {5} fail), rozdíl {6}" -f $beforeTotal, $beforePass, $beforeFail, $afterTotal, $afterPass, $afterFail, ('{0:+0;-0;0}' -f $countDiff))
    $countProblem = ($countDiff -ne 0 -or $beforePass -ne $afterPass -or $beforeFail -ne $afterFail)

    $perSuiteMissing = [Collections.Generic.List[string]]::new()
    $perSuiteNew = [Collections.Generic.List[string]]::new()
    $perSuiteChanged = [Collections.Generic.List[string]]::new()
    $groupChanged = [Collections.Generic.List[string]]::new()
    $suiteCountLines = [Collections.Generic.List[string]]::new()
    $modeChanges = [Collections.Generic.List[string]]::new()

    $allSuites = @(@($beforeStats.Keys) + @($afterStats.Keys) | Sort-Object -Unique -CaseSensitive)
    foreach ($suiteName in $allSuites) {
        $inBefore = $beforeStats.ContainsKey($suiteName)
        $inAfter = $afterStats.ContainsKey($suiteName)
        if ($inBefore -and -not $inAfter) { $perSuiteMissing.Add("Celá sada '$suiteName' chybí v po"); continue }
        if ($inAfter -and -not $inBefore) { $perSuiteNew.Add("Celá sada '$suiteName' je jen v po"); continue }
        if ($beforeModes[$suiteName] -cne $afterModes[$suiteName]) {
            $modeChanges.Add(("{0}: {1} -> {2}" -f $suiteName, $beforeModes[$suiteName], $afterModes[$suiteName]))
        }
        $bs = $beforeStats[$suiteName]
        $as = $afterStats[$suiteName]
        $beforeSuiteTotal = 0
        $afterSuiteTotal = 0
        foreach ($key in $bs.Keys) { $beforeSuiteTotal += $bs[$key].Total }
        foreach ($key in $as.Keys) { $afterSuiteTotal += $as[$key].Total }
        if ($beforeSuiteTotal -ne $afterSuiteTotal) {
            $suiteCountLines.Add(("{0}: {1} -> {2} ({3})" -f $suiteName, $beforeSuiteTotal, $afterSuiteTotal, ('{0:+0;-0;0}' -f ($afterSuiteTotal - $beforeSuiteTotal))))
        }
        $keys = @(@($bs.Keys) + @($as.Keys) | Sort-Object -Unique -CaseSensitive)
        foreach ($key in $keys) {
            $b = if ($bs.ContainsKey($key)) { $bs[$key] } else { $null }
            $a = if ($as.ContainsKey($key)) { $as[$key] } else { $null }
            if ($null -eq $b) { $perSuiteNew.Add((Format-CheckEntry $suiteName $a)); continue }
            if ($null -eq $a) { $perSuiteMissing.Add((Format-CheckEntry $suiteName $b)); continue }
            if ($b.Total -ne $a.Total -or $b.Pass -ne $a.Pass -or $b.Fail -ne $a.Fail) {
                $perSuiteChanged.Add(("{0} [{1}x pass {2}/fail {3} -> {4}x pass {5}/fail {6}]" -f (Format-CheckEntry $suiteName $b), $b.Total, $b.Pass, $b.Fail, $a.Total, $a.Pass, $a.Fail))
            }
        }
        $beforeGroupMap = Get-LabelGroupCounts $bs
        $afterGroupMap = Get-LabelGroupCounts $as
        $labels = @(@($beforeGroupMap.Keys) + @($afterGroupMap.Keys) | Sort-Object -Unique -CaseSensitive)
        foreach ($label in $labels) {
            if (-not $beforeGroupMap.ContainsKey($label) -or -not $afterGroupMap.ContainsKey($label)) { continue }
            $bGroups = Get-GroupCountString $beforeGroupMap[$label]
            $aGroups = Get-GroupCountString $afterGroupMap[$label]
            if ($bGroups -cne $aGroups) {
                $groupChanged.Add(("{0}: {1} [{2} -> {3}]" -f $suiteName, $label, $bGroups, $aGroups))
            }
        }
    }

    $beforeGlobal = Get-GlobalStats $beforeStats
    $afterGlobal = Get-GlobalStats $afterStats
    $globalMissing = [Collections.Generic.List[string]]::new()
    $globalNew = [Collections.Generic.List[string]]::new()
    $globalChanged = [Collections.Generic.List[string]]::new()
    $allChecks = @(@($beforeGlobal.Keys) + @($afterGlobal.Keys) | Sort-Object -Unique -CaseSensitive)
    foreach ($key in $allChecks) {
        $b = if ($beforeGlobal.ContainsKey($key)) { $beforeGlobal[$key] } else { $null }
        $a = if ($afterGlobal.ContainsKey($key)) { $afterGlobal[$key] } else { $null }
        if ($null -eq $b) { $globalNew.Add((Format-CheckEntry '' $a)); continue }
        if ($null -eq $a) { $globalMissing.Add((Format-CheckEntry '' $b)); continue }
        if ($b.Total -ne $a.Total -or $b.Pass -ne $a.Pass -or $b.Fail -ne $a.Fail) {
            $globalChanged.Add(("{0} [{1}x pass {2}/fail {3} -> {4}x pass {5}/fail {6}]" -f (Format-CheckEntry '' $b), $b.Total, $b.Pass, $b.Fail, $a.Total, $a.Pass, $a.Fail))
        }
    }

    $beforeDist = New-OrdinalMap
    foreach ($suiteName in $beforeStats.Keys) {
        foreach ($key in $beforeStats[$suiteName].Keys) {
            if (-not $beforeDist.ContainsKey($key)) { $beforeDist[$key] = New-OrdinalMap }
            $beforeDist[$key][$suiteName] = $beforeStats[$suiteName][$key].Total
        }
    }
    $afterDist = New-OrdinalMap
    foreach ($suiteName in $afterStats.Keys) {
        foreach ($key in $afterStats[$suiteName].Keys) {
            if (-not $afterDist.ContainsKey($key)) { $afterDist[$key] = New-OrdinalMap }
            $afterDist[$key][$suiteName] = $afterStats[$suiteName][$key].Total
        }
    }
    $suiteMoves = [Collections.Generic.List[string]]::new()
    foreach ($key in $allChecks) {
        if (-not $beforeDist.ContainsKey($key) -or -not $afterDist.ContainsKey($key)) { continue }
        $beforeParts = @()
        foreach ($suiteName in @($beforeDist[$key].Keys | Sort-Object -CaseSensitive)) { $beforeParts += ("{0}:{1}" -f $suiteName, $beforeDist[$key][$suiteName]) }
        $afterParts = @()
        foreach ($suiteName in @($afterDist[$key].Keys | Sort-Object -CaseSensitive)) { $afterParts += ("{0}:{1}" -f $suiteName, $afterDist[$key][$suiteName]) }
        $bDist = $beforeParts -join ','
        $aDist = $afterParts -join ','
        if ($bDist -cne $aDist) {
            $entry = if ($afterGlobal.ContainsKey($key)) { $afterGlobal[$key] } else { $beforeGlobal[$key] }
            $suiteMoves.Add(("{0} [{1} -> {2}]" -f (Format-CheckEntry '' $entry), $bDist, $aDist))
        }
    }

    $profileDiff = @(Get-ProfileDiffLines $beforeDoc.profiles $afterDoc.profiles $remap)
    $beforeFixtureRecords = @(Get-FixtureRecordList $beforeDoc $remap)
    $afterFixtureRecords = @(Get-FixtureRecordList $afterDoc)
    $beforeFixtures = New-OrdinalMap
    foreach ($record in $beforeFixtureRecords) { $beforeFixtures[$record.Key] = $record.Signature }
    $afterFixtures = New-OrdinalMap
    foreach ($record in $afterFixtureRecords) { $afterFixtures[$record.Key] = $record.Signature }
    $fixtureDiff = @(Compare-FixtureMaps $beforeFixtures $afterFixtures)
    $groupFixtureChanged = @($fixtureDiff | Where-Object { $_ -match "^Fixtura '[^|]*\|(group-start|group-end)\|.* se změnila:" })
    $groupFixtureOther = @($fixtureDiff | Where-Object { $_ -match "^Fixtura '[^|]*\|(group-start|group-end)\|" -and $_ -notmatch " se změnila:" })
    $groupFixtureMoved = @()
    $groupFixtureDiff = @()
    if ($groupFixtureOther.Count -gt 0) {
        $relocationsAllowed = $false
        if ($AllowMoves) {
            $beforeByKey = New-OrdinalMap
            foreach ($record in $beforeFixtureRecords) { $beforeByKey[$record.Key] = $record }
            $afterByKey = New-OrdinalMap
            foreach ($record in $afterFixtureRecords) { $afterByKey[$record.Key] = $record }
            $missingGroupRecords = @($beforeFixtureRecords | Where-Object { ($_.Stage -eq 'group-start' -or $_.Stage -eq 'group-end') -and -not $afterByKey.ContainsKey($_.Key) })
            $newGroupRecords = @($afterFixtureRecords | Where-Object { ($_.Stage -eq 'group-start' -or $_.Stage -eq 'group-end') -and -not $beforeByKey.ContainsKey($_.Key) })
            $remainingNew = [Collections.ArrayList]::new()
            foreach ($record in $newGroupRecords) { $null = $remainingNew.Add($record) }
            $relocations = [Collections.Generic.List[object]]::new()
            $matched = $true
            foreach ($missingRecord in $missingGroupRecords) {
                $matchIndex = -1
                for ($i = 0; $i -lt $remainingNew.Count; $i++) {
                    $candidate = $remainingNew[$i]
                    if ([string]$candidate.Stage -ceq [string]$missingRecord.Stage -and [string]$candidate.Group -ceq [string]$missingRecord.Group -and [int]$candidate.Index -eq [int]$missingRecord.Index -and [string]$candidate.Canonical -ceq [string]$missingRecord.Canonical) {
                        $matchIndex = $i
                        break
                    }
                }
                if ($matchIndex -lt 0) { $matched = $false; break }
                $matchedRecord = $remainingNew[$matchIndex]
                $remainingNew.RemoveAt($matchIndex)
                if ([string]$matchedRecord.Suite -cne [string]$missingRecord.Suite) {
                    $relocations.Add([pscustomobject]@{ FromSuite = [string]$missingRecord.Suite; ToSuite = [string]$matchedRecord.Suite; Group = [string]$missingRecord.Group })
                } else {
                    $matched = $false
                    break
                }
            }
            if ($remainingNew.Count -gt 0 -or $relocations.Count -eq 0) { $matched = $false }
            if ($matched) {
                $groupCheckSuitesBefore = Get-GroupCheckSuites $beforeStats
                $groupCheckSuitesAfter = Get-GroupCheckSuites $afterStats
                $relocationsAllowed = $true
                foreach ($relocation in $relocations) {
                    if (-not (Test-FixtureBlockMovedWhole $beforeFixtureRecords $afterFixtureRecords $relocation.Group $relocation.FromSuite $relocation.ToSuite)) {
                        $relocationsAllowed = $false
                        break
                    }
                    $beforeSuites = @()
                    if ($groupCheckSuitesBefore.ContainsKey($relocation.Group)) {
                        $beforeSuites = @($groupCheckSuitesBefore[$relocation.Group].Keys | Sort-Object -CaseSensitive)
                    }
                    $afterSuites = @()
                    if ($groupCheckSuitesAfter.ContainsKey($relocation.Group)) {
                        $afterSuites = @($groupCheckSuitesAfter[$relocation.Group].Keys | Sort-Object -CaseSensitive)
                    }
                    if ($beforeSuites.Count -gt 0 -or $afterSuites.Count -gt 0) {
                        # The group's checks must leave the old suite and arrive in the new suite;
                        # they may also have split timing controls into another suite (perf_timing).
                        $targetHasGroup = ($afterSuites -ccontains $relocation.ToSuite)
                        $sourceStillHasGroup = ($afterSuites -ccontains $relocation.FromSuite)
                        if ($beforeSuites.Count -ne 1 -or [string]$beforeSuites[0] -cne $relocation.FromSuite -or -not $targetHasGroup -or $sourceStillHasGroup) {
                            $relocationsAllowed = $false
                            break
                        }
                    } else {
                        # Empty group (no checks before or after): there is no check move to tie the
                        # relocation to. Accept only a complete fixture block (group-start and
                        # group-end) moved together; a lone group-end (or group-start) is rejected.
                        $emptyBlock = @($beforeFixtureRecords | Where-Object { ($_.Stage -eq 'group-start' -or $_.Stage -eq 'group-end') -and $_.Group -ceq $relocation.Group })
                        $hasStart = @($emptyBlock | Where-Object { $_.Stage -eq 'group-start' }).Count -gt 0
                        $hasEnd = @($emptyBlock | Where-Object { $_.Stage -eq 'group-end' }).Count -gt 0
                        if (-not ($hasStart -and $hasEnd)) {
                            $relocationsAllowed = $false
                            break
                        }
                    }
                }
            }
        }
        if ($relocationsAllowed) {
            $groupFixtureMoved = $groupFixtureOther
            $groupFixtureDiff = $groupFixtureChanged
        } else {
            $groupFixtureDiff = @($fixtureDiff | Where-Object { $_ -match "^Fixtura '[^|]*\|(group-start|group-end)\|" })
        }
    } else {
        $groupFixtureDiff = $groupFixtureChanged
    }
    $suiteFixtureDiff = @($fixtureDiff | Where-Object { $_ -notmatch "^Fixtura '[^|]*\|(group-start|group-end)\|" })

    Write-Output ("Profily: {0}" -f $(if ($profileDiff.Count -eq 0) { 'beze změn' } else { "$($profileDiff.Count) rozdílů" }))
    if ($profileDiff.Count -gt 0) { Write-SampleList 'Rozdíly profilů' $profileDiff }
    Write-Output ("Fixtury: {0} záznamů před, {1} po, {2}" -f $beforeFixtures.Count, $afterFixtures.Count, $(if ($fixtureDiff.Count -eq 0) { 'shodné' } else { "$($fixtureDiff.Count) rozdílů" }))
    if ($suiteFixtureDiff.Count -gt 0) { Write-SampleList 'Rozdíly fixtur suite-start' $suiteFixtureDiff }
    if ($groupFixtureDiff.Count -gt 0) {
        Write-Output ("--- Rozdíly fixtur group-start/group-end ({0}) ---" -f $groupFixtureDiff.Count)
        foreach ($line in $groupFixtureDiff) { Write-Output ('  ' + [string]$line) }
    }
    if ($groupFixtureMoved.Count -gt 0) {
        Write-Output ("Fixtury group-start/group-end přesunuté mezi sadami: {0} (povoleno -AllowMoves, celý blok fixtur i kontroly skupiny se přesunuly)" -f $groupFixtureMoved.Count)
    }
    Write-Output ("Rozdíly sad: chybějící {0}, nové {1}, změněné {2}" -f $perSuiteMissing.Count, $perSuiteNew.Count, $perSuiteChanged.Count)
    if ($suiteCountLines.Count -gt 0) { Write-SampleList 'Rozdíly počtů po sadách' $suiteCountLines }
    if ($perSuiteMissing.Count -gt 0) { Write-SampleList 'Chybějící kontroly (sada: label [skupina, fixtura])' $perSuiteMissing }
    if ($perSuiteNew.Count -gt 0) { Write-SampleList 'Nové kontroly (sada: label [skupina, fixtura])' $perSuiteNew }
    if ($perSuiteChanged.Count -gt 0) { Write-SampleList 'Změněné kontroly (sada: label [skupina, fixtura])' $perSuiteChanged }
    Write-Output ("Globální multiset (skupina+fixtura+label, bez sad): chybějící {0}, nové {1}, změněné {2}" -f $globalMissing.Count, $globalNew.Count, $globalChanged.Count)
    if ($globalMissing.Count -gt 0) { Write-SampleList 'Globálně chybějící kontroly' $globalMissing }
    if ($globalNew.Count -gt 0) { Write-SampleList 'Globálně nové kontroly' $globalNew }
    if ($globalChanged.Count -gt 0) { Write-SampleList 'Globálně změněné kontroly' $globalChanged }
    Write-Output ("Přesuny sad: {0} kontrol změnilo sadu" -f $suiteMoves.Count)
    if ($suiteMoves.Count -gt 0) { Write-SampleList 'Kontroly se změněnou sadou' $suiteMoves }
    if ($groupChanged.Count -gt 0) {
        Write-Output ("Změny skupiny u {0} kontrol" -f $groupChanged.Count)
        Write-SampleList 'Změněné skupiny' $groupChanged
    }
    if ($modeChanges.Count -gt 0) {
        Write-Output ("Změny režimu sady u {0} sad" -f $modeChanges.Count)
        Write-SampleList 'Změny režimu sad' $modeChanges
    }

    $globalDiff = ($globalMissing.Count -gt 0 -or ($globalNew.Count -gt 0 -and -not $AllowNewChecks) -or $globalChanged.Count -gt 0)
    $perSuiteMoveDiff = ($perSuiteMissing.Count -gt 0 -or ($perSuiteNew.Count -gt 0 -and -not $AllowNewChecks))
    $failed = $false
    if ($countProblem -and -not $AllowNewChecks) { $failed = $true }
    if ($globalDiff) { $failed = $true }
    if ($perSuiteMoveDiff -and -not $AllowMoves) { $failed = $true }
    # Result/count changes at unchanged check locations stay fatal even with -AllowMoves.
    if ($perSuiteChanged.Count -gt 0) { $failed = $true }
    if ($profileDiff.Count -gt 0 -and -not $AllowProfileChanges) { $failed = $true }
    if ($suiteFixtureDiff.Count -gt 0 -and -not $AllowFixtureChanges) { $failed = $true }
    if ($groupFixtureDiff.Count -gt 0) { $failed = $true }
    if ($groupChanged.Count -gt 0 -or $modeChanges.Count -gt 0) { $failed = $true }

    if ($failed) {
        Write-Output 'Výsledek: ROZDÍLY'
        exit 1
    }
    $hasNew = ($globalNew.Count -gt 0 -or $perSuiteNew.Count -gt 0)
    if ($perSuiteMoveDiff -or $suiteMoves.Count -gt 0 -or ($hasNew -and $AllowNewChecks)) {
        if ($AllowNewChecks -and $hasNew) {
            Write-Output 'Výsledek: BEZ ROZDÍLŮ (přesuny sad a nové kontroly povoleny)'
        } else {
            Write-Output 'Výsledek: BEZ ROZDÍLŮ (přesuny sad povoleny)'
        }
    } else {
        Write-Output 'Výsledek: BEZ ROZDÍLŮ'
    }
    exit 0
}

if ($Merge) {
    if (-not $Out) { Write-Output 'Chybí -Out pro režim -Merge.'; exit 2 }
    Merge-SuiteManifests $Merge $Out
    exit 0
}
if ($Before -or $After) {
    if (-not $Before -or -not $After) { Write-Output 'Režim porovnání potřebuje -Before i -After.'; exit 2 }
    Compare-Manifests $Before $After $Remap
    exit 0
}
Write-Output 'Použití: tools/test-manifest.ps1 -Merge <adresář> -Out <soubor.json>'
Write-Output '        tools/test-manifest.ps1 -Before <pred.json> -After <po.json> [-Remap "view=astronomy"] [-AllowMoves] [-AllowFixtureChanges] [-AllowProfileChanges] [-AllowNewChecks]'
exit 2
