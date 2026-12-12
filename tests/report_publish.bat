@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem THUD-QA-006 checked publication. A prior destination is never replaced.
rem Both paths must be trusted local paths supplied by runner or fixture.
set "QA006_STAGE=%~1"
set "QA006_DEST=%~2"
set "QA006_FAILURE=arguments"
if not defined QA006_STAGE goto :fail
if not defined QA006_DEST goto :fail
if /I "%QA006_STAGE%"=="%QA006_DEST%" goto :fail
set "QA006_FAILURE=source validation"
if not exist "%QA006_STAGE%" goto :fail
set "QA006_ATTR="
for %%I in ("%QA006_STAGE%") do set "QA006_ATTR=%%~aI"
if not "%QA006_ATTR:~0,1%"=="-" goto :fail
for %%I in ("%QA006_STAGE%") do set "QA006_BYTES=%%~zI"
if not defined QA006_BYTES goto :fail
if "%QA006_BYTES%"=="0" goto :fail
set "QA006_FAILURE=destination validation"
for %%I in ("%QA006_DEST%") do set "QA006_PARENT=%%~dpI"
if not exist "%QA006_PARENT%." goto :fail
if exist "%QA006_DEST%" goto :fail
if exist "%QA006_DEST%\NUL" goto :fail
set "QA006_FAILURE=destination copy"
copy /b "%QA006_STAGE%" "%QA006_DEST%" >nul 2>&1
if errorlevel 1 goto :fail
set "QA006_FAILURE=published byte verification"
fc /b "%QA006_STAGE%" "%QA006_DEST%" >nul 2>&1
if errorlevel 1 goto :fail
for %%I in ("%QA006_DEST%") do set "QA006_PUBLISHED_BYTES=%%~zI"
if not "%QA006_PUBLISHED_BYTES%"=="%QA006_BYTES%" goto :fail
echo [EVIDENCE GREEN] Fresh report published and byte-verified: "%QA006_DEST%"
endlocal & exit /b 0

:fail
echo [EVIDENCE RED] Tracker_HUD report publication failed at %QA006_FAILURE%.
echo Intended destination is NOT verified evidence: "%QA006_DEST%"
echo Recoverable original transcript: "%QA006_STAGE%"
endlocal & exit /b 2
