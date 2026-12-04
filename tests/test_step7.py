from datetime import datetime, timedelta

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Alert, TelemetryEvent
from scripts.simulate_telemetry import TAIPEI_TZ


def _visit_payload(
    *,
    event_id: str,
    timestamp: datetime,
    cat_id: str | None = "cat-mochi-01",
    duration_sec: int = 45,
    delta_weight_g: float = 35.0,
    ammonia_voc_index: int | None = 130,
    waste_type: str | None = None,
    identification_method: str | None = None,
    identification_confidence: float | None = None,
) -> dict:
    metrics: dict = {
        "duration_sec": duration_sec,
        "delta_weight_g": delta_weight_g,
        "cat_weight_g": 4350.0,
        "water_ml": None,
    }
    if ammonia_voc_index is not None:
        metrics["ammonia_voc_index"] = ammonia_voc_index

    payload: dict = {
        "schema_version": "1.0",
        "device_id": "litter-box-001a",
        "household_id": "hh-8842",
        "cat_id": cat_id,
        "event_id": event_id,
        "timestamp": timestamp.isoformat(timespec="seconds"),
        "event_type": "litter_visit",
        "metrics": metrics,
    }
    if waste_type is not None:
        payload["waste_type"] = waste_type
    if identification_method is not None:
        payload["identification_method"] = identification_method
    if identification_confidence is not None:
        payload["identification_confidence"] = identification_confidence
    return payload


def test_waste_type_auto_classification_and_override(
    client: TestClient, db_session: Session, auth_headers: dict[str, str]
) -> None:
    now = datetime.now(TAIPEI_TZ)

    cases = [
        # (event_id, delta_weight_g, voc, explicit_waste, cat_id, expected_waste, expected_id_method)
        ("evt-s7-none", 2.5, 95, None, "cat-mochi-01", "none", "weight"),
        ("evt-s7-both", 62.0, 215, None, "cat-mochi-01", "both", "weight"),
        ("evt-s7-poop", 38.0, 225, None, "cat-mochi-01", "poop", "weight"),
        ("evt-s7-pee", 34.0, 140, None, None, "pee", "unassigned"),
        ("evt-s7-override", 12.0, 110, "poop", "cat-mochi-01", "poop", "weight"),
    ]

    for idx, (eid, delta_g, voc, explicit_waste, cat_id, exp_waste, exp_method) in enumerate(cases):
        res = client.post(
            "/api/v1/telemetry/events",
            json=_visit_payload(
                event_id=eid,
                timestamp=now - timedelta(minutes=20 - idx),
                cat_id=cat_id,
                delta_weight_g=delta_g,
                ammonia_voc_index=voc,
                waste_type=explicit_waste,
            ),
            headers=auth_headers,
        )
        assert res.status_code == 201, res.text

        stored = db_session.scalar(
            select(TelemetryEvent).where(TelemetryEvent.event_id == eid)
        )
        assert stored is not None
        assert stored.waste_type == exp_waste
        assert stored.identification_method == exp_method


def test_unassigned_events_and_assign_cat_workflow(
    client: TestClient, db_session: Session, auth_headers: dict[str, str]
) -> None:
    now = datetime.now(TAIPEI_TZ)

    # Seed 4 days of normal visits outside the last 24h, ending at -25h.
    for day_offset in range(2, 6):
        ts = now - timedelta(days=day_offset)
        for j in range(2):
            event_ts = (
                now - timedelta(hours=25 + (1 - j) * 6)
                if day_offset == 2
                else ts + timedelta(hours=j * 6)
            )
            res_base = client.post(
                "/api/v1/telemetry/events",
                json=_visit_payload(
                    event_id=f"evt-s7-base-{day_offset}-{j}",
                    timestamp=event_ts,
                    duration_sec=40,
                    delta_weight_g=38.0,
                    ammonia_voc_index=130,
                ),
                headers=auth_headers,
            )
            assert res_base.status_code == 201

    # Seed 5 short, low-output visits within the last 24h (gap from -25h to -10h is 15h < 20h,
    # and count=5 stays below the >=6 FLUTD_FREQUENCY_SPIKE threshold).
    strain_offsets_hours = [10, 4, 3, 2, 1]
    for idx, hrs_ago in enumerate(strain_offsets_hours):
        res_strain = client.post(
            "/api/v1/telemetry/events",
            json=_visit_payload(
                event_id=f"evt-s7-strain-{idx}",
                timestamp=now - timedelta(hours=hrs_ago),
                duration_sec=8,
                delta_weight_g=1.5,
                ammonia_voc_index=105,
            ),
            headers=auth_headers,
        )
        assert res_strain.status_code == 201

    # Older unassigned event (normal)
    older_ts = now - timedelta(minutes=30)
    res_old = client.post(
        "/api/v1/telemetry/events",
        json=_visit_payload(
            event_id="evt-s7-unassigned-old",
            timestamp=older_ts,
            cat_id=None,
            duration_sec=44,
            delta_weight_g=35.0,
            identification_confidence=0.58,
        ),
        headers=auth_headers,
    )
    assert res_old.status_code == 201

    # Newer unassigned 8th straining visit (triggers FLUTD_FREQUENCY_SPIKE once assigned!)
    newer_ts = now - timedelta(minutes=5)
    res_new = client.post(
        "/api/v1/telemetry/events",
        json=_visit_payload(
            event_id="evt-s7-unassigned-new",
            timestamp=newer_ts,
            cat_id=None,
            duration_sec=8,
            delta_weight_g=1.5,
            ammonia_voc_index=105,
            identification_confidence=0.61,
        ),
        headers=auth_headers,
    )
    assert res_new.status_code == 201

    # GET /api/v1/events/unassigned returns newest first, omitting assigned events
    list_res = client.get("/api/v1/events/unassigned")
    assert list_res.status_code == 200
    body = list_res.json()
    assert body["count"] == 2
    assert [e["event_id"] for e in body["events"]] == [
        "evt-s7-unassigned-new",
        "evt-s7-unassigned-old",
    ]
    assert body["events"][0]["waste_type"] == "none"
    assert body["events"][0]["identification_method"] == "unassigned"

    # 404 cases
    assert (
        client.post(
            "/api/v1/events/non-existent/assign-cat",
            json={"cat_id": "cat-mochi-01"},
        ).status_code
        == 404
    )
    assert (
        client.post(
            "/api/v1/events/evt-s7-unassigned-new/assign-cat",
            json={"cat_id": "cat-does-not-exist"},
        ).status_code
        == 404
    )

    # Assign the newer straining event to Mochi
    assign_res = client.post(
        "/api/v1/events/evt-s7-unassigned-new/assign-cat",
        json={"cat_id": "cat-mochi-01"},
    )
    assert assign_res.status_code == 200
    assigned = assign_res.json()
    assert assigned["cat_id"] == "cat-mochi-01"
    assert assigned["identification_method"] == "manual"
    assert assigned["identification_confidence"] == pytest.approx(1.0)

    # Anomaly evaluation should have triggered an alert for the assigned straining visit
    alerts = list(
        db_session.scalars(
            select(Alert).where(Alert.related_event_id == "evt-s7-unassigned-new")
        ).all()
    )
    assert len(alerts) >= 1

    # Unassigned list now only contains the older event
    after_res = client.get("/api/v1/events/unassigned")
    assert after_res.status_code == 200
    assert [e["event_id"] for e in after_res.json()["events"]] == [
        "evt-s7-unassigned-old"
    ]


def test_summary_includes_pee_poop_counts_and_recent_3d(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    now = datetime.now(TAIPEI_TZ).replace(hour=12, minute=0, second=0, microsecond=0)

    # Prior 3 days in the 7-day baseline window (before today): 1 pee + 1 poop per day
    for day_offset in range(3, 6):
        day_ts = now - timedelta(days=day_offset)
        for kind, wtype, voc in [("p", "pee", 120), ("o", "poop", 230)]:
            res = client.post(
                "/api/v1/telemetry/events",
                json=_visit_payload(
                    event_id=f"evt-s7-prior-{day_offset}-{kind}",
                    timestamp=day_ts + timedelta(minutes=10 if kind == "p" else 20),
                    waste_type=wtype,
                    delta_weight_g=36.0,
                    ammonia_voc_index=voc,
                    duration_sec=45,
                ),
                headers=auth_headers,
            )
            assert res.status_code == 201

    today_events = [
        ("evt-s7-sum-pee", "pee", 34.0, 125, 40),
        ("evt-s7-sum-poop", "poop", 42.0, 230, 55),
        ("evt-s7-sum-both", "both", 65.0, 240, 75),
        ("evt-s7-sum-none", "none", 2.0, 90, 25),
    ]
    for idx, (eid, wtype, delta_g, voc, dur) in enumerate(today_events):
        res = client.post(
            "/api/v1/telemetry/events",
            json=_visit_payload(
                event_id=eid,
                timestamp=now + timedelta(minutes=idx * 5),
                waste_type=wtype,
                delta_weight_g=delta_g,
                ammonia_voc_index=voc,
                duration_sec=dur,
            ),
            headers=auth_headers,
        )
        assert res.status_code == 201

    sum_res = client.get("/api/v1/cats/cat-mochi-01/summary?days=7")
    assert sum_res.status_code == 200
    summary = sum_res.json()

    today_bucket = summary["daily_series"][-1]
    assert today_bucket["visit_count"] == 4
    # "both" increments both pee_count and poop_count; "none" increments neither
    assert today_bucket["pee_count"] == 2
    assert today_bucket["poop_count"] == 2

    baseline = summary["baseline_7d"]
    assert baseline["mean_daily_pee"] > 0
    assert baseline["mean_daily_poop"] > 0

    recent_3d = summary["recent_3d"]
    assert recent_3d is not None
    assert recent_3d["mean_daily_pee"] > 0
    assert recent_3d["mean_daily_poop"] > 0
    assert recent_3d["mean_daily_visits"] > 0


def test_demo_simulate_ambiguous_visit(client: TestClient) -> None:
    cats_before = client.get("/api/v1/cats")
    assert cats_before.status_code == 200
    assert len(cats_before.json()) == 1

    sim_res = client.post("/api/v1/demo/simulate-ambiguous-visit")
    assert sim_res.status_code == 200
    sim_body = sim_res.json()
    assert sim_body["status"] == "accepted"
    ev = sim_body["event"]
    assert ev["cat_id"] is None
    assert ev["waste_type"] == "pee"
    assert ev["identification_method"] == "unassigned"
    assert ev["identification_confidence"] == pytest.approx(0.62)

    # A 2nd sample cat ("Yuzu") was automatically added for 2-cat demo
    cats_after = client.get("/api/v1/cats")
    assert cats_after.status_code == 200
    cat_ids = {c["id"] for c in cats_after.json()}
    assert "cat-mochi-01" in cat_ids
    assert "cat-yuzu-02" in cat_ids

    # The simulated event appears in /api/v1/events/unassigned and can be confirmed for Yuzu
    unassigned_res = client.get("/api/v1/events/unassigned")
    assert unassigned_res.status_code == 200
    unassigned_ids = [e["event_id"] for e in unassigned_res.json()["events"]]
    assert ev["event_id"] in unassigned_ids

    assign_res = client.post(
        f"/api/v1/events/{ev['event_id']}/assign-cat",
        json={"cat_id": "cat-yuzu-02"},
    )
    assert assign_res.status_code == 200
    assert assign_res.json()["cat_id"] == "cat-yuzu-02"
    assert assign_res.json()["identification_method"] == "manual"
