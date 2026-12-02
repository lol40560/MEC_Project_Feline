import hashlib
import hmac
from typing import Optional

from fastapi import Depends, Header, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Device


def hash_api_key(raw_key: str) -> str:
    """Return the SHA-256 hex digest of a raw device API key."""
    return hashlib.sha256(raw_key.encode("utf-8")).hexdigest()


def get_authenticated_device(
    authorization: Optional[str] = Header(default=None),
    db: Session = Depends(get_db),
) -> Device:
    """Validate Bearer device API key against devices.api_key_hash."""
    auth_error = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid or missing device API key",
        headers={"WWW-Authenticate": "Bearer"},
    )

    if not authorization:
        raise auth_error

    scheme, _, token = authorization.partition(" ")
    if scheme.lower() != "bearer":
        raise auth_error

    raw_key = token.strip()
    if not raw_key:
        raise auth_error

    token_hash = hash_api_key(raw_key)
    device = db.scalar(select(Device).where(Device.api_key_hash == token_hash))
    if device is None or not hmac.compare_digest(device.api_key_hash, token_hash):
        raise auth_error

    return device
