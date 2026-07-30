"""
pairing.py

Handles QR-based pairing for OmniHost:
- Generates a single in-memory session token at daemon startup.
- Validates candidate tokens using a constant-time comparison.
- Provides best-effort LAN IP discovery for building the QR payload.
"""

import secrets
import socket

# Generated once at import time (i.e. at daemon startup) and held in memory only.
_SESSION_TOKEN: str = secrets.token_urlsafe(24)


def get_session_token() -> str:
    """Returns the current in-memory session token."""
    return _SESSION_TOKEN


def validate_token(candidate: str | None) -> bool:
    """
    Constant-time validation of a candidate token against the current session token.
    Safely handles None or empty input without raising.
    """
    if not candidate:
        return False
    return secrets.compare_digest(candidate, _SESSION_TOKEN)


def get_local_ip() -> str:
    """
    Best-effort discovery of the machine's LAN IP address.

    Uses the classic UDP "connect" trick: no packets are actually sent
    (UDP connect() is local-only), but the OS will pick the correct
    outbound interface/IP for the destination, which we can then read
    via getsockname(). Falls back to "127.0.0.1" on any failure.
    """
    sock = None
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.connect(("8.8.8.8", 80))
        return sock.getsockname()[0]
    except Exception:
        return "127.0.0.1"
    finally:
        if sock is not None:
            sock.close()
