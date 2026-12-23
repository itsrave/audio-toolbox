"""Endpoint tests for the FastAPI app using synthetic uploads."""

from __future__ import annotations

from conftest import to_wav_bytes
from fastapi.testclient import TestClient

import main
from main import app

client = TestClient(app)


def test_health():
    resp = client.get("/health")
    assert resp.status_code == 200
    assert resp.json() == {"status": "ok"}


def test_metrics_endpoint_exposed():
    resp = client.get("/metrics")
    assert resp.status_code == 200
    assert "http_request" in resp.text  # instrumentator default metrics present


def test_analyze_returns_bpm_and_key(c_major_scale):
    wav = to_wav_bytes(c_major_scale)
    resp = client.post(
        "/analyze",
        files={"file": ("scale.wav", wav, "audio/wav")},
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["filename"] == "scale.wav"
    assert body["bpm"] > 0
    assert body["tonic"] == "C"
    assert body["key"] == "C major"


def test_analyze_rejects_non_audio():
    resp = client.post(
        "/analyze",
        files={"file": ("junk.txt", b"this is not audio", "text/plain")},
    )
    assert resp.status_code == 400


def test_analyze_rejects_oversized_upload(c_major_scale, monkeypatch):
    monkeypatch.setattr(main, "MAX_UPLOAD_BYTES", 1024)
    resp = client.post(
        "/analyze",
        files={"file": ("scale.wav", to_wav_bytes(c_major_scale), "audio/wav")},
    )
    assert resp.status_code == 413


def test_analyze_records_analysis_duration_metric(c_major_scale):
    client.post(
        "/analyze",
        files={"file": ("scale.wav", to_wav_bytes(c_major_scale), "audio/wav")},
    )
    metrics = client.get("/metrics").text
    assert "audio_analysis_duration_seconds" in metrics
