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

from fastapi import FastAPI, File, HTTPException, UploadFile
from prometheus_client import Histogram
from prometheus_fastapi_instrumentator import Instrumentator

from analyzer import AudioDecodeError, analyze_bytes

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


@app.get("/health", tags=["ops"])
def health() -> dict:
    """Liveness probe."""
    return {"status": "ok"}


@app.post("/analyze", tags=["analysis"])
async def analyze(file: UploadFile = File(...)) -> dict:
    """Analyze an uploaded audio file and return its BPM and musical key."""
    data = await file.read()

    try:
        with ANALYSIS_DURATION.time():
            result = analyze_bytes(data)
    except AudioDecodeError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except Exception:  # unexpected DSP failure — don't leak internals
        logger.exception("analysis failed for %r", file.filename)
        raise HTTPException(status_code=500, detail="audio analysis failed")

    return {"filename": file.filename, **result.to_dict()}
