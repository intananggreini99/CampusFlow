"""FastAPI Webhook Receiver Service for CampusFlow Incident Alerting."""

import html
import logging

from fastapi import FastAPI, status
from fastapi.responses import HTMLResponse

from .models import AlertListResponse, AlertPayload, AlertResponse, HealthResponse
from .store import store

# Setup structured logging
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] [webhook-receiver] %(message)s"
)
logger = logging.getLogger("webhook-receiver")

app = FastAPI(
    title="CampusFlow Webhook Receiver",
    description="Incident alerting notification receiver for CampusFlow Data Platform",
    version="1.1.0"
)

_DASHBOARD_TEMPLATE = """<!DOCTYPE html>
<html lang="id"><head><meta charset="utf-8"><meta http-equiv="refresh" content="15">
<title>CampusFlow Webhook Receiver</title>
<style>
body{{font-family:Segoe UI,Arial,sans-serif;margin:2rem;color:#1f2933;background:#f7f9fb}}
h1{{font-size:1.4rem;margin:0 0 .25rem}} .muted{{color:#52606d}}
table{{border-collapse:collapse;margin-top:1rem;background:#fff;width:100%}}
td,th{{border:1px solid #d9e2ec;padding:.45rem .6rem;text-align:left;vertical-align:top;font-size:.9rem}}
th{{background:#eef2f7}} .sev{{font-weight:700}} .CRITICAL,.ERROR{{color:#b42318}} .WARNING{{color:#b54708}}
.INFO{{color:#175cd3}} code{{font-family:Consolas,monospace}}
</style></head><body>
<h1>CampusFlow &mdash; Webhook Receiver</h1>
<div class="muted">Status: <b>healthy</b> &middot; total alert diterima: <b>{total}</b>
(menampilkan {shown} terbaru, auto-refresh 15 detik) &middot;
<a href="/docs">Swagger UI</a> &middot; <a href="/alerts">JSON /alerts</a> &middot; <a href="/health">/health</a></div>
<table>
<tr><th>Waktu (UTC)</th><th>Severity</th><th>DAG / Task</th><th>Pesan error</th><th>Log</th></tr>
{rows}
</table>
</body></html>"""


@app.get("/", response_class=HTMLResponse, include_in_schema=False)
def dashboard() -> HTMLResponse:
    """Human friendly page for the browser (newest alerts first)."""
    alerts = list(reversed(store.get_all()))[:100]
    rows = "".join(
        "<tr><td>{ts}</td><td class='sev {sev}'>{sev}</td><td><code>{dag}</code><br><code>{task}</code></td>"
        "<td>{msg}</td><td><a href='{url}' target='_blank' rel='noopener'>buka log</a></td></tr>".format(
            ts=html.escape(a.timestamp.isoformat()),
            sev=html.escape(a.severity),
            dag=html.escape(a.dag_id),
            task=html.escape(a.task_id),
            msg=html.escape(a.error_message[:500]),
            url=html.escape(str(a.log_url), quote=True),
        )
        for a in alerts
    ) or "<tr><td colspan='5' class='muted'>Belum ada alert. Alert muncul di sini saat task Airflow gagal.</td></tr>"
    return HTMLResponse(_DASHBOARD_TEMPLATE.format(total=store.received_total, shown=len(alerts), rows=rows))


@app.get("/health", response_model=HealthResponse, status_code=status.HTTP_200_OK, tags=["Monitoring"])
def get_health() -> HealthResponse:
    """Health check endpoint for Docker and monitoring infrastructure."""
    return HealthResponse(status="healthy", service="webhook-receiver")


@app.post("/alert", response_model=AlertResponse, status_code=status.HTTP_201_CREATED, tags=["Alerting"])
def receive_alert(payload: AlertPayload) -> AlertResponse:
    """
    Receive and validate an incident alert JSON payload.
    Logs the alert and records it to in-memory history.
    """
    logger.warning(
        "Incident alert received: alert_id=%s severity=%s dag_id=%s task_id=%s error=%s",
        payload.alert_id,
        payload.severity,
        payload.dag_id,
        payload.task_id,
        payload.error_message
    )
    store.add(payload)
    return AlertResponse(
        status="received",
        alert_id=payload.alert_id,
        message="Alert recorded successfully"
    )


@app.get("/alerts", response_model=AlertListResponse, status_code=status.HTTP_200_OK, tags=["Alerting"])
def get_alerts() -> AlertListResponse:
    """
    Retrieve all recorded alerts and total count.
    """
    all_alerts = store.get_all()
    return AlertListResponse(
        total=len(all_alerts),
        alerts=all_alerts
    )
