# Development

All common workflows are wrapped in [`Taskfile.yml`](../Taskfile.yml)
([Task](https://taskfile.dev)). Run `task` with no arguments to list them.

## Environment

- Python `3.13` (`PYTHON` var in the Taskfile).
- Virtualenv at `.venv/`, created and populated by `task venv`.
- Default API port `8000` (`PORT` var).

## Tasks

| Task            | What it does                                                        |
| --------------- | ------------------------------------------------------------------ |
| `task venv`     | Create `.venv` and install `src/requirements-dev.txt`              |
| `task dev`      | Start the local stack (Docker Compose + hot reload), wait `/health` |
| `task serve`    | Run the API locally with hot reload (uvicorn, no Docker)           |
| `task test`     | Run the pytest suite (`src/tests`)                                 |
| `task up`       | Build + start the Docker Compose dev stack, wait for `/health`     |
| `task up:fg`    | Same as `up` but stay in the foreground and stream logs            |
| `task down`     | Tear down the Compose stack                                        |
| `task restart`  | Recreate the container from a fresh build                          |
| `task logs`     | Follow container logs                                              |
| `task ps`       | Show dev stack status                                              |
| `task health`   | Curl `/health`                                                     |
| `task build`    | Build the production image (`audio-toolbox:local`)                |
| `task lint`     | Run all linters (black, isort, terraform fmt, tflint, hadolint)   |
| `task fmt`      | Auto-format Python (black, isort) and Terraform (`terraform fmt`) |
| `task tf-plan ENV=dev` | Terragrunt `plan` for an env (`dev`/`staging`/`production`) |
| `task kubeconfig ENV=dev` | Add the env's EKS cluster to your local kubeconfig (`kubectl`/`argocd`) |
| `task clean`    | Remove the venv and Python caches                                 |

## Running locally without Docker

```bash
task serve    # http://localhost:8000  (docs at /docs, metrics at /metrics)
```

`serve` depends on `venv`, so the environment is provisioned on first run. It
launches `uvicorn main:app --reload` from inside `src/`. `task dev` runs the
same app in the Docker Compose stack instead.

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

## Formatting

Python is formatted with **black** and **isort** (black profile), configured in
[`pyproject.toml`](../pyproject.toml) at 88 columns to match
[`.editorconfig`](../.editorconfig). Both ship in `src/requirements-dev.txt`:

```bash
.venv/bin/black src
.venv/bin/isort src
```

`task fmt` runs both (plus `terraform fmt`); `task lint` checks them in
`--check` mode alongside the Terraform and Dockerfile linters. CI checks the
same, so run one of these before opening a PR.

## Pre-commit hooks

[`.pre-commit-config.yaml`](../.pre-commit-config.yaml) mirrors the CI checks
locally so a failure surfaces at commit time. The hooks: **black** and **isort**
on `src/`, **terraform fmt** and **tflint** on `iac/terraform/`, and **hadolint**
on `docker/Dockerfile` (via its Docker image — Docker must be running).

Enable it once per clone:

```bash
pipx run pre-commit install   # or: pip install pre-commit && pre-commit install
```

Then every `git commit` runs the hooks on the staged files. Run them across the
whole repo at any time with:

```bash
pipx run pre-commit run --all-files
```

The black/isort revs are pinned to the versions in `src/requirements-dev.txt`;
bump both together when those change. tflint runs as a local hook so
`tflint --init` fetches the AWS ruleset first, exactly like CI.

Two hooks shell out to tools that must be present locally: the **tflint** hook
needs `tflint` on `PATH` (`brew install tflint`), and the **hadolint** hook
needs a running Docker daemon (it pulls `hadolint/hadolint`). Without them those
hooks fail with `command not found` / an image-pull error; the black, isort, and
terraform-fmt hooks are self-contained.

## Continuous integration

[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) runs on every pull
request to `main`. Jobs run in parallel:

| Job | What it checks |
| --- | -------------- |
| `terraform` | `fmt`, `init -backend=false`, `validate`, and `tflint` per module (matrix: networking, ecr, eks, alb, secrets) |
| `hadolint` | Lints `docker/Dockerfile` |
| `python-lint` | `black --check` + `isort --check-only` on `src/` |
| `pytest` | Runs the test suite |
| `docker-build` | Builds the image for `linux/amd64` **and** `linux/arm64` (no push) |
| `ci` | Aggregates the above into one status check |

tflint uses [`iac/terraform/.tflint.hcl`](../iac/terraform/.tflint.hcl) (the
built-in terraform ruleset plus the AWS ruleset, fetched by `tflint --init`),
and hadolint uses
[`.hadolint.yaml`](../.hadolint.yaml) (waives only the version-pin rules). Make
the `ci` job a **required status check** in the branch protection rules for
`main` so a PR cannot merge until everything is green.

## Continuous delivery

Three workflows deploy the [Terragrunt](../iac/terragrunt/) stacks. Each builds
(or promotes) the image, applies the environment with Terragrunt, installs or
upgrades Argo CD on the cluster, and hands the release to the environment's
Argo CD Application, then waits until it is synced and healthy. See
[`infrastructure.md`](infrastructure.md#bootstrapped-by-cd) for the steps.

| Workflow | Trigger | Image tag deployed |
| --- | --- | --- |
| [`cd-dev.yml`](../.github/workflows/cd-dev.yml) | push to `main` | the Git SHA (also tagged `latest`) |
| [`cd-staging.yml`](../.github/workflows/cd-staging.yml) | push of a `v*.*.*` tag | the semver tag (also `<sha>`, `staging`) |
| [`cd-production.yml`](../.github/workflows/cd-production.yml) | after **CD Staging** succeeds, or manual `workflow_dispatch` | the same semver image, **promoted** from staging (no rebuild) |

How the image reaches the cluster: the pipeline runs `argocd app set` with
`image.repository` and `image.tag` as Helm parameters; staging and production
also pin the Application's source revision to the release tag, so chart and
image come from the same commit. Production copies the multi-arch manifest
staging validated with `docker buildx imagetools create`, so it runs the
identical artifact, and skips the copy when that version is already promoted.
Rollouts are Kubernetes rolling updates gated by the readiness probe; there is
no blue/green or automatic rollback. To roll back production, run **CD
Production** with an earlier `version`.

### Required GitHub configuration

These workflows authenticate to AWS with **OIDC** (no long-lived keys) and gate
production behind a GitHub Environment:

1. Create GitHub Environments `dev`, `staging`, and `production`. On
   `production`, add **required reviewers** — that is the manual approval gate.
2. In each environment, set a variable `AWS_ROLE_ARN` pointing at an IAM role
   whose trust policy allows this repo's OIDC subject to assume it. The role
   needs permissions for the state backend (S3 + DynamoDB) and for every service
   the stack manages (VPC/EC2, ECR, EKS, ELB, IAM, KMS, Secrets Manager,
   CloudWatch Logs); [`SETUP.md`](../SETUP.md) has the policy. The production
   role also needs pull access to the `audio-toolbox-staging` repository to
   promote images.
3. Optionally set `CLUSTER_ADMIN_PRINCIPAL_ARNS` per environment to grant people
   `kubectl` access (see [`SETUP.md`](../SETUP.md)).
4. `AWS_REGION` is pinned to `eu-west-1` in the workflows to match
   [`env.hcl`](../iac/terragrunt/dev/env.hcl); change both together if needed.

### Teardown

[`destroy.yml`](../.github/workflows/destroy.yml) tears an environment down to
stop incurring costs. It is **manual only** (`workflow_dispatch`): pick the
environment and type its name to confirm. It runs under the chosen GitHub
Environment (so production teardown waits on the production reviewers), deletes
the Argo CD Applications and any Kubernetes load balancers so their ALBs and
ENIs are released, then runs `terragrunt run --all -- destroy` in reverse
dependency order. ECR repositories are created with `force_delete`, so images
do not block the destroy. The shared Terraform state bucket and DynamoDB lock
table are left in place (negligible cost); delete them manually for a fully
clean account.
