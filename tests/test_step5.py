from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import TelemetryEvent
from scripts.simulate_telemetry import TAIPEI_TZ, generate_events


def _telemetry_payload(
    *,
    event_id: str,
    timestamp: datetime,
    event_type: str = "litter_visit",
    ammonia_voc_index: int | None = None,
    humidity_pct: float | None = None,
) -> dict:
    metrics: dict = {
        "duration_sec": 45 if event_type == "litter_visit" else None,
        "delta_weight_g": 38.0 if event_type == "litter_visit" else None,
        "cat_weight_g": 4350.0 if event_type == "litter_visit" else None,
        "water_ml": None,
    }
    if ammonia_voc_index is not None:
        metrics["ammonia_voc_index"] = ammonia_voc_index
    if humidity_pct is not None:
        metrics["humidity_pct"] = humidity_pct
    return {
        "schema_version": "1.0",
        "device_id": "litter-box-001a",
        "household_id": "hh-8842",
        "cat_id": "cat-mochi-01",
        "event_id": event_id,
        "timestamp": timestamp.isoformat(timespec="seconds"),
        "event_type": event_type,
        "metrics": metrics,
    }


def test_telemetry_accepts_optional_voc_and_humidity_and_validates_bounds(
    client: TestClient, db_session: Session, auth_headers: dict[str, str]
) -> None:
    now = datetime.now(TAIPEI_TZ)

    # With VOC + humidity
    res = client.post(
        "/api/v1/telemetry/events",
        json=_telemetry_payload(
            event_id="evt-voc-1",
            timestamp=now - timedelta(minutes=10),
            ammonia_voc_index=145,
            humidity_pct=56.4,
        ),
        headers=auth_headers,
    )
    assert res.status_code == 201
    stored = db_session.scalar(
        select(TelemetryEvent).where(TelemetryEvent.event_id == "evt-voc-1")
    )
    assert stored is not None
    assert stored.ammonia_voc_index == 145
    assert stored.humidity_pct == 56.4

    # Without VOC + humidity (backwards compatible)
    res_legacy = client.post(
        "/api/v1/telemetry/events",
        json=_telemetry_payload(
            event_id="evt-voc-legacy",
            timestamp=now - timedelta(minutes=5),
        ),
        headers=auth_headers,
    )
    assert res_legacy.status_code == 201

    # Invalid bounds / boolean rejected with 400
    for bad_metrics in (
        {"ammonia_voc_index": 501},
        {"ammonia_voc_index": -1},
        {"ammonia_voc_index": True},
        {"humidity_pct": 105.0},
        {"humidity_pct": -0.5},
    ):
        bad_payload = _telemetry_payload(
            event_id="evt-voc-bad",
            timestamp=now,
        )
        bad_payload["metrics"].update(bad_metrics)
        bad_res = client.post(
            "/api/v1/telemetry/events",
            json=bad_payload,
            headers=auth_headers,
        )
        assert bad_res.status_code == 400


def test_summary_includes_wellness_score_box_freshness_and_hourly_activity(
    client: TestClient,
) -> None:
    scores: dict[str, int] = {}
    for scenario in ("healthy", "ckd", "flutd"):
        demo = client.post(f"/api/v1/demo/load-scenario?scenario={scenario}")
        assert demo.status_code == 200

        resp = client.get("/api/v1/cats/cat-mochi-01/summary?days=30")
        assert resp.status_code == 200
        body = resp.json()

        assert isinstance(body["wellness_score"], int)
        assert 0 <= body["wellness_score"] <= 100
        scores[scenario] = body["wellness_score"]

        freshness = body["box_freshness"]
        assert set(freshness.keys()) == {
            "freshness_score",
            "visits_since_scoop",
            "voc_index",
            "humidity_pct",
            "last_scooped_at",
        }
        assert 0 <= freshness["freshness_score"] <= 100
        assert freshness["visits_since_scoop"] >= 0
        assert 0 <= freshness["voc_index"] <= 500
        assert 0.0 <= freshness["humidity_pct"] <= 100.0
        assert freshness["last_scooped_at"] is None

        hourly = body["hourly_activity"]
        assert isinstance(hourly, list)
        assert len(hourly) == 24
        assert all(isinstance(v, int) and v >= 0 for v in hourly)
        assert sum(hourly) == sum(d["visit_count"] for d in body["daily_series"])

    assert scores["healthy"] >= 85
    assert 55 <= scores["ckd"] <= 78
    assert scores["flutd"] <= 45
    assert scores["healthy"] > scores["ckd"] > scores["flutd"]


def test_scoop_endpoint_resets_freshness_and_subsequent_visit_increments(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    now = datetime.now(TAIPEI_TZ)

    # Log 2 litter visits with elevated VOC
    for i in range(2):
        r = client.post(
            "/api/v1/telemetry/events",
            json=_telemetry_payload(
                event_id=f"evt-pre-scoop-{i}",
                timestamp=now - timedelta(hours=2 - i),
                ammonia_voc_index=210,
                humidity_pct=60.0,
            ),
            headers=auth_headers,
        )
        assert r.status_code == 201

    pre = client.get("/api/v1/cats/cat-mochi-01/summary?days=7").json()
    assert pre["box_freshness"]["visits_since_scoop"] == 2
    assert pre["box_freshness"]["freshness_score"] < 98

    scoop_resp = client.post("/api/v1/cats/cat-mochi-01/scoop")
    assert scoop_resp.status_code == 200
    scoop_body = scoop_resp.json()
    assert scoop_body["cat_id"] == "cat-mochi-01"
    assert scoop_body["last_scooped_at"] is not None
    assert scoop_body["box_freshness"]["visits_since_scoop"] == 0
    assert scoop_body["box_freshness"]["freshness_score"] == 98

    post_summary = client.get("/api/v1/cats/cat-mochi-01/summary?days=7").json()
    assert post_summary["box_freshness"]["visits_since_scoop"] == 0
    assert post_summary["box_freshness"]["freshness_score"] == 98
    assert post_summary["box_freshness"]["last_scooped_at"] is not None

    # One visit after scoop increments count back to 1 and reduces freshness
    r_after = client.post(
        "/api/v1/telemetry/events",
        json=_telemetry_payload(
            event_id="evt-post-scoop-1",
            timestamp=datetime.now(TAIPEI_TZ) + timedelta(seconds=5),
            ammonia_voc_index=155,
            humidity_pct=55.5,
        ),
        headers=auth_headers,
    )
    assert r_after.status_code == 201

    after_summary = client.get("/api/v1/cats/cat-mochi-01/summary?days=7").json()
    assert after_summary["box_freshness"]["visits_since_scoop"] == 1
    assert after_summary["box_freshness"]["freshness_score"] < 98

    missing = client.post("/api/v1/cats/unknown-cat/scoop")
    assert missing.status_code == 404


def test_simulator_emits_realistic_voc_and_humidity_across_scenarios() -> None:
    now = datetime(2026, 12, 2, 16, 0, tzinfo=TAIPEI_TZ)
    healthy = generate_events("healthy", now=now, seed=42)
    flutd = generate_events("flutd", now=now, seed=42)
    ckd = generate_events("ckd", now=now, seed=42)

    for events in (healthy, flutd, ckd):
        litter_visits = [e for e in events if e["event_type"] == "litter_visit"]
        assert all(
            isinstance(e["metrics"]["ammonia_voc_index"], int)
            and 60 <= e["metrics"]["ammonia_voc_index"] <= 500
            for e in litter_visits
        )
        assert all(
            isinstance(e["metrics"]["humidity_pct"], float)
            and 35.0 <= e["metrics"]["humidity_pct"] <= 85.0
            for e in litter_visits
        )

    flutd_late_voc = [
        e["metrics"]["ammonia_voc_index"]
        for e in flutd
        if e["event_type"] == "litter_visit"
    ][-10:]
    healthy_voc = [
        e["metrics"]["ammonia_voc_index"]
        for e in healthy
        if e["event_type"] == "litter_visit"
    ]
    assert sum(flutd_late_voc) / len(flutd_late_voc) > sum(healthy_voc) / len(healthy_voc)
