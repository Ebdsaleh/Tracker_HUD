@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="

rem Tracker_HUD full ERIDU maintenance gate.
rem Intended for the Visual Studio 2022 Native Tools Command Prompt.
rem Pure cmd.exe / batch: no PowerShell dependency.
rem
rem Pipeline:
rem   1. git pull --ff-only        (visible)
rem   2. headless Lazy sync        (visible)
rem   3. cumulative test suite     (silent console; Desktop transcript)
rem
rem Test transcript:
rem   %USERPROFILE%\Desktop\trackerHUD_test_results.txt

rem ANSI foreground only; reset after each status line.
rem The literal ESC below avoids a helper process or global console changes.
set "TRACKER_HUD_ESC="
set "TRACKER_HUD_ORANGE=%TRACKER_HUD_ESC%[38;2;255;165;0m"
set "TRACKER_HUD_GREEN=%TRACKER_HUD_ESC%[92m"
set "TRACKER_HUD_RESET=%TRACKER_HUD_ESC%[0m"

pushd "%~dp0"
if errorlevel 1 (
    echo [RED] Could not enter Tracker_HUD repository root.
    exit /b 1
)

echo.
echo [Tracker_HUD] 1/3 Git fast-forward pull
echo ----------------------------------------
git pull --ff-only
set "TRACKER_HUD_EXIT=%errorlevel%"
if not "%TRACKER_HUD_EXIT%"=="0" goto :git_fail

echo.
echo [Tracker_HUD] 2/3 Neovim Lazy sync
echo -----------------------------------
nvim --headless -c "Lazy! sync" -c "qa!"
set "TRACKER_HUD_EXIT=%errorlevel%"
if not "%TRACKER_HUD_EXIT%"=="0" goto :lazy_fail

echo.
echo [Tracker_HUD] 3/3 Cumulative tests
echo -----------------------------------
echo %TRACKER_HUD_ORANGE%Running tests silently...%TRACKER_HUD_RESET%
echo %TRACKER_HUD_ORANGE%Results: %USERPROFILE%\Desktop\trackerHUD_test_results.txt%TRACKER_HUD_RESET%

call tests\run_tests.bat >nul 2>&1
set "TRACKER_HUD_EXIT=%errorlevel%"
if not "%TRACKER_HUD_EXIT%"=="0" goto :test_fail

echo.
echo %TRACKER_HUD_GREEN%[GREEN] Tracker_HUD full gate passed.%TRACKER_HUD_RESET%
echo %TRACKER_HUD_GREEN%Test results: %USERPROFILE%\Desktop\trackerHUD_test_results.txt%TRACKER_HUD_RESET%

popd
exit /b 0

:git_fail
echo.
echo [RED] git pull --ff-only failed.
popd
exit /b %TRACKER_HUD_EXIT%

:lazy_fail
echo.
echo [RED] Neovim Lazy sync failed.
popd
exit /b %TRACKER_HUD_EXIT%

:test_fail
echo.
echo [RED] Tracker_HUD cumulative tests failed.
echo Inspect: %USERPROFILE%\Desktop\trackerHUD_test_results.txt
popd
exit /b %TRACKER_HUD_EXIT%
