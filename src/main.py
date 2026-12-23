"""FastAPI service exposing audio analysis over HTTP.

Endpoints:
  POST /analyze  — upload an audio file, get BPM + detected key as JSON
  GET  /health   — liveness probe
  GET  /metrics  — Prometheus metrics (added by the instrumentator)

Request count and latency come from prometheus-fastapi-instrumentator; a
dedicated histogram tracks how long the analysis itself takes, separate from
request overhead.
"""

from __future__ import annotations

import logging
import os
import threading

from fastapi import FastAPI, File, HTTPException, UploadFile
from prometheus_client import Histogram
from prometheus_fastapi_instrumentator import Instrumentator

from analyzer import AudioDecodeError, analyze_bytes

MAX_UPLOAD_BYTES = 50 * 1024 * 1024

logging.basicConfig(level=os.getenv("LOG_LEVEL", "INFO").upper())
logger = logging.getLogger("audio_toolbox")

# Time spent in the analyzer (decode + DSP), independent of HTTP overhead.
ANALYSIS_DURATION = Histogram(
    "audio_analysis_duration_seconds",
    "Time spent decoding and analyzing an uploaded audio file.",
    buckets=(0.1, 0.25, 0.5, 1.0, 2.0, 5.0, 10.0, 30.0, 60.0),
)

app = FastAPI(
    title="Audio Toolbox",
    description="Detect BPM and musical key from an uploaded audio file.",
    version="0.1.0",
)

# Instruments every request (http_requests_total, http_request_duration_seconds,
# request/response sizes) and mounts GET /metrics.
Instrumentator().instrument(app).expose(app, endpoint="/metrics")


# One analysis per process at a time: each run peaks at several hundred MiB, so
# concurrent runs would exceed the pod memory limit. Scale out with replicas.
_analysis_slot = threading.Semaphore(1)


@app.get("/health", tags=["ops"])
async def health() -> dict:
    """Liveness probe. Async so it is served even while analyses hold threads."""
    return {"status": "ok"}


@app.post("/analyze", tags=["analysis"])
def analyze(file: UploadFile = File(...)) -> dict:
    """Analyze an uploaded audio file and return its BPM and musical key.

    Deliberately sync: FastAPI runs it in the threadpool, so the CPU-bound
    analysis does not block the event loop (and with it the /health probe).
    """
    with _analysis_slot:
        data = file.file.read(MAX_UPLOAD_BYTES + 1)
        if len(data) > MAX_UPLOAD_BYTES:
            raise HTTPException(
                status_code=413,
                detail=f"file exceeds the {MAX_UPLOAD_BYTES // 2**20} MiB upload limit",
            )

        try:
            with ANALYSIS_DURATION.time():
                result = analyze_bytes(data)
        except AudioDecodeError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except Exception:  # unexpected DSP failure — don't leak internals
            logger.exception("analysis failed for %r", file.filename)
            raise HTTPException(status_code=500, detail="audio analysis failed")

    return {"filename": file.filename, **result.to_dict()}
