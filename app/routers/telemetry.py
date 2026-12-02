from fastapi import APIRouter, BackgroundTasks, Depends, status
from fastapi.responses import JSONResponse
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.auth import get_authenticated_device
from app.database import get_db
from app.models import Cat, Device
from app.schemas import (
    TelemetryAcceptedResponse,
    TelemetryDuplicateResponse,
    TelemetryEventIn,
)
from app.services.ingestion import ingest_telemetry_record

router = APIRouter(prefix="/api/v1/telemetry", tags=["telemetry"])


def _validation_error_response(errors: list[dict[str, str]]) -> JSONResponse:
    return JSONResponse(
        status_code=status.HTTP_400_BAD_REQUEST,
        content={"detail": "Validation error", "errors": errors},
    )


@router.post(
    "/events",
    status_code=status.HTTP_201_CREATED,
    responses={
        200: {"model": TelemetryDuplicateResponse},
        201: {"model": TelemetryAcceptedResponse},
    },
)
def ingest_telemetry_event(
    payload: TelemetryEventIn,
    background_tasks: BackgroundTasks,
    device: Device = Depends(get_authenticated_device),
    db: Session = Depends(get_db),
) -> JSONResponse:
    """Validate, deduplicate, persist, and run anomaly detection on a telemetry event."""
    identity_errors: list[dict[str, str]] = []
    if payload.device_id != device.id:
        identity_errors.append(
            {
                "field": "device_id",
                "message": "device_id does not match authenticated device",
            }
        )
    if payload.household_id != device.household_id:
        identity_errors.append(
            {
                "field": "household_id",
                "message": "household_id does not match authenticated device household",
            }
        )
    if identity_errors:
        return _validation_error_response(identity_errors)

    if payload.cat_id is not None:
        cat = db.scalar(
            select(Cat).where(
                Cat.id == payload.cat_id,
                Cat.household_id == device.household_id,
            )
        )
        if cat is None:
            return _validation_error_response(
                [
                    {
                        "field": "cat_id",
                        "message": f"cat_id '{payload.cat_id}' was not found in household '{device.household_id}'",
                    }
                ]
            )

    result = ingest_telemetry_record(
        db,
        device,
        payload,
        background_tasks=background_tasks,
    )

    if result.duplicate:
        return JSONResponse(
            status_code=status.HTTP_200_OK,
            content=TelemetryDuplicateResponse(event_id=result.event_id).model_dump(),
        )

    return JSONResponse(
        status_code=status.HTTP_201_CREATED,
        content=TelemetryAcceptedResponse(
            event_id=result.event_id,
            anomaly_check=result.anomaly_check,
        ).model_dump(),
    )
