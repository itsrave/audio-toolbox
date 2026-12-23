# Documentation

Reference docs for the code and configuration that live in this repo. The
project overview and architecture diagram are in the root
[`README.md`](../README.md); one-time AWS and GitHub setup is in
[`SETUP.md`](../SETUP.md).

## Contents

- [architecture.md](architecture.md) — the FastAPI service and the audio
  analysis (BPM + key) logic, including its memory and upload limits.
- [development.md](development.md) — local setup, running the API, the test
  suite, CI and CD (all driven through `Taskfile.yml`).
- [docker.md](docker.md) — the multi-stage image and the local Compose stack.
- [infrastructure.md](infrastructure.md) — the Terraform modules
  (`networking`, `ecr`, `eks`, `alb`, `secrets`), the Terragrunt multi-env
  wiring under `iac/`, the Helm chart, Argo CD, and the monitoring stack.
- [secrets.md](secrets.md) — AWS Secrets Manager + IRSA scaffolding for future
  app secrets, least-privilege access, and rotation.

## Repository layout

```
audio-toolbox/
├── .github/workflows/
│   ├── ci.yml             # PR checks: terraform, hadolint, lint, pytest, build
│   ├── cd-dev.yml         # push to main     → deploy dev
│   ├── cd-staging.yml     # v*.*.* tag       → deploy staging
│   ├── cd-production.yml  # after staging + approval → promote to production
│   └── destroy.yml        # manual: tear an environment down
├── src/                   # FastAPI app + analyzer + tests
├── docker/                # Dockerfile + docker-compose.yml
├── iac/
│   ├── terraform/modules/ # networking, ecr, eks, alb, secrets
│   └── terragrunt/        # dev / staging / production wiring (S3 + DynamoDB state)
├── helm/
│   ├── audio-toolbox/     # app chart (Deployment, Service, Ingress, HPA, PDB, ConfigMap)
│   └── monitoring/        # ServiceMonitor, alert rules, Grafana dashboard
├── argocd/                # AppProject + per-env Applications
│   └── monitoring/        # kube-prometheus-stack, loki-stack, app monitoring chart
├── docs/                  # this directory
├── Taskfile.yml           # task runner (serve, dev, test, lint, build, ...)
├── pyproject.toml         # black + isort config
├── SETUP.md               # one-time AWS + GitHub setup for CI/CD
├── .pre-commit-config.yaml
├── .editorconfig
├── .dockerignore
└── .gitignore
```
