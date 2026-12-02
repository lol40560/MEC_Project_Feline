from dataclasses import dataclass
from datetime import timezone
from typing import Optional

from fastapi import BackgroundTasks
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.database import utcnow
from app.models import Alert, Device, TelemetryEvent
from app.schemas import TelemetryEventIn
from app.services.anomaly import AnomalyCheck, evaluate_event_anomalies
from app.services.notifications import dispatch_alert


@dataclass
class IngestionResult:
    """Outcome of ingesting a validated TelemetryEventIn payload."""

    duplicate: bool
    event_id: str
    anomaly_check: AnomalyCheck
    created_alerts: list[Alert]


def ingest_telemetry_record(
    db: Session,
    device: Device,
    payload: TelemetryEventIn,
    *,
    background_tasks: Optional[BackgroundTasks] = None,
    send_webhook: bool = True,
) -> IngestionResult:
    """Persist a telemetry event idempotently, update device health, and evaluate anomalies."""
    existing = db.scalar(
        select(TelemetryEvent.id).where(TelemetryEvent.event_id == payload.event_id)
    )
    if existing is not None:
        return IngestionResult(
            duplicate=True,
            event_id=payload.event_id,
            anomaly_check="normal",
            created_alerts=[],
        )

    event = TelemetryEvent(
        event_id=payload.event_id,
        device_id=payload.device_id,
        household_id=payload.household_id,
        cat_id=payload.cat_id,
        timestamp=payload.timestamp.astimezone(timezone.utc),
        event_type=payload.event_type,
        duration_sec=payload.metrics.duration_sec,
        delta_weight_g=payload.metrics.delta_weight_g,
        cat_weight_g=payload.metrics.cat_weight_g,
        water_ml=payload.metrics.water_ml,
        ammonia_voc_index=payload.metrics.ammonia_voc_index,
        humidity_pct=payload.metrics.humidity_pct,
        raw_payload=payload.model_dump(mode="json"),
    )
    db.add(event)

    device.last_seen_at = utcnow()
    if payload.device_health is not None:
        if payload.device_health.battery_pct is not None:
            device.battery_pct = payload.device_health.battery_pct
        if payload.device_health.rssi_dbm is not None:
            device.rssi_dbm = payload.device_health.rssi_dbm
        if payload.device_health.firmware_version is not None:
            device.firmware_version = payload.device_health.firmware_version

    try:
        db.flush()
    except IntegrityError:
        db.rollback()
        raced = db.scalar(
            select(TelemetryEvent.id).where(TelemetryEvent.event_id == payload.event_id)
        )
        if raced is not None:
            return IngestionResult(
                duplicate=True,
                event_id=payload.event_id,
                anomaly_check="normal",
                created_alerts=[],
            )
        raise

    eval_result = evaluate_event_anomalies(db, event)

    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raced = db.scalar(
            select(TelemetryEvent.id).where(TelemetryEvent.event_id == payload.event_id)
        )
        if raced is not None:
            return IngestionResult(
                duplicate=True,
                event_id=payload.event_id,
                anomaly_check="normal",
                created_alerts=[],
            )
        raise

    for alert in eval_result.created_alerts:
        dispatch_alert(
            alert,
            background_tasks=background_tasks,
            send_webhook=send_webhook,
        )

    return IngestionResult(
        duplicate=False,
        event_id=payload.event_id,
        anomaly_check=eval_result.anomaly_check,
        created_alerts=eval_result.created_alerts,
    )
