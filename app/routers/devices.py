import uuid
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.auth import hash_api_key
from app.database import get_db, utcnow
from app.models import Cat, Device, Household
from app.schemas import DeviceOut, DevicePairIn
from scripts.seed import DEFAULT_HOUSEHOLD_ID, seed_database

router = APIRouter(prefix="/api/v1/devices", tags=["devices"])


@router.get("", response_model=list[DeviceOut])
def list_devices(
    household_id: Optional[str] = Query(default=None),
    db: Session = Depends(get_db),
) -> list[DeviceOut]:
    """List paired monitoring devices."""
    query = select(Device).order_by(Device.id.asc())
    if household_id is not None:
        query = query.where(Device.household_id == household_id)
    devices = list(db.scalars(query).all())
    return [DeviceOut.model_validate(d) for d in devices]


@router.post("/pair", response_model=DeviceOut, status_code=status.HTTP_200_OK)
def pair_device(
    payload: DevicePairIn,
    db: Session = Depends(get_db),
) -> DeviceOut:
    """Idempotently pair or update a sensor device and optionally link a cat."""
    household = db.get(Household, payload.household_id)
    if household is None:
        if payload.household_id == DEFAULT_HOUSEHOLD_ID:
            seed_database(db)
            household = db.get(Household, payload.household_id)
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Household '{payload.household_id}' not found",
            )

    if payload.cat_id is not None:
        cat = db.get(Cat, payload.cat_id)
        if cat is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Cat '{payload.cat_id}' not found",
            )

    now_utc = utcnow()
    device = db.get(Device, payload.device_id)
    if device is None:
        device = Device(
            id=payload.device_id,
            household_id=payload.household_id,
            cat_id=payload.cat_id,
            device_type=payload.device_type,
            api_key_hash=hash_api_key(f"paired-{payload.device_id}-{uuid.uuid4().hex}"),
            last_seen_at=now_utc,
            battery_pct=85,
            rssi_dbm=-58,
            firmware_version="0.1.0",
        )
        db.add(device)
    else:
        device.device_type = payload.device_type
        if payload.cat_id is not None:
            device.cat_id = payload.cat_id
        device.last_seen_at = now_utc
        if device.battery_pct is None:
            device.battery_pct = 85
        if device.rssi_dbm is None:
            device.rssi_dbm = -58
        if device.firmware_version is None:
            device.firmware_version = "0.1.0"

    db.commit()
    db.refresh(device)
    return DeviceOut.model_validate(device)
