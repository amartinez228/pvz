@echo off
setlocal
set "ROOT=%~dp0"
set "EXE=%ROOT%windows_demo\PvZ_Fusion_Demo.exe"
set "GODOT=%ROOT%tools\godot\Godot_v4.3-stable_win64.exe"
set "PROJ=%ROOT%pvz_fusion_godot"

if exist "%EXE%" (
    start "" "%EXE%"
    if errorlevel 1 (
        echo [ERROR] Failed to launch "%EXE%".
        pause
        exit /b 1
    )
    exit /b 0
)

if exist "%GODOT%" (
    if not exist "%PROJ%\project.godot" (
        echo [ERROR] Godot project file not found at "%PROJ%\project.godot".
        pause
        exit /b 1
    )
    start "" "%GODOT%" --path "%PROJ%"
    if errorlevel 1 (
        echo [ERROR] Failed to launch Godot 4.3 for "%PROJ%".
        pause
        exit /b 1
    )
    exit /b 0
)

echo [ERROR] Neither windows_demo\PvZ_Fusion_Demo.exe nor tools\godot\Godot_v4.3-stable_win64.exe was found.
echo Run tools\verify_pvz_fusion.ps1 -BuildWindows or place Godot 4.3-stable in tools\godot\.
pause
exit /b 1
