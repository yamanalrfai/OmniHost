# OmniHost

A zero-configuration, local-first deployment engine for people who want to
self-host apps like Nextcloud, Ghost, or Uptime Kuma on their own hardware
without ever touching a terminal.
Scan a QR code from your phone, pick an app, and it's running.

Two pieces:

- **`daemon/`** — a Python/FastAPI service that runs on the home server,
  talks to Docker directly, and streams deploy progress back over a
  WebSocket.
- **`mobile/`** — the Flutter app you pair with the daemon to browse,
  configure, and install apps.

Built and tested on **Debian Linux** , that's the platform I'd recommend
if you're setting this up for the first time or trying to reproduce a
bug. It should run fine on other distros and on Windows too, but Debian
is where the actual day-to-day testing happens.

---

## Requirements

- Python 3.11+
- Docker, installed and running
- Flutter SDK (only needed if you're building/running the mobile app
  from source rather than a pre-built APK)
- A phone with a working camera for scanning the pairing QR code , an
  emulator or a desktop build works for everything else, but can't scan
  a real QR code (there's a workaround for that further down)
- Daemon and phone on the same network

---

## How to run it

Two launcher scripts are included at the project root to handle the
setup for you , venv creation, dependencies, starting the daemon, and
opening the pairing QR code. You don't have to use them; manual steps
are below too if you'd rather see exactly what's happening.

### Linux (Debian — recommended)

**1.Script:**
```bash

chmod +x start_omnihost.sh
./start_omnihost.sh

```

**2.Manual:**
```bash
cd daemon
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

Requirements.txt pulls in `qrcode[pil]` and `Pillow` for QR rendering,
so there's no separate install step for that.

Before starting the daemon, make sure Docker is actually reachable:

```bash
docker ps
```

If that comes back with `permission denied ... docker.sock`, your user
isn't in the `docker` group:

```bash
sudo usermod -aG docker $USER
newgrp docker   # applies it to the current shell without logging out
docker ps       # should work now
```

Once that's clean, start the daemon:

```bash
uvicorn main:app --host 0.0.0.0 --port 8000
```

Leave that terminal running and sanity-check it from a second one:

```bash
curl http://localhost:8000/
```

You should get back:

```json
{"status": "online", "engine": "OmniHost Python Daemon"}
```

If this doesn't work, stop and fix it here , nothing downstream will
until this returns cleanly.

### Windows

```
start_omnihost.bat
```

Double-click it, or run it from a terminal. It checks for Python and
Docker, sets up the venv, starts the daemon in its own window, and opens
the pairing QR code automatically. This path is newer and hasn't had
nearly as much real-world use as the Linux one, so if something breaks,
that's useful to know about.

---

## Getting the pairing QR code

If you used one of the launcher scripts, this already happened
automatically and you can skip ahead. Otherwise, with the daemon
running, open this in a browser (on the daemon machine or any other
device on the same network):

```
http://localhost:8000/api/pair/qr
```

It renders a QR code encoding `{"ip", "port", "token"}` , the daemon's
LAN IP, the port it's on, and a session token generated fresh at
startup. The phone scans this in the next step.

The token lives in memory only and isn't saved anywhere, so it changes
every time the daemon restarts. Don't reuse an old screenshot , scan a
freshly generated one.

If you'd rather grab the pairing values from a terminal than a browser,
they're printed when the daemon starts up too (see Troubleshooting if
you don't see that line).

---

## Running the mobile app

```bash
cd mobile
flutter pub get
flutter devices
flutter run -d <device-id>
```

Any target is fine for poking around the UI — Chrome, Linux desktop,
whatever , but a real phone or an Android emulator is the only way to
get the actual pairing flow working end to end.

---

## Pairing the app with the daemon

On the connect screen, tap **Scan QR code** and point the camera at the
QR from the previous step.

Under the hood this is doing three things:

1. Reading `{"ip", "port", "token"}` out of the QR
2. `POST`ing the token to `http://<ip>:<port>/api/pair` — a quick HTTP
   handshake that fails within 5 seconds with a readable message if the
   token's wrong or the host isn't reachable
3. Opening the deploy WebSocket with the token attached:
   `ws://<ip>:<port>/ws/deploy?token=<token>`

You'll know it worked when the daemon terminal prints
`📱 Client connected via WebSocket.` and the app drops you onto the
Dashboard with the Signal Node lit up amber.

**Pairing code rejected?** The token you scanned doesn't match what the
daemon currently has in memory — almost always because the daemon
restarted (and generated a new one) after you captured the QR. Reopen
`/api/pair/qr` and scan again.

**No camera to test with?** There's a **"paste pairing JSON"** field on
the connect screen for this — grab the JSON the daemon prints on
startup, or decode the QR image with any reader app, and paste the raw
object in. It runs the exact same handshake, just without a camera in
the loop.

There's also an older **"or enter manually"** address field further
down. It predates token-based pairing and can't complete a handshake
against the current daemon at all — it doesn't send a token, so the
WebSocket rejects it outright. Leave it blank.

One exception worth knowing: running an Android emulator on the same
machine as the daemon means the QR will encode your LAN IP, which
doesn't route into the emulator's virtual network. Either swap the `ip`
field for `10.0.2.2` when using "paste pairing JSON," or just test on a
real device.

---

## Installing an app

**Apps** tab → pick something (Nextcloud's a good first test) →
**Install**.

Worth watching three places at once while this runs:

- The daemon terminal, pulling the image and starting the container
- Dashboard → Activity log in the app, streaming progress live
- `docker ps` in a spare terminal — the container should show up once
  the deploy finishes

First install of anything will be slow since Docker has to pull the
image — that's expected, not a bug.

---

## Status tracking

Pull down on the Dashboard to refresh. The app re-checks every
container's live status through the daemon and should show "Running" on
the matching tile.

A couple of things worth trying:

- Open an installed app's detail screen , the button should now read
  **Redeploy**, and the port becomes editable.
- Stop a container by hand (`docker stop omnihost_nextcloud`), then
  refresh the Dashboard — status should flip to "Stopped."

---

## Testing failure paths

Worth actually trying these rather than assuming they work:

- **Daemon drops mid-session** : kill it with Ctrl+C while paired. The
  app should notice and drop back to the connect screen with a message,
  not just hang.
- **Port conflict** : install two apps on the same host port, or edit
  one to a port that's already taken. The error should show up in the
  Activity log.
- **Bad address** : pair with a wrong IP and confirm it times out
  cleanly instead of spinning forever.
- **Stale/invalid token** : reuse an old QR screenshot, or tweak a
  character in a pasted token. You should get a clean "pairing code was
  rejected" message, not a crash or a hang.

---

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `curl http://localhost:8000/` fails | Daemon isn't running, or crashed on startup — check its terminal for a Docker connection error |
| `permission denied ... docker.sock` | Your user isn't in the `docker` group — see the Linux setup above |
| `curl` works on `localhost` but not the LAN IP | Firewall blocking port 8000 on the daemon machine (`sudo ufw allow 8000` on Debian) |
| `"WebSocket /" 403` in the daemon log | The app tried `/` instead of `/ws/deploy` — shouldn't happen on a current build, but if you're on an older one, that's why |
| "That pairing code was rejected" | Token mismatch, usually because the daemon restarted since the QR was generated — refetch `/api/pair/qr` |
| "Couldn't connect to PC" during handshake | Wrong IP/port, daemon unreachable from that network, or a firewall in the way |
| Camera/QR scan doesn't work at all | `mobile_scanner` has no Linux desktop backend, so `flutter run -d linux` can't use a real camera — use a phone, try Chrome with a webcam, or use "paste pairing JSON" |
| Pairing hangs then times out | Wrong IP/port, unreachable network, or (on an emulator) using the LAN IP instead of `10.0.2.2` |
| Install request hangs a while | Normal on first install — Docker's pulling the image. The app allows up to 90 seconds before giving up |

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

start_omnihost.sh          # Linux launcher script
start_omnihost.bat         # Windows launcher script
```
