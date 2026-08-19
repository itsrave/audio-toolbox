# Infrastructure

Terraform modules live under [`iac/terraform/`](../iac/terraform/); Terragrunt
wires them per environment under [`iac/terragrunt/`](../iac/terragrunt/). The
full target design (monitoring, Helm, ArgoCD, CI/CD) is in
[`../PROJECT.md`](../PROJECT.md); this page documents only what is built.

All modules pin `terraform ~> 1.15` and the `hashicorp/aws ~> 6.0` provider.

## Modules

### `networking`

[`iac/terraform/modules/networking/`](../iac/terraform/modules/networking/) — the
VPC foundation the rest of the platform builds on. It provisions:

- a VPC with configurable DNS support/hostnames,
- public and private subnets across two or more availability zones,
- an internet gateway and public route table,
- NAT gateways (one per zone, or a single shared gateway via
  `single_nat_gateway`) with per-zone private route tables,
- an ALB security group (inbound on `alb_ingress_ports` from
  `alb_ingress_cidr_blocks`) and an ECS task security group (inbound on
  `container_port` from the ALB security group only).

Subnets, route tables, NAT gateways, and EIPs are keyed by availability zone
name through `for_each`, so changing the zone set never reshuffles the
addresses of unrelated resources. Every input is a variable — nothing is
hardcoded except the semantic `0.0.0.0/0` default-route destination.

Outputs expose the VPC ID and CIDR, public/private subnet IDs (as ordered lists
and as zone-keyed maps), NAT and internet gateway IDs, and the two security
group IDs, for consumption by the ECS, ALB, and ECR modules.

See the module [`README.md`](../iac/terraform/modules/networking/README.md) for
the full input/output contract and the
[`examples/minimal`](../iac/terraform/modules/networking/examples/minimal/)
fixture.

### `ecr`

[`iac/terraform/modules/ecr/`](../iac/terraform/modules/ecr/) — the container
registry for the service image. Scan-on-push is enabled by default, and a
lifecycle policy keeps only the `max_image_count` (default 10) most recent
images. Encryption defaults to `AES256`, with an opt-in `KMS` mode. Outputs the
repository ARN, URL, name, and registry ID.

### `alb`

[`iac/terraform/modules/alb/`](../iac/terraform/modules/alb/) — the public
entrypoint. It creates an application load balancer, a target group of type
`ip` (for Fargate tasks) health-checking `/health`, and listeners: an HTTP
listener always, plus an HTTPS listener when `certificate_arn` is supplied (the
HTTP listener then redirects to it by default). It consumes the `networking`
module's `vpc_id`, `public_subnet_ids`, and `alb_security_group_id`, and outputs
the ALB ARN and DNS name plus the `target_group_arn` the ECS service registers
against.

### `ecs`

[`iac/terraform/modules/ecs/`](../iac/terraform/modules/ecs/) — the Fargate
service. It creates an ECS cluster, a task definition on the **ARM64 (Graviton)**
Fargate runtime, a service behind the ALB target group (deployment circuit
breaker with rollback enabled), execution/task IAM roles, a CloudWatch log
group, and optional CPU/memory autoscaling. Task size is set by `cpu`/`memory`
and the fleet by `desired_count` plus the autoscaling bounds. It consumes the
`ecr` repository URL, the `networking` private subnets and task security group,
and the `alb` target group ARN.

## Terragrunt

[`iac/terragrunt/`](../iac/terragrunt/) wires the four modules into `dev`,
`staging`, and `production` stacks. The root `terragrunt.hcl` configures the S3 +
DynamoDB remote state and generates the AWS provider; `_envcommon/` holds one
file per module (source, `dependency` blocks, and inputs); each `env.hcl` holds
the environment's region, CIDRs, and compute sizing (dev is smallest, production
largest). Running `terragrunt run-all apply` in an environment folder deploys
the whole stack in dependency order. See the Terragrunt
[`README.md`](../iac/terragrunt/README.md) for the layout, dependency graph, and
sizing table.

## Helm chart

[`helm/audio-toolbox/`](../helm/audio-toolbox/) packages the same service for a
Kubernetes cluster: a Deployment (probing `/health`), a Service, an optional
Ingress, a CPU-based HorizontalPodAutoscaler (default 70%), and a ConfigMap for
non-secret config. `values-dev.yaml` / `values-prod.yaml` override the image
tag, replica count, and resource limits. This is a **separate deployment path**
— the CD pipelines above run the container on **ECS Fargate**, not Kubernetes —
provided for clusters that prefer Helm. See the chart
[`README.md`](../helm/audio-toolbox/README.md). Lint it with
`helm lint helm/audio-toolbox`.

## Working with the modules

The AWS provider is not vendored, so `terraform init` (which downloads it from
the registry) is required before `validate`/`plan`. Formatting is checked
offline across all modules:

```sh
terraform -chdir=iac/terraform fmt -check -recursive
```
