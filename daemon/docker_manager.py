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
         """Checks if a specific container is running."""
         try:
             containers = await asyncio.to_thread(self.client.containers.list, filters={"name": app_name})
             if containers:
                 return {"status": containers[0].status} # usually "running"
             return {"status": "not_found"}
         except Exception as e:
              return {"status": "error", "message": str(e)}

    async def run_command(self, app_name: str, command: list, retries: int = 10, delay: float = 1.5):
        """
        Runs a command inside a running container via `docker exec`, retrying
        for a few seconds since a just-started container's process (e.g.
        Nextcloud's php-fpm) may not be ready to accept exec calls
        immediately after `containers.run()` returns.
        """
        last_error = None
        for _ in range(retries):
            try:
                container = await asyncio.to_thread(self.client.containers.get, app_name)
                result = await asyncio.to_thread(container.exec_run, command)
                if result.exit_code == 0:
                    return {"status": "success", "output": result.output.decode(errors="ignore")}
                last_error = result.output.decode(errors="ignore")
            except Exception as e:
                last_error = str(e)
            await asyncio.sleep(delay)
        return {"status": "error", "message": f"Command failed after {retries} attempts: {last_error}"}

    async def ensure_nextcloud_trusted_domain(self, app_name: str, ip: str):
        """
        Adds `ip` to Nextcloud's trusted_domains list via `occ`, if it isn't
        already there. Safe to call on every deploy (including redeploys of
        an existing container/volume) — unlike the NEXTCLOUD_TRUSTED_DOMAINS
        env var, which Nextcloud's entrypoint only reads on first-ever
        initialization, `occ` edits config.php directly regardless of
        whether this container's data volume already existed.
        """
        get_result = await self.run_command(
            app_name, ["php", "occ", "config:system:get", "trusted_domains"]
        )
        if get_result["status"] != "success":
            return get_result

        existing = [line.strip() for line in get_result["output"].splitlines() if line.strip()]
        if ip in existing:
            return {"status": "success", "message": f"{ip} is already a trusted domain."}

        next_index = len(existing)
        return await self.run_command(
            app_name,
            ["php", "occ", "config:system:set", "trusted_domains", str(next_index), "--value", ip],
        )
