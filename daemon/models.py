from pydantic import BaseModel, Field, model_validator
from typing import Optional, Dict, Any

class DeployPayload(BaseModel):
    """
    Validates commands sent over the WebSocket from the Flutter app.

    `image`, `host_port`, and `container_port` are only required when
    action == "deploy" — `stop` and `delete` only need `app_name`, since
    the daemon already knows the rest from when the app was deployed.
    """
    action: str = Field(..., description="Action to perform: 'deploy', 'status', 'stop', or 'delete'")
    app_name: str = Field(..., description="Sanitized unique name for the app instance (e.g., 'nextcloud_instance')")
    image: Optional[str] = Field(default=None, description="Docker image tag (e.g., 'nextcloud:latest') — required for 'deploy'")
    host_port: Optional[int] = Field(default=None, ge=1, le=65535, description="Port on the server machine — required for 'deploy'")
    container_port: Optional[int] = Field(default=None, ge=1, le=65535, description="Port inside the Docker container — required for 'deploy'")
    environment: Optional[Dict[str, Any]] = Field(default=None, description="Optional environment variables")

    @model_validator(mode="after")
    def _require_deploy_fields(self):
        if self.action == "deploy":
            missing = [
                name for name, value in (
                    ("image", self.image),
                    ("host_port", self.host_port),
                    ("container_port", self.container_port),
                )
                if value is None
            ]
            if missing:
                raise ValueError(f"'deploy' requires: {', '.join(missing)}")
        return self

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
