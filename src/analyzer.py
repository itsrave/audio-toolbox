"""Audio analysis: tempo (BPM) and musical key detection.

The signal-processing functions operate on already-decoded audio (a mono
float waveform plus its sample rate) rather than on files. That keeps the math
pure and unit-testable with synthetic signals, and confines file/format
handling to :func:`load_audio` so the HTTP layer never touches DSP code.

Tempo uses librosa's onset-envelope tempo estimator. Key uses the
Krumhansl-Schmuckler profile-correlation method: average the chromagram over
time into a 12-bin pitch-class vector, then correlate it against the major and
minor key profiles rotated to all 12 tonics and pick the best match.
"""

from __future__ import annotations

import io
from dataclasses import asdict, dataclass

import librosa
import numpy as np

# Target sample rate for analysis. Downsampling to 22.05 kHz is plenty for
# tempo and key while keeping decode + FFT work cheap.
SAMPLE_RATE = 22_050

# Only the first few minutes are decoded. Peak memory scales with decoded
# length, not upload size (a small MP3 can decode to a very long signal), so
# this cap is what keeps a pod inside its memory limit. Measured peak RSS:
# ~660 MiB at the cap, ~960 MiB uncapped for a 290 s CD-quality WAV.
MAX_ANALYSIS_SECONDS = 180.0

PITCH_CLASSES = ("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B")

# Krumhansl-Kessler key profiles: perceived stability of each scale degree,
# indexed from the tonic. These are the canonical weights used by the
# Krumhansl-Schmuckler key-finding algorithm.
_MAJOR_PROFILE = np.array(
    [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
)
_MINOR_PROFILE = np.array(
    [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]
)


@dataclass(frozen=True)
class AnalysisResult:
    """Result of analyzing one audio clip."""

    bpm: float
    key: str  # e.g. "F# minor"
    tonic: str  # e.g. "F#"
    mode: str  # "major" | "minor"
    key_confidence: float  # correlation strength of the winning key, 0..1
    duration_seconds: float
    sample_rate: int

    def to_dict(self) -> dict:
        return asdict(self)


class AudioDecodeError(ValueError):
    """Raised when the uploaded bytes cannot be decoded as audio."""


def load_audio(data: bytes, sr: int = SAMPLE_RATE) -> tuple[np.ndarray, int]:
    """Decode raw file bytes into a mono waveform at ``sr``.

    Raises :class:`AudioDecodeError` if the bytes are not decodable audio.
    """
    if not data:
        raise AudioDecodeError("empty audio payload")
    try:
        y, sr = librosa.load(
            io.BytesIO(data), sr=sr, mono=True, duration=MAX_ANALYSIS_SECONDS
        )
    except Exception as exc:  # librosa/soundfile/audioread raise assorted types
        raise AudioDecodeError(f"could not decode audio: {exc}") from exc
    if y.size == 0:
        raise AudioDecodeError("decoded audio contains no samples")
    return y, sr


def estimate_tempo(y: np.ndarray, sr: int) -> float:
    """Estimate the global tempo in beats per minute."""
    onset_env = librosa.onset.onset_strength(y=y, sr=sr)
    tempo = librosa.feature.tempo(onset_envelope=onset_env, sr=sr)
    return round(float(tempo[0]), 2)


def _chroma_vector(y: np.ndarray, sr: int) -> np.ndarray:
    """Mean chromagram: a 12-bin pitch-class energy profile for the clip."""
    chroma = librosa.feature.chroma_cqt(y=y, sr=sr)
    return chroma.mean(axis=1)


def detect_key(y: np.ndarray, sr: int) -> tuple[str, str, float]:
    """Detect musical key via Krumhansl-Schmuckler profile correlation.

    Returns ``(tonic, mode, confidence)`` where confidence is the Pearson
    correlation of the best-matching key profile, normalized to 0..1.
    """
    chroma = _chroma_vector(y, sr)

    best_corr = -np.inf
    best_tonic = 0
    best_mode = "major"
    for tonic in range(12):
        for mode, profile in (("major", _MAJOR_PROFILE), ("minor", _MINOR_PROFILE)):
            rotated = np.roll(profile, tonic)
            corr = float(np.corrcoef(chroma, rotated)[0, 1])
            if np.isnan(corr):
                continue
            if corr > best_corr:
                best_corr, best_tonic, best_mode = corr, tonic, mode

    confidence = round(max(0.0, best_corr), 4)
    return PITCH_CLASSES[best_tonic], best_mode, confidence


def analyze(y: np.ndarray, sr: int) -> AnalysisResult:
    """Run tempo + key detection on a decoded waveform."""
    tonic, mode, confidence = detect_key(y, sr)
    return AnalysisResult(
        bpm=estimate_tempo(y, sr),
        key=f"{tonic} {mode}",
        tonic=tonic,
        mode=mode,
        key_confidence=confidence,
        duration_seconds=round(float(librosa.get_duration(y=y, sr=sr)), 3),
        sample_rate=sr,
    )


def analyze_bytes(data: bytes) -> AnalysisResult:
    """Decode raw audio bytes and analyze them."""
    y, sr = load_audio(data)
    return analyze(y, sr)
