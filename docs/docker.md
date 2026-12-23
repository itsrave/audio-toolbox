# Docker

Two files live under `docker/`:

- `Dockerfile` — the production image.
- `docker-compose.yml` — the local dev stack.

## Image (`docker/Dockerfile`)

Multi-stage build parameterized by `PYTHON_VERSION` (default `3.13`).

- **builder stage** — installs `build-essential`, creates a venv at
  `/opt/venv`, and installs `src/requirements.txt` (runtime deps, pinned to
  exact versions).
- **runtime stage** — `python:3.13-slim` with `libsndfile1` (needed by
  `soundfile`/`librosa` for audio decode), copies the venv from the builder,
  and copies only `main.py` + `analyzer.py` into `/app`.
- Runs as a non-root user (`appuser`, uid `10001`).
- Exposes `8000` and defines a `HEALTHCHECK` that hits `/health`.
- Entry point: `uvicorn main:app --host 0.0.0.0 --port 8000`.

Build it via the Taskfile:

```bash
task build    # docker build -f docker/Dockerfile -t audio-toolbox:local .
```

The build context is the repo root; `.dockerignore` keeps the image lean by
excluding tests, dev requirements, caches, VCS/tooling files, and the
`iac/`, `helm/` and `argocd/` directories.

## Local Compose stack (`docker/docker-compose.yml`)

One `api` service built from the same Dockerfile, tagged `audio-toolbox:dev`.

- Bind-mounts `../src` into `/app` and runs uvicorn with `--reload` for hot
  reload during development.
- Publishes `8000:8000`.
- Has a `/health` healthcheck and `restart: unless-stopped`.

Driven through the Taskfile (`task up`, `task up:fg`, `task down`, `task logs`,
`task restart`, `task ps`) rather than invoked directly.
