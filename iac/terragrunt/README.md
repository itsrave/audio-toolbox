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
│   └── eks.hcl
├── dev/
│   ├── env.hcl             # environment values (region, CIDRs, node sizing)
│   ├── networking/terragrunt.hcl
│   ├── ecr/terragrunt.hcl
│   └── eks/terragrunt.hcl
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
networking ──────────────► eks
ecr        (independent; consumed by the app at deploy time, not by eks)
```

- `eks` consumes the private subnets from `networking` for the control-plane
  ENIs and the managed node group.
- `ecr` stands alone. The image is pulled by the app when it's deployed to the
  cluster (via the Helm chart), not wired into the cluster by Terragrunt.

`dependency` blocks include `mock_outputs` for `validate`/`plan`, so the whole
stack can be planned before anything is applied.

> The `alb` and `ecs` modules were dropped from the stack when the app moved to
> EKS. The `alb` module still exists under `../terraform/modules/` (unwired); the
> `ecs` module was removed. Reach the app via `kubectl port-forward` or a
> `Service type=LoadBalancer` for now; add an ALB Ingress later if needed.

## Per-environment sizing

| | dev | staging | production |
|---|-----|---------|------|
| VPC CIDR | `10.0.0.0/16` | `10.1.0.0/16` | `10.2.0.0/16` |
| NAT gateways | single | single | single (test-reduced) |
| Node instance type | `t4g.small` | `t4g.small` | `t4g.small` |
| Capacity type | SPOT | SPOT | ON_DEMAND |
| Desired / min / max nodes | 1 / 1 / 2 | 1 / 1 / 2 | 2 / 2 / 3 |
| ECR tag mutability | MUTABLE | MUTABLE | IMMUTABLE |

This is a deliberately **minimal, test-grade** cluster in every environment
(including production). Nodes are small **Graviton (ARM64)** instances; the
Kubernetes version is left at the EKS default (pin `kubernetes_version` in
`env.hcl` to lock it).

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
