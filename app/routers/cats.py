import re
import uuid
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.database import get_db, utcnow
from app.models import Alert, Cat, Device, Household, TelemetryEvent
from app.schemas import (
    AlertOut,
    Baseline7dOut,
    BoxFreshnessOut,
    CatAlertsResponse,
    CatCreate,
    CatEventsResponse,
    CatListItemOut,
    CatOut,
    CatSummaryResponse,
    CatUpdate,
    DailyBucketOut,
    DeviceHealthOut,
    Recent3dOut,
    ScoopResponse,
    TelemetryEventOut,
    classify_waste_type,
)
from app.services.anomaly import compute_baseline_7d, compute_cat_status
from app.services.vet_report import generate_vet_summary_pdf

router = APIRouter(prefix="/api/v1/cats", tags=["cats"])
TAIPEI_TZ = timezone(timedelta(hours=8))


def _get_cat_or_404(db: Session, cat_id: str) -> Cat:
    cat = db.get(Cat, cat_id)
    if cat is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Cat '{cat_id}' not found",
        )
    return cat


def _get_primary_device(db: Session, cat_id: str) -> Optional[Device]:
    return db.scalar(
        select(Device)
        .where(Device.cat_id == cat_id)
        .order_by(Device.last_seen_at.desc().nullslast(), Device.id.asc())
        .limit(1)
    )


@router.get("", response_model=list[CatListItemOut])
def list_cats(
    household_id: Optional[str] = Query(default=None),
    db: Session = Depends(get_db),
) -> list[CatListItemOut]:
    """List cats with their current health status, unacknowledged alert count, and device health."""
    query = select(Cat).order_by(Cat.created_at.asc(), Cat.id.asc())
    if household_id is not None:
        query = query.where(Cat.household_id == household_id)

    cats = list(db.scalars(query).all())
    results: list[CatListItemOut] = []
    for cat in cats:
        device = _get_primary_device(db, cat.id)
        unack_count = (
            db.scalar(
                select(func.count(Alert.id)).where(
                    Alert.cat_id == cat.id,
                    Alert.acknowledged_at.is_(None),
                )
            )
            or 0
        )
        cat_data = CatOut.model_validate(cat).model_dump()
        results.append(
            CatListItemOut(
                **cat_data,
                current_status=compute_cat_status(db, cat.id),
                unacknowledged_alert_count=unack_count,
                device=DeviceHealthOut.model_validate(device) if device else None,
            )
        )
    return results


@router.post("", response_model=CatOut, status_code=status.HTTP_201_CREATED)
def create_cat(payload: CatCreate, db: Session = Depends(get_db)) -> CatOut:
    """Create a new cat profile in an existing household."""
    household = db.get(Household, payload.household_id)
    if household is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Household '{payload.household_id}' not found",
        )

    cat_id = payload.id or f"cat-{uuid.uuid4().hex[:8]}"
    if db.get(Cat, cat_id) is not None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Cat '{cat_id}' already exists",
        )

    cat = Cat(
        id=cat_id,
        household_id=payload.household_id,
        name=payload.name,
        age_years=payload.age_years,
        breed=payload.breed,
        baseline_weight_g=payload.baseline_weight_g,
        medical_notes=payload.medical_notes,
    )
    db.add(cat)
    db.commit()
    db.refresh(cat)
    return CatOut.model_validate(cat)


@router.patch("/{cat_id}", response_model=CatOut)
def update_cat(
    cat_id: str,
    payload: CatUpdate,
    db: Session = Depends(get_db),
) -> CatOut:
    """Update an existing cat profile."""
    cat = _get_cat_or_404(db, cat_id)
    updates = payload.model_dump(exclude_unset=True)
    for field, value in updates.items():
        setattr(cat, field, value)

    db.commit()
    db.refresh(cat)
    return CatOut.model_validate(cat)


@router.get("/{cat_id}/events", response_model=CatEventsResponse)
def get_cat_events(
    cat_id: str,
    days: int = Query(default=30, ge=1, le=365),
    db: Session = Depends(get_db),
) -> CatEventsResponse:
    """Return chronological telemetry events for a cat over the requested lookback window."""
    _get_cat_or_404(db, cat_id)

    cutoff = utcnow() - timedelta(days=days)
    events = list(
        db.scalars(
            select(TelemetryEvent)
            .where(
                TelemetryEvent.cat_id == cat_id,
                TelemetryEvent.timestamp >= cutoff,
            )
            .order_by(TelemetryEvent.timestamp.asc(), TelemetryEvent.id.asc())
        ).all()
    )

    return CatEventsResponse(
        cat_id=cat_id,
        days=days,
        count=len(events),
        events=[TelemetryEventOut.model_validate(event) for event in events],
    )


def _compute_box_freshness(
    db: Session, cat: Cat, now_utc: datetime
) -> BoxFreshnessOut:
    """Compute ESP32 VOC/humidity box freshness and unscooped visit count."""
    visit_query = select(func.count(TelemetryEvent.id)).where(
        TelemetryEvent.cat_id == cat.id,
        TelemetryEvent.event_type == "litter_visit",
    )
    if cat.last_scooped_at is not None:
        visit_query = visit_query.where(
            TelemetryEvent.timestamp > cat.last_scooped_at
        )
    else:
        visit_query = visit_query.where(
            TelemetryEvent.timestamp >= now_utc - timedelta(hours=24)
        )
    visits_since_scoop = int(db.scalar(visit_query) or 0)

    latest_humidity = db.scalar(
        select(TelemetryEvent.humidity_pct)
        .where(
            TelemetryEvent.cat_id == cat.id,
            TelemetryEvent.humidity_pct.is_not(None),
        )
        .order_by(TelemetryEvent.timestamp.desc(), TelemetryEvent.id.desc())
        .limit(1)
    )
    humidity_pct = round(float(latest_humidity), 1) if latest_humidity is not None else 52.0

    voc_query = select(TelemetryEvent.ammonia_voc_index).where(
        TelemetryEvent.cat_id == cat.id,
        TelemetryEvent.ammonia_voc_index.is_not(None),
    )
    if cat.last_scooped_at is not None:
        voc_query = voc_query.where(TelemetryEvent.timestamp > cat.last_scooped_at)
    latest_voc = db.scalar(
        voc_query.order_by(TelemetryEvent.timestamp.desc(), TelemetryEvent.id.desc()).limit(1)
    )

    if visits_since_scoop == 0:
        if cat.last_scooped_at is not None or latest_voc is None:
            voc_index = 85
            freshness_score = 98
        else:
            voc_index = max(0, min(500, int(latest_voc)))
            voc_penalty = max(0.0, (voc_index - 100) * 0.18)
            freshness_score = int(round(max(5, min(98, 98.0 - voc_penalty))))
    else:
        derived_voc = min(420, 88 + visits_since_scoop * 34)
        if latest_voc is not None:
            voc_index = min(500, max(int(latest_voc), derived_voc))
        else:
            voc_index = derived_voc
        visit_penalty = visits_since_scoop * 4.5
        voc_penalty = max(0.0, (voc_index - 100) * 0.18)
        freshness_score = int(
            round(max(5, min(98, 98.0 - visit_penalty - voc_penalty)))
        )

    return BoxFreshnessOut(
        freshness_score=freshness_score,
        visits_since_scoop=visits_since_scoop,
        voc_index=voc_index,
        humidity_pct=humidity_pct,
        last_scooped_at=cat.last_scooped_at,
    )


def _compute_wellness_score(
    current_status: str,
    active_alerts: list[Alert],
    baseline_7d: Baseline7dOut,
    daily_series: list[DailyBucketOut],
    box_freshness: BoxFreshnessOut,
) -> int:
    """Compute a 0-100 feline wellness score aligned with clinical status."""
    score = 96.0
    for alert in active_alerts:
        if alert.severity == "CRITICAL":
            score -= 38.0
        elif alert.severity == "WARNING":
            score -= 18.0

    if baseline_7d.days_sampled >= 3 and daily_series:
        recent = daily_series[-3:]
        n = len(recent)
        recent_visits = sum(d.visit_count for d in recent) / n
        recent_water = sum(d.total_water_ml for d in recent) / n
        variance_penalty = 0.0
        if baseline_7d.mean_daily_visits > 0:
            visit_dev = abs(recent_visits - baseline_7d.mean_daily_visits) / baseline_7d.mean_daily_visits
            if visit_dev > 0.15:
                variance_penalty += min(3.0, (visit_dev - 0.15) * 8.0)
        if baseline_7d.mean_daily_water_ml > 0:
            water_dev = abs(recent_water - baseline_7d.mean_daily_water_ml) / baseline_7d.mean_daily_water_ml
            if water_dev > 0.15:
                variance_penalty += min(3.0, (water_dev - 0.15) * 8.0)
        score -= min(6.0, variance_penalty)

    if box_freshness.freshness_score < 50:
        score -= 2.0

    rounded = int(round(score))
    if current_status == "CRITICAL":
        return max(15, min(45, rounded))
    if current_status == "WARNING":
        return max(55, min(78, rounded))
    return max(85, min(98, rounded))


def build_cat_summary(db: Session, cat_id: str, days: int) -> CatSummaryResponse:
    """Assemble rolling 7-day baseline, daily aggregated series, and active alerts for a cat."""
    cat = _get_cat_or_404(db, cat_id)
    device = _get_primary_device(db, cat_id)

    now_utc = utcnow()
    cutoff = now_utc - timedelta(days=days)
    events = list(
        db.scalars(
            select(TelemetryEvent)
            .where(
                TelemetryEvent.cat_id == cat_id,
                TelemetryEvent.timestamp >= cutoff,
            )
            .order_by(TelemetryEvent.timestamp.asc(), TelemetryEvent.id.asc())
        ).all()
    )

    baseline_ref = events[-1].timestamp if events else now_utc
    baseline_raw = compute_baseline_7d(
        db, cat_id, as_of=baseline_ref, exclude_last_24h=True
    )
    baseline_7d = Baseline7dOut(
        mean_daily_visits=float(baseline_raw["mean_daily_visits"] or 0.0),
        mean_daily_pee=float(baseline_raw.get("mean_daily_pee") or 0.0),
        mean_daily_poop=float(baseline_raw.get("mean_daily_poop") or 0.0),
        avg_duration_sec=baseline_raw["avg_duration_sec"],
        mean_daily_output_g=float(baseline_raw["mean_daily_output_g"] or 0.0),
        mean_daily_water_ml=float(baseline_raw["mean_daily_water_ml"] or 0.0),
        days_sampled=int(baseline_raw["active_days"] or 0),
    )

    buckets: dict[str, list[TelemetryEvent]] = defaultdict(list)
    for ev in events:
        ts_local = (
            ev.timestamp.replace(tzinfo=timezone.utc)
            if ev.timestamp.tzinfo is None
            else ev.timestamp
        ).astimezone(TAIPEI_TZ)
        buckets[ts_local.date().isoformat()].append(ev)

    end_date = now_utc.astimezone(TAIPEI_TZ).date()
    start_date = end_date - timedelta(days=days - 1)
    daily_series: list[DailyBucketOut] = []
    hourly_activity = [0] * 24
    for offset in range(days):
        day_str = (start_date + timedelta(days=offset)).isoformat()
        day_events = buckets.get(day_str, [])
        visits = [ev for ev in day_events if ev.event_type == "litter_visit"]
        for visit in visits:
            ts_local = (
                visit.timestamp.replace(tzinfo=timezone.utc)
                if visit.timestamp.tzinfo is None
                else visit.timestamp
            ).astimezone(TAIPEI_TZ)
            hourly_activity[ts_local.hour] += 1
        waters = [ev for ev in day_events if ev.event_type == "water_intake"]

        durations = [ev.duration_sec for ev in visits if ev.duration_sec is not None]
        weights = [ev.cat_weight_g for ev in visits if ev.cat_weight_g is not None]
        total_output = sum(
            ev.delta_weight_g for ev in visits if ev.delta_weight_g is not None
        )
        total_water = sum(
            ev.water_ml for ev in waters if ev.water_ml is not None
        )
        pee_count = 0
        poop_count = 0
        for visit in visits:
            wt = visit.waste_type or classify_waste_type(
                visit.delta_weight_g, visit.ammonia_voc_index
            )
            if wt == "pee":
                pee_count += 1
            elif wt == "poop":
                poop_count += 1
            elif wt == "both":
                pee_count += 1
                poop_count += 1

        daily_series.append(
            DailyBucketOut(
                date=day_str,
                visit_count=len(visits),
                pee_count=pee_count,
                poop_count=poop_count,
                avg_duration_sec=(
                    round(sum(durations) / len(durations), 2) if durations else None
                ),
                total_output_g=round(total_output, 2),
                total_water_ml=round(total_water, 2),
                avg_cat_weight_g=(
                    round(sum(weights) / len(weights), 1) if weights else None
                ),
            )
        )

    recent_slice = daily_series[-3:] if daily_series else []
    if recent_slice:
        rn = len(recent_slice)
        dur_weighted = 0.0
        visit_total = 0
        for d in recent_slice:
            if d.avg_duration_sec is not None and d.visit_count > 0:
                dur_weighted += d.avg_duration_sec * d.visit_count
                visit_total += d.visit_count
        recent_3d = Recent3dOut(
            mean_daily_visits=round(sum(d.visit_count for d in recent_slice) / rn, 2),
            mean_daily_pee=round(sum(d.pee_count for d in recent_slice) / rn, 2),
            mean_daily_poop=round(sum(d.poop_count for d in recent_slice) / rn, 2),
            avg_duration_sec=(
                round(dur_weighted / visit_total, 2) if visit_total > 0 else None
            ),
            mean_daily_output_g=round(
                sum(d.total_output_g for d in recent_slice) / rn, 2
            ),
            mean_daily_water_ml=round(
                sum(d.total_water_ml for d in recent_slice) / rn, 2
            ),
        )
    else:
        recent_3d = Recent3dOut()

    active_alerts = list(
        db.scalars(
            select(Alert)
            .where(Alert.cat_id == cat_id, Alert.acknowledged_at.is_(None))
            .order_by(Alert.triggered_at.desc())
        ).all()
    )

    current_status = compute_cat_status(db, cat_id)
    box_freshness = _compute_box_freshness(db, cat, now_utc)
    wellness_score = _compute_wellness_score(
        current_status=current_status,
        active_alerts=active_alerts,
        baseline_7d=baseline_7d,
        daily_series=daily_series,
        box_freshness=box_freshness,
    )

    return CatSummaryResponse(
        cat=CatOut.model_validate(cat),
        device=DeviceHealthOut.model_validate(device) if device else None,
        current_status=current_status,
        wellness_score=wellness_score,
        box_freshness=box_freshness,
        hourly_activity=hourly_activity,
        baseline_7d=baseline_7d,
        recent_3d=recent_3d,
        daily_series=daily_series,
        active_alerts=[AlertOut.model_validate(a) for a in active_alerts],
    )


@router.post("/{cat_id}/scoop", response_model=ScoopResponse)
def scoop_litter_box(cat_id: str, db: Session = Depends(get_db)) -> ScoopResponse:
    """Record a litter box scoop reset for a cat."""
    cat = _get_cat_or_404(db, cat_id)
    scooped_at = utcnow()
    cat.last_scooped_at = scooped_at
    db.commit()
    db.refresh(cat)

    freshness = _compute_box_freshness(db, cat, utcnow())
    return ScoopResponse(
        cat_id=cat.id,
        last_scooped_at=scooped_at,
        box_freshness=freshness,
    )


@router.get("/{cat_id}/summary", response_model=CatSummaryResponse)
def get_cat_summary(
    cat_id: str,
    days: int = Query(default=30, ge=1, le=365),
    db: Session = Depends(get_db),
) -> CatSummaryResponse:
    """Return rolling 7-day baseline, daily aggregated series, and active alerts for a cat."""
    return build_cat_summary(db, cat_id, days)


@router.get("/{cat_id}/vet-report.pdf")
def get_cat_vet_report_pdf(
    cat_id: str,
    days: int = Query(default=30, ge=1, le=365),
    db: Session = Depends(get_db),
) -> Response:
    """Generate and return a clinic-ready 1-page veterinary telemetry summary PDF."""
    summary = build_cat_summary(db, cat_id, days)
    cutoff = utcnow() - timedelta(days=days)
    alerts = list(
        db.scalars(
            select(Alert)
            .where(Alert.cat_id == cat_id, Alert.triggered_at >= cutoff)
            .order_by(Alert.triggered_at.desc())
        ).all()
    )
    pdf_bytes = generate_vet_summary_pdf(
        summary=summary,
        alerts=[AlertOut.model_validate(a) for a in alerts],
        days=days,
    )
    safe_cat_id = re.sub(r'[\r\n"/\\]+', "_", cat_id)
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'inline; filename="{safe_cat_id}-vet-summary.pdf"'
        },
    )


@router.get("/{cat_id}/alerts", response_model=CatAlertsResponse)
def get_cat_alerts(
    cat_id: str,
    db: Session = Depends(get_db),
) -> CatAlertsResponse:
    """Return full alert history for a cat ordered newest first."""
    _get_cat_or_404(db, cat_id)
    alerts = list(
        db.scalars(
            select(Alert)
            .where(Alert.cat_id == cat_id)
            .order_by(Alert.triggered_at.desc())
        ).all()
    )
    return CatAlertsResponse(
        cat_id=cat_id,
        count=len(alerts),
        alerts=[AlertOut.model_validate(a) for a in alerts],
    )
