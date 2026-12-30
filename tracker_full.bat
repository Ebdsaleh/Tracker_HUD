@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="

rem Evidence dispatch MUST precede every legacy pull/profile operation.
if /i "%~1"=="evidence" goto :evidence
if not "%~1"=="" (
    echo [BLOCKED] Unknown command. Use tracker_full.bat evidence or no arguments.
    exit /b 2
)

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
rem   %USERPROFILE%\Desktop\TrackerHUD_Test_Results\trackerHUD_test_results_<id>.txt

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
echo %TRACKER_HUD_ORANGE%Visible reports: %USERPROFILE%\Desktop\TrackerHUD_Test_Results%TRACKER_HUD_RESET%

set "TRACKER_HUD_LAST_RESULTS="
set "TRACKER_HUD_LAST_RECOVERY="
set "TRACKER_HUD_LAST_FAILURE="
set "TRACKER_HUD_LAST_TEST_VERDICT="
set "TRACKER_HUD_LAST_PUBLISH_VERDICT="
call tests\run_tests.bat >nul 2>&1
set "TRACKER_HUD_EXIT=%errorlevel%"
if not "%TRACKER_HUD_EXIT%"=="0" goto :test_fail

echo.
echo %TRACKER_HUD_GREEN%[GREEN] Tracker_HUD full gate passed: computation and verified publication.%TRACKER_HUD_RESET%
echo %TRACKER_HUD_GREEN%Verified report: "%TRACKER_HUD_LAST_RESULTS%"%TRACKER_HUD_RESET%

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
echo [RED] Tracker_HUD full gate failed. Exit code: %TRACKER_HUD_EXIT%
echo Test verdict: %TRACKER_HUD_LAST_TEST_VERDICT%
echo Evidence-publication verdict: %TRACKER_HUD_LAST_PUBLISH_VERDICT%
echo Failure checkpoint: %TRACKER_HUD_LAST_FAILURE%
if "%TRACKER_HUD_LAST_PUBLISH_VERDICT%"=="GREEN" echo Verified report: "%TRACKER_HUD_LAST_RESULTS%"
if not "%TRACKER_HUD_LAST_PUBLISH_VERDICT%"=="GREEN" echo Intended destination (unverified): "%TRACKER_HUD_LAST_RESULTS%"
if not "%TRACKER_HUD_LAST_PUBLISH_VERDICT%"=="GREEN" echo Visible recoverable transcript: "%TRACKER_HUD_LAST_RECOVERY%"
popd
exit /b %TRACKER_HUD_EXIT%

:evidence
rem Developer-owned isolated Lua M1 evidence. No pull, checkout of this
rem worktree, Lazy sync, personal profile change or owner-entered SHA.
py -3 -I -c "import sys;sys.exit(0 if sys.version_info >= (3,10) else 2)" >nul 2>&1
if not errorlevel 1 goto :evidence_py
python -I -c "import sys;sys.exit(0 if sys.version_info >= (3,10) else 2)" >nul 2>&1
if not errorlevel 1 goto :evidence_python
echo [BLOCKED] Python 3.10+ is unavailable. No evidence ZIP was created.
exit /b 2

:evidence_py
py -3 -I "%~dp0tests\run_evidence.py" %*
exit /b %errorlevel%

:evidence_python
python -I "%~dp0tests\run_evidence.py" %*
exit /b %errorlevel%
