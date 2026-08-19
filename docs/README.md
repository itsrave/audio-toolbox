# Documentation

Reference docs for the code and configuration that currently live in this repo.
For the broader target architecture (Terraform/Terragrunt under `iac/`, Helm,
ArgoCD, CI/CD, monitoring), see [`../PROJECT.md`](../PROJECT.md) — most of that
is planned, not yet built.

## Contents

- [architecture.md](architecture.md) — the FastAPI service and the audio
  analysis (BPM + key) logic.
- [development.md](development.md) — local setup, running the API, and the test
  suite (all driven through `Taskfile.yml`).
- [docker.md](docker.md) — the multi-stage image and the local Compose stack.

## What exists today

```
audio-toolbox/
├── src/                  # FastAPI app + analyzer + tests
│   ├── main.py
│   ├── analyzer.py
│   ├── requirements.txt
│   ├── requirements-dev.txt
│   └── tests/
├── docker/               # Dockerfile + docker-compose.yml
├── docs/                 # this directory
├── Taskfile.yml          # task runner (up, dev, test, build, ...)
├── PROJECT.md            # full target design (mostly aspirational)
├── CLAUDE.md             # working agreement for AI assistants
├── .editorconfig         # cross-editor formatting rules
├── .dockerignore
└── .gitignore
```
