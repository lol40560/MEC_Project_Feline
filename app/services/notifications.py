import logging
import threading
from typing import Any, Optional

import httpx
from fastapi import BackgroundTasks

from app.config import settings
from app.models import Alert

logger = logging.getLogger("feline_health.alerts")


def _post_webhook(url: str, payload: dict[str, Any]) -> None:
    """Send alert payload to configured webhook URL without raising on failure."""
    try:
        with httpx.Client(timeout=5.0) as client:
            response = client.post(url, json=payload)
            if response.status_code >= 400:
                logger.warning(
                    "Alert webhook returned HTTP %s for alert_id=%s",
                    response.status_code,
                    payload.get("id"),
                )
    except Exception as exc:
        logger.warning(
            "Alert webhook delivery failed for alert_id=%s: %s",
            payload.get("id"),
            exc,
        )


def serialize_alert_payload(alert: Alert) -> dict[str, Any]:
    """Build JSON-serializable alert notification payload."""
    return {
        "id": alert.id,
        "cat_id": alert.cat_id,
        "household_id": alert.household_id,
        "related_event_id": alert.related_event_id,
        "severity": alert.severity,
        "alert_type": alert.alert_type,
        "title": alert.title,
        "message": alert.message,
        "recommended_action": alert.recommended_action,
        "metrics_snapshot": alert.metrics_snapshot,
        "triggered_at": alert.triggered_at.isoformat(),
    }


def dispatch_alert(
    alert: Alert,
    background_tasks: Optional[BackgroundTasks] = None,
    *,
    send_webhook: bool = True,
) -> None:
    """Log structured alert summary and optionally schedule non-blocking webhook POST."""
    logger.warning(
        "[ALERT:%s] cat_id=%s type=%s title=%r message=%r",
        alert.severity,
        alert.cat_id,
        alert.alert_type,
        alert.title,
        alert.message,
    )

    webhook_url = settings.alert_webhook_url
    if not send_webhook or not webhook_url:
        return

    payload = serialize_alert_payload(alert)
    if background_tasks is not None:
        background_tasks.add_task(_post_webhook, webhook_url, payload)
    else:
        thread = threading.Thread(
            target=_post_webhook,
            args=(webhook_url, payload),
            daemon=True,
        )
        thread.start()
