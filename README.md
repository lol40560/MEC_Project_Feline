# FelineGuard AI — Feline Health MVP (Backend, Dashboard & Vet PDF)

Backend foundation, SQLite/PostgreSQL-ready data model, telemetry ingestion API, 7-day rolling-baseline anomaly detection engine, alert lifecycle, synthetic 30-day simulator, responsive Web/PWA dashboard (`GET /`), and 1-click veterinary PDF report (`GET /api/v1/cats/{cat_id}/vet-report.pdf`) for early detection of **FLUTD** (Feline Lower Urinary Tract Disease) and **CKD** (Chronic Kidney Disease).

## Project Structure

```text
feline-health-mvp/
├── app/
│   ├── auth.py                   # Bearer device API key hashing & verification
│   ├── config.py                 # Settings (DATABASE_URL, DEV_DEVICE_API_KEY, ALERT_WEBHOOK_URL)
│   ├── database.py               # SQLAlchemy engine, UTCDateTime type, session dependency
│   ├── main.py                   # FastAPI app factory, static PWA mount & root dashboard route
│   ├── models.py                 # Household, Cat, Device, TelemetryEvent, Alert ORM models
│   ├── schemas.py                # Pydantic v2 request/response contracts
│   ├── static/
│   │   ├── index.html            # Responsive Web/PWA dashboard (Tailwind + Chart.js)
│   │   ├── app.js                # Dashboard state, Live Pitch Demo switcher & charts
│   │   ├── styles.css            # Clinical design tokens, focus rings & accessible controls
│   │   ├── manifest.json         # PWA manifest
│   │   └── icon.svg              # Vector app icon & favicon
│   ├── services/
│   │   ├── anomaly.py            # 7-day rolling-baseline FLUTD & CKD anomaly engine
│   │   ├── ingestion.py          # Shared idempotent event ingestion + anomaly pipeline
│   │   ├── notifications.py      # Structured alert logging & non-blocking webhook dispatch
│   │   └── vet_report.py         # Pure-Python ReportLab 1-page Vet Health Summary PDF generator
│   └── routers/
│       ├── alerts.py             # POST /api/v1/alerts/{alert_id}/acknowledge
│       ├── cats.py               # Cat CRUD, events, summary, alerts, and vet-report.pdf
│       ├── demo.py               # POST /api/v1/demo/load-scenario
│       └── telemetry.py          # POST /api/v1/telemetry/events
├── scripts/
│   ├── seed.py                   # Idempotent local dev seed script
│   └── simulate_telemetry.py     # 30-day healthy / flutd / ckd simulator CLI
├── mobile/                       # Step 4: Cross-platform Flutter app (iOS & Android)
│   ├── lib/
│   │   ├── config/api_config.dart
│   │   ├── models/health_models.dart
│   │   ├── services/api_client.dart
│   │   ├── state/health_controller.dart
│   │   ├── theme/app_theme.dart
│   │   ├── screens/              # Home, Trends (fl_chart), Demo & Settings
│   │   └── main.dart
│   └── test/                     # Flutter unit & widget tests
├── tests/
│   ├── conftest.py
│   ├── test_simulator.py
│   ├── test_step2.py
│   ├── test_step3.py
│   └── test_telemetry.py
├── .env.example
├── .python-version               # 3.12
└── pyproject.toml
```

## Prerequisites

- Python 3.11+ (pinned to `3.12` via `.python-version`)
- [`uv`](https://docs.astral.sh/uv/)

## Setup & Local Run Commands

1. **Install dependencies**:
   ```bash
   uv sync --dev
   ```

2. **Seed the local SQLite database** (`feline_health.db`):
   ```bash
   uv run python -m scripts.seed
   ```
   This creates:
   - Household: `hh-8842`
   - Cat: `cat-mochi-01` ("Mochi")
   - Paired device: `litter-box-001a`
   - Local dev API key: `dev-litter-box-001a-secret-key`

3. **Start the server (Dashboard + API in a single command)**:
   ```bash
   uv run uvicorn app.main:app --reload
   ```
   Then open the Web/PWA Dashboard in your browser at:
   **http://127.0.0.1:8000**

   Use the **Live Pitch Demo Mode** bar at the top of the dashboard (`Healthy Baseline` | `FLUTD Obstruction Risk` | `CKD Hydration Trend`) to switch 30-day clinical scenarios live, acknowledge alerts, inspect 7-day/30-day charts, or click **Export Vet PDF** to generate a 1-page veterinary telemetry summary.

4. **Run automated tests**:
   ```bash
   uv run pytest -v
   ```

## Step 2 Anomaly Detection & Alerting

- **Baseline Window**: Computed over days `-8` to `-1` relative to each event's `timestamp` (excluding the current 24h window). Requires at least 3 days of prior data before triggering alerts.
- **FLUTD (`CRITICAL`)**:
  - `FLUTD_FREQUENCY_SPIKE`: `>= 8` litter visits in 24h (or `>= baseline_mean + 3*std` and `>= 6`) with average duration `< 15s` and average output `< 5g`.
  - `FLUTD_OBSTRUCTION_GAP`: `>= 18` hours since the previous `litter_visit` (when baseline `>= 2` visits/day).
- **CKD (`WARNING`)**:
  - `CKD_HYDRATION_TREND` / `CKD_OUTPUT_TREND`: Recent 3-day daily `water_ml` or `delta_weight_g` exceeds the prior 7-day baseline (days `-14` to `-7`) by `>= 30%`.
- **24h Deduplication**: Prevents duplicate unacknowledged alerts of the same `(cat_id, alert_type)` within 24 hours.
- **Optional Webhook**: Set `ALERT_WEBHOOK_URL` in `.env` to asynchronously POST JSON alert payloads on newly created alerts.

## API Endpoints

- `GET /` — Responsive Web/PWA health monitoring dashboard
- `POST /api/v1/telemetry/events` — Ingest telemetry event (Bearer auth, schema validation, idempotency, real-time anomaly evaluation)
- `GET /api/v1/cats` — List cats with `current_status`, `unacknowledged_alert_count`, and paired `device`
- `POST /api/v1/cats` & `PATCH /api/v1/cats/{cat_id}` — Create / update cat profile
- `GET /api/v1/cats/{cat_id}/events?days=30` — Raw chronological telemetry events
- `GET /api/v1/cats/{cat_id}/summary?days=30` — Cat profile, device health, `current_status`, `baseline_7d`, `daily_series`, and `active_alerts`
- `GET /api/v1/cats/{cat_id}/alerts` — Full alert history (newest first)
- `GET /api/v1/cats/{cat_id}/vet-report.pdf?days=30` — 1-page clinic-ready veterinary summary PDF
- `POST /api/v1/alerts/{alert_id}/acknowledge` — Acknowledge an alert
- `POST /api/v1/demo/load-scenario?scenario=healthy|flutd|ckd` — Reset Mochi's data and load a 30-day demo scenario through the ingestion + anomaly pipeline

## Quick Verification Commands (`curl`)

Load the FLUTD demo scenario and inspect Mochi's 30-day summary:

```bash
curl -X POST "http://127.0.0.1:8000/api/v1/demo/load-scenario?scenario=flutd"

curl "http://127.0.0.1:8000/api/v1/cats/cat-mochi-01/summary?days=30"
```

View alert history and acknowledge an alert:

```bash
curl "http://127.0.0.1:8000/api/v1/cats/cat-mochi-01/alerts"

curl -X POST "http://127.0.0.1:8000/api/v1/alerts/<ALERT_ID>/acknowledge"
```

Switch to CKD or Healthy scenarios, or run the CLI simulator directly:

```bash
curl -X POST "http://127.0.0.1:8000/api/v1/demo/load-scenario?scenario=ckd"
curl -X POST "http://127.0.0.1:8000/api/v1/demo/load-scenario?scenario=healthy"

uv run python -m scripts.simulate_telemetry --scenario flutd
```

## Step 4: Flutter Mobile App (iOS & Android)

1. **Start the FastAPI backend on your local network** (so iOS Simulator, Android Emulator, and physical phones can connect):
   ```bash
   uv run uvicorn app.main:app --host 0.0.0.0 --port 8000
   ```

2. **Run Flutter static analysis and tests**:
   ```bash
   cd mobile
   flutter analyze
   flutter test
   ```

3. **Launch on Simulator / Emulator / Physical Phone**:
   ```bash
   cd mobile
   flutter run
   ```
   - **iOS Simulator / macOS**: defaults to `http://127.0.0.1:8000`.
   - **Android Emulator**: defaults to `http://10.0.2.2:8000`.
   - **Physical Phone (iOS or Android)**: open the **Demo & Settings** tab in the app, enter your Mac's LAN IP (e.g., `http://192.168.1.42:8000`), tap **Test Connection**, and tap **Save URL**.

## Migrating to PostgreSQL

The schema uses SQLAlchemy 2.0 `UTCDateTime` (`TIMESTAMP WITH TIME ZONE` on PostgreSQL) and standard relational constraints. To switch from SQLite to PostgreSQL, install a PostgreSQL driver (e.g. `psycopg[binary]`) and set `DATABASE_URL` in `.env`:

```env
DATABASE_URL=postgresql+psycopg://user:password@localhost:5432/feline_health
```
