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
- [infrastructure.md](infrastructure.md) — the Terraform modules
  (`networking`, `ecr`, `eks`, `alb`, `secrets`) and the Terragrunt multi-env
  wiring under `iac/`.
- [secrets.md](secrets.md) — AWS Secrets Manager + IRSA scaffolding for future
  app secrets, least-privilege access, and rotation.

## What exists today

```
audio-toolbox/
├── .github/
│   └── workflows/
│       ├── ci.yml        # PR checks: terraform, hadolint, lint, pytest, build
│       ├── cd-dev.yml    # merge to main  → deploy dev
│       ├── cd-staging.yml# v*.*.* tag      → deploy staging
│       ├── cd-production.yml   # after staging + approval → promote to production
│       └── destroy.yml   # manual: tear an environment down
├── src/                  # FastAPI app + analyzer + tests
│   ├── main.py
│   ├── analyzer.py
│   ├── requirements.txt
│   ├── requirements-dev.txt
│   └── tests/
├── docker/               # Dockerfile + docker-compose.yml
├── iac/
│   ├── terraform/
│   │   └── modules/
│   │       ├── networking/   # VPC, subnets, IGW, NAT, route tables, SGs
│   │       ├── ecr/          # container registry + scanning + lifecycle
│   │       ├── eks/          # minimal EKS cluster (ARM64 managed node group) + IRSA OIDC
│   │       ├── alb/          # AWS Load Balancer Controller (IRSA + IAM + Helm)
│   │       └── secrets/      # Secrets Manager secret + least-privilege IRSA reader role
│   └── terragrunt/           # dev/staging/production wiring (S3+DynamoDB state)
├── helm/
│   └── audio-toolbox/    # Helm chart (Deployment, Service, Ingress, HPA, ConfigMap)
├── argocd/               # ArgoCD AppProject + dev/prod Applications (GitOps)
├── docs/                 # this directory
├── Taskfile.yml          # task runner (up, dev, test, build, ...)
├── pyproject.toml        # black + isort config
├── SETUP.md              # one-time AWS + GitHub setup for CI/CD
├── PROJECT.md            # full target design (mostly aspirational)
├── CLAUDE.md             # working agreement for AI assistants
├── .editorconfig         # cross-editor formatting rules
├── .dockerignore
└── .gitignore
```
