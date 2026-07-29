import json
import os
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from pydantic import ValidationError
from docker_manager import DockerManager
from models import DeployPayload

app = FastAPI(
    title="OmniHost Engine",
    description="Zero-configuration local container orchestrator for non-technical users.",
    version="1.0.0"
)

# Initialize the Docker SDK abstraction layer
docker_mgr = DockerManager()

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

@app.get("/")
async def health_check():
    """Simple HTTP check to confirm the daemon is alive."""
    return {"status": "online", "engine": "OmniHost Python Daemon"}

@app.websocket("/ws/deploy")
async def deployment_websocket(websocket: WebSocket):
    """
    Persistent WebSocket connection endpoint.
    Streams real-time container orchestration progress back to the Flutter mobile app.
    """
    await websocket.accept()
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