import re

from fastapi.testclient import TestClient


def test_root_serves_dashboard_html_and_static_assets(client: TestClient) -> None:
    resp = client.get("/")
    assert resp.status_code == 200
    assert resp.headers["content-type"].startswith("text/html")
    html = resp.text
    assert "FelineGuard AI" in html
    assert "/static/styles.css" in html
    assert "/static/app.js" in html
    assert "/static/manifest.json" in html
    assert "/static/vendor/chart.umd.min.js" in html
    assert "cdn.tailwindcss.com" not in html
    assert "fonts.googleapis.com" not in html

    css_resp = client.get("/static/styles.css")
    assert css_resp.status_code == 200
    assert "--bg-page: #FAF8F5" in css_resp.text

    js_resp = client.get("/static/app.js")
    assert js_resp.status_code == 200
    assert "/api/v1/demo/load-scenario" in js_resp.text

    chart_resp = client.get("/static/vendor/chart.umd.min.js")
    assert chart_resp.status_code == 200
    assert len(chart_resp.content) > 150_000

    manifest_resp = client.get("/static/manifest.json")
    assert manifest_resp.status_code == 200
    manifest = manifest_resp.json()
    assert manifest["name"].startswith("FelineGuard")
    assert manifest["start_url"] == "/"

    icon_resp = client.get("/static/icon.svg")
    assert icon_resp.status_code == 200

    favicon_resp = client.get("/favicon.ico")
    assert favicon_resp.status_code == 200
    assert "svg" in favicon_resp.headers["content-type"]


def test_vet_report_pdf_healthy_flutd_and_ckd_scenarios(client: TestClient) -> None:
    for scenario in ("healthy", "flutd", "ckd"):
        demo_resp = client.post(f"/api/v1/demo/load-scenario?scenario={scenario}")
        assert demo_resp.status_code == 200

        pdf_resp = client.get("/api/v1/cats/cat-mochi-01/vet-report.pdf?days=30")
        assert pdf_resp.status_code == 200
        assert pdf_resp.headers["content-type"] == "application/pdf"

        disposition = pdf_resp.headers.get("content-disposition", "")
        assert "inline" in disposition
        assert "cat-mochi-01-vet-summary.pdf" in disposition

        pdf_bytes = pdf_resp.content
        assert pdf_bytes.startswith(b"%PDF-")
        assert len(pdf_bytes) > 1500

        # Ensure report stays strictly 1 page
        pages = re.findall(rb"/Type\s*/Page(?![a-zA-Z])", pdf_bytes)
        assert len(pages) == 1, f"Expected 1 page for {scenario}, got {len(pages)}"


def test_vet_report_pdf_unknown_cat_returns_404(client: TestClient) -> None:
    resp = client.get("/api/v1/cats/unknown-cat/vet-report.pdf")
    assert resp.status_code == 404


def test_vet_report_pdf_empty_cat_profile_succeeds(client: TestClient) -> None:
    create_resp = client.post(
        "/api/v1/cats",
        json={
            "id": "cat-sesame-03",
            "household_id": "hh-8842",
            "name": "Sesame & Ginger",
            "age_years": 3.0,
            "breed": "Ragdoll <Indoor>",
            "baseline_weight_g": 5100.0,
            "medical_notes": "Monitoring hydration & litter habits; no prior obstruction.",
        },
    )
    assert create_resp.status_code == 201

    pdf_resp = client.get("/api/v1/cats/cat-sesame-03/vet-report.pdf?days=30")
    assert pdf_resp.status_code == 200
    assert pdf_resp.headers["content-type"] == "application/pdf"
    assert pdf_resp.content.startswith(b"%PDF-")
    pages = re.findall(rb"/Type\s*/Page(?![a-zA-Z])", pdf_resp.content)
    assert len(pages) == 1


def test_demo_simulate_live_event_litter_and_water(client: TestClient) -> None:
    litter_resp = client.post("/api/v1/demo/simulate-event?event_type=litter_visit")
    assert litter_resp.status_code == 200
    litter_body = litter_resp.json()
    assert litter_body["status"] == "accepted"
    assert litter_body["anomaly_check"] in ("normal", "warning", "critical")
    assert litter_body["event"]["event_type"] == "litter_visit"
    assert litter_body["event"]["duration_sec"] >= 35
    assert litter_body["event"]["delta_weight_g"] >= 30.0

    water_resp = client.post("/api/v1/demo/simulate-event?event_type=water_intake")
    assert water_resp.status_code == 200
    water_body = water_resp.json()
    assert water_body["status"] == "accepted"
    assert water_body["event"]["event_type"] == "water_intake"
    assert water_body["event"]["water_ml"] >= 22.0

    events_resp = client.get("/api/v1/cats/cat-mochi-01/events?days=1")
    assert events_resp.status_code == 200
    ids = {ev["event_id"] for ev in events_resp.json()["events"]}
    assert litter_body["event"]["event_id"] in ids
    assert water_body["event"]["event_id"] in ids


def test_devices_pair_and_list(client: TestClient, auth_headers: dict[str, str]) -> None:
    pair_existing = client.post(
        "/api/v1/devices/pair",
        json={
            "device_id": "litter-box-001a",
            "device_type": "litter_box",
            "cat_id": "cat-mochi-01",
        },
    )
    assert pair_existing.status_code == 200
    existing_body = pair_existing.json()
    assert existing_body["id"] == "litter-box-001a"
    assert existing_body["cat_id"] == "cat-mochi-01"
    assert existing_body["last_seen_at"] is not None

    # Confirm existing device API key was preserved after pairing update
    telemetry_resp = client.post(
        "/api/v1/telemetry/events",
        json={
            "schema_version": "1.0",
            "device_id": "litter-box-001a",
            "household_id": "hh-8842",
            "cat_id": "cat-mochi-01",
            "event_id": "evt-after-pair-001",
            "timestamp": "2026-12-02T10:00:00+08:00",
            "event_type": "heartbeat",
        },
        headers=auth_headers,
    )
    assert telemetry_resp.status_code == 201

    pair_new = client.post(
        "/api/v1/devices/pair",
        json={
            "device_id": "water-bowl-002b",
            "device_type": "water_bowl",
            "cat_id": "cat-mochi-01",
        },
    )
    assert pair_new.status_code == 200
    assert pair_new.json()["device_type"] == "water_bowl"

    list_resp = client.get("/api/v1/devices")
    assert list_resp.status_code == 200
    device_ids = {d["id"] for d in list_resp.json()}
    assert {"litter-box-001a", "water-bowl-002b"}.issubset(device_ids)

    missing_cat = client.post(
        "/api/v1/devices/pair",
        json={
            "device_id": "litter-box-001a",
            "device_type": "litter_box",
            "cat_id": "cat-does-not-exist",
        },
    )
    assert missing_cat.status_code == 404


