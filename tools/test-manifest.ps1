<#
.SYNOPSIS
Sloučí manifesty kontrol ze sad nebo porovná dva manifesty kontrol (multiset, profily, fixtury).

.DESCRIPTION
Režim sloučení:
  tools/test-manifest.ps1 -Merge <adresář> -Out <soubor.json>
  Spojí soubory <sada>.json zapsané sadami přes VLACKY_CHECK_MANIFEST do jednoho manifestu.

Režim porovnání:
  tools/test-manifest.ps1 -Before <pred.json> -After <po.json> [-Remap "view=astronomy"] [-AllowMoves]
  Porovná multiset normalizovaných labelů po sadách i globálně (klíče case-sensitive/ordinal),
  počty kontrol, profily, podpisy fixtur a nahlásí kontroly, které změnily sadu. Změny skupiny
  uvnitř sady a změny režimu sady jsou vždy chybou a vždy se vypíšou. Nenulový exit při rozdílu,
  který není povolený přemapováním sad (-Remap) nebo přepínačem -AllowMoves
  (povolí jen přesun kontrol mezi sadami, když globální multiset sedí).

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

function Get-SuiteStats($suiteDoc) {
    $labels = @($suiteDoc.labels)
    $groups = @($suiteDoc.groups)
    $stats = New-OrdinalMap
    foreach ($check in @($suiteDoc.checks)) {
        $label = Normalize-ManifestLabel ([string]$labels[[int]$check[1]])
        $failed = ([int]$check[2] -ne 0)
        $group = [string]$groups[[int]$check[0]]
        if (-not $stats.ContainsKey($label)) {
            $stats[$label] = [pscustomobject]@{ Total = 0; Pass = 0; Fail = 0; Groups = (New-OrdinalMap) }
        }
        $entry = $stats[$label]
        $entry.Total++
        if ($failed) { $entry.Fail++ } else { $entry.Pass++ }
        $entry.Groups[$group] = 1
    }
    return $stats
}

function Merge-SuiteStats($target, $source) {
    foreach ($label in $source.Keys) {
        if (-not $target.ContainsKey($label)) {
            $target[$label] = [pscustomobject]@{ Total = 0; Pass = 0; Fail = 0; Groups = (New-OrdinalMap) }
        }
        $entry = $target[$label]
        $entry.Total += $source[$label].Total
        $entry.Pass += $source[$label].Pass
        $entry.Fail += $source[$label].Fail
        foreach ($group in $source[$label].Groups.Keys) { $entry.Groups[$group] = 1 }
    }
}

function Get-GroupString($groupsTable) {
    $names = @($groupsTable.Keys | ForEach-Object { [string]$_ } | Sort-Object -CaseSensitive)
    return ($names -join ',')
}

function Get-GlobalStats($suiteStats) {
    $global = New-OrdinalMap
    foreach ($suiteName in $suiteStats.Keys) {
        $stats = $suiteStats[$suiteName]
        foreach ($label in $stats.Keys) {
            if (-not $global.ContainsKey($label)) {
                $global[$label] = [pscustomobject]@{ Total = 0; Pass = 0; Fail = 0 }
            }
            $global[$label].Total += $stats[$label].Total
            $global[$label].Pass += $stats[$label].Pass
            $global[$label].Fail += $stats[$label].Fail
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
        $occurrences = New-OrdinalMap
        foreach ($fixture in @($suiteDoc.fixtures)) {
            $stage = [string]$fixture.stage
            $group = [string]$fixture.group
            if ($stage -eq 'suite-start' -and $remap -and $remap.ContainsKey($group)) { $group = [string]$remap[$group] }
            $base = $stage + '|' + $group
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
        foreach ($label in $bs.Keys) { $beforeSuiteTotal += $bs[$label].Total }
        foreach ($label in $as.Keys) { $afterSuiteTotal += $as[$label].Total }
        if ($beforeSuiteTotal -ne $afterSuiteTotal) {
            $suiteCountLines.Add(("{0}: {1} -> {2} ({3})" -f $suiteName, $beforeSuiteTotal, $afterSuiteTotal, ('{0:+0;-0;0}' -f ($afterSuiteTotal - $beforeSuiteTotal))))
        }
        $labels = @(@($bs.Keys) + @($as.Keys) | Sort-Object -Unique -CaseSensitive)
        foreach ($label in $labels) {
            $b = if ($bs.ContainsKey($label)) { $bs[$label] } else { $null }
            $a = if ($as.ContainsKey($label)) { $as[$label] } else { $null }
            if ($null -eq $b) { $perSuiteNew.Add(("{0}: {1}" -f $suiteName, $label)); continue }
            if ($null -eq $a) { $perSuiteMissing.Add(("{0}: {1}" -f $suiteName, $label)); continue }
            if ($b.Total -ne $a.Total -or $b.Pass -ne $a.Pass -or $b.Fail -ne $a.Fail) {
                $perSuiteChanged.Add(("{0}: {1} [{2}x pass {3}/fail {4} -> {5}x pass {6}/fail {7}]" -f $suiteName, $label, $b.Total, $b.Pass, $b.Fail, $a.Total, $a.Pass, $a.Fail))
            }
            $bGroups = Get-GroupString $b.Groups
            $aGroups = Get-GroupString $a.Groups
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
    $allLabels = @(@($beforeGlobal.Keys) + @($afterGlobal.Keys) | Sort-Object -Unique -CaseSensitive)
    foreach ($label in $allLabels) {
        $b = if ($beforeGlobal.ContainsKey($label)) { $beforeGlobal[$label] } else { $null }
        $a = if ($afterGlobal.ContainsKey($label)) { $afterGlobal[$label] } else { $null }
        if ($null -eq $b) { $globalNew.Add($label); continue }
        if ($null -eq $a) { $globalMissing.Add($label); continue }
        if ($b.Total -ne $a.Total -or $b.Pass -ne $a.Pass -or $b.Fail -ne $a.Fail) {
            $globalChanged.Add(("{0} [{1}x pass {2}/fail {3} -> {4}x pass {5}/fail {6}]" -f $label, $b.Total, $b.Pass, $b.Fail, $a.Total, $a.Pass, $a.Fail))
        }
    }

    $beforeDist = New-OrdinalMap
    foreach ($suiteName in $beforeStats.Keys) {
        foreach ($label in $beforeStats[$suiteName].Keys) {
            if (-not $beforeDist.ContainsKey($label)) { $beforeDist[$label] = New-OrdinalMap }
            $beforeDist[$label][$suiteName] = $beforeStats[$suiteName][$label].Total
        }
    }
    $afterDist = New-OrdinalMap
    foreach ($suiteName in $afterStats.Keys) {
        foreach ($label in $afterStats[$suiteName].Keys) {
            if (-not $afterDist.ContainsKey($label)) { $afterDist[$label] = New-OrdinalMap }
            $afterDist[$label][$suiteName] = $afterStats[$suiteName][$label].Total
        }
    }
    $suiteMoves = [Collections.Generic.List[string]]::new()
    foreach ($label in $allLabels) {
        if (-not $beforeDist.ContainsKey($label) -or -not $afterDist.ContainsKey($label)) { continue }
        $beforeParts = @()
        foreach ($suiteName in @($beforeDist[$label].Keys | Sort-Object -CaseSensitive)) { $beforeParts += ("{0}:{1}" -f $suiteName, $beforeDist[$label][$suiteName]) }
        $afterParts = @()
        foreach ($suiteName in @($afterDist[$label].Keys | Sort-Object -CaseSensitive)) { $afterParts += ("{0}:{1}" -f $suiteName, $afterDist[$label][$suiteName]) }
        $bDist = $beforeParts -join ','
        $aDist = $afterParts -join ','
        if ($bDist -cne $aDist) { $suiteMoves.Add(("{0} [{1} -> {2}]" -f $label, $bDist, $aDist)) }
    }

    $profileDiff = @(Get-ProfileDiffLines $beforeDoc.profiles $afterDoc.profiles $remap)
    $beforeFixtures = Get-FixtureMap $beforeDoc $remap
    $afterFixtures = Get-FixtureMap $afterDoc
    $fixtureDiff = @(Compare-FixtureMaps $beforeFixtures $afterFixtures)

    Write-Output ("Profily: {0}" -f $(if ($profileDiff.Count -eq 0) { 'beze změn' } else { "$($profileDiff.Count) rozdílů" }))
    if ($profileDiff.Count -gt 0) { Write-SampleList 'Rozdíly profilů' $profileDiff }
    $groupFixtureDiff = @($fixtureDiff | Where-Object { $_ -match "^Fixtura '(group-start|group-end)\|" })
    $suiteFixtureDiff = @($fixtureDiff | Where-Object { $_ -notmatch "^Fixtura '(group-start|group-end)\|" })
    Write-Output ("Fixtury: {0} záznamů před, {1} po, {2}" -f $beforeFixtures.Count, $afterFixtures.Count, $(if ($fixtureDiff.Count -eq 0) { 'shodné' } else { "$($fixtureDiff.Count) rozdílů" }))
    if ($suiteFixtureDiff.Count -gt 0) { Write-SampleList 'Rozdíly fixtur suite-start' $suiteFixtureDiff }
    if ($groupFixtureDiff.Count -gt 0) {
        Write-Output ("--- Rozdíly fixtur group-start/group-end ({0}) ---" -f $groupFixtureDiff.Count)
        foreach ($line in $groupFixtureDiff) { Write-Output ('  ' + [string]$line) }
    }
    Write-Output ("Rozdíly sad: chybějící {0}, nové {1}, změněné {2}" -f $perSuiteMissing.Count, $perSuiteNew.Count, $perSuiteChanged.Count)
    if ($suiteCountLines.Count -gt 0) { Write-SampleList 'Rozdíly počtů po sadách' $suiteCountLines }
    if ($perSuiteMissing.Count -gt 0) { Write-SampleList 'Chybějící kontroly (sada: label)' $perSuiteMissing }
    if ($perSuiteNew.Count -gt 0) { Write-SampleList 'Nové kontroly (sada: label)' $perSuiteNew }
    if ($perSuiteChanged.Count -gt 0) { Write-SampleList 'Změněné kontroly (sada: label)' $perSuiteChanged }
    Write-Output ("Globální multiset (bez sad): chybějící {0}, nové {1}, změněné {2}" -f $globalMissing.Count, $globalNew.Count, $globalChanged.Count)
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
    $perSuiteDiff = ($perSuiteMissing.Count -gt 0 -or ($perSuiteNew.Count -gt 0 -and -not $AllowNewChecks) -or $perSuiteChanged.Count -gt 0)
    $failed = $false
    if ($countProblem -and -not $AllowNewChecks) { $failed = $true }
    if ($globalDiff) { $failed = $true }
    if ($perSuiteDiff -and -not $AllowMoves) { $failed = $true }
    if ($profileDiff.Count -gt 0 -and -not $AllowProfileChanges) { $failed = $true }
    if ($suiteFixtureDiff.Count -gt 0 -and -not $AllowFixtureChanges) { $failed = $true }
    if ($groupFixtureDiff.Count -gt 0) { $failed = $true }
    if ($groupChanged.Count -gt 0 -or $modeChanges.Count -gt 0) { $failed = $true }

    if ($failed) {
        Write-Output 'Výsledek: ROZDÍLY'
        exit 1
    }
    $hasNew = ($globalNew.Count -gt 0 -or $perSuiteNew.Count -gt 0)
    if ($perSuiteDiff -or $suiteMoves.Count -gt 0 -or ($hasNew -and $AllowNewChecks)) {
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
