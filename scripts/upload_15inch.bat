@echo off
REM Build and OTA-upload ChronoBloom firmware to the 15" clock.
REM Usage: upload_15inch.bat <address>, from any directory. Or create
REM scripts\upload_15inch.local.bat once (see below) and then just double-click.
REM
REM WHY THIS TARGETS AN IP AND NOT esp32c3-v3-15inch.local
REM DEVICE_HOSTNAME is a compile-time constant, so every unit built from the
REM same environment claims the same .local name and whichever wins the mDNS
REM race owns it. MEASURED 2026-08-01: a .local name resolved to a bare test
REM board instead of the clock. An OTA to that name flashes whatever
REM answered. So this script talks to the 15" by address, and reads /diag first
REM so you can see which device and which firmware you are about to overwrite.

setlocal
set REPO_ROOT=%~dp0..
set ENV_NAME=esp32c3_v3_15inch
REM Where the clock is: the first argument, else scripts\upload_15inch.local.bat
REM (one line, set TARGET=address; it stays on your PC and is never committed).
set TARGET=%~1
if "%TARGET%"=="" if exist "%~dp0upload_15inch.local.bat" call "%~dp0upload_15inch.local.bat"
if "%TARGET%"=="" (
    echo No address for the 15inch clock.
    echo   Run:  upload_15inch.bat ^<address^>
    echo   or create scripts\upload_15inch.local.bat holding one line:  set TARGET=^<address^>
    pause
    exit /b 1
)
set FIRMWARE_BIN=%REPO_ROOT%\.pio\build\%ENV_NAME%\firmware.bin

echo ==========================================================
echo  ChronoBloom - 15inch build + OTA upload
echo  target: %TARGET%
echo ==========================================================

cd /d "%REPO_ROOT%"

echo.
echo [1/3] Asking %TARGET% who it is ...
curl -s -f -m 8 "http://%TARGET%/diag" -o "%TEMP%\cb15_diag.json"
if errorlevel 1 (
    echo.
    echo NO ANSWER from %TARGET%.
    echo   - Is the 15inch clock powered on and on WiFi?
    echo   - If its address changed, check the router, then pass the new
    echo     address, or edit TARGET in scripts\upload_15inch.local.bat.
    pause
    exit /b 1
)
type "%TEMP%\cb15_diag.json"
echo.

findstr /C:"\"clock_pixel_count\":96" "%TEMP%\cb15_diag.json" >nul
if errorlevel 1 (
    echo.
    echo REFUSING: %TARGET% does not report the 15inch 96-LED chain, so it is
    echo not a 15inch clock. Nothing was sent. For an 8inch, use upload_8inch.bat.
    pause
    exit /b 1
)
echo.
choice /C YN /N /M "Send new firmware to this clock? (Y/N) "
if errorlevel 2 (
    echo Canceled. Nothing written.
    pause
    exit /b 0
)

echo.
echo [2/3] Building %ENV_NAME% ...
pio run -e %ENV_NAME%
if errorlevel 1 (
    echo.
    echo BUILD FAILED - aborting upload. Nothing was sent to the clock.
    pause
    exit /b 1
)

echo.
echo [3/3] Uploading to http://%TARGET%/update ...
curl -f -m 120 -F "image=@%FIRMWARE_BIN%" "http://%TARGET%/update"
if errorlevel 1 (
    echo.
    echo OTA UPLOAD FAILED.
    echo   - Try browsing to http://%TARGET%/update and picking the .bin by hand:
    echo     %FIRMWARE_BIN%
    echo   - USB fallback: pio run -e %ENV_NAME% -t upload --upload-protocol esptool
    pause
    exit /b 1
)

echo.
echo Done. The clock reboots on its own; give it about 15 seconds.
echo Then check the version it came back on:
curl -s -m 15 "http://%TARGET%/diag"
echo.
pause
