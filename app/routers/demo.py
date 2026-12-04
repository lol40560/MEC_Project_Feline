import random
import uuid
from datetime import datetime, timezone
from typing import Literal

from fastapi import APIRouter, BackgroundTasks, Depends, Query
from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import Alert, Cat, Device, TelemetryEvent
from app.schemas import (
    DemoLoadResponse,
    DemoSimulateEventResponse,
    TelemetryEventIn,
    TelemetryEventOut,
)
from app.services.anomaly import compute_cat_status
from app.services.ingestion import ingest_telemetry_record
from scripts.seed import (
    DEFAULT_CAT_ID,
    DEFAULT_DEVICE_ID,
    DEFAULT_HOUSEHOLD_ID,
    seed_database,
)
from scripts.simulate_telemetry import generate_events

router = APIRouter(prefix="/api/v1/demo", tags=["demo"])


@router.post("/load-scenario", response_model=DemoLoadResponse)
def load_demo_scenario(
    background_tasks: BackgroundTasks,
    scenario: Literal["healthy", "flutd", "ckd"] = Query(...),
    db: Session = Depends(get_db),
) -> DemoLoadResponse:
    """Reset Mochi's events and alerts and ingest a 30-day synthetic demo scenario."""
    device = db.get(Device, DEFAULT_DEVICE_ID)
    if device is None:
        seed_database(db)
        device = db.get(Device, DEFAULT_DEVICE_ID)
    assert device is not None

    db.execute(delete(Alert).where(Alert.cat_id == DEFAULT_CAT_ID))
    db.execute(delete(TelemetryEvent).where(TelemetryEvent.cat_id == DEFAULT_CAT_ID))
    cat = db.get(Cat, DEFAULT_CAT_ID)
    if cat is not None:
        cat.last_scooped_at = None
    db.commit()

    raw_events = generate_events(
        scenario,
        device_id=DEFAULT_DEVICE_ID,
        household_id=DEFAULT_HOUSEHOLD_ID,
        cat_id=DEFAULT_CAT_ID,
    )

    events_loaded = 0
    for raw in raw_events:
        payload = TelemetryEventIn.model_validate(raw)
        result = ingest_telemetry_record(
            db,
            device,
            payload,
            background_tasks=background_tasks,
            send_webhook=False,
        )
        if not result.duplicate:
            events_loaded += 1

    alerts_triggered = (
        db.scalar(
            select(func.count(Alert.id)).where(Alert.cat_id == DEFAULT_CAT_ID)
        )
        or 0
    )
    current_status = compute_cat_status(db, DEFAULT_CAT_ID)

    return DemoLoadResponse(
        scenario=scenario,
        cat_id=DEFAULT_CAT_ID,
        events_loaded=events_loaded,
        alerts_triggered=alerts_triggered,
        current_status=current_status,
    )


@router.post("/simulate-event", response_model=DemoSimulateEventResponse)
def simulate_live_event(
    background_tasks: BackgroundTasks,
    event_type: Literal["litter_visit", "water_intake"] = Query(...),
    db: Session = Depends(get_db),
) -> DemoSimulateEventResponse:
    """Ingest a single realistic live event for Mochi at current UTC time."""
    device = db.get(Device, DEFAULT_DEVICE_ID)
    if device is None:
        seed_database(db)
        device = db.get(Device, DEFAULT_DEVICE_ID)
    assert device is not None

    now_utc = datetime.now(timezone.utc)
    event_id = f"evt-live-{event_type}-{uuid.uuid4().hex[:10]}"

    if event_type == "litter_visit":
        metrics = {
            "duration_sec": random.randint(35, 65),
            "delta_weight_g": round(random.uniform(30.0, 48.0), 1),
            "cat_weight_g": round(4350.0 + random.uniform(-25.0, 25.0), 1),
            "water_ml": None,
            "ammonia_voc_index": random.randint(115, 165),
            "humidity_pct": round(random.uniform(49.0, 61.0), 1),
        }
        extra_meta = {
            "waste_type": "pee",
            "identification_method": "weight",
            "identification_confidence": 0.94,
        }
    else:
        metrics = {
            "duration_sec": random.randint(15, 35),
            "delta_weight_g": None,
            "cat_weight_g": None,
            "water_ml": round(random.uniform(22.0, 45.0), 1),
        }
        extra_meta = {}

    payload = TelemetryEventIn.model_validate(
        {
            "schema_version": "1.0",
            "device_id": DEFAULT_DEVICE_ID,
            "household_id": DEFAULT_HOUSEHOLD_ID,
            "cat_id": DEFAULT_CAT_ID,
            "event_id": event_id,
            "timestamp": now_utc.isoformat(timespec="seconds"),
            "event_type": event_type,
            "metrics": metrics,
            "device_health": {
                "battery_pct": 86,
                "rssi_dbm": -59,
                "firmware_version": "0.1.0",
            },
            **extra_meta,
        }
    )

    result = ingest_telemetry_record(
        db,
        device,
        payload,
        background_tasks=background_tasks,
        send_webhook=False,
    )
    persisted = db.scalar(
        select(TelemetryEvent).where(TelemetryEvent.event_id == event_id)
    )
    assert persisted is not None

    return DemoSimulateEventResponse(
        status="accepted",
        anomaly_check=result.anomaly_check,
        event=TelemetryEventOut.model_validate(persisted),
    )


@router.post("/simulate-ambiguous-visit", response_model=DemoSimulateEventResponse)
def simulate_ambiguous_visit(
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
) -> DemoSimulateEventResponse:
    """Create a live unassigned multi-cat litter visit (and ensure a 2nd cat exists) for 1-tap disambiguation."""
    device = db.get(Device, DEFAULT_DEVICE_ID)
    if device is None:
        seed_database(db)
        device = db.get(Device, DEFAULT_DEVICE_ID)
    assert device is not None

    household_cats = list(
        db.scalars(select(Cat).where(Cat.household_id == DEFAULT_HOUSEHOLD_ID)).all()
    )
    if len(household_cats) < 2 and db.get(Cat, "cat-yuzu-02") is None:
        yuzu = Cat(
            id="cat-yuzu-02",
            household_id=DEFAULT_HOUSEHOLD_ID,
            name="Yuzu",
            age_years=3.0,
            breed="Domestic Shorthair",
            baseline_weight_g=3200.0,
            medical_notes="2nd household cat for multi-cat disambiguation demo.",
        )
        db.add(yuzu)
        db.commit()

    now_utc = datetime.now(timezone.utc)
    event_id = f"evt-ambiguous-{uuid.uuid4().hex[:10]}"
    payload = TelemetryEventIn.model_validate(
        {
            "schema_version": "1.0",
            "device_id": DEFAULT_DEVICE_ID,
            "household_id": DEFAULT_HOUSEHOLD_ID,
            "cat_id": None,
            "event_id": event_id,
            "timestamp": now_utc.isoformat(timespec="seconds"),
            "event_type": "litter_visit",
            "waste_type": "pee",
            "identification_method": "unassigned",
            "identification_confidence": 0.62,
            "metrics": {
                "duration_sec": 42,
                "delta_weight_g": 36.0,
                "cat_weight_g": 3790.0,
                "ammonia_voc_index": 128,
                "humidity_pct": 53.5,
            },
            "device_health": {
                "battery_pct": 86,
                "rssi_dbm": -59,
                "firmware_version": "0.1.0",
            },
        }
    )

    result = ingest_telemetry_record(
        db,
        device,
        payload,
        background_tasks=background_tasks,
        send_webhook=False,
    )
    persisted = db.scalar(
        select(TelemetryEvent).where(TelemetryEvent.event_id == event_id)
    )
    assert persisted is not None

    return DemoSimulateEventResponse(
        status="accepted",
        anomaly_check=result.anomaly_check,
        event=TelemetryEventOut.model_validate(persisted),
    )
