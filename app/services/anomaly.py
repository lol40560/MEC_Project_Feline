import math
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Literal, Optional

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Alert, TelemetryEvent
from app.schemas import classify_waste_type

AnomalyCheck = Literal["normal", "warning", "critical"]
CatStatus = Literal["NORMAL", "WARNING", "CRITICAL"]


@dataclass
class AnomalyEvaluationResult:
    """Result returned by evaluating a single telemetry event."""

    anomaly_check: AnomalyCheck
    created_alerts: list[Alert]


def _ensure_utc(dt: datetime) -> datetime:
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def _pstdev(values: list[float]) -> float:
    if len(values) <= 1:
        return 0.0
    mean = sum(values) / len(values)
    variance = sum((x - mean) ** 2 for x in values) / len(values)
    return math.sqrt(variance)


def _bucket_daily_counts(
    events: list[TelemetryEvent], window_start: datetime, num_days: int
) -> tuple[list[int], int]:
    """Bucket events into num_days consecutive 24h slices starting at window_start.

    Returns (daily_counts_over_covered_days, active_days_count).
    """
    if not events:
        return [], 0

    earliest_ts = min(_ensure_utc(ev.timestamp) for ev in events)
    counts: list[int] = []
    active_days = 0
    for idx in range(num_days):
        slice_start = window_start + timedelta(days=idx)
        slice_end = slice_start + timedelta(days=1)
        if slice_end <= earliest_ts:
            continue
        day_count = sum(
            1
            for ev in events
            if slice_start <= _ensure_utc(ev.timestamp) < slice_end
        )
        counts.append(day_count)
        if day_count > 0:
            active_days += 1
    return counts, active_days


def _full_slice_daily_avg(
    events: list[TelemetryEvent],
    window_start: datetime,
    num_days: int,
    earliest_ever: Optional[datetime],
    value_fn,
) -> tuple[float, int]:
    """Compute daily average strictly over full 24h slices that started after earliest_ever."""
    if not events or earliest_ever is None:
        return 0.0, 0

    earliest_utc = _ensure_utc(earliest_ever)
    total = 0.0
    active_days = 0
    covered_days = 0
    for idx in range(num_days):
        slice_start = window_start + timedelta(days=idx)
        slice_end = slice_start + timedelta(days=1)
        if slice_start < earliest_utc:
            continue
        covered_days += 1
        slice_events = [
            ev
            for ev in events
            if slice_start <= _ensure_utc(ev.timestamp) < slice_end
        ]
        if slice_events:
            active_days += 1
            for ev in slice_events:
                val = value_fn(ev)
                if val is not None:
                    total += float(val)

    if covered_days == 0:
        return 0.0, 0
    return total / covered_days, active_days


def compute_baseline_7d(
    db: Session,
    cat_id: str,
    as_of: datetime,
    *,
    exclude_last_24h: bool = True,
) -> dict[str, Optional[float]]:
    """Compute 7-day rolling baseline metrics for a cat."""
    ref = _ensure_utc(as_of)
    window_end = ref - timedelta(days=1) if exclude_last_24h else ref
    window_start = window_end - timedelta(days=7)

    earliest_cat_ts = db.scalar(
        select(TelemetryEvent.timestamp)
        .where(TelemetryEvent.cat_id == cat_id)
        .order_by(TelemetryEvent.timestamp.asc())
        .limit(1)
    )
    events = list(
        db.scalars(
            select(TelemetryEvent).where(
                TelemetryEvent.cat_id == cat_id,
                TelemetryEvent.timestamp >= window_start,
                TelemetryEvent.timestamp < window_end,
            )
        ).all()
    )

    if not events:
        return {
            "active_days": 0,
            "mean_daily_visits": 0.0,
            "mean_daily_pee": 0.0,
            "mean_daily_poop": 0.0,
            "std_daily_visits": 0.0,
            "avg_duration_sec": None,
            "mean_daily_output_g": 0.0,
            "mean_daily_water_ml": 0.0,
        }

    earliest_ts = _ensure_utc(earliest_cat_ts) if earliest_cat_ts else min(
        _ensure_utc(ev.timestamp) for ev in events
    )
    full_slices: list[tuple[datetime, datetime]] = []
    covered_slices: list[tuple[datetime, datetime]] = []
    for idx in range(7):
        slice_start = window_start + timedelta(days=idx)
        slice_end = slice_start + timedelta(days=1)
        if slice_end <= earliest_ts:
            continue
        covered_slices.append((slice_start, slice_end))
        if slice_start >= earliest_ts:
            full_slices.append((slice_start, slice_end))

    eval_slices = full_slices if len(full_slices) >= 3 else covered_slices
    eval_start = eval_slices[0][0]
    eval_end = eval_slices[-1][1]
    eval_events = [
        ev for ev in events if eval_start <= _ensure_utc(ev.timestamp) < eval_end
    ]

    all_active_days = sum(
        1
        for s_start, s_end in covered_slices
        if any(s_start <= _ensure_utc(ev.timestamp) < s_end for ev in events)
    )

    litter_events = [ev for ev in eval_events if ev.event_type == "litter_visit"]
    water_events = [ev for ev in eval_events if ev.event_type == "water_intake"]

    visit_counts = [
        sum(1 for ev in litter_events if s_start <= _ensure_utc(ev.timestamp) < s_end)
        for s_start, s_end in eval_slices
    ]
    if not litter_events:
        mean_visits = 0.0
        std_visits = 0.0
    else:
        mean_visits = sum(visit_counts) / len(eval_slices)
        std_visits = _pstdev([float(c) for c in visit_counts])

    durations = [ev.duration_sec for ev in litter_events if ev.duration_sec is not None]
    avg_duration = round(sum(durations) / len(durations), 2) if durations else None

    span_days = max(1, len(eval_slices))
    pee_total = 0
    poop_total = 0
    for ev in litter_events:
        wt = ev.waste_type or classify_waste_type(ev.delta_weight_g, ev.ammonia_voc_index)
        if wt == "pee":
            pee_total += 1
        elif wt == "poop":
            poop_total += 1
        elif wt == "both":
            pee_total += 1
            poop_total += 1

    total_output = sum(
        ev.delta_weight_g for ev in litter_events if ev.delta_weight_g is not None
    )
    total_water = sum(
        ev.water_ml for ev in water_events if ev.water_ml is not None
    )

    return {
        "active_days": all_active_days,
        "mean_daily_visits": round(mean_visits, 2),
        "mean_daily_pee": round(pee_total / span_days, 2),
        "mean_daily_poop": round(poop_total / span_days, 2),
        "std_daily_visits": round(std_visits, 2),
        "avg_duration_sec": avg_duration,
        "mean_daily_output_g": round(total_output / span_days, 2),
        "mean_daily_water_ml": round(total_water / span_days, 2),
    }


def _create_or_dedup_alert(
    db: Session,
    *,
    cat_id: str,
    household_id: str,
    related_event_id: str,
    severity: Literal["WARNING", "CRITICAL"],
    alert_type: str,
    title: str,
    message: str,
    recommended_action: str,
    metrics_snapshot: dict,
    triggered_at: datetime,
    created_alerts: list[Alert],
    active_severities: list[str],
) -> None:
    """Create a new alert unless an unacknowledged alert of same type exists within 24h."""
    cooldown_start = triggered_at - timedelta(hours=24)
    existing = db.scalar(
        select(Alert).where(
            Alert.cat_id == cat_id,
            Alert.alert_type == alert_type,
            Alert.acknowledged_at.is_(None),
            Alert.triggered_at >= cooldown_start,
            Alert.triggered_at <= triggered_at,
        )
    )
    if existing is not None:
        active_severities.append(existing.severity)
        return

    alert = Alert(
        id=str(uuid.uuid4()),
        cat_id=cat_id,
        household_id=household_id,
        related_event_id=related_event_id,
        severity=severity,
        alert_type=alert_type,
        title=title,
        message=message,
        recommended_action=recommended_action,
        metrics_snapshot=metrics_snapshot,
        triggered_at=triggered_at,
    )
    db.add(alert)
    db.flush()
    created_alerts.append(alert)
    active_severities.append(severity)


def evaluate_event_anomalies(
    db: Session, event: TelemetryEvent
) -> AnomalyEvaluationResult:
    """Evaluate FLUTD and CKD anomaly rules relative to event.timestamp."""
    if not event.cat_id:
        return AnomalyEvaluationResult(anomaly_check="normal", created_alerts=[])

    t = _ensure_utc(event.timestamp)
    cat_id = event.cat_id
    created_alerts: list[Alert] = []
    active_severities: list[str] = []

    baseline = compute_baseline_7d(db, cat_id, as_of=t, exclude_last_24h=True)
    active_days_7d = int(baseline["active_days"] or 0)
    mean_daily_visits = float(baseline["mean_daily_visits"] or 0.0)
    std_daily_visits = float(baseline["std_daily_visits"] or 0.0)

    # 1. FLUTD Frequency Spike (CRITICAL)
    if event.event_type == "litter_visit" and active_days_7d >= 3:
        recent_24h_start = t - timedelta(hours=24)
        recent_visits = list(
            db.scalars(
                select(TelemetryEvent).where(
                    TelemetryEvent.cat_id == cat_id,
                    TelemetryEvent.event_type == "litter_visit",
                    TelemetryEvent.timestamp > recent_24h_start,
                    TelemetryEvent.timestamp <= t,
                )
            ).all()
        )
        visit_count = len(recent_visits)
        durations = [v.duration_sec for v in recent_visits if v.duration_sec is not None]
        outputs = [v.delta_weight_g for v in recent_visits if v.delta_weight_g is not None]

        if durations and outputs:
            avg_duration = sum(durations) / len(durations)
            avg_output = sum(outputs) / len(outputs)
            statistical_threshold = mean_daily_visits + 3.0 * std_daily_visits
            freq_spike = (visit_count >= 8) or (
                visit_count >= statistical_threshold and visit_count >= 6
            )

            if freq_spike and avg_duration < 15.0 and avg_output < 5.0:
                _create_or_dedup_alert(
                    db,
                    cat_id=cat_id,
                    household_id=event.household_id,
                    related_event_id=event.event_id,
                    severity="CRITICAL",
                    alert_type="FLUTD_FREQUENCY_SPIKE",
                    title="Urgent: Frequent Straining with Minimal Output",
                    message=(
                        f"{visit_count} litter box visits in the past 24h (7-day baseline: "
                        f"{mean_daily_visits:.1f}/day) with short duration ({avg_duration:.1f}s avg) "
                        f"and minimal output ({avg_output:.1f}g avg)."
                    ),
                    recommended_action=(
                        "Check litter box for straining or blood; contact a veterinarian "
                        "immediately to rule out urinary obstruction."
                    ),
                    metrics_snapshot={
                        "window": "24h",
                        "observed_visits_24h": visit_count,
                        "observed_avg_duration_sec": round(avg_duration, 2),
                        "observed_avg_output_g": round(avg_output, 2),
                        "baseline_daily_visits_mean": mean_daily_visits,
                        "baseline_daily_visits_std": std_daily_visits,
                    },
                    triggered_at=t,
                    created_alerts=created_alerts,
                    active_severities=active_severities,
                )

    # 2. FLUTD Obstruction Gap (CRITICAL)
    if (
        event.event_type in ("litter_visit", "heartbeat")
        and active_days_7d >= 3
        and mean_daily_visits >= 2.0
    ):
        prev_visit = db.scalar(
            select(TelemetryEvent)
            .where(
                TelemetryEvent.cat_id == cat_id,
                TelemetryEvent.event_type == "litter_visit",
                TelemetryEvent.timestamp < t,
            )
            .order_by(TelemetryEvent.timestamp.desc(), TelemetryEvent.id.desc())
            .limit(1)
        )
        if prev_visit is not None:
            gap_hours = (t - _ensure_utc(prev_visit.timestamp)).total_seconds() / 3600.0
            if gap_hours >= 18.0:
                _create_or_dedup_alert(
                    db,
                    cat_id=cat_id,
                    household_id=event.household_id,
                    related_event_id=event.event_id,
                    severity="CRITICAL",
                    alert_type="FLUTD_OBSTRUCTION_GAP",
                    title="Critical: Prolonged Absence of Litter Box Visits",
                    message=(
                        f"No litter box visits recorded for {gap_hours:.1f} hours "
                        f"(7-day baseline: {mean_daily_visits:.1f} visits/day)."
                    ),
                    recommended_action=(
                        "Check litter box for urine output and inspect your cat for lethargy, "
                        "vocalizing, or abdominal pain; contact an emergency vet immediately if "
                        "no urine output is observed."
                    ),
                    metrics_snapshot={
                        "gap_hours": round(gap_hours, 2),
                        "previous_visit_at": _ensure_utc(prev_visit.timestamp).isoformat(),
                        "baseline_daily_visits_mean": mean_daily_visits,
                    },
                    triggered_at=t,
                    created_alerts=created_alerts,
                    active_severities=active_severities,
                )

    # 3 & 4. CKD Hydration & Output Progression Trends (WARNING)
    prior_start = t - timedelta(days=14)
    prior_end = t - timedelta(days=7)
    recent_start = t - timedelta(days=3)

    if event.event_type == "water_intake":
        earliest_water = db.scalar(
            select(TelemetryEvent.timestamp)
            .where(
                TelemetryEvent.cat_id == cat_id,
                TelemetryEvent.event_type == "water_intake",
            )
            .order_by(TelemetryEvent.timestamp.asc())
            .limit(1)
        )
        prior_water = list(
            db.scalars(
                select(TelemetryEvent).where(
                    TelemetryEvent.cat_id == cat_id,
                    TelemetryEvent.event_type == "water_intake",
                    TelemetryEvent.timestamp >= prior_start,
                    TelemetryEvent.timestamp < prior_end,
                )
            ).all()
        )
        prior_daily_avg, prior_active = _full_slice_daily_avg(
            prior_water, prior_start, 7, earliest_water, lambda ev: ev.water_ml
        )
        if prior_active >= 3 and prior_daily_avg > 0:
            recent_water = list(
                db.scalars(
                    select(TelemetryEvent).where(
                        TelemetryEvent.cat_id == cat_id,
                        TelemetryEvent.event_type == "water_intake",
                        TelemetryEvent.timestamp > recent_start,
                        TelemetryEvent.timestamp <= t,
                    )
                ).all()
            )
            recent_daily_avg, recent_active = _full_slice_daily_avg(
                recent_water, recent_start, 3, earliest_water, lambda ev: ev.water_ml
            )
            if recent_active >= 2:
                pct_increase = (recent_daily_avg - prior_daily_avg) / prior_daily_avg
                if pct_increase >= 0.30:
                    _create_or_dedup_alert(
                        db,
                        cat_id=cat_id,
                        household_id=event.household_id,
                        related_event_id=event.event_id,
                        severity="WARNING",
                        alert_type="CKD_HYDRATION_TREND",
                        title="Watch: Sustained Increase in Daily Water Intake",
                        message=(
                            f"3-day average water intake rose {pct_increase * 100:.0f}% to "
                            f"{recent_daily_avg:.1f} mL/day (prior 7-day baseline: "
                            f"{prior_daily_avg:.1f} mL/day)."
                        ),
                        recommended_action=(
                            "Monitor hydration and appetite over the next 24-48 hours and "
                            "schedule a routine kidney & urinalysis check with your veterinarian."
                        ),
                        metrics_snapshot={
                            "recent_3d_daily_water_ml": round(recent_daily_avg, 2),
                            "prior_7d_daily_water_ml": round(prior_daily_avg, 2),
                            "percent_increase": round(pct_increase * 100, 1),
                        },
                        triggered_at=t,
                        created_alerts=created_alerts,
                        active_severities=active_severities,
                    )

    if event.event_type == "litter_visit":
        earliest_visit = db.scalar(
            select(TelemetryEvent.timestamp)
            .where(
                TelemetryEvent.cat_id == cat_id,
                TelemetryEvent.event_type == "litter_visit",
            )
            .order_by(TelemetryEvent.timestamp.asc())
            .limit(1)
        )
        prior_visits = list(
            db.scalars(
                select(TelemetryEvent).where(
                    TelemetryEvent.cat_id == cat_id,
                    TelemetryEvent.event_type == "litter_visit",
                    TelemetryEvent.timestamp >= prior_start,
                    TelemetryEvent.timestamp < prior_end,
                )
            ).all()
        )
        prior_daily_output, prior_active = _full_slice_daily_avg(
            prior_visits, prior_start, 7, earliest_visit, lambda ev: ev.delta_weight_g
        )
        if prior_active >= 3 and prior_daily_output > 0:
            recent_visits = list(
                db.scalars(
                    select(TelemetryEvent).where(
                        TelemetryEvent.cat_id == cat_id,
                        TelemetryEvent.event_type == "litter_visit",
                        TelemetryEvent.timestamp > recent_start,
                        TelemetryEvent.timestamp <= t,
                    )
                ).all()
            )
            recent_daily_output, recent_active = _full_slice_daily_avg(
                recent_visits, recent_start, 3, earliest_visit, lambda ev: ev.delta_weight_g
            )
            if recent_active >= 2:
                pct_increase = (recent_daily_output - prior_daily_output) / prior_daily_output
                if pct_increase >= 0.30:
                    _create_or_dedup_alert(
                        db,
                        cat_id=cat_id,
                        household_id=event.household_id,
                        related_event_id=event.event_id,
                        severity="WARNING",
                        alert_type="CKD_OUTPUT_TREND",
                        title="Watch: Sustained Increase in Daily Urine Output",
                        message=(
                            f"3-day average litter output rose {pct_increase * 100:.0f}% to "
                            f"{recent_daily_output:.1f} g/day (prior 7-day baseline: "
                            f"{prior_daily_output:.1f} g/day)."
                        ),
                        recommended_action=(
                            "Track litter box output and body weight trends; share the 30-day "
                            "summary with your veterinarian to screen for early CKD."
                        ),
                        metrics_snapshot={
                            "recent_3d_daily_output_g": round(recent_daily_output, 2),
                            "prior_7d_daily_output_g": round(prior_daily_output, 2),
                            "percent_increase": round(pct_increase * 100, 1),
                        },
                        triggered_at=t,
                        created_alerts=created_alerts,
                        active_severities=active_severities,
                    )

    if "CRITICAL" in active_severities:
        anomaly_check: AnomalyCheck = "critical"
    elif "WARNING" in active_severities:
        anomaly_check = "warning"
    else:
        anomaly_check = "normal"

    return AnomalyEvaluationResult(
        anomaly_check=anomaly_check,
        created_alerts=created_alerts,
    )


def compute_cat_status(db: Session, cat_id: str) -> CatStatus:
    """Return current health status for a cat from its unacknowledged alerts."""
    severities = set(
        db.scalars(
            select(Alert.severity).where(
                Alert.cat_id == cat_id,
                Alert.acknowledged_at.is_(None),
            )
        ).all()
    )
    if "CRITICAL" in severities:
        return "CRITICAL"
    if "WARNING" in severities:
        return "WARNING"
    return "NORMAL"
