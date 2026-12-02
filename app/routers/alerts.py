from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.database import get_db, utcnow
from app.models import Alert
from app.schemas import AlertOut

router = APIRouter(prefix="/api/v1/alerts", tags=["alerts"])


@router.post("/{alert_id}/acknowledge", response_model=AlertOut)
def acknowledge_alert(
    alert_id: str,
    db: Session = Depends(get_db),
) -> AlertOut:
    """Mark an alert as acknowledged."""
    alert = db.get(Alert, alert_id)
    if alert is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Alert '{alert_id}' not found",
        )

    if alert.acknowledged_at is None:
        alert.acknowledged_at = utcnow()
        db.commit()
        db.refresh(alert)

    return AlertOut.model_validate(alert)
