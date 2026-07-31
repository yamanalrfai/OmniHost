#!/usr/bin/env bash
# Starts the OmniHost daemon and opens the pairing QR code in your browser.
# Place this file in the same folder as daemon/ and mobile/ before running.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR/daemon"

if ! command -v python3 &> /dev/null; then
    echo "Python 3 was not found on this computer."
    echo "Install it (e.g. 'sudo apt install python3 python3-venv') and try again."
    read -p "Press Enter to close..."
    exit 1
fi

if [ ! -d venv ]; then
    echo "Setting up OmniHost for the first time, this may take a minute..."
    python3 -m venv venv
fi

# Always call the venv's own interpreter by its exact path from here on,
# rather than relying on `source venv/bin/activate` + bare `python3`/`pip`.
# This avoids picking up a different Python (e.g. one from ~/.local or
# another venv still cached on PATH) and sidesteps Debian/Ubuntu's
# "externally-managed-environment" restriction, which only applies to the
# system Python, not this isolated one.
PYTHON="$SCRIPT_DIR/daemon/venv/bin/python3"

# If venv creation didn't bundle pip (missing python3-venv/ensurepip on
# some Debian setups), bootstrap it now instead of failing later.
if ! "$PYTHON" -m pip --version &> /dev/null; then
    echo "Setting up pip inside the virtual environment..."
    "$PYTHON" -m ensurepip --upgrade
fi

echo "Checking dependencies..."
"$PYTHON" -m pip install --quiet -r requirements.txt

echo "Starting the OmniHost daemon..."
"$PYTHON" -m uvicorn main:app --host 0.0.0.0 --port 8000 &
DAEMON_PID=$!

cleanup() {
    echo
    echo "Stopping the OmniHost daemon..."
    kill "$DAEMON_PID" 2>/dev/null
}
trap cleanup EXIT

echo "Waiting for the daemon to be ready..."
until curl -s -o /dev/null http://localhost:8000/ 2>/dev/null; do
    sleep 1
done

echo "Opening your pairing QR code..."
if command -v xdg-open &> /dev/null; then
    xdg-open "http://localhost:8000/api/pair/qr" 2>/dev/null
else
    echo "Couldn't open a browser automatically. Open this link manually:"
    echo "  http://localhost:8000/api/pair/qr"
fi

echo
echo "=================================================================="
echo " Scan the QR code that just opened using the OmniHost mobile app."
echo " Keep this window open while you use the app."
echo " Press Ctrl+C here to stop the daemon when you're done."
echo "=================================================================="
echo

wait "$DAEMON_PID"