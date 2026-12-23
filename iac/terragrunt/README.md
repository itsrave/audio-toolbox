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
│   ├── eks.hcl
│   ├── alb.hcl
│   └── secrets.hcl
├── dev/
│   ├── env.hcl             # environment values (region, CIDRs, node sizing)
│   ├── networking/terragrunt.hcl
│   ├── ecr/terragrunt.hcl
│   ├── eks/terragrunt.hcl
│   ├── alb/terragrunt.hcl
│   └── secrets/terragrunt.hcl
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
Terragrunt command (including `plan`/`validate`), not just `apply`. For the same
reason `allowed_account_ids` always matches the current credentials and does not
guard against a wrong-account role.

## Dependency graph

```
networking ──┬──► eks ──┬──► alb       (AWS Load Balancer Controller)
             └──────────┴──► alb       (VPC id + subnet discovery tags)
                         └──► secrets   (OIDC provider for the IRSA reader role)
ecr          (independent; consumed by the app at deploy time, not by eks)
```

- `eks` consumes the private subnets from `networking` for the control-plane
  ENIs and the managed node group.
- `alb` consumes the cluster (name/endpoint/CA/OIDC) from `eks` and the VPC from
  `networking`, and installs the AWS Load Balancer Controller so `alb` Ingresses
  provision real load balancers.
- `secrets` consumes the cluster OIDC provider from `eks` to scope the
  least-privilege IRSA role that reads the app's Secrets Manager secret.
- `ecr` stands alone. The image is pulled by the app when it's deployed to the
  cluster (via the Helm chart), not wired into the cluster by Terragrunt.

`dependency` blocks include `mock_outputs` for `validate`/`plan`, so the whole
stack can be planned before anything is applied.

> The old ECS-era `ecs` module was removed when the app moved to EKS; the `alb`
> module slot was repurposed from a static `aws_lb` into the AWS Load Balancer
> Controller install.

## Per-environment sizing

| | dev | staging | production |
|---|-----|---------|------|
| VPC CIDR | `10.0.0.0/16` | `10.1.0.0/16` | `10.2.0.0/16` |
| NAT gateways | single | single | single (test-reduced) |
| Node instance type | `t4g.medium` | `t4g.medium` | `t4g.medium` |
| Capacity type | SPOT | SPOT | ON_DEMAND |
| Desired / min / max nodes | 1 / 1 / 2 | 1 / 1 / 2 | 2 / 2 / 3 |
| ECR tag mutability | MUTABLE | MUTABLE | IMMUTABLE |
| Secret recovery window | 0 days | 0 days | 30 days |

This is a deliberately **minimal, test-grade** cluster in every environment
(including production). Nodes are **Graviton (ARM64)** `t4g.medium` (4 GiB):
a 2 GiB `t4g.small` cannot hold Argo CD, the monitoring stack and the app
together. There is no cluster autoscaler, so `max` nodes is only an upper bound
for manual scaling. The Kubernetes version is left at the EKS default (pin
`kubernetes_version` in `env.hcl` to lock it); the cluster's upgrade policy is
`STANDARD`, so it never moves to paid extended support.

Extra cluster-admin principals come from the `CLUSTER_ADMIN_PRINCIPAL_ARNS`
environment variable (JSON list), not from `env.hcl`; see
[`../../SETUP.md`](../../SETUP.md).

## Usage

Prerequisites: `terraform`, `terragrunt`, and AWS credentials for the target
account.

```sh
# Plan or apply the whole stack for an environment:
cd iac/terragrunt/dev
terragrunt run --all -- plan
terragrunt run --all -- apply

# Work on a single module:
cd iac/terragrunt/dev/networking
terragrunt apply

# Tear an environment down (destroys in reverse dependency order):
cd iac/terragrunt/dev
terragrunt run --all -- destroy
```

Swap `dev` for `staging` or `production` to target another environment.
