param([switch]$BuildWindows)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$engine = Join-Path $root 'tools\godot\Godot_v4.3-stable_win64_console.exe'
$project = Join-Path $root 'pvz_fusion_godot'
$checks = Join-Path $env:TEMP ('pvz-fusion-check-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $checks | Out-Null
Write-Output "Verification logs in $checks"

function Invoke-ProjectCheck([string]$Name, [string]$Program, [string[]]$Options) {
    $log = Join-Path $checks "$Name.log"
    $process = Start-Process -FilePath $Program -ArgumentList $Options -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput "$log.out" -RedirectStandardError "$log.err"
    $lines = Get-Content -LiteralPath "$log.out","$log.err"
    $lines | Set-Content -LiteralPath $log
    $issues = $lines | Where-Object { $_ -match 'ERROR:|WARNING:|Leaked instance|CrashHandlerException' -and $_ -notmatch 'Failed to read the root certificate store' }
    if ($issues -or $process.ExitCode -ne 0) {
        $lines | Select-Object -Last 30 | Write-Output
        throw "$Name failed (exit $($process.ExitCode)). See $log"
    }
    Write-Output "Passed $Name"
}

$oldRoaming = $env:APPDATA
$oldLocal = $env:LOCALAPPDATA
try {
    $common = @('--headless','--disable-crash-handler','--path',('"' + $project + '"'))
    # Run headless import using existing LOCALAPPDATA help cache to avoid Godot 4.3's cold-cache exit race,
    # then isolate APPDATA/LOCALAPPDATA for every test and standalone run so user:// saves stay clean.
    Invoke-ProjectCheck 'import' $engine ($common + @('--import'))
    $env:APPDATA = $checks
    $env:LOCALAPPDATA = $checks
    $testScripts = @(Get-ChildItem -LiteralPath "$project\tests" -Filter 'validate_*.gd' | Sort-Object Name)
    if ($testScripts.Count -eq 0) {
        throw "No validate_*.gd test scripts found under $project\tests."
    }
    foreach ($test in $testScripts) {
        Invoke-ProjectCheck $test.BaseName $engine ($common + @('--script', ('res://tests/' + $test.Name)))
    }
    $mainScene = Join-Path $project 'scenes\world\main.tscn'
    if (Test-Path -LiteralPath $mainScene) {
        Invoke-ProjectCheck 'main' $engine ($common + @('--quit-after','60'))
    }
    if ($BuildWindows) {
        if (-not (Test-Path -LiteralPath $mainScene)) {
            throw 'Cannot build Windows demo before scenes/world/main.tscn exists.'
        }
        $output = Join-Path $root 'windows_demo'
        New-Item -ItemType Directory -Path $output -Force | Out-Null
        Invoke-ProjectCheck 'export' $engine ($common + @('--export-release','"Windows Desktop"'))
        Invoke-ProjectCheck 'standalone' "$output\PvZ_Fusion_Demo.exe" @('--headless','--quit-after','60')
    }
} finally {
    $env:APPDATA = $oldRoaming
    $env:LOCALAPPDATA = $oldLocal
}
