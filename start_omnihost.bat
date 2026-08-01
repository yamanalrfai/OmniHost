@echo off
:: ==============================================================================
:: OmniHost Unified Windows Launcher
:: Starts the FastAPI Daemon, opens the pairing QR code, and (if available)
:: launches the Flutter Windows app.
:: ==============================================================================

setlocal enabledelayedexpansion

set "ROOT_DIR=%~dp0"
set "DAEMON_DIR=%ROOT_DIR%daemon"
set "MOBILE_DIR=%ROOT_DIR%mobile"
set "DAEMON_WINDOW_TITLE=OmniHost Daemon"

echo ==================================================================
echo  Starting OmniHost Engine Setup (Windows)...
echo ==================================================================

:: ------------------------------------------------------------------------------
:: 1. System checks — Python and Docker are both hard requirements. Failing
::    fast here with a clear message beats letting the daemon crash silently
::    in a hidden window and hanging the health-check loop forever.
:: ------------------------------------------------------------------------------
where python >nul 2>&1
if errorlevel 1 (
    echo [!] Error: Python was not found on this computer.
    echo     Download and install Python from https://www.python.org/downloads/
    echo     IMPORTANT: Check the box "Add python.exe to PATH" during setup.
    echo.
    pause
    exit /b 1
)

where docker >nul 2>&1
if errorlevel 1 (
    echo [!] Error: Docker was not found on this computer.
    echo     OmniHost needs Docker Desktop to run apps. Install it from
    echo     https://www.docker.com/products/docker-desktop/ and try again.
    echo.
    pause
    exit /b 1
)

docker ps >nul 2>&1
if errorlevel 1 (
    echo [!] Error: Docker Desktop doesn't seem to be running.
    echo     Open Docker Desktop, wait for it to finish starting, then run
    echo     this script again.
    echo.
    pause
    exit /b 1
)

echo [v] Python and Docker are ready.

:: ------------------------------------------------------------------------------
:: 2. Clean up a previous OmniHost Daemon instance, if one is still running.
::    Makes re-running this script after a crash/close safe instead of
::    hitting a "port already in use" failure with no clear explanation.
:: ------------------------------------------------------------------------------
tasklist /FI "WINDOWTITLE eq %DAEMON_WINDOW_TITLE%" 2>NUL | find /I "cmd.exe" >NUL
if not errorlevel 1 (
    echo [+] Stopping a previous OmniHost Daemon instance...
    taskkill /FI "WINDOWTITLE eq %DAEMON_WINDOW_TITLE%" /T /F >nul 2>&1
    timeout /t 1 /nobreak >nul
)

:: ------------------------------------------------------------------------------
:: 3. Virtual environment & Python dependencies
:: ------------------------------------------------------------------------------
cd /d "%DAEMON_DIR%"

if not exist "venv" (
    echo [+] Setting up OmniHost for the first time, this may take a minute...
    python -m venv venv
)

set "PYTHON_BIN=%DAEMON_DIR%\venv\Scripts\python.exe"

if not exist "%PYTHON_BIN%" (
    echo [!] Error: The virtual environment looks broken ^(missing python.exe^).
    echo     Delete the "venv" folder inside "daemon" and run this script again.
    echo.
    pause
    exit /b 1
)

:: Defensive: bootstrap pip if venv creation didn't bundle it.
"%PYTHON_BIN%" -m pip --version >nul 2>&1
if errorlevel 1 (
    echo [+] Setting up pip inside the virtual environment...
    "%PYTHON_BIN%" -m ensurepip --upgrade
)

echo [+] Checking dependencies...
"%PYTHON_BIN%" -m pip install --quiet -r requirements.txt

:: ------------------------------------------------------------------------------
:: 4. Launch the daemon in its own VISIBLE window (not minimized). If it
::    crashes on startup, "cmd /k" keeps the window open so the error is
::    actually readable instead of flashing away instantly.
:: ------------------------------------------------------------------------------
echo [+] Starting the OmniHost daemon...
start "%DAEMON_WINDOW_TITLE%" cmd /k "%PYTHON_BIN%" -m uvicorn main:app --host 0.0.0.0 --port 8000

echo [+] Waiting for the daemon to be ready...
set "RETRY_COUNT=0"
set "MAX_RETRIES=30"

:waitloop
set /a RETRY_COUNT+=1
powershell -NoProfile -Command "try { $r = Invoke-WebRequest -UseBasicParsing http://localhost:8000/ -TimeoutSec 1; if ($r.StatusCode -eq 200) { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>&1
if not errorlevel 1 goto daemon_ready

if %RETRY_COUNT% GEQ %MAX_RETRIES% goto daemon_timeout
timeout /t 1 /nobreak >nul
goto waitloop

:daemon_timeout
echo.
echo [!] The daemon didn't respond after %MAX_RETRIES% seconds.
echo     Check the "%DAEMON_WINDOW_TITLE%" window for the actual error —
echo     common causes are port 8000 already being used by another program,
echo     or Docker Desktop still finishing its own startup.
echo.
pause
exit /b 1

:daemon_ready
echo [v] Daemon is online.

:: ------------------------------------------------------------------------------
:: 5. Open the pairing QR code in the default browser
:: ------------------------------------------------------------------------------
echo [+] Opening your pairing QR code...
start "" "http://localhost:8000/api/pair/qr"

:: ------------------------------------------------------------------------------
:: 6. Launch the Flutter Windows client, if a build is available
:: ------------------------------------------------------------------------------
cd /d "%MOBILE_DIR%"
set "FLUTTER_EXE=%MOBILE_DIR%\build\windows\x64\runner\Release\mobile.exe"

if exist "%FLUTTER_EXE%" (
    echo [+] Launching the OmniHost Windows app...
    start "" "%FLUTTER_EXE%"
) else (
    where flutter >nul 2>&1
    if not errorlevel 1 (
        echo [+] Launching via Flutter CLI ^(Windows Desktop^)...
        start "" flutter run -d windows
    ) else (
        echo [*] No Windows app build found — running in server-only mode.
        echo     Scan the QR code above with the OmniHost mobile app instead.
    )
)

:: ------------------------------------------------------------------------------
:: 7. Status
:: ------------------------------------------------------------------------------
echo.
echo ==================================================================
echo  OmniHost is now running!
echo.
echo  1. Scan the QR code that just opened using the OmniHost mobile app.
echo  2. The daemon runs in the separate "%DAEMON_WINDOW_TITLE%" window —
echo     leave THAT window open while you use OmniHost.
echo  3. To stop the server, close the "%DAEMON_WINDOW_TITLE%" window
echo     ^(or just run this script again next time — it cleans up
echo     automatically^).
echo ==================================================================
echo.
pause
