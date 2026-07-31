# OmniHost

A zero-configuration, local-first deployment engine that lets non-technical
users install and manage self-hosted, open-source apps (Nextcloud, Ghost,
Uptime Kuma, ...) on their own home server — straight from a mobile app,
no terminal required.

OmniHost has two parts:

- **`daemon/`** — a Python (FastAPI) service that runs on the home server,
  talks to Docker, and streams deploy progress over a WebSocket.
- **`mobile/`** — a Flutter app that pairs with the daemon and lets you
  browse, configure, and install apps.

---

## Requirements

- Python 3.11+
- Docker, installed and running
- Flutter SDK
- A phone with a working camera to scan the pairing QR code (an emulator
  or desktop target works for everything else, but can't scan a real QR
  code — see the pairing section below for alternatives)
- Daemon machine and app device on the **same network**

---

## 1. Start the daemon

```bash
cd daemon
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

`requirements.txt` now also installs `qrcode[pil]` and `Pillow`, used to
render the pairing QR code — no separate install step needed.

Confirm Docker is reachable **before** starting the daemon:

```bash
docker ps
```

If you get `permission denied ... docker.sock`, your user isn't in the
`docker` group yet:

```bash
sudo usermod -aG docker $USER
```

Then either fully log out and back in, or apply it to your current shell
without logging out:

```bash
newgrp docker
docker ps   # should now work without sudo
```

Once `docker ps` works cleanly, start the daemon:

```bash
uvicorn main:app --host 0.0.0.0 --port 8000
```

Leave this terminal running. Sanity-check it locally in a second terminal:

```bash
curl http://localhost:8000/
```

Expected:

```json
{"status": "online", "engine": "OmniHost Python Daemon"}
```

If this fails, stop here and fix the daemon — nothing downstream will work
until this returns cleanly.

---

## 2. Get the daemon's pairing QR code

The daemon now handles pairing itself — no need to manually run
`hostname -I` or type an IP into the app. Once it's running, open this
in any browser (on the daemon machine, or another device on the same
network):

```
http://localhost:8000/api/pair/qr
```

This renders a QR code encoding `{"ip", "port", "token"}` — the daemon's
real LAN IP, the port it's running on, and a fresh session token
generated at startup. This is what the phone will scan in the next step.

**Note:** the token is held in memory only and is **not** persisted — it
changes every time the daemon restarts. Always scan a freshly generated
QR code rather than reusing an old screenshot.

If you'd rather confirm the pairing values from the terminal instead of
a browser, they're also printed by the daemon on startup (see
Troubleshooting if you don't see this).

---

## 3. Run the mobile app

```bash
cd mobile
flutter pub get
flutter devices        # see what's available
flutter run -d <device-id>
```

Any target works to check the UI (`chrome`, `linux`, etc.), but a real
phone or Android emulator gives the truest demo experience.

---

## 4. Pair the app with the daemon

On the connect screen, tap **Scan QR code** and point the phone's camera
at the QR code from step 2 (`http://<daemon-ip>:8000/api/pair/qr`).

Behind the scenes, the app:

1. Reads `{"ip", "port", "token"}` from the QR code
2. `POST`s the token to `http://<ip>:<port>/api/pair` (a fast HTTP
   handshake — fails within 5 seconds with a clear message if the token
   is wrong or the host is unreachable)
3. Opens the deploy WebSocket with the token attached:
   `ws://<ip>:<port>/ws/deploy?token=<token>`

**Success looks like:**
- The daemon terminal prints `📱 Client connected via WebSocket.`
- The app navigates to the Dashboard, and the Signal Node lights up amber.

**If the pairing code is rejected:** the token doesn't match what the
daemon currently holds — almost always because the daemon was restarted
(and generated a new token) after the QR code was captured. Re-open
`/api/pair/qr` and scan again.

**No working camera available?** (e.g. testing entirely on one Linux
desktop machine, or an emulator that can't see a real QR code) — there's
a **"paste pairing JSON"** field on the connect screen for exactly this
case. Copy the JSON the daemon prints on startup (or fetch
`/api/pair/qr`, decode it with any QR reader, and copy the resulting
text) and paste the whole object in; it runs the identical handshake
without needing a camera.

There's also a legacy **"or enter manually"** address field further down
the screen — this predates token-based pairing and can no longer
complete a handshake against this daemon (it doesn't send a token, so
the WebSocket will reject it). Leave it blank and use one of the two
methods above instead.

**Exception:** if you're running an Android emulator on the *same
machine* as the daemon, the QR code will encode your LAN IP, which won't
route into the emulator's virtual network. Either use "paste pairing
JSON" with `10.0.2.2` substituted for the `ip` field, or test on a real
device instead.

---

## 5. Install an app

Go to the **Apps** tab → pick a recipe (e.g. Nextcloud) → **Install**.

Watch three places at once:

- **Daemon terminal** — pulling the image, then starting the container
- **App → Dashboard → Activity log** — progress and success messages
  streaming in live
- **A spare terminal:** `docker ps` — the new container should appear
  once the deploy finishes

The first install of any app will be slower, since Docker has to pull the
image from Docker Hub — that's expected.

---

## 6. Confirm status tracking

Back on the **Dashboard**, pull down to refresh. The app re-checks every
container's live status through the daemon and should reflect "Running"
on the matching tile and Signal Node satellite.

Also worth trying:

- Open an installed app's detail screen — the button should now say
  **Redeploy**, and the configured port is editable.
- Stop the container manually (`docker stop omnihost_nextcloud`), then
  refresh the Dashboard — status should flip back to "Stopped".

---

## 7. Test failure paths (worth demoing to judges)

- **Daemon drops mid-session** — stop the daemon (`Ctrl+C`) while the app
  is paired. The app should detect the disconnect and return to the
  connect screen with a message, rather than hanging silently.
- **Port conflict** — try installing two apps on the same host port, or
  edit a port to one that's already taken, and confirm the error shows
  up in the Activity log.
- **Bad address** — try pairing with a wrong IP and confirm it times out
  cleanly with a readable message instead of hanging forever.
- **Stale/invalid pairing token** — scan an old QR screenshot from a
  previous daemon run (or edit a character in a pasted token) and confirm
  the app shows a clean "pairing code was rejected" message rather than
  hanging or crashing.

---

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `curl http://localhost:8000/` fails | Daemon isn't running, or crashed on startup (check for a Docker connection error in its terminal) |
| `permission denied ... docker.sock` | Your user isn't in the `docker` group yet — see step 1 |
| `curl` works on `localhost` but not on the LAN IP | Firewall blocking port 8000 on the daemon machine (e.g. `sudo ufw allow 8000` on Linux) |
| `"WebSocket /" 403` in the daemon log | The app connected to `/` instead of `/ws/deploy` — fixed automatically now, but if you're on an older build of the app, add `/ws/deploy` to the address manually |
| "That pairing code was rejected" | The token in the QR/pasted JSON doesn't match the daemon's current in-memory token — usually because the daemon restarted since the code was generated. Re-fetch `/api/pair/qr` and scan/paste again |
| "Couldn't connect to PC" during the HTTP handshake | Wrong IP/port, daemon not reachable from that network, or a firewall blocking port 8000 |
| Camera / QR scan doesn't work at all | `mobile_scanner` (the scanning package) has no Linux desktop backend — `flutter run -d linux` can't scan real QR codes. Use a real phone, try `flutter run -d chrome` with a webcam, or use the "paste pairing JSON" dev field on the connect screen instead |
| Pairing hangs, then times out | Wrong IP/port, daemon not reachable from that network, or (on emulator) using the LAN IP instead of `10.0.2.2` |
| Install request hangs indefinitely | Docker is slow to pull the image (expected on first install) — the app allows up to 90 seconds before timing out |

---

## Project structure

```
daemon/
├── main.py               # FastAPI app: health check, /api/pair,
│                          #   /api/pair/qr, WebSocket (/ws/deploy)
├── pairing.py             # Session token generation/validation, LAN IP discovery
├── models.py              # Pydantic request/response models (incl. PairRequest)
├── docker_manager.py      # Docker SDK wrapper (deploy, status)
├── recipes/               # One JSON file per installable app
└── requirements.txt

mobile/lib/
├── main.dart
├── theme/
│   └── app_theme.dart
├── models/
│   ├── app_recipe.dart
│   ├── app_state.dart
│   ├── daemon_status.dart
│   ├── log_entry.dart
│   └── pairing_payload.dart      # Parses/validates the QR payload
├── services/
│   ├── daemon_service.dart
│   ├── pairing_service.dart      # POST /api/pair handshake
│   └── pairing_storage.dart      # Persists last successful pairing
├── widgets/
│   ├── signal_node.dart
│   ├── app_tile.dart
│   ├── terminal_log.dart
│   ├── section_header.dart
│   └── status_pill.dart
└── screens/
    ├── connect_screen.dart       # Scan QR / paste JSON (dev) / legacy manual entry
    ├── qr_scanner_screen.dart    # Camera-based QR scanner (mobile_scanner)
    ├── main_shell.dart
    ├── dashboard_screen.dart
    ├── catalog_screen.dart
    └── app_detail_screen.dart
```
