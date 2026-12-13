"""In-memory alert history store with thread safety."""

import os
import threading
from collections import deque
from typing import Deque, List

from .models import AlertPayload

# Keep memory bounded (the container has a 256 MB limit and alerts are never purged).
MAX_STORED_ALERTS = int(os.getenv("WEBHOOK_MAX_STORED_ALERTS", "1000"))


class AlertStore:
    """Thread-safe in-memory store for alert history (oldest alerts are dropped first)."""

    def __init__(self, max_alerts: int = MAX_STORED_ALERTS) -> None:
        self._alerts: Deque[AlertPayload] = deque(maxlen=max(1, max_alerts))
        self._received_total = 0
        self._lock = threading.Lock()

    def add(self, alert: AlertPayload) -> None:
        """Add a validated alert to the store."""
        with self._lock:
            self._alerts.append(alert)
            self._received_total += 1

    def get_all(self) -> List[AlertPayload]:
        """Retrieve a copy of all alerts in the store."""
        with self._lock:
            return list(self._alerts)

    def clear(self) -> None:
        """Clear all alerts (primarily used in testing)."""
        with self._lock:
            self._alerts.clear()
            self._received_total = 0

    @property
    def total(self) -> int:
        """Get the total count of alerts currently kept in the store."""
        with self._lock:
            return len(self._alerts)

    @property
    def received_total(self) -> int:
        """Number of alerts received since start (including ones already rotated out)."""
        with self._lock:
            return self._received_total


# Singleton store instance for application lifecycle
store = AlertStore()
