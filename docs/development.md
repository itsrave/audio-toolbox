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

## Formatting

Python is formatted with **black** and **isort** (black profile), configured in
[`pyproject.toml`](../pyproject.toml) at 88 columns to match
[`.editorconfig`](../.editorconfig). Both ship in `src/requirements-dev.txt`:

```bash
.venv/bin/black src
.venv/bin/isort src
```

CI checks these in `--check` mode, so run them before opening a PR.

## Continuous integration

[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) runs on every pull
request to `main`. Jobs run in parallel:

| Job | What it checks |
| --- | -------------- |
| `terraform` | `fmt`, `init -backend=false`, `validate`, and `tflint` per module (matrix: networking, ecr, alb, ecs) |
| `hadolint` | Lints `docker/Dockerfile` |
| `python-lint` | `black --check` + `isort --check-only` on `src/` |
| `pytest` | Runs the test suite |
| `docker-build` | Builds the image for `linux/amd64` **and** `linux/arm64` (no push) — one matrix leg per arch, each on its **native** runner (`ubuntu-latest` / `ubuntu-24.04-arm`), so nothing is emulated |
| `ci` | Aggregates the above into one status check |

tflint uses [`iac/terraform/.tflint.hcl`](../iac/terraform/.tflint.hcl) (the
built-in terraform ruleset plus the AWS ruleset, fetched by `tflint --init`),
and hadolint uses
[`.hadolint.yaml`](../.hadolint.yaml) (waives only the version-pin rules). Make
the `ci` job a **required status check** in the branch protection rules for
`main` so a PR cannot merge until everything is green.

## Continuous delivery

Three workflows deploy the [Terragrunt](../iac/terragrunt/) stacks. Each builds
(or promotes) the image, applies the environment with Terragrunt, and rolls the
ECS service, relying on the module's deployment **circuit breaker** to roll back
a bad release automatically.

`cd-dev` and `cd-staging` build multi-arch without QEMU: an `ecr` job ensures the
repository exists, a `build` matrix builds each architecture on its **native**
runner (`linux/amd64` on `ubuntu-latest`, `linux/arm64` on `ubuntu-24.04-arm`)
and pushes it to ECR **by digest**, then a `merge` job assembles the two digests
into one multi-arch manifest with `docker buildx imagetools create` before
`deploy` applies the stack. `cd-production` skips the build entirely and copies
the staging-validated manifest across repositories the same way.

| Workflow | Trigger | Image tag deployed |
| --- | --- | --- |
| [`cd-dev.yml`](../.github/workflows/cd-dev.yml) | push to `main` | the Git SHA (also tagged `latest`) |
| [`cd-staging.yml`](../.github/workflows/cd-staging.yml) | push of a `v*.*.*` tag | the semver tag (also `<sha>`, `staging`) |
| [`cd-production.yml`](../.github/workflows/cd-production.yml) | after **CD Staging** succeeds, or manual `workflow_dispatch` | the same semver image, **promoted** from staging (no rebuild) |

How the image reaches ECS: each job exports `IMAGE_TAG`, which
[`env.hcl`](../iac/terragrunt/dev/env.hcl) reads via `get_env("IMAGE_TAG", …)`
into the ECS task definition, so `terragrunt run-all apply` rolls the service
onto that exact image. Production copies the multi-arch manifest staging validated
with `docker buildx imagetools create`, so it runs the identical artifact.

### Required GitHub configuration

These workflows authenticate to AWS with **OIDC** (no long-lived keys) and gate
production behind a GitHub Environment:

1. Create GitHub Environments `dev`, `staging`, and `production`. On
   `production`, add **required reviewers** — that is the manual approval gate.
2. In each environment, set a variable `AWS_ROLE_ARN` pointing at an IAM role
   whose trust policy allows this repo's OIDC subject to assume it. The role
   needs permissions for the state backend (S3 + DynamoDB) and for every service
   the stack manages (VPC/EC2, ECR, ECS, ELB, IAM, CloudWatch Logs, Application
   Auto Scaling). The production role also needs pull access to the `audio-toolbox-staging`
   repository to promote images.
3. `AWS_REGION` is pinned to `eu-west-1` in the workflows to match
   [`env.hcl`](../iac/terragrunt/dev/env.hcl); change both together if needed.

> Note on "blue/green": the ECS service uses the rolling deployment controller
> with the circuit breaker (`rollback = true`), not a CodeDeploy blue/green
> controller. The production workflow deploys the promoted image and fails the job if
> the new deployment does not reach `COMPLETED` (i.e. the breaker rolled back).

### Teardown

[`destroy.yml`](../.github/workflows/destroy.yml) tears an environment down to
stop incurring costs. It is **manual only** (`workflow_dispatch`): pick the
environment and type its name to confirm. It empties the ECR repository (so it
can be deleted), then runs `terragrunt run-all destroy` in reverse dependency
order. Every teardown — even `dev`/`staging` — runs under the `production`
environment, so it always waits on the production approval gate. The
shared Terraform state bucket and DynamoDB lock table are left in place
(negligible cost) — delete them manually for a fully clean account.
