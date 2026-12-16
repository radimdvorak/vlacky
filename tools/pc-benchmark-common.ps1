# Shared PC benchmark provenance helpers. Dot-sourced by PC benchmark wrappers.
. "$PSScriptRoot\provenance-common.ps1"

function Get-PcDeviceParameters {
    param($Report)
    $gpu = Get-ProvenanceField $Report 'device'
    $renderer = Get-ProvenanceField $Report 'renderer'
    $missing = @()
    if (-not [string]$gpu) { $missing += 'device' }
    if (-not [string]$renderer) { $missing += 'renderer' }
    $result = [ordered]@{
        Status = $(if ($missing.Count -eq 0) { 'verified' } else { 'unverified' })
        Reason = $(if ($missing.Count -eq 0) { $null } else { "report lacks device/renderer parameters: $($missing -join ', ')" })
        Gpu = $(if ($gpu) { [string]$gpu } else { $null })
        Os = $(if ($null -ne (Get-ProvenanceField $Report 'os')) { [string](Get-ProvenanceField $Report 'os') } else { $null })
        Model = $(if ($null -ne (Get-ProvenanceField $Report 'model')) { [string](Get-ProvenanceField $Report 'model') } else { $null })
        Renderer = $(if ($renderer) { [string]$renderer } else { $null })
        Driver = $(if ($null -ne (Get-ProvenanceField $Report 'driver')) { [string](Get-ProvenanceField $Report 'driver') } else { $null })
        Vsync = Get-ProvenanceField $Report 'vsync'
        Viewport = Get-ProvenanceField $Report 'viewport'
        Profile = $(if ($null -ne (Get-ProvenanceField $Report 'profile')) { [string](Get-ProvenanceField $Report 'profile') } else { $null })
        Clock = $(if ($null -ne (Get-ProvenanceField $Report 'clock')) { [string](Get-ProvenanceField $Report 'clock') } else { $null })
        MeasureSeconds = Get-ProvenanceField $Report 'measure_seconds'
        Fixture = $(if ($null -ne (Get-ProvenanceField $Report 'fixture')) { [string](Get-ProvenanceField $Report 'fixture') } else { $null })
    }
    return $result
}

function Get-PcBenchmarkProvenance {
    param(
        [string]$ProjectRoot,
        [string]$Godot,
        [DateTime]$StartedAt,
        [DateTime]$FinishedAt,
        [string]$Kind,
        $Configuration,
        $Device,
        [string]$GitCommand = '',
        [string]$GodotVersion = '',
        $Source = $null
    )
    $sourceProvenance = if ($null -ne $Source) { $Source } else { Get-SourceProvenance -ProjectRoot $ProjectRoot -GitCommand $GitCommand }
    $version = if ($GodotVersion) { $GodotVersion } else { Get-GodotVersionText $Godot }
    return New-BenchmarkProvenance -Kind $Kind -Source $sourceProvenance -StartedAt (Format-ProvenanceTimestamp $StartedAt) -FinishedAt (Format-ProvenanceTimestamp $FinishedAt) -GodotVersion $version -Configuration $Configuration -Device $Device -RequireDevice
}
