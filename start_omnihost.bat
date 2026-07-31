@echo off
:: Starts the OmniHost daemon and opens the pairing QR code in your browser.
:: Place this file in the same folder as the daemon and mobile folders before running.

setlocal
cd /d "%~dp0daemon"

where python >nul 2>&1
if errorlevel 1 (
    echo Python was not found on this computer.
    echo Install it from https://www.python.org/downloads/ and try again.
    echo IMPORTANT: during install, check the box "Add python.exe to PATH".
    pause
    exit /b 1
)

if not exist venv (
    echo Setting up OmniHost for the first time, this may take a minute...
    python -m venv venv
)

call venv\Scripts\activate.bat
echo Checking dependencies...
python -m pip install --quiet -r requirements.txt

echo Starting the OmniHost daemon...
start "OmniHost Daemon" cmd /k venv\Scripts\python.exe -m uvicorn main:app --host 0.0.0.0 --port 8000

echo Waiting for the daemon to be ready...
:waitloop
powershell -NoProfile -Command "try { Invoke-WebRequest -UseBasicParsing http://localhost:8000/ -TimeoutSec 1 | Out-Null; exit 0 } catch { exit 1 }" >nul 2>&1
if errorlevel 1 (
    timeout /t 1 /nobreak >nul
    goto waitloop
)

echo Opening your pairing QR code...
start "" "http://localhost:8000/api/pair/qr"

echo.
echo ==================================================================
echo  Scan the QR code that just opened using the OmniHost mobile app.
echo  Keep the "OmniHost Daemon" window open while you use the app.
echo  Close that window when you're done to stop the daemon.
echo ==================================================================
echo.
pause