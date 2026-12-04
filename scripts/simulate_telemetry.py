import argparse
import random
import sys
from datetime import datetime, timedelta, timezone
from typing import Any, Literal

import httpx

from app.config import settings

Scenario = Literal["healthy", "flutd", "ckd"]
TAIPEI_TZ = timezone(timedelta(hours=8))


def _day_bounds(anchor_now: datetime, day_index: int, total_days: int = 30) -> tuple[datetime, datetime]:
    """Return [start, end] for day_index (0..total_days-1) strictly within [anchor_now-30d, anchor_now]."""
    if day_index == 0:
        start = anchor_now - timedelta(days=total_days - 1, hours=23)
    else:
        start = anchor_now - timedelta(days=total_days - day_index)

    if day_index == total_days - 1:
        end = anchor_now - timedelta(minutes=10)
    else:
        end = anchor_now - timedelta(days=total_days - day_index - 1, minutes=5)
    return start, end


def _sample_timestamps(
    rng: random.Random, start: datetime, end: datetime, count: int
) -> list[datetime]:
    total_seconds = max(60, int((end - start).total_seconds()))
    offsets = sorted(rng.randint(0, total_seconds) for _ in range(count))
    return [start + timedelta(seconds=offset) for offset in offsets]


def _sample_spaced_timestamps(
    rng: random.Random, start: datetime, end: datetime, count: int
) -> list[datetime]:
    """Sample count timestamps evenly across sub-windows so healthy gaps stay < 17 hours."""
    total_seconds = max(60, int((end - start).total_seconds()))
    slot = total_seconds / count
    timestamps: list[datetime] = []
    for idx in range(count):
        low = int(idx * slot + slot * 0.30)
        high = max(low, int((idx + 1) * slot - slot * 0.30))
        timestamps.append(start + timedelta(seconds=rng.randint(low, high)))
    return timestamps


def _split_daily_total(
    rng: random.Random, total: float, count: int, min_val: float, max_val: float
) -> list[float]:
    """Generate count positive numbers summing near total, clamped within [min_val, max_val]."""
    weights = [rng.uniform(0.85, 1.15) for _ in range(count)]
    weight_sum = sum(weights)
    return [
        round(max(min_val, min(max_val, total * w / weight_sum)), 1)
        for w in weights
    ]


def _make_payload(
    *,
    scenario: Scenario,
    seq: int,
    device_id: str,
    household_id: str,
    cat_id: str,
    timestamp: datetime,
    event_type: Literal["litter_visit", "water_intake", "heartbeat"],
    duration_sec: int | None = None,
    delta_weight_g: float | None = None,
    cat_weight_g: float | None = None,
    water_ml: float | None = None,
    ammonia_voc_index: int | None = None,
    humidity_pct: float | None = None,
    device_health: dict[str, Any] | None = None,
    waste_type: str | None = None,
    identification_method: str | None = None,
    identification_confidence: float | None = None,
) -> dict[str, Any]:
    ts_local = timestamp.astimezone(TAIPEI_TZ)
    event_id = f"evt-{scenario}-{ts_local.strftime('%Y%m%d-%H%M%S')}-{seq:04d}"
    payload: dict[str, Any] = {
        "schema_version": "1.0",
        "device_id": device_id,
        "household_id": household_id,
        "cat_id": cat_id,
        "event_id": event_id,
        "timestamp": ts_local.isoformat(timespec="seconds"),
        "event_type": event_type,
        "metrics": {
            "duration_sec": duration_sec,
            "delta_weight_g": delta_weight_g,
            "cat_weight_g": cat_weight_g,
            "water_ml": water_ml,
            "ammonia_voc_index": ammonia_voc_index,
            "humidity_pct": humidity_pct,
        },
    }
    if waste_type is not None:
        payload["waste_type"] = waste_type
    if identification_method is not None:
        payload["identification_method"] = identification_method
    if identification_confidence is not None:
        payload["identification_confidence"] = identification_confidence
    if device_health is not None:
        payload["device_health"] = device_health
    return payload


def _device_health_for_day(rng: random.Random, day_index: int) -> dict[str, Any]:
    battery_pct = max(20, min(100, int(round(98 - day_index * 0.45))))
    return {
        "battery_pct": battery_pct,
        "rssi_dbm": rng.randint(-68, -56),
        "firmware_version": "0.1.0",
    }


def generate_events(
    scenario: Scenario,
    *,
    device_id: str = "litter-box-001a",
    household_id: str = "hh-8842",
    cat_id: str = "cat-mochi-01",
    now: datetime | None = None,
    seed: int = 42,
    include_water: bool = True,
) -> list[dict[str, Any]]:
    """Generate 30 days of synthetic telemetry payloads for healthy, flutd, or ckd scenarios."""
    rng = random.Random(seed)
    env_rng = random.Random(seed + 1001)
    anchor_now = (now or datetime.now(TAIPEI_TZ)).astimezone(TAIPEI_TZ)
    events: list[dict[str, Any]] = []
    seq = 1

    def add_event(**kwargs: Any) -> None:
        nonlocal seq
        events.append(
            _make_payload(
                scenario=scenario,
                seq=seq,
                device_id=device_id,
                household_id=household_id,
                cat_id=cat_id,
                **kwargs,
            )
        )
        seq += 1

    if scenario == "healthy":
        for day in range(30):
            start, end = _day_bounds(anchor_now, day)
            health = _device_health_for_day(rng, day)

            visit_count = rng.randint(2, 4)
            daily_urine_target = rng.uniform(112.0, 128.0)
            urine_outputs = _split_daily_total(rng, daily_urine_target, visit_count, 25.0, 60.0)
            for idx, (ts, output_g) in enumerate(
                zip(_sample_spaced_timestamps(rng, start, end, visit_count), urine_outputs)
            ):
                if idx == visit_count - 1 and day % 3 == 0:
                    w_type = "both"
                elif idx == visit_count - 1:
                    w_type = "poop"
                else:
                    w_type = "pee"
                id_method = "vision" if idx == 0 and day % 4 == 0 else "weight"
                id_conf = round(rng.uniform(0.88, 0.99), 2)
                add_event(
                    timestamp=ts,
                    event_type="litter_visit",
                    duration_sec=rng.randint(30, 90),
                    delta_weight_g=output_g,
                    cat_weight_g=round(4350.0 + rng.uniform(-35.0, 35.0), 1),
                    water_ml=None,
                    ammonia_voc_index=max(60, min(500, 90 + idx * 24 + env_rng.randint(-6, 10))),
                    humidity_pct=round(env_rng.uniform(48.0, 58.0), 1),
                    device_health=health,
                    waste_type=w_type,
                    identification_method=id_method,
                    identification_confidence=id_conf,
                )

            if include_water:
                water_count = rng.randint(3, 4)
                daily_water_target = rng.uniform(172.0, 192.0)
                water_amounts = _split_daily_total(rng, daily_water_target, water_count, 35.0, 70.0)
                for ts, water_ml in zip(
                    _sample_spaced_timestamps(rng, start, end, water_count), water_amounts
                ):
                    add_event(
                        timestamp=ts,
                        event_type="water_intake",
                        duration_sec=rng.randint(15, 45),
                        delta_weight_g=None,
                        cat_weight_g=None,
                        water_ml=water_ml,
                    )

            hb_ts = start + (end - start) / 2
            add_event(
                timestamp=hb_ts,
                event_type="heartbeat",
                ammonia_voc_index=env_rng.randint(85, 115),
                humidity_pct=round(env_rng.uniform(48.0, 56.0), 1),
                device_health=health,
            )

    elif scenario == "flutd":
        gap_start = anchor_now - timedelta(hours=20)

        # Days 0..24: 25 days of healthy baseline
        for day in range(25):
            start, end = _day_bounds(anchor_now, day)
            health = _device_health_for_day(rng, day)

            visit_count = rng.randint(2, 4)
            urine_outputs = _split_daily_total(rng, rng.uniform(112.0, 128.0), visit_count, 25.0, 60.0)
            for idx, (ts, output_g) in enumerate(
                zip(_sample_spaced_timestamps(rng, start, end, visit_count), urine_outputs)
            ):
                w_type = "poop" if idx == visit_count - 1 else "pee"
                id_method = "vision" if idx == 0 and day % 5 == 0 else "weight"
                add_event(
                    timestamp=ts,
                    event_type="litter_visit",
                    duration_sec=rng.randint(30, 90),
                    delta_weight_g=output_g,
                    cat_weight_g=round(4350.0 + rng.uniform(-35.0, 35.0), 1),
                    ammonia_voc_index=max(60, min(500, 90 + idx * 24 + env_rng.randint(-6, 10))),
                    humidity_pct=round(env_rng.uniform(48.0, 58.0), 1),
                    device_health=health,
                    waste_type=w_type,
                    identification_method=id_method,
                    identification_confidence=round(rng.uniform(0.86, 0.98), 2),
                )

            if include_water:
                water_count = rng.randint(3, 4)
                water_amounts = _split_daily_total(rng, rng.uniform(172.0, 192.0), water_count, 35.0, 70.0)
                for ts, water_ml in zip(
                    _sample_spaced_timestamps(rng, start, end, water_count), water_amounts
                ):
                    add_event(
                        timestamp=ts,
                        event_type="water_intake",
                        duration_sec=rng.randint(15, 45),
                        water_ml=water_ml,
                    )

            add_event(
                timestamp=start + (end - start) / 2,
                event_type="heartbeat",
                ammonia_voc_index=env_rng.randint(85, 115),
                humidity_pct=round(env_rng.uniform(48.0, 56.0), 1),
                device_health=health,
            )

        # Days 25..28 up until 20 hours before now: acute FLUTD straining spike
        for day in range(25, 29):
            start, end = _day_bounds(anchor_now, day)
            if start >= gap_start:
                continue
            effective_end = min(end, gap_start - timedelta(minutes=5))
            if effective_end <= start:
                continue
            health = _device_health_for_day(rng, day)

            spike_count = rng.randint(8, 12)
            for idx, ts in enumerate(_sample_timestamps(rng, start, effective_end, spike_count)):
                delta_g = round(rng.uniform(0.0, 5.0), 1)
                w_type = "none" if delta_g < 4.5 else "pee"
                add_event(
                    timestamp=ts,
                    event_type="litter_visit",
                    duration_sec=rng.randint(5, 15),
                    delta_weight_g=delta_g,
                    cat_weight_g=round(4340.0 + rng.uniform(-30.0, 30.0), 1),
                    ammonia_voc_index=min(500, 160 + min(idx * 14, 140) + env_rng.randint(-8, 12)),
                    humidity_pct=round(env_rng.uniform(56.0, 68.0), 1),
                    device_health=health,
                    waste_type=w_type,
                    identification_method="weight",
                    identification_confidence=round(rng.uniform(0.84, 0.96), 2),
                )

            add_event(
                timestamp=start + (effective_end - start) / 2,
                event_type="heartbeat",
                ammonia_voc_index=env_rng.randint(210, 260),
                humidity_pct=round(env_rng.uniform(56.0, 64.0), 1),
                device_health=health,
            )

        # Final 20-hour zero-visit gap: sensor stays online via heartbeat, zero litter visits
        add_event(
            timestamp=anchor_now - timedelta(minutes=5),
            event_type="heartbeat",
            ammonia_voc_index=245,
            humidity_pct=61.5,
            device_health=_device_health_for_day(rng, 29),
        )

    elif scenario == "ckd":
        for day in range(30):
            start, end = _day_bounds(anchor_now, day)
            health = _device_health_for_day(rng, day)

            if day < 14:
                multiplier = 1.0
                weight_base = 4350.0
                progress = 0.0
            else:
                progress = (day - 13) / 16.0
                # Accelerating climb reaching ~40% increase (35-45% band) by days 27-29
                multiplier = 1.0 + 0.44 * (progress ** 2.2)
                weight_base = 4350.0 - 120.0 * progress

            # 3 litter visits/day, baseline ~40g each (~120g/day), scaling with multiplier
            for idx, ts in enumerate(_sample_spaced_timestamps(rng, start, end, 3)):
                base_urine = rng.uniform(37.0, 43.0)
                if day < 14:
                    voc_val = max(60, min(500, 90 + idx * 24 + env_rng.randint(-6, 10)))
                    hum_val = round(env_rng.uniform(48.0, 58.0), 1)
                else:
                    voc_val = max(60, min(500, int(120 + 95 * progress + idx * 18 + env_rng.randint(-8, 8))))
                    hum_val = round(54.0 + 16.0 * progress + env_rng.uniform(-2.0, 2.0), 1)
                w_type = "poop" if idx == 2 and day % 2 == 0 else "pee"
                id_method = "vision" if idx == 1 and day % 4 == 0 else "weight"
                add_event(
                    timestamp=ts,
                    event_type="litter_visit",
                    duration_sec=rng.randint(35, 75),
                    delta_weight_g=round(base_urine * multiplier, 1),
                    cat_weight_g=round(weight_base + rng.uniform(-25.0, 25.0), 1),
                    ammonia_voc_index=voc_val,
                    humidity_pct=hum_val,
                    device_health=health,
                    waste_type=w_type,
                    identification_method=id_method,
                    identification_confidence=round(rng.uniform(0.87, 0.98), 2),
                )

            # 4 water intake events/day, baseline ~45mL each (~180mL/day), scaling with multiplier
            for ts in _sample_spaced_timestamps(rng, start, end, 4):
                base_water = rng.uniform(42.0, 48.0)
                add_event(
                    timestamp=ts,
                    event_type="water_intake",
                    duration_sec=rng.randint(15, 45),
                    water_ml=round(base_water * multiplier, 1),
                )

            add_event(
                timestamp=start + (end - start) / 2,
                event_type="heartbeat",
                ammonia_voc_index=int(95 + 75 * progress) if day >= 14 else env_rng.randint(85, 115),
                humidity_pct=round(52.0 + 12.0 * progress, 1) if day >= 14 else round(env_rng.uniform(48.0, 56.0), 1),
                device_health=health,
            )

    else:
        raise ValueError(f"Unsupported scenario: {scenario}")

    events.sort(key=lambda item: item["timestamp"])
    return events


def post_events(
    events: list[dict[str, Any]],
    *,
    base_url: str,
    api_key: str,
    client: httpx.Client | None = None,
) -> dict[str, int]:
    """Post generated events to POST /api/v1/telemetry/events and return status counts."""
    counts = {"total": len(events), "accepted": 0, "duplicate_ignored": 0, "errors": 0}
    headers = {"Authorization": f"Bearer {api_key}"}
    url = f"{base_url.rstrip('/')}/api/v1/telemetry/events"

    owns_client = client is None
    http = client or httpx.Client(timeout=15.0)
    try:
        for payload in events:
            response = http.post(url, json=payload, headers=headers)
            if response.status_code == 201:
                counts["accepted"] += 1
            elif response.status_code == 200:
                counts["duplicate_ignored"] += 1
            else:
                counts["errors"] += 1
                print(
                    f"Error posting {payload['event_id']}: {response.status_code} {response.text}",
                    file=sys.stderr,
                )
    finally:
        if owns_client:
            http.close()

    return counts


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Simulate 30 days of cat litter & water telemetry events."
    )
    parser.add_argument(
        "--scenario",
        required=True,
        choices=["healthy", "flutd", "ckd"],
        help="Clinical telemetry scenario to generate.",
    )
    parser.add_argument(
        "--base-url",
        default="http://127.0.0.1:8000",
        help="FastAPI server base URL (default: http://127.0.0.1:8000).",
    )
    parser.add_argument(
        "--api-key",
        default=settings.dev_device_api_key,
        help="Device Bearer API key (defaults to DEV_DEVICE_API_KEY).",
    )
    parser.add_argument("--device-id", default="litter-box-001a")
    parser.add_argument("--household-id", default="hh-8842")
    parser.add_argument("--cat-id", default="cat-mochi-01")
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument(
        "--no-water",
        action="store_true",
        help="Omit water_intake events (ignored for ckd scenario).",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Generate events and print summary without sending HTTP requests.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    events = generate_events(
        args.scenario,
        device_id=args.device_id,
        household_id=args.household_id,
        cat_id=args.cat_id,
        seed=args.seed,
        include_water=not args.no_water,
    )

    if args.dry_run:
        by_type: dict[str, int] = {}
        for ev in events:
            by_type[ev["event_type"]] = by_type.get(ev["event_type"], 0) + 1
        print(f"Dry run ({args.scenario}): generated {len(events)} events -> {by_type}")
        return 0

    counts = post_events(events, base_url=args.base_url, api_key=args.api_key)
    print(
        f"Scenario '{args.scenario}' complete: "
        f"total={counts['total']} accepted={counts['accepted']} "
        f"duplicate_ignored={counts['duplicate_ignored']} errors={counts['errors']}"
    )
    return 1 if counts["errors"] > 0 else 0


if __name__ == "__main__":
    raise SystemExit(main())
