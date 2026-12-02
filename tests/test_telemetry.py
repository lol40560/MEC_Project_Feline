from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models import Device, TelemetryEvent


def _valid_payload(**overrides) -> dict:
    now = datetime.now(timezone(timedelta(hours=8)))
    payload = {
        "schema_version": "1.0",
        "device_id": "litter-box-001a",
        "household_id": "hh-8842",
        "cat_id": "cat-mochi-01",
        "event_id": "evt-20261202-081530-991",
        "timestamp": now.isoformat(timespec="seconds"),
        "event_type": "litter_visit",
        "metrics": {
            "duration_sec": 42,
            "delta_weight_g": 38.5,
            "cat_weight_g": 4350.0,
            "water_ml": None,
        },
        "device_health": {
            "battery_pct": 87,
            "rssi_dbm": -62,
            "firmware_version": "0.1.0",
        },
    }
    payload.update(overrides)
    return payload


def test_ingest_valid_litter_visit_returns_201_and_updates_device_health(
    client: TestClient, db_session: Session, auth_headers: dict[str, str]
) -> None:
    payload = _valid_payload()
    response = client.post("/api/v1/telemetry/events", json=payload, headers=auth_headers)

    assert response.status_code == 201
    assert response.json() == {
        "status": "accepted",
        "event_id": payload["event_id"],
        "anomaly_check": "normal",
    }

    stored = db_session.scalar(
        select(TelemetryEvent).where(TelemetryEvent.event_id == payload["event_id"])
    )
    assert stored is not None
    assert stored.event_type == "litter_visit"
    assert stored.duration_sec == 42
    assert stored.delta_weight_g == 38.5
    assert stored.cat_weight_g == 4350.0
    assert stored.raw_payload["event_id"] == payload["event_id"]

    db_session.expire_all()
    device = db_session.get(Device, "litter-box-001a")
    assert device is not None
    assert device.last_seen_at is not None
    assert device.battery_pct == 87
    assert device.rssi_dbm == -62
    assert device.firmware_version == "0.1.0"


def test_ingest_water_intake_and_heartbeat_return_201(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    water_payload = _valid_payload(
        event_id="evt-water-001",
        event_type="water_intake",
        metrics={"duration_sec": 20, "delta_weight_g": None, "cat_weight_g": None, "water_ml": 52.3},
    )
    heartbeat_payload = _valid_payload(
        event_id="evt-hb-001",
        event_type="heartbeat",
        metrics={},
    )

    r1 = client.post("/api/v1/telemetry/events", json=water_payload, headers=auth_headers)
    r2 = client.post("/api/v1/telemetry/events", json=heartbeat_payload, headers=auth_headers)

    assert r1.status_code == 201
    assert r2.status_code == 201


def test_ingest_auth_failures_return_401(client: TestClient) -> None:
    payload = _valid_payload()

    missing = client.post("/api/v1/telemetry/events", json=payload)
    assert missing.status_code == 401

    empty_body_no_auth = client.post("/api/v1/telemetry/events", json={})
    assert empty_body_no_auth.status_code == 401

    malformed = client.post(
        "/api/v1/telemetry/events",
        json=payload,
        headers={"Authorization": "Token wrong-scheme"},
    )
    assert malformed.status_code == 401

    wrong_key = client.post(
        "/api/v1/telemetry/events",
        json=payload,
        headers={"Authorization": "Bearer wrong-secret-key"},
    )
    assert wrong_key.status_code == 401


def test_ingest_invalid_schema_returns_400_with_field_errors(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    bad_cases = [
        (_valid_payload(schema_version="2.0"), "schema_version"),
        (_valid_payload(event_type="unknown_type"), "event_type"),
        (
            _valid_payload(
                metrics={"duration_sec": -5, "delta_weight_g": 10.0, "cat_weight_g": 4300.0}
            ),
            "metrics.duration_sec",
        ),
        (_valid_payload(timestamp="2026-12-02T08:15:30"), "timestamp"),
        (_valid_payload(device_health={"battery_pct": 150}), "device_health.battery_pct"),
        (_valid_payload(cat_id="cat-does-not-exist"), "cat_id"),
        (_valid_payload(device_id="other-device"), "device_id"),
    ]

    for bad_payload, expected_field in bad_cases:
        response = client.post("/api/v1/telemetry/events", json=bad_payload, headers=auth_headers)
        assert response.status_code == 400, f"Expected 400 for {expected_field}, got {response.text}"
        body = response.json()
        assert body["detail"] == "Validation error"
        fields = [err["field"] for err in body["errors"]]
        assert expected_field in fields, f"Expected {expected_field} in {fields}"

    missing_required = _valid_payload()
    del missing_required["event_id"]
    del missing_required["device_id"]
    res_missing = client.post(
        "/api/v1/telemetry/events", json=missing_required, headers=auth_headers
    )
    assert res_missing.status_code == 400
    missing_fields = {err["field"] for err in res_missing.json()["errors"]}
    assert {"event_id", "device_id"}.issubset(missing_fields)


def test_ingest_duplicate_event_id_is_idempotent(
    client: TestClient, db_session: Session, auth_headers: dict[str, str]
) -> None:
    payload = _valid_payload(event_id="evt-dup-001")

    first = client.post("/api/v1/telemetry/events", json=payload, headers=auth_headers)
    second = client.post("/api/v1/telemetry/events", json=payload, headers=auth_headers)

    assert first.status_code == 201
    assert second.status_code == 200
    assert second.json() == {
        "status": "duplicate_ignored",
        "event_id": "evt-dup-001",
    }

    row_count = db_session.scalar(
        select(func.count(TelemetryEvent.id)).where(TelemetryEvent.event_id == "evt-dup-001")
    )
    assert row_count == 1


def test_get_cat_events_filters_by_days_and_orders_chronologically(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    now = datetime.now(timezone(timedelta(hours=8)))
    old_ts = (now - timedelta(days=45)).isoformat(timespec="seconds")
    mid_ts = (now - timedelta(days=5)).isoformat(timespec="seconds")
    recent_ts = (now - timedelta(hours=2)).isoformat(timespec="seconds")

    for event_id, ts in [
        ("evt-old-45d", old_ts),
        ("evt-recent-2h", recent_ts),
        ("evt-mid-5d", mid_ts),
    ]:
        res = client.post(
            "/api/v1/telemetry/events",
            json=_valid_payload(event_id=event_id, timestamp=ts),
            headers=auth_headers,
        )
        assert res.status_code == 201

    resp = client.get("/api/v1/cats/cat-mochi-01/events?days=30")
    assert resp.status_code == 200
    body = resp.json()
    assert body["cat_id"] == "cat-mochi-01"
    assert body["days"] == 30
    assert body["count"] == 2
    assert [e["event_id"] for e in body["events"]] == ["evt-mid-5d", "evt-recent-2h"]

    not_found = client.get("/api/v1/cats/unknown-cat/events?days=30")
    assert not_found.status_code == 404
