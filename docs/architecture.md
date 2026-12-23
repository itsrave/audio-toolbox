# Architecture

The service is a single Python package in `src/`, split into a thin HTTP layer
and a pure signal-processing core.

## Layers

| File              | Responsibility                                              |
| ----------------- | ----------------------------------------------------------- |
| `src/main.py`     | FastAPI app: routing, upload handling, error mapping, metrics |
| `src/analyzer.py` | Audio decode + DSP: tempo (BPM) and key detection            |

`analyzer.py` operates on already-decoded audio (a mono float waveform plus its
sample rate) rather than on files. File and format handling is confined to
`load_audio`, which keeps the DSP math pure and unit-testable with synthetic
signals and keeps the HTTP layer out of the DSP code.

## HTTP API (`main.py`)

| Method | Path       | Description                                              |
| ------ | ---------- | ------------------------------------------------------- |
| `POST` | `/analyze` | Upload an audio file; returns BPM + detected key as JSON |
| `GET`  | `/health`  | Liveness probe, returns `{"status": "ok"}`               |
| `GET`  | `/metrics` | Prometheus metrics (mounted by the instrumentator)       |

- Request count and latency come from `prometheus-fastapi-instrumentator`.
- A dedicated `audio_analysis_duration_seconds` histogram tracks time spent in
  the analyzer (decode + DSP), separate from HTTP overhead.
- Errors: a bad/undecodable upload maps to `400`, an upload over
  `MAX_UPLOAD_BYTES` (50 MiB) to `413`; an unexpected DSP failure is logged and
  mapped to a generic `500` so internals never leak to the client.
- `/analyze` is a sync handler, so FastAPI runs it in its threadpool and the
  event loop (and `/health`) stays responsive during an analysis. A semaphore
  allows one analysis per process at a time, because each run peaks at several
  hundred MiB; throughput comes from more replicas, not more threads.
- Logging level comes from the `LOG_LEVEL` env var (default `INFO`), which the
  Helm chart sets through its ConfigMap.

### `/analyze` response shape

```json
{
  "filename": "track.wav",
  "bpm": 120.0,
  "key": "C major",
  "tonic": "C",
  "mode": "major",
  "key_confidence": 0.87,
  "duration_seconds": 4.0,
  "sample_rate": 22050
}
```

The non-`filename` fields come from `AnalysisResult.to_dict()`.

## Analysis core (`analyzer.py`)

- **Sample rate** — audio is decoded/downsampled to 22.05 kHz (`SAMPLE_RATE`),
  which is plenty for tempo and key while keeping decode + FFT work cheap.
- **Length cap** — only the first `MAX_ANALYSIS_SECONDS` (180 s) are decoded, so
  `duration_seconds` reports the analysed length. Peak memory follows decoded
  length rather than upload size (a small MP3 decodes to a long signal); the cap
  holds peak RSS near 660 MiB, against ~960 MiB for an uncapped 290 s
  CD-quality WAV. The chart's memory limits are sized from these numbers.
- **Tempo** — `estimate_tempo` runs librosa's onset-envelope tempo estimator and
  returns a rounded BPM. Estimators can lock onto a metrical multiple
  (60/120/240), which the tests account for.
- **Key** — `detect_key` uses the Krumhansl-Schmuckler profile-correlation
  method: average the chromagram over time into a 12-bin pitch-class vector, then
  correlate it against the major and minor key profiles rotated to all 12 tonics
  and pick the best match. Confidence is the winning Pearson correlation clamped
  to `0..1`.
- **`AnalysisResult`** — a frozen dataclass carrying `bpm`, `key`, `tonic`,
  `mode`, `key_confidence`, `duration_seconds`, and `sample_rate`.
- **`AudioDecodeError`** — raised for empty payloads or bytes that are not
  decodable audio; `main.py` translates it into an HTTP `400`.

### Key functions

- `load_audio(data) -> (waveform, sr)` — decode raw bytes to a mono waveform.
- `estimate_tempo(y, sr) -> float` — global tempo in BPM.
- `detect_key(y, sr) -> (tonic, mode, confidence)`.
- `analyze(y, sr) -> AnalysisResult` — run tempo + key on a decoded waveform.
- `analyze_bytes(data) -> AnalysisResult` — decode raw bytes, then `analyze`.

## Dependencies

Runtime (`src/requirements.txt`): `fastapi`, `uvicorn[standard]`,
`python-multipart`, `librosa`, `soundfile`, `numpy`, `prometheus-client`,
`prometheus-fastapi-instrumentator`.

Dev/test (`src/requirements-dev.txt`): the above plus `pytest`, `httpx`,
`black`, and `isort`.
