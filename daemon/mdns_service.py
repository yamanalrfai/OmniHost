"""
mdns_service.py

Registers OmniHost as an mDNS (Zeroconf) service on the local network so the
mobile client can automatically rediscover the daemon when its LAN IP
changes — e.g. after a router reboot reassigns a new DHCP lease — instead of
requiring the user to re-scan the pairing QR code every time.
"""

from zeroconf import ServiceInfo
from zeroconf.asyncio import AsyncZeroconf

from pairing import get_local_ip, get_token_hash

SERVICE_TYPE = "_omnihost._tcp.local."
SERVICE_NAME = f"OmniHost-Daemon.{SERVICE_TYPE}"


def _build_service_info(port: int) -> ServiceInfo:
    return ServiceInfo(
        SERVICE_TYPE,
        SERVICE_NAME,
        port=port,
        parsed_addresses=[get_local_ip()],
        properties={
            # A one-way hash, never the raw token — safe to broadcast in
            # plaintext over the LAN. See get_token_hash() for why.
            "token_hash": get_token_hash(),
            "version": "1.0.0",
        },
    )


async def register_mdns_service(port: int) -> tuple[AsyncZeroconf, ServiceInfo]:
    """
    Registers the daemon on the local network via mDNS/Zeroconf.

    Returns the (AsyncZeroconf, ServiceInfo) pair — hold onto both for the
    life of the daemon and pass them to unregister_mdns_service() on
    shutdown so the advertisement is cleanly withdrawn from the network.
    """
    info = _build_service_info(port)
    aiozc = AsyncZeroconf()
    await aiozc.async_register_service(info)
    print(f"📡 mDNS: advertising as {SERVICE_NAME} on port {port}")
    return aiozc, info


async def unregister_mdns_service(aiozc: AsyncZeroconf, info: ServiceInfo) -> None:
    """Cleanly withdraws the mDNS advertisement on daemon shutdown."""
    try:
        await aiozc.async_unregister_service(info)
    finally:
        await aiozc.async_close()
    print("📡 mDNS: service unregistered.")
