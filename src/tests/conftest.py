"""Shared test fixtures: synthetic audio with known ground truth.

Tests run against generated signals (click tracks at a known BPM, tones in a
known key) so they never depend on sample files, formats, or a network.
"""

from __future__ import annotations

import io
import sys
from pathlib import Path

import librosa
import numpy as np
import pytest
import soundfile as sf

# Make the `src` package root importable as top-level modules (analyzer, main)
# regardless of the directory pytest is invoked from.
SRC_ROOT = Path(__file__).resolve().parents[1]
if str(SRC_ROOT) not in sys.path:
    sys.path.insert(0, str(SRC_ROOT))

SR = 22_050


@pytest.fixture
def sr() -> int:
    return SR


@pytest.fixture
def click_track_120bpm() -> np.ndarray:
    """8 seconds of clicks at exactly 120 BPM (one every 0.5 s)."""
    bpm = 120
    times = np.arange(0, 8, 60.0 / bpm)
    return librosa.clicks(times=times, sr=SR, length=SR * 8)


@pytest.fixture
def c_major_scale() -> np.ndarray:
    """An ascending C major scale rendered as pure tones."""
    return _render_notes(
        ["C4", "D4", "E4", "F4", "G4", "A4", "B4", "C5"], note_seconds=0.5
    )


@pytest.fixture
def a_minor_scale() -> np.ndarray:
    """An ascending A natural-minor scale rendered as pure tones."""
    return _render_notes(
        ["A3", "B3", "C4", "D4", "E4", "F4", "G4", "A4"], note_seconds=0.5
    )


def _render_notes(notes: list[str], note_seconds: float = 0.5) -> np.ndarray:
    """Concatenate sine tones for the given note names into one waveform."""
    segments = []
    for name in notes:
        freq = librosa.note_to_hz(name)
        t = np.linspace(0, note_seconds, int(SR * note_seconds), endpoint=False)
        segments.append(0.5 * np.sin(2 * np.pi * freq * t))
    return np.concatenate(segments).astype(np.float32)


def to_wav_bytes(y: np.ndarray, sr: int = SR) -> bytes:
    """Encode a waveform to in-memory WAV bytes (for HTTP upload tests)."""
    buf = io.BytesIO()
    sf.write(buf, y, sr, format="WAV")
    return buf.getvalue()
