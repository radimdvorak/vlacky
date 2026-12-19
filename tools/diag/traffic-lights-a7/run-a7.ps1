<#
Diagnosis-only A7 runner for the Traffic Lights I study. Wraps tools/performance_android.ps1
(always -KeepInstalled -Device) with a request file for experiments/view3d/tl_a7_bench.gd
(see patches/). SDK adb only. Raw output stays under -Root (a %TEMP%\vlacky-* directory).
Plan: JSON array of {run, side:'main'|'feat', request:{scenario,guard,derived,ablate,walkers,cars,buses,segments:[{view,seconds,probes,series}]}, perfetto:bool}
#>
param([Parameter(Mandatory)][string]$Plan, [string]$Root = "$env:TEMP\vlacky-tl-a7b", [string]$Device = 'R9TR30LB53J', [int]$First = 1)
$ErrorActionPreference = 'Stop'
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$pkg = 'cz.vlacky.hra.benchmark'; $files = "/sdcard/Android/data/$pkg/files"
$out = "$Root\runs"; New-Item -ItemType Directory -Force $out | Out-Null
$items = Get-Content $Plan -Raw | ConvertFrom-Json
$state = "dumpsys battery | grep -E 'level|temperature|AC powered'; dumpsys thermalservice 2>/dev/null | grep 'Thermal Status'; cat /proc/loadavg; dumpsys power | grep mWakefulness="
foreach ($item in $items) {
  $run = $item.run; $side = $item.side; $dir = "$out\$run"
  if (Test-Path "$dir\result.json") { Write-Output "SKIP $run (done)"; continue }
  New-Item -ItemType Directory -Force $dir | Out-Null
  $req = $item.request; $req | Add-Member -Force side $side; $req | Add-Member -Force run $run; $req | Add-Member -Force picture $false
  if ($null -eq $req.guard) { $req | Add-Member guard $false }
  [IO.File]::WriteAllText("$dir\request.json", ($req | ConvertTo-Json -Depth 6 -Compress))
  $lock = "$env:TEMP\vlacky-adb-lock-$Device"
  if (Test-Path $lock) {
    $holder = (Get-Content $lock -Raw | ConvertFrom-Json).pid
    if ($holder -and (Get-Process -Id $holder -ErrorAction SilentlyContinue)) { throw "device locked by live PID $holder" }
  }
  & $adb -s $Device shell am force-stop $pkg
  & $adb -s $Device shell rm -f "$files/vlacky-tl-result.json"
  & $adb -s $Device push "$dir\request.json" "$files/vlacky-tl-request.json" | Out-Null
  & $adb -s $Device shell $state | Set-Content "$dir\device-before.txt" -Encoding UTF8
  $pj = $null
  if ($item.perfetto) {
    & $adb -s $Device push "$PSScriptRoot\perfetto-a7.cfg" /data/local/tmp/vlacky-perfetto.cfg | Out-Null
    $pdelay = [int]$item.perfetto.delay; $pj = Start-Job -ArgumentList $adb, $Device, $pdelay { param($a, $d, $delay) Start-Sleep $delay; & $a -s $d shell 'cat /data/local/tmp/vlacky-perfetto.cfg | perfetto -c - --txt -o /data/misc/perfetto-traces/vlacky-tl.pftrace' 2>&1 }
  }
  $t = Get-Date
  $argv = "-NoProfile -ExecutionPolicy Bypass -File `"$Root\$side\tools\performance_android.ps1`" -Device $Device -KeepInstalled -Apk `"$Root\apk\$side.apk`" -ExpectedCases $($req.segments.Count) -TimeoutSeconds 300"
  $p = Start-Process powershell -ArgumentList $argv -PassThru -WindowStyle Hidden -RedirectStandardOutput "$dir\wrapper.log" -RedirectStandardError "$dir\wrapper.err"
  $null = $p.Handle
  if (-not $p.WaitForExit(540000)) { Write-Output "RUN TIMEOUT $run (PID $($p.Id) left)"; exit 1 }
  & $adb -s $Device shell $state | Set-Content "$dir\device-after.txt" -Encoding UTF8
  if ($pj) {
    $null = Wait-Job $pj -Timeout 90; Receive-Job $pj | Set-Content "$dir\perfetto.log"; Remove-Job $pj -Force
    & $adb -s $Device pull /data/misc/perfetto-traces/vlacky-tl.pftrace "$dir\trace.pftrace" | Out-Null
    & $adb -s $Device shell rm -f /data/misc/perfetto-traces/vlacky-tl.pftrace
  }
  if ($p.ExitCode) { Write-Output "RUN FAILED $run exit=$($p.ExitCode)"; Get-Content "$dir\wrapper.log" -Tail 6; continue }
  & $adb -s $Device pull "$files/vlacky-tl-result.json" "$dir\result.json" | Out-Null
  $m = Get-Content "$dir\wrapper.log" | Select-String 'vlacky-tablet-probe-[0-9a-f]{32}' | Select-Object -First 1
  $probe = Join-Path $env:TEMP $m.Matches[0].Value
  Copy-Item "$probe\results.json", "$probe\godot.log" $dir
  $inst = ((& $adb -s $Device shell "sha256sum `$(pm path $pkg | cut -d: -f2)") -split ' ')[0]
  $exp = (Get-FileHash "$Root\apk\$side.apk").Hash.ToLower()
  [IO.File]::WriteAllText("$dir\identity.json", (@{run=$run;installed_apk_sha256=$inst;expected_apk_sha256=$exp;match=($inst -eq $exp);started=$t.ToString('s');finished=(Get-Date).ToString('s')} | ConvertTo-Json))
  $res = Get-Content "$dir\result.json" -Raw | ConvertFrom-Json
  $line = ($res.segments | ForEach-Object { '{0}{1} mean {2:n1} p95 {3:n1} max {4:n0} d{5:n0}' -f $_.view, $(if ($_.probes) {'*'} else {''}), $_.mean_ms, $_.p95_ms, $_.max_ms, $_.vehicle_distance }) -join ' | '
  Write-Output "RUN OK $run apk=$($inst -eq $exp) $([int]((Get-Date)-$t).TotalSeconds)s $line"
}
Write-Output 'PLAN DONE'


