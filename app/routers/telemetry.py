from typing import Optional

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, status
from fastapi.responses import JSONResponse
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.auth import get_authenticated_device
from app.database import get_db
from app.models import Cat, Device, TelemetryEvent
from app.schemas import (
    AssignCatIn,
    TelemetryAcceptedResponse,
    TelemetryDuplicateResponse,
    TelemetryEventIn,
    TelemetryEventOut,
    UnassignedEventsResponse,
)
from app.services.anomaly import evaluate_event_anomalies
from app.services.ingestion import ingest_telemetry_record
from app.services.notifications import dispatch_alert

router = APIRouter(prefix="/api/v1/telemetry", tags=["telemetry"])
events_router = APIRouter(prefix="/api/v1/events", tags=["events"])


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


@events_router.get("/unassigned", response_model=UnassignedEventsResponse)
def get_unassigned_events(
    household_id: Optional[str] = Query(default=None),
    db: Session = Depends(get_db),
) -> UnassignedEventsResponse:
    """Return recent unassigned litter visit events awaiting household confirmation."""
    query = (
        select(TelemetryEvent)
        .where(
            TelemetryEvent.event_type == "litter_visit",
            TelemetryEvent.cat_id.is_(None),
        )
        .order_by(TelemetryEvent.timestamp.desc(), TelemetryEvent.id.desc())
        .limit(10)
    )
    if household_id is not None:
        query = query.where(TelemetryEvent.household_id == household_id)

    events = list(db.scalars(query).all())
    return UnassignedEventsResponse(
        count=len(events),
        events=[TelemetryEventOut.model_validate(ev) for ev in events],
    )


@events_router.post("/{event_id}/assign-cat", response_model=TelemetryEventOut)
def assign_event_cat(
    event_id: str,
    payload: AssignCatIn,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
) -> TelemetryEventOut:
    """Assign an unassigned litter visit event to a household cat and re-evaluate anomalies."""
    event = db.scalar(
        select(TelemetryEvent).where(TelemetryEvent.event_id == event_id)
    )
    if event is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Event '{event_id}' not found",
        )

    cat = db.scalar(
        select(Cat).where(
            Cat.id == payload.cat_id,
            Cat.household_id == event.household_id,
        )
    )
    if cat is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Cat '{payload.cat_id}' not found in household '{event.household_id}'",
        )

    event.cat_id = cat.id
    event.identification_method = "manual"
    event.identification_confidence = 1.0
    db.flush()

    eval_result = evaluate_event_anomalies(db, event)
    db.commit()
    db.refresh(event)

    for alert in eval_result.created_alerts:
        dispatch_alert(
            alert,
            background_tasks=background_tasks,
            send_webhook=True,
        )

    return TelemetryEventOut.model_validate(event)
