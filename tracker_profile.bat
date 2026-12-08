@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="

rem Tracker_HUD repeatable performance profile runner.
rem Pure cmd.exe only. No PowerShell dependency.
rem This is an observational fixture, not a wall-clock CI gate.

rem ANSI foreground only; reset after each status line.
rem The literal ESC below avoids a helper process or global console changes.
set "TRACKER_HUD_ESC="
set "TRACKER_HUD_ORANGE=%TRACKER_HUD_ESC%[38;2;255;165;0m"
set "TRACKER_HUD_GREEN=%TRACKER_HUD_ESC%[92m"
set "TRACKER_HUD_RESET=%TRACKER_HUD_ESC%[0m"

rem Optional trusted destination override for disposable publication tests.
set "TRACKER_HUD_PROFILE_RESULTS=%USERPROFILE%\Desktop\trackerHUD_profile_results.txt"
if defined TRACKER_HUD_PROFILE_DESTINATION set "TRACKER_HUD_PROFILE_RESULTS=%TRACKER_HUD_PROFILE_DESTINATION%"
set "TRACKER_HUD_PROFILE_TEMP=%TEMP%\trackerHUD_profile_output_%RANDOM%_%RANDOM%.txt"
rem Normalize trusted paths before COPY, FC and MOVE (cmd native separators).
set "TRACKER_HUD_PROFILE_RESULTS=%TRACKER_HUD_PROFILE_RESULTS:/=\%"
set "TRACKER_HUD_PROFILE_TEMP=%TRACKER_HUD_PROFILE_TEMP:/=\%"
set "TRACKER_HUD_PROFILE_STAGE=%TRACKER_HUD_PROFILE_RESULTS%.stage.%RANDOM%_%RANDOM%"

if exist "%TRACKER_HUD_PROFILE_TEMP%" (
    echo [RED] Profile temporary path already exists: "%TRACKER_HUD_PROFILE_TEMP%"
    exit /b 1
)
pushd "%~dp0"
if errorlevel 1 (
    echo [RED] Could not enter Tracker_HUD repository root.
    exit /b 1
)

echo %TRACKER_HUD_ORANGE%[Tracker_HUD] Running automated ASM performance profile...%TRACKER_HUD_RESET%
echo [Tracker_HUD] Intended destination: "%TRACKER_HUD_PROFILE_RESULTS%"
echo.

nvim --headless -c "lua local ok, err = pcall(vim.cmd, 'luafile tests/asm_performance_profile_fixture.lua'); if not ok then io.stderr:write(tostring(err) .. string.char(10)); vim.cmd('cquit 1') end" -c "qa!" > "%TRACKER_HUD_PROFILE_TEMP%" 2>&1
set "PROFILE_EXIT=%errorlevel%"
if not "%PROFILE_EXIT%"=="0" goto :compute_fail
set "PROFILE_FAILURE_STAGE=report validation"
findstr /l /c:"[Tracker_HUD] Profile identity:" "%TRACKER_HUD_PROFILE_TEMP%" >nul
if errorlevel 1 goto :publication_fail
findstr /l /c:"[GREEN] Tracker_HUD automated performance profile completed." "%TRACKER_HUD_PROFILE_TEMP%" >nul
if errorlevel 1 goto :publication_fail

rem Stage in the destination directory. A failed copy must not overwrite
rem a prior report, and a directory is never accepted as the final file.
set "PROFILE_FAILURE_STAGE=destination validation"
call :validate_profile_destination
if errorlevel 1 goto :publication_fail
if exist "%TRACKER_HUD_PROFILE_STAGE%" goto :publication_fail
set "PROFILE_FAILURE_STAGE=destination copy"
copy /b /y "%TRACKER_HUD_PROFILE_TEMP%" "%TRACKER_HUD_PROFILE_STAGE%" >nul
if errorlevel 1 goto :publication_fail
set "PROFILE_FAILURE_STAGE=staged byte verification"
fc /b "%TRACKER_HUD_PROFILE_TEMP%" "%TRACKER_HUD_PROFILE_STAGE%" >nul
if errorlevel 1 goto :publication_fail
set "PROFILE_FAILURE_STAGE=destination validation"
call :validate_profile_destination
if errorlevel 1 goto :publication_fail
set "PROFILE_FAILURE_STAGE=destination publication"
move /y "%TRACKER_HUD_PROFILE_STAGE%" "%TRACKER_HUD_PROFILE_RESULTS%" >nul
if errorlevel 1 goto :publication_fail
set "PROFILE_FAILURE_STAGE=published byte verification"
fc /b "%TRACKER_HUD_PROFILE_TEMP%" "%TRACKER_HUD_PROFILE_RESULTS%" >nul
if errorlevel 1 goto :publication_fail

type "%TRACKER_HUD_PROFILE_TEMP%"
del /q "%TRACKER_HUD_PROFILE_TEMP%" >nul 2>&1
echo.
echo %TRACKER_HUD_GREEN%[GREEN] Tracker_HUD automated performance profile passed.%TRACKER_HUD_RESET%
echo %TRACKER_HUD_GREEN%Results: %TRACKER_HUD_PROFILE_RESULTS%%TRACKER_HUD_RESET%
echo %TRACKER_HUD_GREEN%[GREEN] Profile finished - terminal ready.%TRACKER_HUD_RESET%
popd
exit /b 0

:compute_fail
set "PROFILE_FAILURE_STAGE=Neovim computation (exit %PROFILE_EXIT%)"
:publication_fail
echo.
echo [RED] Tracker_HUD profile failed at %PROFILE_FAILURE_STAGE%.
echo Intended destination (not fresh evidence): "%TRACKER_HUD_PROFILE_RESULTS%"
echo Recoverable report: "%TRACKER_HUD_PROFILE_TEMP%"
if exist "%TRACKER_HUD_PROFILE_STAGE%" echo Staged report: "%TRACKER_HUD_PROFILE_STAGE%"
popd
exit /b 1

:validate_profile_destination
rem Inspect actual attributes, not synthetic directory paths that cmd may normalize.
set "PROFILE_DEST_ATTRIBUTES="
for %%I in ("%TRACKER_HUD_PROFILE_RESULTS%") do set "PROFILE_DEST_ATTRIBUTES=%%~aI"
echo [Tracker_HUD] Destination attributes: "%PROFILE_DEST_ATTRIBUTES%"
rem An existing regular file has a leading dash; directories have a leading d.
rem If an existing path cannot be classified, reject it rather than risk MOVE.
if defined PROFILE_DEST_ATTRIBUTES if not "%PROFILE_DEST_ATTRIBUTES:~0,1%"=="-" exit /b 1
if not defined PROFILE_DEST_ATTRIBUTES if exist "%TRACKER_HUD_PROFILE_RESULTS%" exit /b 1
exit /b 0
