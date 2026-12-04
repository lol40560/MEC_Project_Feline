import uuid
from datetime import datetime
from typing import Any, Optional

from sqlalchemy import (
    JSON,
    CheckConstraint,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base, UTCDateTime, utcnow


class Household(Base):
    """Tenant household owning cats and monitoring devices."""

    __tablename__ = "households"

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False, default=utcnow)

    cats: Mapped[list["Cat"]] = relationship(
        back_populates="household", cascade="all, delete-orphan"
    )
    devices: Mapped[list["Device"]] = relationship(
        back_populates="household", cascade="all, delete-orphan"
    )
    telemetry_events: Mapped[list["TelemetryEvent"]] = relationship(
        back_populates="household", cascade="all, delete-orphan"
    )
    alerts: Mapped[list["Alert"]] = relationship(
        back_populates="household", cascade="all, delete-orphan"
    )


class Cat(Base):
    """Cat profile tracked within a household."""

    __tablename__ = "cats"

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    household_id: Mapped[str] = mapped_column(
        String(64),
        ForeignKey("households.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    name: Mapped[str] = mapped_column(String(128), nullable=False)
    age_years: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    breed: Mapped[Optional[str]] = mapped_column(String(128), nullable=True)
    baseline_weight_g: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    medical_notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    last_scooped_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False, default=utcnow)

    household: Mapped["Household"] = relationship(back_populates="cats")
    devices: Mapped[list["Device"]] = relationship(back_populates="cat")
    telemetry_events: Mapped[list["TelemetryEvent"]] = relationship(back_populates="cat")
    alerts: Mapped[list["Alert"]] = relationship(
        back_populates="cat", cascade="all, delete-orphan"
    )


class Device(Base):
    """Paired litter box or water bowl hardware sensor node."""

    __tablename__ = "devices"
    __table_args__ = (
        CheckConstraint(
            "device_type IN ('litter_box', 'water_bowl')",
            name="ck_devices_device_type",
        ),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    household_id: Mapped[str] = mapped_column(
        String(64),
        ForeignKey("households.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    cat_id: Mapped[Optional[str]] = mapped_column(
        String(64),
        ForeignKey("cats.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    device_type: Mapped[str] = mapped_column(String(32), nullable=False)
    api_key_hash: Mapped[str] = mapped_column(
        String(128), nullable=False, unique=True, index=True
    )
    last_seen_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)
    battery_pct: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    rssi_dbm: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    firmware_version: Mapped[Optional[str]] = mapped_column(String(64), nullable=True)

    household: Mapped["Household"] = relationship(back_populates="devices")
    cat: Mapped[Optional["Cat"]] = relationship(back_populates="devices")
    telemetry_events: Mapped[list["TelemetryEvent"]] = relationship(
        back_populates="device", cascade="all, delete-orphan"
    )


class TelemetryEvent(Base):
    """Ingested sensor telemetry event with idempotency key and raw JSON payload."""

    __tablename__ = "telemetry_events"
    __table_args__ = (
        CheckConstraint(
            "event_type IN ('litter_visit', 'water_intake', 'heartbeat')",
            name="ck_telemetry_events_event_type",
        ),
        Index("ix_telemetry_events_cat_timestamp", "cat_id", "timestamp"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    event_id: Mapped[str] = mapped_column(String(128), nullable=False, unique=True, index=True)
    device_id: Mapped[str] = mapped_column(
        String(64),
        ForeignKey("devices.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    household_id: Mapped[str] = mapped_column(
        String(64),
        ForeignKey("households.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    cat_id: Mapped[Optional[str]] = mapped_column(
        String(64),
        ForeignKey("cats.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    timestamp: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False, index=True)
    event_type: Mapped[str] = mapped_column(String(32), nullable=False)
    duration_sec: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    delta_weight_g: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    cat_weight_g: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    water_ml: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    ammonia_voc_index: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    humidity_pct: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    waste_type: Mapped[Optional[str]] = mapped_column(String(16), nullable=True)
    identification_method: Mapped[Optional[str]] = mapped_column(String(24), nullable=True)
    identification_confidence: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    raw_payload: Mapped[dict[str, Any]] = mapped_column(JSON, nullable=False)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False, default=utcnow)

    device: Mapped["Device"] = relationship(back_populates="telemetry_events")
    household: Mapped["Household"] = relationship(back_populates="telemetry_events")
    cat: Mapped[Optional["Cat"]] = relationship(back_populates="telemetry_events")


class Alert(Base):
    """Persisted health anomaly alert with acknowledgment state and snapshot metrics."""

    __tablename__ = "alerts"
    __table_args__ = (
        CheckConstraint(
            "severity IN ('WARNING', 'CRITICAL')",
            name="ck_alerts_severity",
        ),
        CheckConstraint(
            "alert_type IN ('FLUTD_FREQUENCY_SPIKE', 'FLUTD_OBSTRUCTION_GAP', "
            "'CKD_HYDRATION_TREND', 'CKD_OUTPUT_TREND')",
            name="ck_alerts_alert_type",
        ),
        Index("ix_alerts_cat_type_triggered", "cat_id", "alert_type", "triggered_at"),
    )

    id: Mapped[str] = mapped_column(
        String(64), primary_key=True, default=lambda: str(uuid.uuid4())
    )
    cat_id: Mapped[str] = mapped_column(
        String(64),
        ForeignKey("cats.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    household_id: Mapped[str] = mapped_column(
        String(64),
        ForeignKey("households.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    related_event_id: Mapped[Optional[str]] = mapped_column(String(128), nullable=True)
    severity: Mapped[str] = mapped_column(String(16), nullable=False)
    alert_type: Mapped[str] = mapped_column(String(64), nullable=False)
    title: Mapped[str] = mapped_column(String(255), nullable=False)
    message: Mapped[str] = mapped_column(Text, nullable=False)
    recommended_action: Mapped[str] = mapped_column(Text, nullable=False)
    metrics_snapshot: Mapped[dict[str, Any]] = mapped_column(JSON, nullable=False)
    triggered_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False, index=True)
    acknowledged_at: Mapped[Optional[datetime]] = mapped_column(UTCDateTime, nullable=True)

    cat: Mapped["Cat"] = relationship(back_populates="alerts")
    household: Mapped["Household"] = relationship(back_populates="alerts")
