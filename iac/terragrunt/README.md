# Terragrunt

Multi-environment wiring for the Terraform modules under
[`../terraform/modules`](../terraform/modules). Terragrunt supplies remote state,
the AWS provider, and per-environment inputs, and connects module outputs to
inputs with `dependency` blocks.

## Layout

```
terragrunt/
├── terragrunt.hcl          # root: S3 + DynamoDB remote state, generated AWS provider
├── _envcommon/             # one file per module: source + dependencies + inputs
│   ├── networking.hcl
│   ├── ecr.hcl
│   ├── alb.hcl
│   └── ecs.hcl
├── dev/
│   ├── env.hcl             # environment values (region, CIDRs, sizing, image tag)
│   ├── networking/terragrunt.hcl
│   ├── ecr/terragrunt.hcl
│   ├── alb/terragrunt.hcl
│   └── ecs/terragrunt.hcl
├── staging/                # same structure, staging/env.hcl
└── production/                   # same structure, production/env.hcl
```

Each per-module `terragrunt.hcl` is a thin file that `include`s the root (for
state + provider) and the matching `_envcommon` file (for the module source,
dependencies, and inputs). All environment-specific differences live in
`env.hcl` — the unit files are identical across environments.

## Remote state

The root configures an S3 backend with DynamoDB locking. State is keyed per
environment and module (`<env>/<module>/terraform.tfstate`). The state bucket
(`audio-toolbox-tfstate-<account-id>-<region>`) and lock table
(`audio-toolbox-tflock`) are created automatically by Terragrunt on first run if
they do not already exist.

Because the bucket name and provider `allowed_account_ids` are derived from
`get_aws_account_id()`, valid AWS credentials must be present for **any**
Terragrunt command (including `plan`/`validate`), not just `apply`.

## Dependency graph

```
networking ──┬─────────────► alb ──┐
             │                      │
             └──────────────► ecs ◄─┤
ecr ────────────────────────► ecs ◄─┘
```

- `alb` consumes the VPC ID, public subnets, and ALB security group from
  `networking`.
- `ecs` consumes the private subnets and task security group from `networking`,
  the repository URL from `ecr`, and the target group ARN from `alb`.

`dependency` blocks include `mock_outputs` for `validate`/`plan`, so the whole
stack can be planned before anything is applied.

## Per-environment sizing

| | dev | staging | production |
|---|-----|---------|------|
| VPC CIDR | `10.0.0.0/16` | `10.1.0.0/16` | `10.2.0.0/16` |
| NAT gateways | single | single | one per AZ |
| Task CPU / memory | 256 / 512 | 512 / 1024 | 1024 / 2048 |
| Desired / min / max tasks | 1 / 1 / 2 | 2 / 2 / 4 | 3 / 3 / 10 |
| Image tag | `latest` | `staging` | `stable` |
| ECR tag mutability | MUTABLE | MUTABLE | IMMUTABLE |

All tasks run on the **ARM64 (Graviton)** Fargate runtime; "small vs larger" is
expressed through task CPU/memory and the autoscaling bounds.

## Usage

Prerequisites: `terraform`, `terragrunt`, and AWS credentials for the target
account.

```sh
# Plan or apply the whole stack for an environment:
cd iac/terragrunt/dev
terragrunt run-all plan
terragrunt run-all apply

# Work on a single module:
cd iac/terragrunt/dev/networking
terragrunt apply

# Tear an environment down (destroys in reverse dependency order):
cd iac/terragrunt/dev
terragrunt run-all destroy
```

Swap `dev` for `staging` or `production` to target another environment.
