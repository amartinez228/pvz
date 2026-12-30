<#
.SYNOPSIS
  Build Blender 5.3.1 2D cutout rigs, showcases, trimmed Godot sprite-sheet atlases,
  and visual contact sheets/GIFs across all project waves.

.EXAMPLE
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/blender/build_all_pilot.ps1 -SyncGodot -SyncIcons
#>
param(
    [ValidateSet("all", "pilot", "wave2", "wave3", "wave4", "wave5")]
    [string]$Wave = "all",
    [switch]$Force,
    [switch]$SkipExport,
    [switch]$SyncGodot,
    [switch]$SyncIcons,
    [switch]$SkipPreviews,
    [double]$RuntimeScale = 0.75,
    [string]$Only = ""
)

$ErrorActionPreference = "Stop"

$blender = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
if (-not (Test-Path $blender)) {
    $cmd = Get-Command blender -ErrorAction SilentlyContinue
    if ($cmd) { $blender = $cmd.Source } else { throw "Blender 5.3 executable not found." }
}

$scriptDir = $PSScriptRoot

function Invoke-BlenderScript([string]$ScriptName, [string[]]$ExtraArgs) {
    $scriptPath = Join-Path $scriptDir $ScriptName
    if (-not (Test-Path $scriptPath)) { return }
    $cmdArgs = @("--background", "--factory-startup", "--python-exit-code", "1", "--python", $scriptPath)
    if ($ExtraArgs.Count -gt 0) {
        $cmdArgs += "--"
        $cmdArgs += $ExtraArgs
    }
    & $blender @cmdArgs
    if ($LASTEXITCODE -ne 0) { throw "$ScriptName failed with exit code $LASTEXITCODE" }
}

$forceArgs = @()
if ($Force) { $forceArgs += "--force" }

if ($Wave -eq "all" -or $Wave -eq "pilot") {
    Write-Host "=== Preparing Pilot segmented cutout parts ===" -ForegroundColor Cyan
    python (Join-Path $scriptDir "prepare_cutout_parts.py")
    if ($LASTEXITCODE -ne 0) { throw "prepare_cutout_parts.py failed" }
    Write-Host "=== Building 11 Pilot Blender 5.3 cutout rigs ===" -ForegroundColor Cyan
    Invoke-BlenderScript "build_pilot_rigs.py" $forceArgs
}

if ($Wave -eq "all" -or $Wave -eq "wave2") {
    Write-Host "=== Building 13 Wave 2 Fusion Blender 5.3 cutout rigs ===" -ForegroundColor Cyan
    Invoke-BlenderScript "build_wave2_rigs.py" $forceArgs
}

if ($Wave -eq "all" -or $Wave -eq "wave3") {
    if (Test-Path (Join-Path $scriptDir "build_wave3_rigs.py")) {
        Write-Host "=== Building Wave 3 Base-5 Complete Blender 5.3 cutout rigs ===" -ForegroundColor Cyan
        Invoke-BlenderScript "build_wave3_rigs.py" $forceArgs
    }
}

if ($Wave -eq "all" -or $Wave -eq "wave4") {
    if (Test-Path (Join-Path $scriptDir "build_wave4_chomper_rigs.py")) {
        Write-Host "=== Building Wave 4 Chomper Fusions Blender 5.3 cutout rigs ===" -ForegroundColor Cyan
        Invoke-BlenderScript "build_wave4_chomper_rigs.py" $forceArgs
    }
}

if ($Wave -eq "all" -or $Wave -eq "wave5") {
    if (Test-Path (Join-Path $scriptDir "build_wave5_finale_rigs.py")) {
        Write-Host "=== Building Wave 5 Finale Blender 5.3 cutout rigs ===" -ForegroundColor Cyan
        Invoke-BlenderScript "build_wave5_finale_rigs.py" $forceArgs
    }
}

Write-Host "=== Building review showcase .blend files ===" -ForegroundColor Cyan
Invoke-BlenderScript "build_showcase.py" @("--render-stills")

if (-not $SkipExport) {
    Write-Host "=== Exporting Blender frames & packing trimmed Godot atlases ===" -ForegroundColor Cyan
    $expArgs = @()
    if ($Only) { $expArgs += @("--only", $Only) }
    Invoke-BlenderScript "export_spritesheets.py" $expArgs

    $packArgs = @((Join-Path $scriptDir "pack_and_preview.py"), "--runtime-scale", "$RuntimeScale")
    if ($SyncGodot) { $packArgs += "--sync-godot" }
    if ($SyncIcons) { $packArgs += "--sync-icons" }
    if ($SkipPreviews) { $packArgs += "--skip-previews" }
    if ($Only) { $packArgs += @("--only", $Only) }
    & python @packArgs
    if ($LASTEXITCODE -ne 0) { throw "pack_and_preview.py failed" }
}

Write-Host "Done! Blender studio & Godot spritesheets updated cleanly." -ForegroundColor Green
