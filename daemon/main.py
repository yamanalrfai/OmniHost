import io
import json
import os
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect
from fastapi.responses import StreamingResponse
from pydantic import ValidationError
import qrcode
from docker_manager import DockerManager
from mdns_service import register_mdns_service, unregister_mdns_service
from models import DeployPayload, PairRequest
from pairing import get_local_ip, get_session_token, validate_token

# The port the daemon is actually running on. Overridable via the OMNIHOST_PORT
# env var if the process is launched with a non-default port; used to build the
# QR pairing payload and the mDNS advertisement so both reflect reality rather
# than a hardcoded guess.
DAEMON_PORT = int(os.environ.get("OMNIHOST_PORT", "8000"))


@asynccontextmanager
async def lifespan(app: FastAPI):
    # --- startup ---
    aiozc, service_info = await register_mdns_service(DAEMON_PORT)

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

    yield

    # --- shutdown ---
    await unregister_mdns_service(aiozc, service_info)


app = FastAPI(
    title="OmniHost Engine",
    description="Zero-configuration local container orchestrator for non-technical users.",
    version="1.0.0",
    lifespan=lifespan,
)

# Initialize the Docker SDK abstraction layer
docker_mgr = DockerManager()

def get_recipe_for_image(image_tag: str):
    """Finds the corresponding JSON recipe for a requested Docker image."""
    recipes_dir = os.path.join(os.path.dirname(__file__), "recipes")
    if not os.path.exists(recipes_dir):
        return {}

    for filename in os.listdir(recipes_dir):
        # Recipe files (e.g. "Nextcloud", "Ghost") don't carry a .json
        # extension, so every file in this directory is a candidate —
        # the try/except below is what actually filters out anything
        # that isn't valid JSON.
        filepath = os.path.join(recipes_dir, filename)
        if not os.path.isfile(filepath):
            continue
        with open(filepath, "r") as f:
            try:
                recipe = json.load(f)
                if recipe.get("image") == image_tag:
                    return recipe
            except json.JSONDecodeError:
                continue
    return {}


def resolve_recipe_environment(environment: dict) -> dict:
    """
    Substitutes placeholders in a recipe's environment values with live
    daemon state. Currently supports:

        {{LOCAL_IP}} — the daemon's current LAN IP, e.g. for
                        NEXTCLOUD_TRUSTED_DOMAINS. Resolved fresh on every
                        deploy rather than hardcoded in the recipe file,
                        since the LAN IP can change (DHCP lease renewal,
                        router reboot, etc.) independently of the recipe.
    """
    local_ip = get_local_ip()
    return {
        key: value.replace("{{LOCAL_IP}}", local_ip) if isinstance(value, str) else value
        for key, value in environment.items()
    }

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
                    environment=resolve_recipe_environment(recipe.get("environment", {}))
                )

                if result.get("status") == "success":
                    post_hook = recipe.get("post_deploy_hook")
                    if post_hook == "nextcloud_trusted_domains":
                        await websocket.send_json({
                            "status": "progress",
                            "message": "Trusting this device's address so Nextcloud doesn't block it..."
                        })
                        hook_result = await docker_mgr.ensure_nextcloud_trusted_domain(
                            payload.app_name, get_local_ip()
                        )
                        if hook_result.get("status") != "success":
                            # Non-fatal: the app is up, just not auto-configured.
                            # Surface it in the log so it's not a silent gap.
                            print(f"⚠️ Could not auto-configure trusted_domains: {hook_result.get('message')}")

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

            else:
                await websocket.send_json({
                    "status": "error",
                    "message": f"Unsupported action: '{payload.action}'"
                })

    except WebSocketDisconnect:
        print("📱 Mobile client disconnected.")
    except Exception as e:
        print(f"⚠️ Unexpected WebSocket error: {e}")
