# 🎵 Audio Toolbox

A Python microservice that analyzes audio files — detecting BPM and musical key. Built with a production-grade cloud infrastructure on AWS.

---

## Directory Structure

```
audio-toolbox/
├── .github/
│   └── workflows/
│       ├── ci.yml                  # lint + test + build
│       ├── cd-dev.yml              # deploy to dev on merge to main
│       ├── cd-staging.yml          # deploy to staging on tag
│       └── cd-prod.yml             # blue/green deploy to prod on release
│
├── src/
│   ├── main.py                     # FastAPI app
│   ├── analyzer.py                 # BPM + key detection logic
│   ├── requirements.txt
│   └── tests/
│       ├── test_analyzer.py
│       └── conftest.py
│
├── docker/
│   ├── Dockerfile                  # multi-stage, non-root, ARM-compatible
│   └── docker-compose.yml          # local dev stack
│
├── iac/
│   ├── terraform/
│   │   ├── modules/
│   │   │   ├── networking/         # VPC, subnets, IGW, NAT, SGs
│   │   │   │   ├── main.tf
│   │   │   │   ├── variables.tf
│   │   │   │   └── outputs.tf
│   │   │   ├── ecs/                # ECS cluster, task def, service
│   │   │   │   ├── main.tf
│   │   │   │   ├── variables.tf
│   │   │   │   └── outputs.tf
│   │   │   ├── alb/                # ALB, target groups, listeners
│   │   │   │   ├── main.tf
│   │   │   │   ├── variables.tf
│   │   │   │   └── outputs.tf
│   │   │   ├── ecr/                # container registry
│   │   │   │   ├── main.tf
│   │   │   │   └── outputs.tf
│   │   │   └── monitoring/         # CloudWatch, dashboards, alarms
│   │   │       ├── main.tf
│   │   │       └── variables.tf
│   │   └── environments/           # raw tfvars per env (used by Terragrunt)
│   │       ├── dev.tfvars
│   │       ├── staging.tfvars
│   │       └── prod.tfvars
│   │
│   └── terragrunt/
│       ├── terragrunt.hcl          # root config, remote state S3 + DynamoDB lock
│       ├── dev/
│       │   ├── networking/terragrunt.hcl
│       │   ├── ecr/terragrunt.hcl
│       │   ├── ecs/terragrunt.hcl
│       │   └── alb/terragrunt.hcl
│       ├── staging/
│       │   └── ... (same structure)
│       └── prod/
│           └── ... (same structure)
│
├── helm/
│   └── audio-toolbox/
│       ├── Chart.yaml
│       ├── values.yaml             # defaults
│       ├── values-dev.yaml
│       ├── values-prod.yaml
│       └── templates/
│           ├── deployment.yaml
│           ├── service.yaml
│           ├── ingress.yaml
│           ├── hpa.yaml            # Horizontal Pod Autoscaler
│           ├── configmap.yaml
│           └── _helpers.tpl
│
├── argocd/
│   ├── application-dev.yaml        # ArgoCD Application manifest
│   ├── application-prod.yaml
│   └── project.yaml
│
├── monitoring/
│   ├── docker-compose.yml          # local: Prometheus + Grafana + Loki
│   ├── prometheus/
│   │   ├── prometheus.yml
│   │   └── alerts/
│   │       ├── app-alerts.yml      # high error rate, slow responses
│   │       └── infra-alerts.yml    # CPU, memory, pod restarts
│   ├── grafana/
│   │   ├── provisioning/
│   │   │   ├── dashboards/
│   │   │   └── datasources/
│   │   └── dashboards/
│   │       └── audio-toolbox.json  # pre-built dashboard
│   └── loki/
│       └── loki-config.yml
│
├── scripts/
│   ├── setup-local.sh              # one-command local env bootstrap
│   ├── health-check.sh
│   └── rotate-secrets.sh
│
├── .dockerignore
├── .gitignore
├── .pre-commit-config.yaml         # tflint, hadolint, black, isort
├── Taskfile.yml                    # task runner
└── README.md                       # architecture diagram + deploy guide
```

---

## Architecture

### App
- **FastAPI** — async REST API, `/health` and `/metrics` endpoints
- Accepts audio file upload → returns JSON with BPM + detected key
- Prometheus metrics at `/metrics` (request count, latency, analysis duration)

### Docker
- Multi-stage build: separate builder and runtime stages
- Non-root user
- ARM64 compatible (`--platform linux/arm64`)
- Lean image via `.dockerignore`

### Infrastructure (Terraform + Terragrunt)
- Remote state in S3 with DynamoDB locking
- Isolated environments: separate VPCs and ECS clusters per env
- Terragrunt `dependency` blocks wire module outputs cleanly
- `dev` — `t4g.small` (ARM Graviton), `prod` — `m7g.medium`

### CI/CD (GitHub Actions)

```
PR opened:
  → tflint + terraform validate
  → hadolint (Dockerfile lint)
  → pytest
  → docker build (no push)

Merge to main:
  → build + push to ECR (tagged with SHA)
  → terragrunt apply dev
  → deploy to ECS dev (rolling)

Git tag (v*):
  → push to ECR (tagged with semver)
  → deploy to staging
  → manual approval gate
  → blue/green deploy to prod via ECS deployment circuit breaker
```

### Secrets
- **Doppler** for local dev and CI
- **AWS Secrets Manager** for prod ECS task definitions
- No secrets in git, `.env` excluded via `.gitignore`

### Monitoring
- Grafana dashboard: request rate, p95 latency, error rate, analysis duration histogram
- Alerts: error rate >5% for 5min, p95 latency >2s, task restarts
- Loki for structured log aggregation

---

## Build Order

1. App + Dockerfile + docker-compose local stack
2. ECR module + push pipeline
3. Networking module (VPC)
4. ECS + ALB modules + deploy pipeline
5. Terragrunt multi-env wiring
6. Monitoring stack (local first, then CloudWatch alarms)
7. Helm chart + ArgoCD (GitOps)
8. README with architecture diagram