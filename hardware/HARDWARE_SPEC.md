# FelineGuard / Mochi — L-Shape Smart Litter Base Hardware Spec (Phase 1)

This hardware handoff pack defines the Phase 1 **L-Shape Smart Litter Base** sensor module (HX711 load cells + SGP40 VOC + VL53L0X + optional ESP32-S3-CAM overhead lens; water fountain pad deferred to Phase 2) that sits under a standard litter box and streams real-time visit, waste classification, weight, and box freshness telemetry to `POST /api/v1/telemetry/events`.

---

## 1. Target Bill of Materials (BOM — Taiwan NTD Estimates)

| Component | Qty | Role | Est. Price (NTD) | Notes |
|---|---:|---|---:|---|
| **ESP32-WROOM-32** DevKit (or **ESP32-C3 SuperMini**) | 1 | Wi-Fi MCU + state machine + HTTPS/HTTP client | NT\$110–140 | Built-in Wi-Fi, I2C, GPIO, ADC |
| **HX711 24-bit ADC + 4× 50kg Half-Bridge Load Cells** | 1 set | Cat body weight (`cat_weight_g`) & output (`delta_weight_g`) | NT\$145 | Wired in full Wheatstone bridge under corner feet |
| **VL53L0X ToF Laser Proximity Sensor** (I2C) | 1 | Accurate cat entry/exit detection (`readProximityMm()`) | NT\$75 | Avoids false triggers from ambient light |
| **SGP40** (VOC) or **BME680** (VOC + Humidity/Temp) I2C | 1 | Litter box odor (`ammonia_voc_index`) & `humidity_pct` | NT\$95–130 | SGP40 (`0..500` Sensirion VOC index) or BME680 |
| **USB-C 5V Power Cable** *(or 18650 LiPo + TP4056 + 100kΩ/100kΩ divider)* | 1 | Continuous power (or battery + `battery_pct` telemetry) | NT\$35 | USB-C recommended for continuous Wi-Fi |
| **3D-Printed Clip-On Housing & 4× Load-Cell Foot Brackets** | 1 set | PETG/PLA enclosure + rigid leveling feet | ~NT\$30 (filament) | Mounts HX711 + ESP32 on side rim; feet under box |
| **Estimated Total** | | | **~NT\$490–545** | Fits target NT\$450–550 budget |

---

## 2. Pinout & Wiring Table

### ESP32-WROOM-32 (Default Reference Pinout in `esp32_feline_sensor.ino`)

| Signal | ESP32 GPIO | Connected Module | Notes |
|---|---|---|---|
| **3.3V** | `3V3` | VL53L0X `VIN`, SGP40/BME680 `VIN`, HX711 `VCC` | All modules operate cleanly at 3.3V |
| **GND** | `GND` | Common ground for all sensors & divider | Tie all grounds together |
| **I2C SDA** | `GPIO 21` | VL53L0X `SDA` + SGP40/BME680 `SDA` | Shared I2C bus (`0x29` VL53L0X, `0x59` SGP40 / `0x76` BME680) |
| **I2C SCL** | `GPIO 22` | VL53L0X `SCL` + SGP40/BME680 `SCL` | 400 kHz / 100 kHz I2C |
| **HX711 DOUT** | `GPIO 18` | HX711 `DT / DOUT` | Digital data out |
| **HX711 SCK** | `GPIO 19` | HX711 `SCK` | Clock input |
| **Battery ADC** *(optional)* | `GPIO 34` | Center of 100kΩ + 100kΩ LiPo voltage divider | Input-only ADC pin; omit if USB-C powered |

> **ESP32-C3 SuperMini Alternative Pins:** `SDA -> GPIO 8`, `SCL -> GPIO 9`, `HX711 DOUT -> GPIO 4`, `HX711 SCK -> GPIO 5`, `Battery ADC -> GPIO 2`.

---

## 3. Backend API & JSON Payload Contract (`app/schemas.py`)

- **Endpoint:** `POST <BACKEND_BASE_URL>/api/v1/telemetry/events`
- **Headers:**
  - `Content-Type: application/json`
  - `Authorization: Bearer <device_api_key>` *(default local dev key in `app/config.py`: `dev-litter-box-001a-secret-key`)*

### `litter_visit` Payload Example

```json
{
  "schema_version": "1.0",
  "device_id": "litter-box-001a",
  "household_id": "hh-8842",
  "cat_id": "cat-mochi-01",
  "event_id": "litter-box-001a-20261202T123005Z-0001",
  "timestamp": "2026-12-02T12:30:05Z",
  "event_type": "litter_visit",
  "waste_type": "pee",
  "identification_method": "weight",
  "identification_confidence": 0.95,
  "metrics": {
    "duration_sec": 46,
    "delta_weight_g": 41.5,
    "cat_weight_g": 4350.0,
    "ammonia_voc_index": 132,
    "humidity_pct": 54.2
  },
  "device_health": {
    "battery_pct": 92,
    "rssi_dbm": -58,
    "firmware_version": "0.1.0"
  }
}
```

### `heartbeat` Payload Example (every 15 minutes)

```json
{
  "schema_version": "1.0",
  "device_id": "litter-box-001a",
  "household_id": "hh-8842",
  "cat_id": "cat-mochi-01",
  "event_id": "litter-box-001a-hb-20261202T124500Z",
  "timestamp": "2026-12-02T12:45:00Z",
  "event_type": "heartbeat",
  "metrics": {
    "ammonia_voc_index": 118,
    "humidity_pct": 53.0
  },
  "device_health": {
    "battery_pct": 92,
    "rssi_dbm": -58,
    "firmware_version": "0.1.0"
  }
}
```

### Field Rules (`TelemetryEventIn`)
- `schema_version`: Must equal `"1.0"`.
- `device_id` & `household_id`: Must match the authenticated `Device` record bound to the Bearer API key.
- `cat_id`: Optional (`null` or valid `cat.id` belonging to `household_id`). Set `cat_id: null` and `identification_method: "unassigned"` when weight/vision confidence is ambiguous so the mobile app prompts 1-tap owner confirmation (`POST /api/v1/events/{event_id}/assign-cat`).
- `waste_type`: Optional `"pee" | "poop" | "both" | "none"`. If omitted on `litter_visit`, the backend auto-classifies using `delta_weight_g` + `ammonia_voc_index` (`< 5g` → `"none"`, `VOC >= 200 & >= 55g` → `"both"`, `VOC >= 200` → `"poop"`, else `"pee"`).
- `identification_method`: Optional `"weight" | "vision" | "manual" | "unassigned"`.
- `identification_confidence`: Optional float `0.0..1.0`.
- `event_id`: Globally unique string (`1..128` chars). Re-sending the same `event_id` safely returns `200 OK` (`{"status": "duplicate_ignored"}`) so network retries never create duplicate visits.
- `timestamp`: **Required ISO-8601 with timezone offset** (e.g., `...Z` synced via NTP). Naive timestamps without a timezone are rejected with `400`.
- `metrics`:
  - `duration_sec`: integer `>= 0`
  - `delta_weight_g`: float `>= 0` (net urine/stool mass deposited during visit)
  - `cat_weight_g`: float `> 0` (measured cat body weight for Auto-ID)
  - `water_ml`: float `>= 0` (used for `water_intake` bowl sensors)
  - `ammonia_voc_index`: integer `0..500`
  - `humidity_pct`: float `0.0..100.0`

---

## 4. Weight Calibration & Multi-Cat Auto-ID Logic

1. **Zero-Point Tare (Empty Box):**
   - Place the filled litter box on the 4 load-cell corner brackets.
   - Sample 20 readings at boot when `readProximityMm() > PROXIMITY_THRESHOLD_MM` to establish `emptyBoxBaselineG`.
2. **Scale Factor Calibration:**
   - Place a known reference weight (e.g., `1000.0 g` water bottle) on the center of the box and adjust `HX711_CALIBRATION_FACTOR` until `readWeightGrams() - emptyBoxBaselineG` reads within `±2.0 g`.
3. **Scoop / Litter Refill Auto-Rebase:**
   - Whenever the box sits idle for `>= 10 s` with a steady weight drop (`< -30 g` from a scoop) or gain (`> +150 g` from litter refill) and no cat inside (`VL53L0X > threshold`), update `emptyBoxBaselineG` automatically so `delta_weight_g` on the next visit remains accurate.
4. **Multi-Cat Weight Matching:**
   - During a visit, `cat_weight_g = peakMedianWeightG - emptyBoxBaselineG`.
   - If the household has multiple cats with distinct baseline weights (`>= 400 g` apart, e.g., Mochi `4350 g` vs. Yuzu `5400 g`), match `cat_weight_g` against registered `CatProfile.baseline_weight_g` (on device or server-side) to tag `cat_id`.

---

## 5. Visit State Machine (`esp32_feline_sensor.ino`)

```text
  [IDLE]
    │  (weight_delta > +1200g  OR  VL53L0X < 350mm)
    ▼
  [CAT_ENTERED] ── record entryMillis, capture preVisitBaselineG
    │  (elapsed >= 2500ms)
    ▼
  [STABILIZING] ── collect rolling weight samples (ignore digging spikes)
    │  (cat_weight_g settled; wait until cat exits)
    │  (weight_delta < +400g AND VL53L0X > 450mm for >= 2000ms)
    ▼
  [CAT_EXITED]
    │
    ▼
  [COMPUTE_DELTA] ── settle 2500ms, read postVisitBoxG
    │                 delta_weight_g = max(0.0, postVisitBoxG - preVisitBaselineG)
    │                 duration_sec   = (exitMillis - entryMillis) / 1000
    │                 sample SGP40/BME680 VOC + humidity
    ▼
  [POST_EVENT] ── POST /api/v1/telemetry/events with exponential backoff (up to 3 retries)
    │              update preVisitBaselineG = postVisitBoxG
    ▼
  [IDLE]
```
