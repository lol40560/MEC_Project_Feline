from sqlalchemy.orm import Session

from app.auth import hash_api_key
from app.config import settings
from app.database import SessionLocal, init_db
from app.models import Cat, Device, Household

DEFAULT_HOUSEHOLD_ID = "hh-8842"
DEFAULT_CAT_ID = "cat-mochi-01"
DEFAULT_DEVICE_ID = "litter-box-001a"


def seed_database(db: Session, dev_api_key: str | None = None) -> dict[str, str]:
    """Idempotently seed the sample household, cat, and paired device."""
    api_key = dev_api_key or settings.dev_device_api_key
    api_key_hash = hash_api_key(api_key)

    household = db.get(Household, DEFAULT_HOUSEHOLD_ID)
    if household is None:
        household = Household(id=DEFAULT_HOUSEHOLD_ID, name="Mochi's Household")
        db.add(household)
        db.flush()

    cat = db.get(Cat, DEFAULT_CAT_ID)
    if cat is None:
        cat = Cat(
            id=DEFAULT_CAT_ID,
            household_id=DEFAULT_HOUSEHOLD_ID,
            name="Mochi",
            age_years=4.0,
            breed="Domestic Shorthair",
            baseline_weight_g=4350.0,
            medical_notes="Healthy adult neutered male; baseline monitoring active.",
        )
        db.add(cat)
        db.flush()

    device = db.get(Device, DEFAULT_DEVICE_ID)
    if device is None:
        device = Device(
            id=DEFAULT_DEVICE_ID,
            household_id=DEFAULT_HOUSEHOLD_ID,
            cat_id=DEFAULT_CAT_ID,
            device_type="litter_box",
            api_key_hash=api_key_hash,
            firmware_version="0.1.0",
        )
        db.add(device)
    else:
        device.api_key_hash = api_key_hash

    db.commit()

    return {
        "household_id": DEFAULT_HOUSEHOLD_ID,
        "cat_id": DEFAULT_CAT_ID,
        "device_id": DEFAULT_DEVICE_ID,
        "api_key": api_key,
    }


def main() -> None:
    init_db()
    with SessionLocal() as db:
        result = seed_database(db)
    print("Seeded local development database:")
    print(f"  household_id : {result['household_id']}")
    print(f"  cat_id       : {result['cat_id']} (Mochi)")
    print(f"  device_id    : {result['device_id']}")
    print(f"  api_key      : {result['api_key']}")


if __name__ == "__main__":
    main()
