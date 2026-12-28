<#
Diagnosis-only Galaxy Tab A7 runner for Traffic performance II (stages 0 and 1).
Derived from tools/diag/traffic-lights-a7/run-a7.ps1 @ 788d9262. Every run goes through
tools/performance_android.ps1 or tools/experiment-3d-android.ps1 with -KeepInstalled -Device
(SDK adb only, never uninstall, never pm clear). The device lock is never broken: while another
measurement holds it, the runner waits and retries.

Plan: JSON array of items
  {run, kind:'tl',    side:'A'|'B'|..., request:{scenario,guard,seed?,segments:[{view,seconds,probes,series?,instr?}]}}
  {run, kind:'hitch', side:'A'|'B'|..., view:'cab'|'near', seconds:60, guard:'on'|'off', datetime:'2026-06-21T16:30:00', weather:'clear'}
Layout under -Root: <side>\tools\*.ps1 (the checkout of that side), apk\<side>.apk (walk probe, kind tl),
apk\<side>-view3d.apk (kind hitch). Raw output stays under -Root (a %TEMP%\vlacky-traffic-ii-* directory).
#>
param([Parameter(Mandatory)][string]$Plan, [Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string]$Device, [int]$WaitMinutes = 240)
$ErrorActionPreference = 'Stop'
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$pkg = 'cz.vlacky.hra.benchmark'; $files = "/sdcard/Android/data/$pkg/files"
$out = "$Root\runs"; New-Item -ItemType Directory -Force $out | Out-Null
$items = Get-Content $Plan -Raw | ConvertFrom-Json
$state = "dumpsys battery | grep -E 'level|temperature|AC powered|USB powered'; dumpsys thermalservice 2>/dev/null | grep 'Thermal Status'; cat /proc/loadavg; dumpsys power | grep mWakefulness="

function Wait-DeviceFree {
  $deadline = (Get-Date).AddMinutes($WaitMinutes)
  $lock = "$env:TEMP\vlacky-adb-lock-$Device"
  while ($true) {
    $holder = $null
    if (Test-Path $lock) {
      try { $holder = (Get-Content $lock -Raw | ConvertFrom-Json).pid } catch { $holder = $null }
    }
    if (-not $holder -or -not (Get-Process -Id $holder -ErrorAction SilentlyContinue)) { return }
    if ((Get-Date) -gt $deadline) { throw "device lock still held by PID $holder after $WaitMinutes min" }
    Write-Output "WAIT lock held by PID $holder $(Get-Date -f s)"
    Start-Sleep -Seconds 45
  }
}

foreach ($item in $items) {
  $run = $item.run; $side = $item.side; $dir = "$out\$run"
  if (Test-Path "$dir\done.json") { Write-Output "SKIP $run (done)"; continue }
  New-Item -ItemType Directory -Force $dir | Out-Null
  Wait-DeviceFree
  & $adb -s $Device shell $state | Set-Content "$dir\device-before.txt" -Encoding UTF8
  $t = Get-Date
  if ($item.kind -eq 'hitch') {
    $apk = "$Root\apk\$side-view3d.apk"
    $argv = "-NoProfile -ExecutionPolicy Bypass -File `"$Root\$side\tools\experiment-3d-android.ps1`" -Fixture stress -Profile hitch_gameplay -Device $Device -KeepInstalled -NoScreenshots -FrameGuard $($item.guard) -MeasureSeconds $($item.seconds) -HitchThreshold 40 -HitchViews $($item.view) -HitchNoProbes -Apk `"$apk`" -ReuseInstalled"
    if ($item.datetime) { $argv += " -SkyBenchDatetime $($item.datetime)" }
    if ($item.weather) { $argv += " -SkyBenchWeather $($item.weather)" }
    if ($item.shadows) { $argv += " -HitchShadows $($item.shadows)" }
  } else {
    $apk = "$Root\apk\$side.apk"
    $req = $item.request; $req | Add-Member -Force side $side; $req | Add-Member -Force run $run; $req | Add-Member -Force picture $false
    if ($null -eq $req.guard) { $req | Add-Member guard $false }
    [IO.File]::WriteAllText("$dir\request.json", ($req | ConvertTo-Json -Depth 8 -Compress))
    & $adb -s $Device shell am force-stop $pkg
    & $adb -s $Device shell rm -f "$files/vlacky-tl-result.json"
    & $adb -s $Device push "$dir\request.json" "$files/vlacky-tl-request.json" | Out-Null
    $argv = "-NoProfile -ExecutionPolicy Bypass -File `"$Root\$side\tools\performance_android.ps1`" -Device $Device -KeepInstalled -Apk `"$apk`" -ExpectedCases $($req.segments.Count) -TimeoutSeconds 300"
  }
  $p = Start-Process powershell -ArgumentList $argv -PassThru -WindowStyle Hidden -RedirectStandardOutput "$dir\wrapper.log" -RedirectStandardError "$dir\wrapper.err"
  $null = $p.Handle
  if (-not $p.WaitForExit(900000)) { Write-Output "RUN TIMEOUT $run (PID $($p.Id) left)"; exit 1 }
  & $adb -s $Device shell $state | Set-Content "$dir\device-after.txt" -Encoding UTF8
  if ($p.ExitCode) { Write-Output "RUN FAILED $run exit=$($p.ExitCode)"; Get-Content "$dir\wrapper.log" -Tail 8; Get-Content "$dir\wrapper.err" -Tail 5; continue }
  $inst = ((& $adb -s $Device shell "sha256sum `$(pm path $pkg | cut -d: -f2)") -split ' ')[0]
  $exp = (Get-FileHash $apk).Hash.ToLower()
  $summary = ''
  if ($item.kind -eq 'hitch') {
    $m = Get-Content "$dir\wrapper.log" | Select-String '^Results: (.+)$' | Select-Object -First 1
    $res = $m.Matches[0].Groups[1].Value.Trim()
    Copy-Item "$res\results.json" $dir
    Get-ChildItem $res -Filter '*hitch*.json' | Copy-Item -Destination $dir
    $summary = "results=$res"
  } else {
    & $adb -s $Device pull "$files/vlacky-tl-result.json" "$dir\result.json" | Out-Null
    $m = Get-Content "$dir\wrapper.log" | Select-String 'vlacky-tablet-probe-[0-9a-f]{32}' | Select-Object -First 1
    $probe = Join-Path $env:TEMP $m.Matches[0].Value
    Copy-Item "$probe\results.json", "$probe\godot.log" $dir
    $res = Get-Content "$dir\result.json" -Raw | ConvertFrom-Json
    $summary = ($res.segments | ForEach-Object { '{0}{1} mean {2:n1} p95 {3:n1} max {4:n0} d{5:n0}' -f $_.view, $(if ($_.probes) {'*'} else {''}), $_.mean_ms, $_.p95_ms, $_.max_ms, $_.vehicle_distance }) -join ' | '
  }
  [IO.File]::WriteAllText("$dir\identity.json", (@{run=$run;side=$side;apk=(Split-Path -Leaf $apk);installed_apk_sha256=$inst;expected_apk_sha256=$exp;match=($inst -eq $exp);started=$t.ToString('s');finished=(Get-Date).ToString('s')} | ConvertTo-Json))
  [IO.File]::WriteAllText("$dir\done.json", '{}')
  Write-Output "RUN OK $run apk=$($inst -eq $exp) $([int]((Get-Date)-$t).TotalSeconds)s $summary"
}
Write-Output 'PLAN DONE'
