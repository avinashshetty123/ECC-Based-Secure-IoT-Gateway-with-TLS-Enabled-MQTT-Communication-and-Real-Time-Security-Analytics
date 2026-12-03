@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"

echo.
echo  ============================================================
echo   IoT Secure Gateway  ^|  Full Setup ^& Start
echo  ============================================================
echo.

rem ── 1. Python ────────────────────────────────────────────────
echo [1/7] Checking Python...
python --version >nul 2>&1
if errorlevel 1 (
    echo.
    echo  ERROR: Python not found on PATH.
    echo  Install Python 3.12 from https://python.org
    echo  Make sure to tick "Add Python to PATH" during install.
    echo.
    pause & exit /b 1
)
for /f "tokens=2" %%v in ('python --version 2^>^&1') do set PYVER=%%v
echo  Found Python %PYVER%

rem ── 2. Node.js ───────────────────────────────────────────────
echo [2/7] Checking Node.js...
node --version >nul 2>&1
if errorlevel 1 (
    echo.
    echo  ERROR: Node.js not found on PATH.
    echo  Install Node.js 20+ from https://nodejs.org
    echo.
    pause & exit /b 1
)
for /f %%v in ('node --version 2^>^&1') do set NODEVER=%%v
echo  Found Node.js %NODEVER%

rem ── 3. OpenSSL (Git for Windows) ─────────────────────────────
echo [3/7] Checking OpenSSL...
set OPENSSL=
if exist "C:\Program Files\Git\usr\bin\openssl.exe" set "OPENSSL=C:\Program Files\Git\usr\bin\openssl.exe"
where openssl >nul 2>&1 && set "OPENSSL=openssl"
if "!OPENSSL!"=="" (
    echo.
    echo  ERROR: OpenSSL not found.
    echo  Install Git for Windows from https://git-scm.com
    echo  It includes OpenSSL. No extra steps needed.
    echo.
    pause & exit /b 1
)
echo  Found OpenSSL

rem ── 4. Mosquitto (auto-download if missing) ──────────────────
echo [4/7] Checking Mosquitto...

rem Use local tools\mosquitto if present, else check default install, else download
set "MOSQ_LOCAL=%~dp0tools\mosquitto"
set "MOSQ_DEFAULT=C:\Program Files\mosquitto"

if exist "!MOSQ_LOCAL!\mosquitto.exe" (
    set "MOSQ_DIR=!MOSQ_LOCAL!"
    echo  Found local Mosquitto at tools\mosquitto\
    goto :mosq_ok
)
if exist "!MOSQ_DEFAULT!\mosquitto.exe" (
    set "MOSQ_DIR=!MOSQ_DEFAULT!"
    echo  Found system Mosquitto at C:\Program Files\mosquitto\
    goto :mosq_ok
)

echo  Mosquitto not found. Downloading portable build...
if not exist "tools" mkdir tools

rem Download the official Mosquitto Windows zip (no installer needed)
set "MOSQ_VER=2.0.21"
set "MOSQ_ZIP=tools\mosquitto.zip"
set "MOSQ_URL=https://mosquitto.org/files/binary/win64/mosquitto-%MOSQ_VER%-install-windows-x64.exe"

rem Use PowerShell to download the installer and run it silently to a custom dir
echo  Downloading mosquitto %MOSQ_VER% installer...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
    "try { Invoke-WebRequest -Uri '%MOSQ_URL%' -OutFile 'tools\mosq_setup.exe' -UseBasicParsing } catch { Write-Error $_.Exception.Message; exit 1 }"
if errorlevel 1 (
    echo  ERROR: Download failed. Check your internet connection.
    pause & exit /b 1
)

echo  Installing Mosquitto to tools\mosquitto\ ...
rem /S = silent, /D sets install dir (must be last, no quotes)
"tools\mosq_setup.exe" /S /D=%~dp0tools\mosquitto
if errorlevel 1 (
    echo  ERROR: Mosquitto installer failed.
    del /q tools\mosq_setup.exe 2>nul
    pause & exit /b 1
)
del /q tools\mosq_setup.exe 2>nul

if not exist "!MOSQ_LOCAL!\mosquitto.exe" (
    echo  ERROR: Mosquitto install completed but exe not found.
    echo  Try installing manually from https://mosquitto.org/download/
    pause & exit /b 1
)
set "MOSQ_DIR=!MOSQ_LOCAL!"
echo  Mosquitto installed to tools\mosquitto\

:mosq_ok

rem Write MOSQUITTO_DIR to backend\.env so Python picks it up
echo  Setting MOSQUITTO_DIR in backend\.env...
if not exist "backend\.env" (
    echo MOSQUITTO_DIR=!MOSQ_DIR!> backend\.env
) else (
    rem Remove any existing MOSQUITTO_DIR line and append the new one
    powershell -NoProfile -ExecutionPolicy Bypass -Command ^
        "$f='backend\.env'; $lines=(Get-Content $f -ErrorAction SilentlyContinue) -notmatch '^MOSQUITTO_DIR'; $lines+'MOSQUITTO_DIR=!MOSQ_DIR!' | Set-Content $f"
)

rem ── 5. Python venv + packages ────────────────────────────────
echo [5/7] Setting up Python environment...
if not exist ".venv\Scripts\python.exe" (
    echo  Creating virtual environment...
    python -m venv .venv
    if errorlevel 1 ( echo  ERROR: venv creation failed. & pause & exit /b 1 )
)
echo  Installing Python packages (first run may take a minute)...
.venv\Scripts\python.exe -m pip install --quiet --upgrade pip
.venv\Scripts\python.exe -m pip install --quiet -r backend\requirements.txt
if errorlevel 1 ( echo  ERROR: pip install failed. & pause & exit /b 1 )
echo  Python environment ready.

rem ── 6. Credentials + certificates ───────────────────────────
echo [6/7] Setting up credentials and certificates...
if not exist "backend\config\secrets\credentials.json" (
    echo  Generating device passwords...
    .venv\Scripts\python.exe backend\scripts\setup_credentials.py
    if errorlevel 1 ( echo  ERROR: setup_credentials.py failed. & pause & exit /b 1 )
)
if not exist "backend\certificates\server\server.crt" (
    echo  Generating ECC certificates...
    powershell -ExecutionPolicy Bypass -File backend\scripts\gen_certs.ps1
    if errorlevel 1 ( echo  ERROR: gen_certs.ps1 failed. & pause & exit /b 1 )
)
echo  Credentials and certificates ready.

rem ── 7. Frontend packages ─────────────────────────────────────
echo [7/7] Installing frontend packages...
if not exist "frontend\node_modules" (
    echo  Running npm install (first run may take a minute)...
    pushd frontend
    call npm install --silent
    if errorlevel 1 ( popd & echo  ERROR: npm install failed. & pause & exit /b 1 )
    popd
)
echo  Frontend packages ready.

rem ── Launch ───────────────────────────────────────────────────
echo.
echo  ============================================================
echo   All done! Launching servers...
echo  ============================================================
echo.
echo   Backend API  ->  http://127.0.0.1:8600
echo   Frontend UI  ->  http://localhost:3000   ^<-- open this
echo.
echo   Close either window to stop that server.
echo.

start "IoT Backend  :8600" powershell -NoExit -ExecutionPolicy Bypass -File backend\scripts\start_backend.ps1
timeout /t 3 /nobreak >nul
start "IoT Frontend :3000" cmd /k "cd /d "%~dp0frontend" && npm run dev"
timeout /t 8 /nobreak >nul
start "" http://localhost:3000

exit /b 0
