from pydantic import BaseModel, Field
from typing import Optional, Dict, Any

class DeployPayload(BaseModel):
    """
    Validates the deployment command sent over the WebSocket from the Flutter app.
    """
    action: str = Field(..., description="Action to perform: 'deploy', 'stop', or 'delete'")
    app_name: str = Field(..., description="Sanitized unique name for the app instance (e.g., 'nextcloud_instance')")
    image: str = Field(..., description="Docker image tag (e.g., 'nextcloud:latest')")
    host_port: int = Field(..., ge=1, le=65535, description="Port on the server machine")
    container_port: int = Field(..., ge=1, le=65535, description="Port inside the Docker container")
    environment: Optional[Dict[str, Any]] = Field(default=None, description="Optional environment variables")

class PairRequest(BaseModel):
    """
    Body for POST /api/pair — the session token the mobile app read from the QR code.
    """
    token: str

class StatusResponse(BaseModel):
    """
    Standard format for progress/error messages streamed back to the mobile client.
    """
    status: str  # 'progress', 'success', 'error'
    message: str
    details: Optional[Dict[str, Any]] = None
