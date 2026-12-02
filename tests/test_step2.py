from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import settings
from app.models import Alert


def _make_event(
    *,
    event_id: str,
    timestamp: datetime,
    event_type: str = "litter_visit",
    duration_sec: int | None = 45,
    delta_weight_g: float | None = 38.0,
    cat_weight_g: float | None = 4350.0,
    water_ml: float | None = None,
) -> dict:
    return {
        "schema_version": "1.0",
        "device_id": "litter-box-001a",
        "household_id": "hh-8842",
        "cat_id": "cat-mochi-01",
        "event_id": event_id,
        "timestamp": timestamp.isoformat(timespec="seconds"),
        "event_type": event_type,
        "metrics": {
            "duration_sec": duration_sec,
            "delta_weight_g": delta_weight_g,
            "cat_weight_g": cat_weight_g,
            "water_ml": water_ml,
        },
        "device_health": {
            "battery_pct": 90,
            "rssi_dbm": -60,
            "firmware_version": "0.1.0",
        },
    }


def test_demo_healthy_scenario_normal_and_zero_alerts(client: TestClient) -> None:
    resp = client.post("/api/v1/demo/load-scenario?scenario=healthy")
    assert resp.status_code == 200
    body = resp.json()
    assert body["scenario"] == "healthy"
    assert body["cat_id"] == "cat-mochi-01"
    assert body["events_loaded"] >= 180
    assert body["alerts_triggered"] == 0
    assert body["current_status"] == "NORMAL"

    summary_resp = client.get("/api/v1/cats/cat-mochi-01/summary?days=30")
    assert summary_resp.status_code == 200
    summary = summary_resp.json()
    assert summary["current_status"] == "NORMAL"
    assert summary["active_alerts"] == []
    assert len(summary["daily_series"]) == 30
    assert 2.0 <= summary["baseline_7d"]["mean_daily_visits"] <= 4.0
    assert summary["baseline_7d"]["days_sampled"] >= 6


def test_demo_flutd_scenario_triggers_critical_alerts(client: TestClient) -> None:
    resp = client.post("/api/v1/demo/load-scenario?scenario=flutd")
    assert resp.status_code == 200
    body = resp.json()
    assert body["scenario"] == "flutd"
    assert body["alerts_triggered"] >= 1
    assert body["current_status"] == "CRITICAL"

    alerts_resp = client.get("/api/v1/cats/cat-mochi-01/alerts")
    assert alerts_resp.status_code == 200
    alerts_body = alerts_resp.json()
    assert alerts_body["count"] >= 1
    alert_types = {a["alert_type"] for a in alerts_body["alerts"]}
    assert alert_types.intersection({"FLUTD_FREQUENCY_SPIKE", "FLUTD_OBSTRUCTION_GAP"})
    assert all(a["severity"] == "CRITICAL" for a in alerts_body["alerts"])
    timestamps = [a["triggered_at"] for a in alerts_body["alerts"]]
    assert timestamps == sorted(timestamps, reverse=True)


def test_demo_ckd_scenario_triggers_warning_alerts(client: TestClient) -> None:
    resp = client.post("/api/v1/demo/load-scenario?scenario=ckd")
    assert resp.status_code == 200
    body = resp.json()
    assert body["scenario"] == "ckd"
    assert body["alerts_triggered"] >= 1
    assert body["current_status"] == "WARNING"

    alerts_resp = client.get("/api/v1/cats/cat-mochi-01/alerts")
    assert alerts_resp.status_code == 200
    alerts = alerts_resp.json()["alerts"]
    alert_types = {a["alert_type"] for a in alerts}
    assert alert_types.intersection({"CKD_HYDRATION_TREND", "CKD_OUTPUT_TREND"})
    assert all(a["severity"] == "WARNING" for a in alerts)


def test_live_flutd_spike_dedup_and_acknowledge(
    client: TestClient, db_session: Session, auth_headers: dict[str, str]
) -> None:
    tz = timezone(timedelta(hours=8))
    base_start = datetime.now(tz) - timedelta(days=7)

    # Seed 5 baseline days (2 visits/day, 45s duration, 38g output)
    for day in range(5):
        for idx, hour in enumerate((8, 20)):
            ts = base_start + timedelta(days=day, hours=hour)
            res = client.post(
                "/api/v1/telemetry/events",
                json=_make_event(
                    event_id=f"evt-base-{day}-{idx}",
                    timestamp=ts,
                    duration_sec=45,
                    delta_weight_g=38.0,
                ),
                headers=auth_headers,
            )
            assert res.status_code == 201
            assert res.json()["anomaly_check"] == "normal"

    # Inject 8 short low-output straining visits within 6 hours -> triggers CRITICAL by 6th visit (statistical >= mean + 3*std and >= 6)
    spike_base = base_start + timedelta(days=6, hours=10)
    for i in range(8):
        ts = spike_base + timedelta(minutes=i * 30)
        res = client.post(
            "/api/v1/telemetry/events",
            json=_make_event(
                event_id=f"evt-spike-{i}",
                timestamp=ts,
                duration_sec=8,
                delta_weight_g=1.5,
            ),
            headers=auth_headers,
        )
        assert res.status_code == 201
        if i < 5:
            assert res.json()["anomaly_check"] == "normal"
        else:
            assert res.json()["anomaly_check"] == "critical"

    # 9th spike visit 20 minutes later still returns "critical" without creating a duplicate alert
    res_9 = client.post(
        "/api/v1/telemetry/events",
        json=_make_event(
            event_id="evt-spike-8",
            timestamp=spike_base + timedelta(minutes=8 * 30),
            duration_sec=8,
            delta_weight_g=1.0,
        ),
        headers=auth_headers,
    )
    assert res_9.status_code == 201
    assert res_9.json()["anomaly_check"] == "critical"

    alert_count = db_session.scalar(
        select(func.count(Alert.id)).where(
            Alert.cat_id == "cat-mochi-01",
            Alert.alert_type == "FLUTD_FREQUENCY_SPIKE",
        )
    )
    assert alert_count == 1

    alert = db_session.scalar(select(Alert).where(Alert.cat_id == "cat-mochi-01"))
    assert alert is not None
    assert alert.acknowledged_at is None

    ack_resp = client.post(f"/api/v1/alerts/{alert.id}/acknowledge")
    assert ack_resp.status_code == 200
    assert ack_resp.json()["acknowledged_at"] is not None

    summary = client.get("/api/v1/cats/cat-mochi-01/summary?days=30").json()
    assert summary["current_status"] == "NORMAL"
    assert summary["active_alerts"] == []

    missing_ack = client.post("/api/v1/alerts/nonexistent-id/acknowledge")
    assert missing_ack.status_code == 404


def test_webhook_failure_does_not_break_ingestion(
    client: TestClient, auth_headers: dict[str, str], monkeypatch
) -> None:
    monkeypatch.setattr(settings, "alert_webhook_url", "https://example.invalid/webhook")

    class _FailingClient:
        def __init__(self, *args, **kwargs):
            pass

        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def post(self, *args, **kwargs):
            raise RuntimeError("simulated webhook failure")

    monkeypatch.setattr("app.services.notifications.httpx.Client", _FailingClient)

    tz = timezone(timedelta(hours=8))
    base_start = datetime.now(tz) - timedelta(days=7)
    for day in range(5):
        for idx, hour in enumerate((8, 14, 20)):
            res = client.post(
                "/api/v1/telemetry/events",
                json=_make_event(
                    event_id=f"evt-wh-base-{day}-{idx}",
                    timestamp=base_start + timedelta(days=day, hours=hour),
                ),
                headers=auth_headers,
            )
            assert res.status_code == 201

    # Trigger a 20-hour obstruction gap via heartbeat (last visit was day 4 20:00 -> day 5 16:00)
    hb_res = client.post(
        "/api/v1/telemetry/events",
        json=_make_event(
            event_id="evt-wh-gap",
            timestamp=base_start + timedelta(days=5, hours=16),
            event_type="heartbeat",
            duration_sec=None,
            delta_weight_g=None,
            cat_weight_g=None,
        ),
        headers=auth_headers,
    )
    assert hb_res.status_code == 201
    assert hb_res.json()["anomaly_check"] == "critical"


def test_cats_crud_and_listing(client: TestClient) -> None:
    list_resp = client.get("/api/v1/cats")
    assert list_resp.status_code == 200
    cats = list_resp.json()
    assert len(cats) == 1
    assert cats[0]["id"] == "cat-mochi-01"
    assert cats[0]["current_status"] == "NORMAL"
    assert cats[0]["device"]["id"] == "litter-box-001a"

    create_resp = client.post(
        "/api/v1/cats",
        json={
            "id": "cat-yuzu-02",
            "household_id": "hh-8842",
            "name": "Yuzu",
            "age_years": 7.5,
            "breed": "British Shorthair",
            "baseline_weight_g": 4900.0,
            "medical_notes": "Senior kidney watch.",
        },
    )
    assert create_resp.status_code == 201
    assert create_resp.json()["name"] == "Yuzu"

    patch_resp = client.patch(
        "/api/v1/cats/cat-yuzu-02",
        json={"baseline_weight_g": 4820.0, "medical_notes": "Updated notes."},
    )
    assert patch_resp.status_code == 200
    assert patch_resp.json()["baseline_weight_g"] == 4820.0
    assert patch_resp.json()["medical_notes"] == "Updated notes."

    missing_patch = client.patch("/api/v1/cats/cat-missing", json={"name": "Ghost"})
    assert missing_patch.status_code == 404
