# audio-toolbox

A small FastAPI service that detects the tempo (BPM) and musical key of an
uploaded audio file, and the platform around it: a Docker image, AWS
infrastructure in Terraform/Terragrunt, an EKS cluster deployed through Helm and
Argo CD, Prometheus/Grafana/Loki monitoring, and GitHub Actions pipelines for
dev, staging and production.

## API

| Method | Path       | Purpose                                                   |
|--------|------------|-----------------------------------------------------------|
| `POST` | `/analyze` | multipart `file` upload (max 50 MiB, first 180 s analysed) → `{bpm, key}` |
| `GET`  | `/health`  | liveness/readiness probe                                  |
| `GET`  | `/metrics` | Prometheus metrics                                        |

## Quick start

```sh
task venv      # create .venv with dev dependencies
task test      # pytest
task serve     # run the API locally on :8000
task up        # or: build and run the Compose stack
```

See [`docs/development.md`](docs/development.md) for the full task list.

## Architecture

```
GitHub Actions ──build/push──▶ ECR
      │                         │
      │ terragrunt apply        │ image
      ▼                         ▼
 VPC ─ EKS (ARM64 nodes) ◀── Argo CD ◀── helm/audio-toolbox (this repo)
          │
          ├─ AWS Load Balancer Controller ──▶ ALB ──▶ audio-toolbox pods
          └─ kube-prometheus-stack + Loki  ◀── ServiceMonitor, alerts, dashboard
```

| Environment | Trigger                         | Image tag          |
|-------------|---------------------------------|--------------------|
| dev         | push to `main`                  | commit SHA         |
| staging     | `v*.*.*` tag                    | release version    |
| production  | staging success + manual approval | same image as staging, no rebuild |

## Documentation

- [`SETUP.md`](SETUP.md) - one-time AWS (OIDC role, state backend) and GitHub setup.
- [`docs/`](docs/README.md) - service internals, local workflow, Docker,
  infrastructure, GitOps, monitoring and secrets.
