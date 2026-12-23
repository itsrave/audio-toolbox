"""Unit tests for the analyzer DSP logic against known-ground-truth signals."""

from __future__ import annotations

import numpy as np
import pytest
from conftest import SR, to_wav_bytes

import analyzer
from analyzer import (
    AnalysisResult,
    AudioDecodeError,
    analyze,
    analyze_bytes,
    detect_key,
    estimate_tempo,
)


class TestTempo:
    def test_click_track_recovers_120bpm(self, click_track_120bpm):
        bpm = estimate_tempo(click_track_120bpm, SR)
        # Tempo estimators can lock onto a metrical multiple (60/120/240),
        # so accept the true tempo or a common octave of it.
        assert any(abs(bpm - t) <= 3 for t in (60, 120, 240)), bpm

    def test_returns_rounded_float(self, click_track_120bpm):
        bpm = estimate_tempo(click_track_120bpm, SR)
        assert isinstance(bpm, float)
        assert bpm > 0


class TestKey:
    def test_c_major_scale(self, c_major_scale):
        tonic, mode, confidence = detect_key(c_major_scale, SR)
        assert tonic == "C"
        assert mode == "major"
        assert 0.0 <= confidence <= 1.0

    def test_a_minor_scale(self, a_minor_scale):
        tonic, mode, confidence = detect_key(a_minor_scale, SR)
        # A minor and C major share pitch classes; accept the relative pair
        # but the tonic should be one of the two expected roots.
        assert tonic in {"A", "C"}
        assert 0.0 <= confidence <= 1.0

    def test_confidence_is_normalized(self, c_major_scale):
        _, _, confidence = detect_key(c_major_scale, SR)
        assert confidence >= 0.0


class TestAnalyze:
    def test_result_shape(self, c_major_scale):
        result = analyze(c_major_scale, SR)
        assert isinstance(result, AnalysisResult)
        assert result.key == f"{result.tonic} {result.mode}"
        assert result.sample_rate == SR
        assert result.duration_seconds == pytest.approx(4.0, abs=0.1)

    def test_to_dict_is_json_friendly(self, c_major_scale):
        d = analyze(c_major_scale, SR).to_dict()
        assert set(d) == {
            "bpm",
            "key",
            "tonic",
            "mode",
            "key_confidence",
            "duration_seconds",
            "sample_rate",
        }
        assert isinstance(d["bpm"], float)
        assert isinstance(d["key"], str)

    def test_decode_is_capped_at_max_analysis_seconds(self, c_major_scale, monkeypatch):
        monkeypatch.setattr(analyzer, "MAX_ANALYSIS_SECONDS", 1.0)
        y, sr = analyzer.load_audio(to_wav_bytes(c_major_scale))
        assert y.size / sr == pytest.approx(1.0, abs=0.01)

    def test_analyze_bytes_roundtrip(self, c_major_scale):
        result = analyze_bytes(to_wav_bytes(c_major_scale))
        assert result.tonic == "C"
        assert result.bpm > 0


class TestDecodeErrors:
    def test_empty_payload(self):
        with pytest.raises(AudioDecodeError):
            analyzer.load_audio(b"")

    def test_garbage_bytes(self):
        with pytest.raises(AudioDecodeError):
            analyzer.load_audio(b"not an audio file, just text" * 10)

    def test_analyze_bytes_rejects_garbage(self):
        with pytest.raises(AudioDecodeError):
            analyze_bytes(b"\x00\x01\x02\x03garbage")
