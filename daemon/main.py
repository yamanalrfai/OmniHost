import asyncio
import io
import json
import os
import tarfile
from fastapi import FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect
from fastapi.responses import StreamingResponse
from pydantic import ValidationError
import qrcode
from docker_manager import DockerManager
from models import DeployPayload, PairRequest
from pairing import get_local_ip, get_session_token, validate_token

app = FastAPI(
    title="OmniHost Engine",
    description="Zero-configuration local container orchestrator for non-technical users.",
    version="1.0.0"
)

# Initialize the Docker SDK abstraction layer
docker_mgr = DockerManager()

# The port the daemon is actually running on. Overridable via the OMNIHOST_PORT
# env var if the process is launched with a non-default port; used to build the
# QR pairing payload so it reflects reality rather than a hardcoded guess.
DAEMON_PORT = int(os.environ.get("OMNIHOST_PORT", "8000"))

# --- TEMPORARY DEV AID: remove once real QR/camera testing is available ---
# Prints the exact JSON the QR code encodes, straight from the daemon's
# actual in-memory token, so it can be copy-pasted into the app's
# "paste pairing JSON" dev field without needing a camera at all.
print("PAIR WITH:", json.dumps({
    "ip": get_local_ip(),
    "port": DAEMON_PORT,
    "token": get_session_token(),
}))
# --- end dev aid ---

def get_recipe_for_image(image_tag: str):
    """Finds the corresponding JSON recipe for a requested Docker image."""
    recipes_dir = os.path.join(os.path.dirname(__file__), "recipes")
    if not os.path.exists(recipes_dir):
        return {}
        
    for filename in os.listdir(recipes_dir):
        if filename.endswith(".json"):
            with open(os.path.join(recipes_dir, filename), "r") as f:
                try:
                    recipe = json.load(f)
                    if recipe.get("image") == image_tag:
                        return recipe
                except json.JSONDecodeError:
                    continue
    return {}


# In-memory record of what's been deployed this session, keyed by app_name.
# The frontend only ever sends `app_name` for stop/delete/export — it doesn't
# resend the image or volumes it used to deploy — so the daemon needs to
# remember which recipe (and therefore which volumes) each running app_name
# corresponds to. This is intentionally NOT persisted to disk; see
# `_rebuild_registry_from_running_containers` for how it survives a daemon
# restart instead.
DEPLOYED_APPS: dict[str, dict] = {}


def _rebuild_registry_from_running_containers():
    """
    Repopulates DEPLOYED_APPS from whatever OmniHost containers Docker
    already knows about, so a daemon restart doesn't orphan stop/delete/
    export for apps that were deployed in a previous session.
    """
    try:
        containers = docker_mgr.client.containers.list(all=True, filters={"name": "omnihost_"})
    except Exception as e:
        print(f"⚠️ Could not rebuild app registry from Docker: {e}")
        return

    for container in containers:
        try:
            image_tag = container.image.tags[0] if container.image.tags else None
        except Exception:
            image_tag = None
        if not image_tag:
            continue

        recipe = get_recipe_for_image(image_tag)
        DEPLOYED_APPS[container.name] = {
            "image": image_tag,
            "volumes": recipe.get("volumes", []),
        }

    if DEPLOYED_APPS:
        print(f"🔁 Rebuilt app registry for: {', '.join(DEPLOYED_APPS.keys())}")


_rebuild_registry_from_running_containers()

@app.get("/")
async def health_check():
    """Simple HTTP check to confirm the daemon is alive."""
    return {"status": "online", "engine": "OmniHost Python Daemon"}

@app.post("/api/pair")
async def pair(payload: PairRequest):
    """
    HTTP handshake step of QR pairing. The mobile app POSTs the token it read
    from the QR code here before opening the deploy WebSocket.
    """
    if not validate_token(payload.token):
        raise HTTPException(status_code=401, detail="Invalid or expired pairing token.")
    return {"status": "success", "message": "Paired."}


@app.get("/api/pair/qr")
async def pair_qr():
    """
    Renders a QR code (PNG) encoding {"ip", "port", "token"} so a companion
    UI (e.g. a local web page or desktop app) can display it for scanning.
    """
    payload = {
        "ip": get_local_ip(),
        "port": DAEMON_PORT,
        "token": get_session_token(),
    }
    img = qrcode.make(json.dumps(payload))

    buffer = io.BytesIO()
    img.save(buffer, format="PNG")
    buffer.seek(0)

    return StreamingResponse(buffer, media_type="image/png")


@app.get("/api/apps/{app_name}/export")
async def export_app_data(app_name: str, token: str | None = Query(default=None)):
    """
    Lets the user pull their own data back out of a self-hosted app — the
    whole point of self-hosting over a locked-in cloud service. Packages
    the app's Docker volume(s) into a single .tar.gz and streams it back.

    Gated by the same pairing token as everything else; this is real user
    data leaving the machine, so it shouldn't be reachable by anyone who
    hasn't scanned the QR code.
    """
    if not validate_token(token):
        raise HTTPException(status_code=401, detail="Invalid or expired pairing token.")

    entry = DEPLOYED_APPS.get(app_name)
    if entry is None or not entry.get("volumes"):
        raise HTTPException(
            status_code=404,
            detail="No exportable data found for this app. Is it installed?",
        )

    # Recipes declare volumes as "volume_name:/container/path" — only the
    # volume name matters here, since we're reading it straight off disk
    # rather than through the container.
    volume_names = [spec.split(":")[0] for spec in entry["volumes"] if ":" in spec]
    if not volume_names:
        raise HTTPException(status_code=404, detail="This app has no named data volume to export.")

    def build_archive() -> io.BytesIO:
        buffer = io.BytesIO()
        with tarfile.open(fileobj=buffer, mode="w:gz") as tar:
            for volume_name in volume_names:
                try:
                    volume = docker_mgr.client.volumes.get(volume_name)
                    mountpoint = volume.attrs["Mountpoint"]
                except Exception as e:
                    raise RuntimeError(f"Could not read volume '{volume_name}': {e}")
                tar.add(mountpoint, arcname=volume_name)
        buffer.seek(0)
        return buffer

    try:
        archive = await asyncio.to_thread(build_archive)
    except RuntimeError as e:
        # Most likely cause: the daemon process doesn't have filesystem
        # permission to read Docker's volume storage directly (common if
        # it isn't running as a user in the `docker` group / with root).
        raise HTTPException(status_code=500, detail=str(e))

    filename = f"{app_name}_backup.tar.gz"
    return StreamingResponse(
        archive,
        media_type="application/gzip",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


@app.websocket("/ws/deploy")
async def deployment_websocket(websocket: WebSocket, token: str | None = Query(default=None)):
    """
    Persistent WebSocket connection endpoint.
    Streams real-time container orchestration progress back to the Flutter mobile app.
    """
    await websocket.accept()

    # Validate the pairing token BEFORE any deploy/status logic runs.
    if not validate_token(token):
        print("📱 WebSocket connection rejected: invalid or missing pairing token.")
        await websocket.close(code=1008)
        return

    print("📱 Client connected via WebSocket.")

    try:
        while True:
            # Receive raw text message from the mobile client
            raw_data = await websocket.receive_text()
            
            try:
                # 1. Parse and validate JSON payload (Updated for Pydantic V2)
                payload = DeployPayload.model_validate_json(raw_data)
            except ValidationError as e:
                await websocket.send_json({
                    "status": "error",
                    "message": "Invalid JSON format or missing required fields.",
                    "details": e.errors()
                })
                continue

            # 2. Handle actions
            if payload.action == "deploy":
                await websocket.send_json({
                    "status": "progress",
                    "message": f"Connecting to Docker socket for '{payload.app_name}'..."
                })
                
                # Look up the recipe JSON to get volumes and environment vars
                recipe = get_recipe_for_image(payload.image)
                
                # Execute container deployment
                result = await docker_mgr.deploy_container(
                    app_name=payload.app_name,
                    image=payload.image,
                    host_port=payload.host_port,
                    container_port=payload.container_port,
                    volumes=recipe.get("volumes", []),
                    environment=recipe.get("environment", {})
                )

                if result.get("status") == "success":
                    DEPLOYED_APPS[payload.app_name] = {
                        "image": payload.image,
                        "volumes": recipe.get("volumes", []),
                    }
                    await websocket.send_json({
                        "status": "success",
                        "message": f"Successfully deployed {payload.app_name}!",
                        "details": {
                            "container_id": result.get("id"),
                            "port": payload.host_port
                        }
                    })
                else:
                    await websocket.send_json({
                        "status": "error",
                        "message": result.get("message", "Deployment failed.")
                    })

            elif payload.action == "status":
                status = await docker_mgr.get_container_status(payload.app_name)
                await websocket.send_json({
                    "status": "success",
                    "message": f"App status: {status['status']}"
                })

            elif payload.action == "stop":
                result = await docker_mgr.stop_container(payload.app_name)
                if result.get("status") == "success":
                    await websocket.send_json({
                        "status": "success",
                        "message": f"Stopped {payload.app_name}."
                    })
                else:
                    await websocket.send_json({
                        "status": "error",
                        "message": result.get("message", "Failed to stop the app.")
                    })

            elif payload.action == "delete":
                result = await docker_mgr.remove_container(payload.app_name, remove_volumes=False)
                if result.get("status") == "success":
                    DEPLOYED_APPS.pop(payload.app_name, None)
                    await websocket.send_json({
                        "status": "success",
                        "message": f"Uninstalled {payload.app_name}. Its data volume was kept — reinstalling will pick it back up."
                    })
                else:
                    await websocket.send_json({
                        "status": "error",
                        "message": result.get("message", "Failed to uninstall the app.")
                    })

            else:
                await websocket.send_json({
                    "status": "error",
                    "message": f"Unsupported action: '{payload.action}'"
                })

    except WebSocketDisconnect:
        print("📱 Mobile client disconnected.")
    except Exception as e:
        print(f"⚠️ Unexpected WebSocket error: {e}")
