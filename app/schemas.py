from datetime import datetime
from typing import Any, Literal, Optional

from pydantic import BaseModel, ConfigDict, Field, field_validator

WasteType = Literal["pee", "poop", "both", "none"]
IdentificationMethod = Literal["weight", "vision", "manual", "unassigned"]


def classify_waste_type(
    delta_weight_g: Optional[float],
    ammonia_voc_index: Optional[int],
) -> str:
    """Auto-classify litter visit waste type from weight delta and VOC index."""
    if delta_weight_g is not None and delta_weight_g < 5.0:
        return "none"
    if (
        ammonia_voc_index is not None
        and ammonia_voc_index >= 200
        and delta_weight_g is not None
        and delta_weight_g >= 55.0
    ):
        return "both"
    if ammonia_voc_index is not None and ammonia_voc_index >= 200:
        return "poop"
    return "pee"


class TelemetryMetrics(BaseModel):
    """Sensor measurements attached to a telemetry event."""

    duration_sec: Optional[int] = Field(default=None, ge=0)
    delta_weight_g: Optional[float] = Field(default=None, ge=0)
    cat_weight_g: Optional[float] = Field(default=None, gt=0)
    water_ml: Optional[float] = Field(default=None, ge=0)
    ammonia_voc_index: Optional[int] = Field(default=None, ge=0, le=500)
    humidity_pct: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    waste_type: Optional[WasteType] = None

    @field_validator("duration_sec", "ammonia_voc_index", mode="before")
    @classmethod
    def _reject_bool_int_fields(cls, value: Any) -> Any:
        if isinstance(value, bool):
            raise ValueError("value must be an integer, not a boolean")
        return value


class DeviceHealth(BaseModel):
    """Optional hardware diagnostics reported alongside an event."""

    battery_pct: Optional[int] = Field(default=None, ge=0, le=100)
    rssi_dbm: Optional[int] = None
    firmware_version: Optional[str] = Field(default=None, min_length=1, max_length=64)


class TelemetryEventIn(BaseModel):
    """Contract payload for POST /api/v1/telemetry/events."""

    schema_version: Literal["1.0"]
    device_id: str = Field(min_length=1, max_length=64)
    household_id: str = Field(min_length=1, max_length=64)
    cat_id: Optional[str] = Field(default=None, min_length=1, max_length=64)
    event_id: str = Field(min_length=1, max_length=128)
    timestamp: datetime
    event_type: Literal["litter_visit", "water_intake", "heartbeat"]
    metrics: TelemetryMetrics = Field(default_factory=TelemetryMetrics)
    device_health: Optional[DeviceHealth] = None
    waste_type: Optional[WasteType] = None
    identification_method: Optional[IdentificationMethod] = None
    identification_confidence: Optional[float] = Field(default=None, ge=0.0, le=1.0)

    @field_validator("timestamp")
    @classmethod
    def _require_timezone(cls, value: datetime) -> datetime:
        if value.tzinfo is None or value.utcoffset() is None:
            raise ValueError("timestamp must include a timezone offset")
        return value


class TelemetryAcceptedResponse(BaseModel):
    """Response returned when a new telemetry event is ingested."""

    status: Literal["accepted"] = "accepted"
    event_id: str
    anomaly_check: Literal["normal", "warning", "critical"] = "normal"


class TelemetryDuplicateResponse(BaseModel):
    """Response returned when an event_id was already ingested."""

    status: Literal["duplicate_ignored"] = "duplicate_ignored"
    event_id: str


class TelemetryEventOut(BaseModel):
    """Serialized telemetry event returned by read endpoints."""

    id: int
    event_id: str
    device_id: str
    household_id: str
    cat_id: Optional[str]
    timestamp: datetime
    event_type: str
    duration_sec: Optional[int]
    delta_weight_g: Optional[float]
    cat_weight_g: Optional[float]
    water_ml: Optional[float]
    ammonia_voc_index: Optional[int] = None
    humidity_pct: Optional[float] = None
    waste_type: Optional[str] = None
    identification_method: Optional[str] = None
    identification_confidence: Optional[float] = None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class UnassignedEventsResponse(BaseModel):
    """List of recent unassigned litter visit events awaiting household confirmation."""

    count: int
    events: list[TelemetryEventOut]


class AssignCatIn(BaseModel):
    """Payload to assign an unassigned litter visit event to a specific cat."""

    cat_id: str = Field(min_length=1, max_length=64)


class CatEventsResponse(BaseModel):
    """List of telemetry events for a specific cat within a lookback window."""

    cat_id: str
    days: int
    count: int
    events: list[TelemetryEventOut]


class DeviceHealthOut(BaseModel):
    """Paired device status and health metrics."""

    id: str
    device_type: str
    last_seen_at: Optional[datetime]
    battery_pct: Optional[int]
    rssi_dbm: Optional[int]
    firmware_version: Optional[str]

    model_config = ConfigDict(from_attributes=True)


class DevicePairIn(BaseModel):
    """Payload to pair or link a hardware sensor device."""

    device_id: str = Field(min_length=1, max_length=64)
    device_type: Literal["litter_box", "water_bowl"] = "litter_box"
    cat_id: Optional[str] = Field(default=None, min_length=1, max_length=64)
    household_id: str = Field(default="hh-8842", min_length=1, max_length=64)


class DeviceOut(DeviceHealthOut):
    """Paired device including household and linked cat metadata."""

    household_id: str
    cat_id: Optional[str] = None


class CatCreate(BaseModel):
    """Payload to create a new cat profile."""

    id: Optional[str] = Field(default=None, min_length=1, max_length=64)
    household_id: str = Field(default="hh-8842", min_length=1, max_length=64)
    name: str = Field(min_length=1, max_length=128)
    age_years: Optional[float] = Field(default=None, ge=0)
    breed: Optional[str] = Field(default=None, max_length=128)
    baseline_weight_g: Optional[float] = Field(default=None, gt=0)
    medical_notes: Optional[str] = None


class CatUpdate(BaseModel):
    """Payload to partially update a cat profile."""

    name: Optional[str] = Field(default=None, min_length=1, max_length=128)
    age_years: Optional[float] = Field(default=None, ge=0)
    breed: Optional[str] = Field(default=None, max_length=128)
    baseline_weight_g: Optional[float] = Field(default=None, gt=0)
    medical_notes: Optional[str] = None


class CatOut(BaseModel):
    """Serialized cat profile."""

    id: str
    household_id: str
    name: str
    age_years: Optional[float]
    breed: Optional[str]
    baseline_weight_g: Optional[float]
    medical_notes: Optional[str]
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class CatListItemOut(CatOut):
    """Cat summary row for household listing."""

    current_status: Literal["NORMAL", "WARNING", "CRITICAL"]
    unacknowledged_alert_count: int
    device: Optional[DeviceHealthOut] = None


class AlertOut(BaseModel):
    """Serialized anomaly alert."""

    id: str
    cat_id: str
    household_id: str
    related_event_id: Optional[str]
    severity: Literal["WARNING", "CRITICAL"]
    alert_type: str
    title: str
    message: str
    recommended_action: str
    metrics_snapshot: dict[str, Any]
    triggered_at: datetime
    acknowledged_at: Optional[datetime]

    model_config = ConfigDict(from_attributes=True)


class CatAlertsResponse(BaseModel):
    """Alert history response for a cat."""

    cat_id: str
    count: int
    alerts: list[AlertOut]


class Baseline7dOut(BaseModel):
    """7-day rolling baseline metrics for dashboard display."""

    mean_daily_visits: float
    mean_daily_pee: float = 0.0
    mean_daily_poop: float = 0.0
    avg_duration_sec: Optional[float]
    mean_daily_output_g: float
    mean_daily_water_ml: float
    days_sampled: int


class DailyBucketOut(BaseModel):
    """Single day of aggregated litter and water metrics."""

    date: str
    visit_count: int
    pee_count: int = 0
    poop_count: int = 0
    avg_duration_sec: Optional[float]
    total_output_g: float
    total_water_ml: float
    avg_cat_weight_g: Optional[float]


class Recent3dOut(BaseModel):
    """3-day rolling average metrics for dashboard KPI tiles."""

    mean_daily_visits: float = 0.0
    mean_daily_pee: float = 0.0
    mean_daily_poop: float = 0.0
    avg_duration_sec: Optional[float] = None
    mean_daily_output_g: float = 0.0
    mean_daily_water_ml: float = 0.0


class BoxFreshnessOut(BaseModel):
    """Litter box air quality & scoop tracker derived from VOC/humidity and visit counts."""

    freshness_score: int = Field(ge=0, le=100)
    visits_since_scoop: int = Field(ge=0)
    voc_index: int = Field(ge=0, le=500)
    humidity_pct: float = Field(ge=0.0, le=100.0)
    last_scooped_at: Optional[datetime] = None


class ScoopResponse(BaseModel):
    """Response returned when recording a litter box scoop reset."""

    cat_id: str
    last_scooped_at: datetime
    box_freshness: BoxFreshnessOut


class CatSummaryResponse(BaseModel):
    """Aggregated health summary for a single cat."""

    cat: CatOut
    device: Optional[DeviceHealthOut]
    current_status: Literal["NORMAL", "WARNING", "CRITICAL"]
    wellness_score: int = Field(ge=0, le=100)
    box_freshness: BoxFreshnessOut
    hourly_activity: list[int]
    baseline_7d: Baseline7dOut
    recent_3d: Optional[Recent3dOut] = None
    daily_series: list[DailyBucketOut]
    active_alerts: list[AlertOut]


class DemoLoadResponse(BaseModel):
    """Result summary returned by POST /api/v1/demo/load-scenario."""

    scenario: Literal["healthy", "flutd", "ckd"]
    cat_id: str
    events_loaded: int
    alerts_triggered: int
    current_status: Literal["NORMAL", "WARNING", "CRITICAL"]


class DemoSimulateEventResponse(BaseModel):
    """Result returned by POST /api/v1/demo/simulate-event."""

    status: Literal["accepted"] = "accepted"
    anomaly_check: Literal["normal", "warning", "critical"]
    event: TelemetryEventOut
