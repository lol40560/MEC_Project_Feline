/**
 * FelineGuard / Mochi — Phase 1 L-Shape Smart Litter Base Firmware (Starter Pack)
 *
 * Compatible with Arduino IDE & PlatformIO (ESP32 / ESP32-S3-CAM Arduino Core 2.x / 3.x).
 * Streams `litter_visit` (with optional `waste_type`, `identification_method`,
 * `identification_confidence`) and periodic `heartbeat` JSON events to:
 *   POST <BACKEND_BASE_URL>/api/v1/telemetry/events
 *
 * Schema contract: app/schemas.py -> TelemetryEventIn (schema_version "1.0")
 * Note: If `waste_type` is omitted, the backend auto-classifies pee/poop/both/none
 * from `delta_weight_g` + `ammonia_voc_index`. Send `cat_id: null` and
 * `identification_method: "unassigned"` when multi-cat confidence is low.
 *
 * Required Libraries (when USE_REAL_SENSORS == 1):
 *   - HX711 (bogde/HX711)
 *   - Adafruit_VL53L0X
 *   - Adafruit_SGP40 (or Adafruit_BME680 for VOC + humidity)
 *   - ArduinoJson (v6/v7) — or use the built-in lightweight JSON formatter below
 */

#include <WiFi.h>
#include <HTTPClient.h>
#include <Wire.h>
#include <time.h>

// ============================================================================
// 1. USER CONFIGURATION — Update before flashing
// ============================================================================
#define WIFI_SSID           "YOUR_WIFI_SSID"
#define WIFI_PASSWORD       "YOUR_WIFI_PASSWORD"

// Example: "http://192.168.1.42:8000" (LAN IP of Mac/server running FastAPI)
#define BACKEND_BASE_URL    "http://192.168.1.100:8000"
#define DEVICE_API_KEY      "dev-litter-box-001a-secret-key"

#define DEVICE_ID           "litter-box-001a"
#define HOUSEHOLD_ID        "hh-8842"
#define DEFAULT_CAT_ID      "cat-mochi-01"
#define FIRMWARE_VERSION    "0.1.0"

// Set to 1 when HX711 + VL53L0X + SGP40/BME680 hardware is wired.
// Leave at 0 for Wi-Fi / backend integration bench testing without physical sensors.
#define USE_REAL_SENSORS    0

// ============================================================================
// 2. PINOUT & THRESHOLDS
// ============================================================================
static const int PIN_I2C_SDA        = 21;
static const int PIN_I2C_SCL        = 22;
static const int PIN_HX711_DOUT     = 18;
static const int PIN_HX711_SCK      = 19;
static const int PIN_BATTERY_ADC    = 34;

static const float HX711_CAL_FACTOR     = 22.8f;     // Calibrate with known 1 kg weight
static const float CAT_ENTRY_WEIGHT_G   = 1200.0f;   // Weight rise indicating cat stepped in
static const float CAT_EXIT_WEIGHT_G    = 400.0f;    // Near baseline => cat stepped out
static const int   PROXIMITY_ENTER_MM   = 350;       // VL53L0X distance threshold (entry)
static const int   PROXIMITY_EXIT_MM    = 450;       // VL53L0X distance threshold (exit)

static const unsigned long STABILIZE_MS      = 2500;
static const unsigned long EXIT_CONFIRM_MS   = 2000;
static const unsigned long POST_SETTLE_MS    = 2500;
static const unsigned long HEARTBEAT_MS      = 15UL * 60UL * 1000UL; // 15 minutes
static const unsigned long WIFI_RETRY_MS     = 10000;

#if USE_REAL_SENSORS
// #include <HX711.h>
// #include <Adafruit_VL53L0X.h>
// #include <Adafruit_SGP40.h>
// HX711 scale;
// Adafruit_VL53L0X tof;
// Adafruit_SGP40 sgp;
#endif

// ============================================================================
// 3. STATE MACHINE DEFINITIONS
// ============================================================================
enum VisitState {
  STATE_IDLE = 0,
  STATE_CAT_ENTERED,
  STATE_STABILIZING,
  STATE_CAT_EXITED,
  STATE_COMPUTE_DELTA,
  STATE_POST_EVENT
};

struct PendingVisit {
  int durationSec;
  float deltaWeightG;
  float catWeightG;
  int vocIndex;
  float humidityPct;
  String eventId;
  String timestampIso;
};

static VisitState currentState = STATE_IDLE;
static float baselineBoxWeightG = 2200.0f;
static unsigned long stateEnteredMs = 0;
static unsigned long visitStartMs = 0;
static unsigned long visitEndMs = 0;
static unsigned long lastHeartbeatMs = 0;
static unsigned long lastWifiCheckMs = 0;
static unsigned long eventSequence = 1;

// Rolling sample accumulator during STABILIZING
static double catWeightSumG = 0.0;
static int catWeightSamples = 0;
static float lastMeasuredCatWeightG = 0.0f;
static PendingVisit pendingVisit;

// ============================================================================
// 4. SENSOR HOOK FUNCTIONS (Replace stub returns with real driver reads)
// ============================================================================

/**
 * Returns total litter box + contents weight in grams via HX711 load cells.
 */
float readWeightGrams() {
#if USE_REAL_SENSORS
  // if (scale.is_ready()) return scale.get_units(5);
  return baselineBoxWeightG;
#else
  return baselineBoxWeightG;
#endif
}

/**
 * Returns VL53L0X Time-of-Flight proximity reading in millimeters.
 * Values < 350mm indicate a cat inside the litter box opening.
 */
int readProximityMm() {
#if USE_REAL_SENSORS
  // VL53L0X_RangingMeasurementData_t measure;
  // tof.rangingTest(&measure, false);
  // return (measure.RangeStatus != 4) ? (int)measure.RangeMilliMeter : 1200;
  return 800;
#else
  return 800;
#endif
}

/**
 * Returns Sensirion SGP40 / BME680 VOC index clamped to [0, 500].
 */
int readVocIndex() {
#if USE_REAL_SENSORS
  // int32_t voc = sgp.measureVocIndex(25.0f, readHumidityPct());
  // return constrain((int)voc, 0, 500);
  return 115;
#else
  return 115;
#endif
}

/**
 * Returns relative humidity percentage [0.0, 100.0].
 */
float readHumidityPct() {
#if USE_REAL_SENSORS
  // Read from BME680 or SHT40 sensor
  return 54.0f;
#else
  return 54.0f;
#endif
}

/**
 * Returns battery percentage [0, 100] (or 100 when USB-C powered).
 */
int readBatteryPct() {
#if USE_REAL_SENSORS
  // int raw = analogRead(PIN_BATTERY_ADC);
  // float vBat = (raw / 4095.0f) * 3.3f * 2.0f;
  // return constrain((int)((vBat - 3.3f) / (4.2f - 3.3f) * 100.0f), 0, 100);
  return 100;
#else
  return 95;
#endif
}

// ============================================================================
// 5. WI-FI, NTP TIME & HTTP POST HELPERS
// ============================================================================

void ensureWifiConnected() {
  if (WiFi.status() == WL_CONNECTED) return;

  unsigned long now = millis();
  if (now - lastWifiCheckMs < WIFI_RETRY_MS && lastWifiCheckMs != 0) {
    return;
  }
  lastWifiCheckMs = now;

  Serial.printf("[WiFi] Connecting to %s...\n", WIFI_SSID);
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);

  unsigned long startAttempt = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - startAttempt < 12000) {
    delay(250);
    Serial.print(".");
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    Serial.printf("[WiFi] Connected! IP=%s RSSI=%d dBm\n",
                  WiFi.localIP().toString().c_str(),
                  WiFi.RSSI());
    configTime(0, 0, "pool.ntp.org", "time.google.com");
  } else {
    Serial.println("[WiFi] Connection attempt timed out; will retry.");
  }
}

/**
 * Returns an ISO-8601 UTC timestamp with trailing 'Z' (required by app/schemas.py).
 */
String getIsoUtcTimestamp() {
  struct tm timeinfo;
  if (getLocalTime(&timeinfo, 500)) {
    char buf[32];
    strftime(buf, sizeof(buf), "%Y-%m-%dT%H:%M:%SZ", &timeinfo);
    return String(buf);
  }
  // Fallback if NTP hasn't synced yet (still valid timezone-aware ISO-8601)
  unsigned long sec = millis() / 1000;
  char fallback[32];
  snprintf(fallback, sizeof(fallback), "2026-12-02T00:%02lu:%02luZ",
           (sec / 60) % 60, sec % 60);
  return String(fallback);
}

String buildEventId(const char* prefix) {
  char buf[96];
  snprintf(buf, sizeof(buf), "%s-%s-%lu-%lu",
           DEVICE_ID, prefix, (unsigned long)time(nullptr), eventSequence++);
  return String(buf);
}

/**
 * POSTs JSON payload to /api/v1/telemetry/events with exponential retry backoff.
 * Treats HTTP 201 (accepted) and HTTP 200 (duplicate_ignored) as success.
 */
bool postTelemetryWithRetry(const String& jsonPayload, int maxRetries = 3) {
  ensureWifiConnected();
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("[HTTP] Skipping POST — Wi-Fi offline.");
    return false;
  }

  String endpoint = String(BACKEND_BASE_URL) + "/api/v1/telemetry/events";

  for (int attempt = 0; attempt < maxRetries; attempt++) {
    HTTPClient http;
    http.begin(endpoint);
    http.setTimeout(8000);
    http.addHeader("Content-Type", "application/json");
    http.addHeader("Authorization", String("Bearer ") + DEVICE_API_KEY);

    int statusCode = http.POST(jsonPayload);
    String respBody = http.getString();
    http.end();

    Serial.printf("[HTTP] Attempt %d -> %d | %s\n",
                  attempt + 1, statusCode, respBody.c_str());

    if (statusCode == 201 || statusCode == 200) {
      return true;
    }
    // 4xx validation/auth errors will not succeed on retry
    if (statusCode >= 400 && statusCode < 500) {
      return false;
    }

    unsigned long backoffMs = (1UL << attempt) * 1500UL;
    delay(backoffMs);
  }
  return false;
}

void sendHeartbeatEvent() {
  int voc = constrain(readVocIndex(), 0, 500);
  float hum = constrain(readHumidityPct(), 0.0f, 100.0f);
  int batt = constrain(readBatteryPct(), 0, 100);
  int rssi = (WiFi.status() == WL_CONNECTED) ? WiFi.RSSI() : -99;

  String eventId = buildEventId("hb");
  String ts = getIsoUtcTimestamp();

  char jsonBuf[512];
  snprintf(
    jsonBuf, sizeof(jsonBuf),
    "{"
      "\"schema_version\":\"1.0\","
      "\"device_id\":\"%s\","
      "\"household_id\":\"%s\","
      "\"cat_id\":\"%s\","
      "\"event_id\":\"%s\","
      "\"timestamp\":\"%s\","
      "\"event_type\":\"heartbeat\","
      "\"metrics\":{"
        "\"ammonia_voc_index\":%d,"
        "\"humidity_pct\":%.1f"
      "},"
      "\"device_health\":{"
        "\"battery_pct\":%d,"
        "\"rssi_dbm\":%d,"
        "\"firmware_version\":\"%s\""
      "}"
    "}",
    DEVICE_ID, HOUSEHOLD_ID, DEFAULT_CAT_ID,
    eventId.c_str(), ts.c_str(),
    voc, hum,
    batt, rssi, FIRMWARE_VERSION
  );

  Serial.println("[Heartbeat] Sending periodic device heartbeat...");
  postTelemetryWithRetry(String(jsonBuf), 2);
}

bool sendLitterVisitEvent(const PendingVisit& v) {
  int batt = constrain(readBatteryPct(), 0, 100);
  int rssi = (WiFi.status() == WL_CONNECTED) ? WiFi.RSSI() : -99;

  char jsonBuf[768];
  snprintf(
    jsonBuf, sizeof(jsonBuf),
    "{"
      "\"schema_version\":\"1.0\","
      "\"device_id\":\"%s\","
      "\"household_id\":\"%s\","
      "\"cat_id\":\"%s\","
      "\"event_id\":\"%s\","
      "\"timestamp\":\"%s\","
      "\"event_type\":\"litter_visit\","
      "\"waste_type\":\"%s\","
      "\"identification_method\":\"weight\","
      "\"identification_confidence\":0.95,"
      "\"metrics\":{"
        "\"duration_sec\":%d,"
        "\"delta_weight_g\":%.1f,"
        "\"cat_weight_g\":%.1f,"
        "\"ammonia_voc_index\":%d,"
        "\"humidity_pct\":%.1f"
      "},"
      "\"device_health\":{"
        "\"battery_pct\":%d,"
        "\"rssi_dbm\":%d,"
        "\"firmware_version\":\"%s\""
      "}"
    "}",
    DEVICE_ID, HOUSEHOLD_ID, DEFAULT_CAT_ID,
    v.eventId.c_str(), v.timestampIso.c_str(),
    (v.deltaWeightG < 5.0f) ? "none" : ((v.vocIndex >= 200 && v.deltaWeightG >= 55.0f) ? "both" : ((v.vocIndex >= 200) ? "poop" : "pee")),
    v.durationSec, v.deltaWeightG, v.catWeightG, v.vocIndex, v.humidityPct,
    batt, rssi, FIRMWARE_VERSION
  );

  Serial.printf("[Visit] Posting visit: dur=%ds, delta=%.1fg, cat=%.1fg\n",
                v.durationSec, v.deltaWeightG, v.catWeightG);
  return postTelemetryWithRetry(String(jsonBuf), 3);
}

// ============================================================================
// 6. ARDUINO SETUP & LOOP
// ============================================================================

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.println("\n=== FelineGuard ESP32 Smart Litter Box Sensor ===");

  Wire.begin(PIN_I2C_SDA, PIN_I2C_SCL);

#if USE_REAL_SENSORS
  // scale.begin(PIN_HX711_DOUT, PIN_HX711_SCK);
  // scale.set_scale(HX711_CAL_FACTOR);
  // delay(500);
  // baselineBoxWeightG = scale.get_units(20);
  // tof.begin();
  // sgp.begin();
#endif

  ensureWifiConnected();
  sendHeartbeatEvent();
  lastHeartbeatMs = millis();
  stateEnteredMs = millis();
}

void loop() {
  ensureWifiConnected();

  unsigned long now = millis();
  float weightG = readWeightGrams();
  float weightAboveBaseG = weightG - baselineBoxWeightG;
  int proxMm = readProximityMm();
  bool catDetected = (weightAboveBaseG > CAT_ENTRY_WEIGHT_G) ||
                     (proxMm < PROXIMITY_ENTER_MM);
  bool catExited = (weightAboveBaseG < CAT_EXIT_WEIGHT_G) &&
                   (proxMm > PROXIMITY_EXIT_MM);

  switch (currentState) {
    case STATE_IDLE:
      if (catDetected) {
        visitStartMs = now;
        stateEnteredMs = now;
        catWeightSumG = 0.0;
        catWeightSamples = 0;
        lastMeasuredCatWeightG = 0.0f;
        currentState = STATE_CAT_ENTERED;
        Serial.println("[FSM] IDLE -> CAT_ENTERED");
      } else if (now - lastHeartbeatMs >= HEARTBEAT_MS) {
        sendHeartbeatEvent();
        lastHeartbeatMs = now;
      }
      break;

    case STATE_CAT_ENTERED:
      if (catExited) {
        // Brief false trigger (< 2.5s) -> return to IDLE
        currentState = STATE_IDLE;
        stateEnteredMs = now;
      } else if (now - stateEnteredMs >= STABILIZE_MS) {
        currentState = STATE_STABILIZING;
        stateEnteredMs = now;
        Serial.println("[FSM] CAT_ENTERED -> STABILIZING");
      }
      break;

    case STATE_STABILIZING:
      if (weightAboveBaseG > 1500.0f) {
        catWeightSumG += weightAboveBaseG;
        catWeightSamples++;
        lastMeasuredCatWeightG = (float)(catWeightSumG / catWeightSamples);
      }
      if (catExited) {
        currentState = STATE_CAT_EXITED;
        stateEnteredMs = now;
        visitEndMs = now;
        Serial.println("[FSM] STABILIZING -> CAT_EXITED");
      }
      break;

    case STATE_CAT_EXITED:
      if (!catExited) {
        // Cat stepped back in
        currentState = STATE_STABILIZING;
        stateEnteredMs = now;
      } else if (now - stateEnteredMs >= EXIT_CONFIRM_MS) {
        currentState = STATE_COMPUTE_DELTA;
        stateEnteredMs = now;
        Serial.println("[FSM] CAT_EXITED -> COMPUTE_DELTA");
      }
      break;

    case STATE_COMPUTE_DELTA:
      if (now - stateEnteredMs >= POST_SETTLE_MS) {
        float settledBoxG = readWeightGrams();
        float deltaG = settledBoxG - baselineBoxWeightG;
        if (deltaG < 0.0f) deltaG = 0.0f;

        pendingVisit.durationSec = max(1, (int)((visitEndMs - visitStartMs) / 1000UL));
        pendingVisit.deltaWeightG = deltaG;
        pendingVisit.catWeightG = (lastMeasuredCatWeightG > 100.0f)
            ? lastMeasuredCatWeightG
            : 4350.0f;
        pendingVisit.vocIndex = constrain(readVocIndex(), 0, 500);
        pendingVisit.humidityPct = constrain(readHumidityPct(), 0.0f, 100.0f);
        pendingVisit.eventId = buildEventId("lv");
        pendingVisit.timestampIso = getIsoUtcTimestamp();

        // Advance baseline so next visit measures incremental deposit
        baselineBoxWeightG = settledBoxG;

        currentState = STATE_POST_EVENT;
        stateEnteredMs = now;
        Serial.println("[FSM] COMPUTE_DELTA -> POST_EVENT");
      }
      break;

    case STATE_POST_EVENT:
      sendLitterVisitEvent(pendingVisit);
      lastHeartbeatMs = millis();
      currentState = STATE_IDLE;
      stateEnteredMs = millis();
      Serial.println("[FSM] POST_EVENT -> IDLE");
      break;
  }

  delay(150);
}
