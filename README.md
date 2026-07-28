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
- A phone, emulator, or desktop target for the Flutter app
- Daemon machine and app device on the **same network**

---

## 1. Start the daemon

```bash
cd daemon
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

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

## 2. Find the daemon machine's IP

```bash
hostname -I
```

Note the first address, e.g. `192.168.1.42`. This is what the mobile app
will connect to — **not** `localhost`, since the app and the daemon
usually aren't on the same device.

Confirm it's reachable over the network (from another device on the same
Wi-Fi, or just the same machine again):

```bash
curl http://192.168.1.42:8000/
```

If this fails but `localhost` worked, it's a firewall blocking port 8000
on the daemon machine — allow it (e.g. `sudo ufw allow 8000` on Linux)
and retest.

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

On the connect screen, enter just the host and port:

```
192.168.1.42:8000
```

The app automatically resolves this to the daemon's real endpoint
(`ws://192.168.1.42:8000/ws/deploy`) — you don't need to type the scheme
or the path.

**Exception:** if you're running an Android emulator on the *same
machine* as the daemon, use `10.0.2.2:8000` instead — `10.0.2.2` is the
emulator's alias for the host machine, and your LAN IP won't route into
the emulator's virtual network.

Tap **Pair with server**.

**Success looks like:**
- The daemon terminal prints `📱 Client connected via WebSocket.`
- The app navigates to the Dashboard, and the Signal Node lights up amber.

**If pairing times out:** wrong IP, daemon not running, or a firewall /
network mismatch between the two devices.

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

---

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `curl http://localhost:8000/` fails | Daemon isn't running, or crashed on startup (check for a Docker connection error in its terminal) |
| `permission denied ... docker.sock` | Your user isn't in the `docker` group yet — see step 1 |
| `curl` works on `localhost` but not on the LAN IP | Firewall blocking port 8000 on the daemon machine |
| `"WebSocket /" 403` in the daemon log | The app connected to `/` instead of `/ws/deploy` — fixed automatically now, but if you're on an older build of the app, add `/ws/deploy` to the address manually |
| Pairing hangs, then times out | Wrong IP/port, daemon not reachable from that network, or (on emulator) using the LAN IP instead of `10.0.2.2` |
| Install request hangs indefinitely | Docker is slow to pull the image (expected on first install) — the app allows up to 90 seconds before timing out |

---

## Project structure

```
daemon/
├── main.py              # FastAPI app, WebSocket endpoint (/ws/deploy)
├── models.py             # Pydantic request/response models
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
│   └── log_entry.dart
├── services/
│   └── daemon_service.dart
├── widgets/
│   ├── signal_node.dart
│   ├── app_tile.dart
│   ├── terminal_log.dart
│   ├── section_header.dart
│   └── status_pill.dart
└── screens/
    ├── connect_screen.dart
    ├── main_shell.dart
    ├── dashboard_screen.dart
    ├── catalog_screen.dart
    └── app_detail_screen.dart
```
