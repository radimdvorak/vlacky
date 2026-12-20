# Interleaved A/B of traffic us/frame between two checkouts (replay, instrument off).
# Prints each run and the median / min per side. Hash parity is checked by pc-replay.ps1 output compare.
param([Parameter(Mandatory)][string]$A, [Parameter(Mandatory)][string]$B, [string]$Scenario = "stress_with_signals", [int]$Pairs = 4, [int]$Frames = 3000, [string]$Instr = "off")
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$values = @{ A = @(); B = @() }
for ($i = 0; $i -lt $Pairs; $i++) {
	$order = if ($i % 2 -eq 0) { @("A", "B") } else { @("B", "A") }
	foreach ($side in $order) {
		$root = if ($side -eq "A") { $A } else { $B }
		$line = & powershell -NoProfile -File (Join-Path $here "pc-replay.ps1") -Root $root -Tag "ab$side$i" -Scenario $Scenario -Frames $Frames -Instr $Instr | Select-Object -Last 1
		$row = $line | ConvertFrom-Json
		$values[$side] += [double]$row.us_per_frame
		"{0} pair {1} {2} us/frame {3} hashes {4}" -f $side, $i, $Scenario, $row.us_per_frame, $row.hashes.Substring(0, 24)
	}
}
foreach ($side in "A", "B") {
	$sorted = $values[$side] | Sort-Object
	"{0}: median {1:N0} min {2:N0} mean {3:N0}" -f $side, $sorted[[int][math]::Floor($sorted.Count / 2)], $sorted[0], ($sorted | Measure-Object -Average).Average
}
