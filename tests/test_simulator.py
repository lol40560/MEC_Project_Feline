from collections import defaultdict
from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.database import get_db
from app.main import create_app
from scripts.simulate_telemetry import TAIPEI_TZ, generate_events, post_events
from tests.conftest import TEST_API_KEY


def test_generate_healthy_scenario_ranges() -> None:
    now = datetime(2026, 12, 2, 16, 0, tzinfo=TAIPEI_TZ)
    events = generate_events("healthy", now=now, seed=42)

    visits_by_day: dict[int, list[dict]] = defaultdict(list)
    for ev in events:
        ts = datetime.fromisoformat(ev["timestamp"])
        assert ts >= now - timedelta(days=30)
        assert ts <= now
        if ev["event_type"] == "litter_visit":
            day_idx = (now - ts).days
            visits_by_day[day_idx].append(ev)
            assert 30 <= ev["metrics"]["duration_sec"] <= 90
            assert 25.0 <= ev["metrics"]["delta_weight_g"] <= 60.0

    assert sum(len(v) for v in visits_by_day.values()) >= 60
    for day_visits in visits_by_day.values():
        assert 2 <= len(day_visits) <= 4


def test_generate_flutd_scenario_spike_and_20h_gap() -> None:
    now = datetime(2026, 12, 2, 16, 0, tzinfo=TAIPEI_TZ)
    events = generate_events("flutd", now=now, seed=42)

    gap_start = now - timedelta(hours=20)
    spike_start = now - timedelta(days=5)

    litter_visits = [ev for ev in events if ev["event_type"] == "litter_visit"]
    gap_visits = [
        ev for ev in litter_visits if datetime.fromisoformat(ev["timestamp"]) > gap_start
    ]
    assert gap_visits == []

    spike_visits = [
        ev
        for ev in litter_visits
        if spike_start <= datetime.fromisoformat(ev["timestamp"]) <= gap_start
    ]
    assert len(spike_visits) >= 24
    for ev in spike_visits:
        assert 5 <= ev["metrics"]["duration_sec"] <= 15
        assert 0.0 <= ev["metrics"]["delta_weight_g"] <= 5.0


def test_generate_ckd_scenario_35_to_45_percent_increase() -> None:
    now = datetime(2026, 12, 2, 16, 0, tzinfo=TAIPEI_TZ)
    events = generate_events("ckd", now=now, seed=42)

    start_anchor = now - timedelta(days=30)
    baseline_water = 0.0
    baseline_urine = 0.0
    late_water = 0.0
    late_urine = 0.0

    for ev in events:
        ts = datetime.fromisoformat(ev["timestamp"])
        day_num = min(29, max(0, int((ts - start_anchor).total_seconds() // 86400)))
        if ev["event_type"] == "water_intake":
            if day_num < 14:
                baseline_water += ev["metrics"]["water_ml"]
            elif day_num >= 27:
                late_water += ev["metrics"]["water_ml"]
        elif ev["event_type"] == "litter_visit":
            if day_num < 14:
                baseline_urine += ev["metrics"]["delta_weight_g"]
            elif day_num >= 27:
                late_urine += ev["metrics"]["delta_weight_g"]

    baseline_daily_water = baseline_water / 14.0
    late_daily_water = late_water / 3.0
    water_increase_pct = (late_daily_water - baseline_daily_water) / baseline_daily_water

    baseline_daily_urine = baseline_urine / 14.0
    late_daily_urine = late_urine / 3.0
    urine_increase_pct = (late_daily_urine - baseline_daily_urine) / baseline_daily_urine

    assert 0.30 <= water_increase_pct <= 0.48
    assert 0.30 <= urine_increase_pct <= 0.48


def test_simulator_end_to_end_ingestion_and_readback(db_session: Session) -> None:
    app = create_app()
    app.dependency_overrides[get_db] = lambda: db_session

    now = datetime.now(timezone(timedelta(hours=8)))
    events = generate_events("flutd", now=now, seed=7)

    with TestClient(app, base_url="http://testserver") as http_client:
        first_run = post_events(
            events,
            base_url="http://testserver",
            api_key=TEST_API_KEY,
            client=http_client,
        )
        assert first_run["errors"] == 0
        assert first_run["accepted"] == len(events)

        second_run = post_events(
            events,
            base_url="http://testserver",
            api_key=TEST_API_KEY,
            client=http_client,
        )
        assert second_run["errors"] == 0
        assert second_run["duplicate_ignored"] == len(events)

        read_resp = http_client.get("/api/v1/cats/cat-mochi-01/events?days=30")
        assert read_resp.status_code == 200
        data = read_resp.json()
        assert data["count"] == len(events)
        assert [e["event_id"] for e in data["events"]] == [e["event_id"] for e in events]

    app.dependency_overrides.clear()
