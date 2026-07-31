import docker
import asyncio

class DockerManager:
    def __init__(self):
        # Initialize the Docker client. This connects to the local Docker daemon.
        try:
            self.client = docker.from_env()
        except docker.errors.DockerException as e:
            raise RuntimeError(f"CRITICAL: Could not connect to Docker. Is it running? Error: {e}")

    async def deploy_container(self, app_name: str, image: str, host_port: int, container_port: int, volumes: list = None, environment: dict = None):
        """
        Deploys a container asynchronously.
        Uses asyncio.to_thread to prevent blocking the main FastAPI event loop.
        """
        try:
            # 1. Check if a container with this name already exists and remove it
            existing_containers = self.client.containers.list(all=True, filters={"name": app_name})
            if existing_containers:
                # We need to remove the old one first to avoid conflicts
                await asyncio.to_thread(existing_containers[0].remove, force=True)

            # 2. Pull the latest image
            # This can take a while, so it MUST be run in a thread
            await asyncio.to_thread(self.client.images.pull, image)

            # 3. Configure port mappings (Host -> Container)
            ports_config = {f"{container_port}/tcp": host_port}

            # 4. Run the container
            container = await asyncio.to_thread(
                self.client.containers.run,
                image,
                name=app_name,
                detach=True,                  # Run in background
                ports=ports_config,           # Map the ports
                volumes=volumes or [],        # Mount persistent storage from recipe
                environment=environment or {},# Set environment variables from recipe
                restart_policy={"Name": "unless-stopped"} # Keep it running on reboot
            )
            
            return {"status": "success", "id": container.short_id}
            
        except docker.errors.APIError as e:
             return {"status": "error", "message": f"Docker API Error: {e.explanation}"}
        except Exception as e:
             return {"status": "error", "message": f"Unexpected System Error: {str(e)}"}

    async def get_container_status(self, app_name: str):
         """
         Checks a container's actual state. `all=True` is essential here —
         without it, Docker's list() only returns *running* containers, so a
         stopped-but-still-installed app and a fully uninstalled one would
         both come back "not_found", making Stop and Uninstall look
         identical from the app's perspective.
         """
         try:
             containers = await asyncio.to_thread(
                 self.client.containers.list, all=True, filters={"name": app_name}
             )
             if containers:
                 return {"status": containers[0].status}  # "running", "exited", "created", "paused", ...
             return {"status": "not_found"}
         except Exception as e:
              return {"status": "error", "message": str(e)}

    async def stop_container(self, app_name: str):
        """Stops a running container without removing it (data/volumes untouched)."""
        try:
            containers = await asyncio.to_thread(
                self.client.containers.list, all=True, filters={"name": app_name}
            )
            if not containers:
                return {"status": "error", "message": f"No container named '{app_name}' was found."}

            await asyncio.to_thread(containers[0].stop)
            return {"status": "success"}
        except docker.errors.APIError as e:
            return {"status": "error", "message": f"Docker API Error: {e.explanation}"}
        except Exception as e:
            return {"status": "error", "message": f"Unexpected System Error: {str(e)}"}

    async def remove_container(self, app_name: str, remove_volumes: bool = False):
        """
        Fully uninstalls a container. By default the named Docker volume(s)
        are left alone (so re-installing the same app can pick its data back
        up); pass remove_volumes=True for a true "delete everything" wipe.
        """
        try:
            containers = await asyncio.to_thread(
                self.client.containers.list, all=True, filters={"name": app_name}
            )
            if not containers:
                return {"status": "error", "message": f"No container named '{app_name}' was found."}

            await asyncio.to_thread(containers[0].remove, force=True, v=remove_volumes)
            return {"status": "success"}
        except docker.errors.APIError as e:
            return {"status": "error", "message": f"Docker API Error: {e.explanation}"}
        except Exception as e:
            return {"status": "error", "message": f"Unexpected System Error: {str(e)}"}
