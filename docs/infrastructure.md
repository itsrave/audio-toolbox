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

### `eks`

[`iac/terraform/modules/eks/`](../iac/terraform/modules/eks/) — a deliberately
**minimal, test-grade** Kubernetes cluster. It creates an EKS control plane
(`authentication_mode = API`, the creating principal bootstrapped as cluster
admin), the control-plane and node IAM roles, one **managed node group** on
small **Graviton (ARM64)** instances, and the core add-ons (`vpc-cni`,
`kube-proxy`, `coredns` pinned to one replica). Node sizing comes from
`node_instance_types`, `node_capacity_type` (on-demand/spot), and the
desired/min/max node counts. It consumes only the `networking` private subnets.
The app is deployed onto the cluster separately, with the
[Helm chart](../helm/audio-toolbox/) — the module provisions the cluster, not
the workload. It intentionally omits IRSA, the AWS Load Balancer Controller, and
a cluster autoscaler; add those when the cluster graduates past testing.

### `alb` (unwired)

[`iac/terraform/modules/alb/`](../iac/terraform/modules/alb/) — an application
load balancer with an `ip` target group health-checking `/health`. It was built
for the ECS deployment and is **no longer part of any environment stack** now
that the app runs on EKS; the module is kept on disk for reference or a future
ALB Ingress. Reach the service via `kubectl port-forward` or a
`Service type=LoadBalancer` in the meantime.

## Terragrunt

[`iac/terragrunt/`](../iac/terragrunt/) wires the `networking`, `ecr`, and `eks`
modules into `dev`, `staging`, and `production` stacks. The root `terragrunt.hcl`
configures the S3 + DynamoDB remote state and generates the AWS provider;
`_envcommon/` holds one file per module (source, `dependency` blocks, and
inputs); each `env.hcl` holds the environment's region, CIDRs, and node sizing.
Every environment — production included — is currently the same minimal,
test-grade EKS cluster. Running `terragrunt run-all apply` in an environment
folder deploys the whole stack in dependency order. See the Terragrunt
[`README.md`](../iac/terragrunt/README.md) for the layout, dependency graph, and
sizing table.

## Helm chart

[`helm/audio-toolbox/`](../helm/audio-toolbox/) is how the app is deployed onto
the `eks` cluster: a Deployment (probing `/health`), a Service, an optional
Ingress, a CPU-based HorizontalPodAutoscaler (default 70%), and a ConfigMap for
non-secret config. `values-dev.yaml` / `values-prod.yaml` override the image
tag, replica count, and resource limits. Terragrunt provisions the cluster; the
chart is applied separately:

```sh
aws eks update-kubeconfig --name audio-toolbox-dev --region eu-west-1
helm upgrade --install audio-toolbox helm/audio-toolbox \
  -f helm/audio-toolbox/values-dev.yaml \
  --set image.repository=<account>.dkr.ecr.eu-west-1.amazonaws.com/audio-toolbox-dev
```

See the chart [`README.md`](../helm/audio-toolbox/README.md); lint it with
`helm lint helm/audio-toolbox`.

> The CD workflows (`cd-dev`/`cd-staging`/`cd-production`) still target the old
> **ECS** service and have not been rewired to deploy the chart to EKS — they
> will need updating (or replacing with a `helm upgrade` step) before they work
> against this stack.

## Working with the modules

The AWS provider is not vendored, so `terraform init` (which downloads it from
the registry) is required before `validate`/`plan`. Formatting is checked
offline across all modules:

```sh
terraform -chdir=iac/terraform fmt -check -recursive
```
