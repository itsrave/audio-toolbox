# Development

All common workflows are wrapped in [`Taskfile.yml`](../Taskfile.yml)
([Task](https://taskfile.dev)). Run `task` with no arguments to list them.

## Environment

- Python `3.12` (`PYTHON` var in the Taskfile).
- Virtualenv at `.venv/`, created and populated by `task venv`.
- Default API port `8000` (`PORT` var).

## Tasks

| Task          | What it does                                                     |
| ------------- | --------------------------------------------------------------- |
| `task venv`   | Create `.venv` and install `src/requirements-dev.txt`           |
| `task dev`    | Run the API locally with hot reload (uvicorn, no Docker)        |
| `task test`   | Run the pytest suite (`src/tests`)                              |
| `task up`     | Build + start the Docker Compose dev stack, wait for `/health`  |
| `task up:fg`  | Same as `up` but stay in the foreground and stream logs         |
| `task down`   | Tear down the Compose stack                                     |
| `task restart`| Recreate the container from a fresh build                      |
| `task logs`   | Follow container logs                                           |
| `task ps`     | Show dev stack status                                           |
| `task health` | Curl `/health`                                                 |
| `task build`  | Build the production image (`audio-toolbox:local`)             |
| `task clean`  | Remove the venv and Python caches                              |

## Running locally without Docker

```bash
task dev      # http://localhost:8000  (docs at /docs, metrics at /metrics)
```

`dev` depends on `venv`, so the environment is provisioned on first run. It
launches `uvicorn main:app --reload` from inside `src/`.

## Tests

```bash
task test     # .venv/bin/python -m pytest src/tests -q
```

- `src/tests/conftest.py` builds **synthetic audio with known ground truth**
  (click tracks at a known BPM, tones in a known key), so tests never depend on
  sample files, formats, or a network. It also puts `src/` on `sys.path` so
  `analyzer` and `main` import as top-level modules regardless of the working
  directory.
- `test_analyzer.py` — unit tests for the DSP: tempo recovery, key detection,
  result shape, and decode-error handling.
- `test_api.py` — endpoint tests via FastAPI's `TestClient`: `/health`,
  `/metrics`, and `/analyze` (success, non-audio rejection, metric emission).
