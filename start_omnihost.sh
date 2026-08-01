#!/usr/bin/env bash
# ==============================================================================
# OmniHost Unified Launcher
# Starts the FastAPI Docker Daemon & Launches the Flutter Control Panel
# ==============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DAEMON_DIR="$SCRIPT_DIR/daemon"
MOBILE_DIR="$SCRIPT_DIR/mobile"

echo "=================================================================="
echo " Starting OmniHost Engine Setup..."
echo "=================================================================="

# ------------------------------------------------------------------------------
# 1. System & Dependency Checks
# ------------------------------------------------------------------------------

# Check Python 3
if ! command -v python3 &> /dev/null; then
    echo "[!] Error: Python 3 was not found on this computer."
    echo "    Please install it (e.g., 'sudo apt install python3 python3-venv') and try again."
    read -p "Press Enter to close..."
    exit 1
fi

# Check Docker Reachability
if ! command -v docker &> /dev/null; then
    echo "[!] Error: Docker CLI is not installed."
    exit 1
fi

if ! docker ps &> /dev/null; then
    echo "[!] Error: Cannot connect to Docker daemon."
    echo "    Make sure Docker is running and your user is in the 'docker' group:"
    echo "    'sudo usermod -aG docker \$USER' (then re-log or run 'newgrp docker')"
    exit 1
fi

# ------------------------------------------------------------------------------
# 2. Virtual Environment & Python Daemon Setup
# ------------------------------------------------------------------------------
cd "$DAEMON_DIR"

if [ ! -d "venv" ]; then
    echo "[+] Creating Python virtual environment..."
    python3 -m venv venv
fi

PYTHON="$DAEMON_DIR/venv/bin/python3"

# Ensure pip exists inside venv (Debian/Ubuntu fallback)
if ! "$PYTHON" -m pip --version &> /dev/null; then
    echo "[+] Bootstrapping pip inside virtual environment..."
    "$PYTHON" -m ensurepip --upgrade
fi

echo "[+] Verifying Python dependencies (FastAPI, Docker SDK, Pillow)..."
"$PYTHON" -m pip install --quiet -r requirements.txt

# ------------------------------------------------------------------------------
# 3. Process Lifetime & Cleanup Handler
# ------------------------------------------------------------------------------
DAEMON_PID=""
FLUTTER_PID=""

cleanup() {
    echo
    echo "=================================================================="
    echo " Shutting down OmniHost Services..."
    echo "=================================================================="
    if [ -n "$DAEMON_PID" ] && kill -0 "$DAEMON_PID" 2>/dev/null; then
        echo "[+] Stopping Python daemon (PID $DAEMON_PID)..."
        kill "$DAEMON_PID" 2>/dev/null || true
    fi
    if [ -n "$FLUTTER_PID" ] && kill -0 "$FLUTTER_PID" 2>/dev/null; then
        echo "[+] Stopping Flutter desktop app (PID $FLUTTER_PID)..."
        kill "$FLUTTER_PID" 2>/dev/null || true
    fi
    echo "[✓] Cleanup complete."
}

trap cleanup EXIT INT TERM

# ------------------------------------------------------------------------------
# 4. Launch Daemon Background Process
# ------------------------------------------------------------------------------
echo "[+] Starting OmniHost FastAPI Daemon on 0.0.0.0:8000..."
"$PYTHON" -m uvicorn main:app --host 0.0.0.0 --port 8000 &
DAEMON_PID=$!

echo "[+] Waiting for daemon health check..."
until curl -s -o /dev/null http://localhost:8000/ 2>/dev/null; do
    sleep 1
done

echo "[✓] Daemon is online."

# ------------------------------------------------------------------------------
# 5. Launch Flutter Desktop Client & Open QR Browser
# ------------------------------------------------------------------------------
echo "[+] Opening pairing QR code page in default web browser..."
if command -v xdg-open &> /dev/null; then
    xdg-open "http://localhost:8000/api/pair/qr" 2>/dev/null || true
fi

cd "$MOBILE_DIR"
FLUTTER_BUNDLE="build/linux/x64/release/bundle/mobile"

if [ -f "$FLUTTER_BUNDLE" ]; then
    echo "[+] Launching compiled Linux Flutter UI..."
    "./$FLUTTER_BUNDLE" &
    FLUTTER_PID=$!
elif command -v flutter &> /dev/null; then
    echo "[+] Launching Flutter via CLI (Desktop Linux)..."
    flutter run -d linux &
    FLUTTER_PID=$!
fi
# ------------------------------------------------------------------------------
# 6. Status Output & Process Hold
# ------------------------------------------------------------------------------
echo
echo "=================================================================="
echo " OmniHost is fully operational!"
echo " Scan the pairing QR code using your mobile device app."
echo " If testing on desktop, use the 'paste pairing JSON' option."
echo "  Keep this terminal window open during your session."
echo " Press Ctrl+C to shut down all processes."
echo "=================================================================="
echo

# Wait for daemon process to keep script alive
wait "$DAEMON_PID"
