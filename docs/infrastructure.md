# Infrastructure

Terraform modules live under [`iac/terraform/`](../iac/terraform/); Terragrunt
wires them per environment under [`iac/terragrunt/`](../iac/terragrunt/); the
Helm chart and ArgoCD GitOps manifests are documented lower down. The full
target design (monitoring, CI/CD) is in [`../PROJECT.md`](../PROJECT.md); this
page documents only what is built.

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
- subnet tags for AWS Load Balancer Controller discovery (the controller creates
  and owns the load balancer security groups itself),
- **VPC flow logs** to CloudWatch Logs (on by default via `enable_flow_logs`),
  with a dedicated IAM role and a retention-bounded log group, for network
  auditing and forensics.

Subnets, route tables, NAT gateways, and EIPs are keyed by availability zone
name through `for_each`, so changing the zone set never reshuffles the
addresses of unrelated resources. Every input is a variable — nothing is
hardcoded except the semantic `0.0.0.0/0` default-route destination.

Outputs expose the VPC ID and CIDR, public/private subnet IDs (as ordered lists
and as zone-keyed maps), and the NAT and internet gateway IDs; `eks` and `alb`
consume the private subnets and the VPC ID.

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
`kube-proxy`, `coredns` pinned to one replica). `vpc-cni` runs with **prefix
delegation** and the node group's kubelet `--max-pods` is raised to match
(`node_max_pods`, default 110), so pod count is no longer capped by the ENI-based
ceiling (~11 on `t4g.small`). Memory is the remaining limit, which is why every
environment runs `t4g.medium` (4 GiB) nodes. Node
sizing comes from `node_instance_types`, `node_capacity_type` (on-demand/spot),
and the desired/min/max node counts. It consumes only the `networking` private
subnets.

Baseline hardening is built in: **control-plane logs** (`api`, `audit`,
`authenticator`, `controllerManager`, `scheduler`) ship to a retention-bounded
CloudWatch log group (`cluster_log_types` / `cluster_log_retention_days`); the
node group runs from a **launch template** that **requires IMDSv2** (hop limit 1,
closing the pod→node-credential SSRF path) and **encrypts the root EBS volume**;
and **etcd secrets envelope-encryption** with a dedicated rotating KMS key is
available via `enable_secrets_encryption` (off by default, **on in production**).
The Kubernetes API endpoint is still **public by default**
(`endpoint_public_access = true`, `public_access_cidrs = ["0.0.0.0/0"]`) — the
variable descriptions flag this; restrict `public_access_cidrs` to your
operator/CI ranges (or go private-endpoint) before any non-test use.

Because `authentication_mode = API`, only the **creating principal** (the
GitHub Actions deploy role) starts with cluster access, so `aws eks
update-kubeconfig` / `task kubeconfig` alone yields `Unauthorized` for anyone
else. Grant additional IAM principals cluster-admin (an EKS access entry +
`AmazonEKSClusterAdminPolicy`) by listing their ARNs in
`cluster_admin_principal_arns`. Terragrunt reads them from the
`CLUSTER_ADMIN_PRINCIPAL_ARNS` environment variable (a JSON list), which CD takes
from the GitHub Environment variable of the same name; they stay out of git
because the ARNs contain the account ID. See [`../SETUP.md`](../SETUP.md).

The module now creates the cluster's **IAM OIDC provider** (IRSA), so service
accounts can assume IAM roles — the AWS Load Balancer Controller (the `alb`
module) is the first consumer. `oidc_provider_arn` and `oidc_issuer_url` are
exported for it. The app itself is deployed separately via the
[Helm chart](../helm/audio-toolbox/) — the module provisions the cluster, not
the workload. It still omits a cluster autoscaler; add that when the cluster
graduates past testing.

### `alb` — AWS Load Balancer Controller

[`iac/terraform/modules/alb/`](../iac/terraform/modules/alb/) installs the
**AWS Load Balancer Controller** (replacing the old ECS-era static `aws_lb`).
The controller watches `Ingress` objects with `ingressClassName: alb` and
provisions/reconciles real ALBs for them; without it such an Ingress never gets
an address. The module creates the IRSA role (trusting the `eks` OIDC provider
for the `kube-system/aws-load-balancer-controller` service account), attaches
the upstream IAM policy ([`iam-policy.json`](../iac/terraform/modules/alb/iam-policy.json)),
and installs the controller Helm chart. It configures the `helm` provider itself
via `aws eks get-token`, so the Terragrunt stack needs no extra provider wiring.
It depends on `eks` (cluster + OIDC) and `networking` (VPC + the subnet
discovery tags `kubernetes.io/role/elb` / `internal-elb`). See the module
[`README.md`](../iac/terraform/modules/alb/README.md).

### `secrets` — Secrets Manager + IRSA

[`iac/terraform/modules/secrets/`](../iac/terraform/modules/secrets/) is the
scaffolding for the app's **future** secret needs — the service has none today.
It creates a Secrets Manager secret (`audio-toolbox-<env>/app`, encrypted with
the AWS-managed key by default or an opt-in customer-managed KMS key) and a
least-privilege **IRSA** role (`audio-toolbox-<env>-secrets-reader`) that trusts
**only** the app's service account and can `GetSecretValue`/`DescribeSecret` on
that one secret ARN. Terraform owns the secret's metadata, never its value —
values are put out-of-band so plaintext stays out of state and git. Rotation is
wired but disabled until a rotatable credential exists. It depends on `eks` for
the OIDC provider. The full workflow for adding a secret, granting the pod
access, reading it from the app, and enabling rotation is in
[`secrets.md`](secrets.md); see the module
[`README.md`](../iac/terraform/modules/secrets/README.md).

## Terragrunt

[`iac/terragrunt/`](../iac/terragrunt/) wires the `networking`, `ecr`, `eks`,
`alb`, and `secrets` modules into `dev`, `staging`, and `production` stacks. The root `terragrunt.hcl`
configures the S3 + DynamoDB remote state and generates the AWS provider;
`_envcommon/` holds one file per module (source, `dependency` blocks, and
inputs); each `env.hcl` holds the environment's region, CIDRs, and node sizing.
Every environment — production included — is currently the same minimal,
test-grade EKS cluster. Running `terragrunt run --all -- apply` in an environment
folder deploys the whole stack in dependency order. See the Terragrunt
[`README.md`](../iac/terragrunt/README.md) for the layout, dependency graph, and
sizing table.

## Helm chart

[`helm/audio-toolbox/`](../helm/audio-toolbox/) is how the app is deployed onto
the `eks` cluster: a Deployment (probing `/health`), a Service, an optional
Ingress, a CPU-based HorizontalPodAutoscaler (default 70%), a
PodDisruptionBudget, and a ConfigMap for non-secret config. Replicas spread
across zones and nodes by default (`defaultTopologySpread`); the PDB keeps one
pod serving through voluntary disruptions and is disabled in single-replica dev.
`values-dev.yaml`, `values-staging.yaml` and `values-prod.yaml` override the
image tag, replica count, and resource limits (1Gi memory everywhere, since one
analysis peaks near 660 MiB). All three overlays enable an internet-facing ALB
Ingress (`scheme: internet-facing`, `target-type: ip`, health check `/health`,
HTTP only), provisioned by the AWS Load Balancer Controller from the `alb`
stack. The Ingress must not
be enabled on a cluster without that controller — it never gets an address,
stays `Progressing`, and hangs `argocd app wait --health`. Terragrunt provisions
the cluster; the chart is applied separately:

```sh
aws eks update-kubeconfig --name audio-toolbox-dev --region eu-west-1
helm upgrade --install audio-toolbox helm/audio-toolbox \
  -f helm/audio-toolbox/values-dev.yaml \
  --set image.repository=<account>.dkr.ecr.eu-west-1.amazonaws.com/audio-toolbox-dev
```

See the chart [`README.md`](../helm/audio-toolbox/README.md); lint it with
`helm lint helm/audio-toolbox`.

> All three CD workflows (`cd-dev`, `cd-staging`, `cd-production`) deploy the
> chart to EKS through Argo CD (see below), not with a direct `helm upgrade`.

## GitOps (ArgoCD)

[`argocd/`](../argocd/) declares how ArgoCD reconciles the chart onto the
cluster, so deployments are driven from git rather than an out-of-band `helm
upgrade`:

- `project.yaml` — an `AppProject` (`audio-toolbox`) that scopes the three
  Applications to the `audio-toolbox-dev` / `-staging` / `-prod` namespaces,
  restricts sources to this repo, and whitelists exactly the resource kinds the
  chart renders (Deployment, Service, ConfigMap, ServiceAccount, HPA,
  PodDisruptionBudget, Ingress).
- `application-dev.yaml` — deploys `helm/audio-toolbox` with
  `values.yaml` + `values-dev.yaml` into `audio-toolbox-dev`. `automated` sync
  with `prune` and `selfHeal`, so every push to `main` is reconciled and drift
  is corrected without intervention.
- `application-staging.yaml` — the chart with `values-staging.yaml` into
  `audio-toolbox-staging`. Like production it has **no** `automated` block, so it
  changes only when the tag-triggered `cd-staging` pipeline syncs it — stable
  between releases.
- `application-prod.yaml` — the same chart with `values-prod.yaml` into
  `audio-toolbox-prod`, also **without** an `automated` block: production waits
  for a manual sync (prune/self-heal still run as part of that sync).

All three Applications set `CreateNamespace=true`, so the target namespace is
created on first sync.

### Bootstrapped by CD

The CD pipelines install Argo CD and register these Applications for you — you
do not apply them by hand. After building the image and running
`terragrunt apply`, each of `cd-dev`, `cd-staging`, and `cd-production`:

1. `aws eks update-kubeconfig` for the environment's cluster (the deploy role
   created the cluster, so it holds the bootstrap cluster-admin access entry).
2. Install or upgrade Argo CD (`ARGOCD_VERSION`) in the `argocd` namespace —
   idempotent, so re-runs just reconcile it.
3. Register the chart repository credentials (`argocd repo add --upsert`) from
   the `ARGOCD_REPO_TOKEN` secret, so Argo CD can pull a **private** repo; the
   step is skipped when no token is set (public repo). See
   [`../SETUP.md`](../SETUP.md).
4. `kubectl apply` `project.yaml` and the environment's Application.
5. `argocd app set … -p image.repository=<ecr-repo> -p image.tag=<sha|version>`
   to point the chart at the freshly pushed image (staging and production also
   pass `--revision <version>`, so the chart is rendered from the release tag
   rather than from `main`), then `argocd app sync` /
   `argocd app wait`. The CLI runs in `--core` mode (talks to the Kubernetes API
   via the kubeconfig), so no `argocd-server` login is needed.

CD injects `image.repository`/`image.tag` as Helm parameters, which is why the
chart default `image.repository: audio-toolbox` is left as a harmless
placeholder. For **dev** the `argocd app sync` is belt-and-suspenders — the
Application's automated sync already rolls out the new SHA. For **staging** and
**production** the Application has no automated sync, so the tag-triggered (and,
for production, approved) pipeline step is the deliberate promotion.

To reconcile manually against a cluster that already runs Argo CD, the same
`kubectl apply -n argocd -f argocd/…` commands work; set `image.repository` to
the per-environment ECR repo
(`<account>.dkr.ecr.eu-west-1.amazonaws.com/audio-toolbox-<env>`) first, and add
the repo with `argocd repo add` if it is private.

## Monitoring (Prometheus, Grafana, Loki)

The observability stack is GitOps too — the [`argocd/monitoring/`](../argocd/monitoring/)
manifests, which the CD pipelines `kubectl apply` alongside the app Application,
so ArgoCD reconciles the stack into a dedicated `monitoring` namespace under its
own `AppProject`
([`argocd/monitoring/project.yaml`](../argocd/monitoring/project.yaml), which
permits the cluster-scoped resources these charts install):

- [`kube-prometheus-stack.yaml`](../argocd/monitoring/kube-prometheus-stack.yaml)
  — the upstream `kube-prometheus-stack` chart: Prometheus Operator, Prometheus,
  Grafana, and Alertmanager. Prometheus is configured with
  `serviceMonitorSelectorNilUsesHelmValues: false` (and the same for rules) so it
  discovers our `ServiceMonitor`/`PrometheusRule` cluster-wide; Grafana's sidecar
  loads dashboards from any namespace and gets a Loki datasource.
- [`loki.yaml`](../argocd/monitoring/loki.yaml) — the upstream
  `loki-stack` chart (single-binary Loki + Promtail). Promtail ships every pod's
  logs to Loki with no per-app config; Grafana's built-in Loki datasource makes
  them queryable alongside metrics.
- [`audio-toolbox.yaml`](../argocd/monitoring/audio-toolbox.yaml) —
  deploys the in-repo [`helm/monitoring`](../helm/monitoring/) chart, which is
  the only app-specific glue:
  - a **`ServiceMonitor`** scraping the audio-toolbox Service's `/metrics` across
    the three app namespaces,
  - a **`PrometheusRule`** with two alerts — `AudioToolboxHighErrorRate` (5xx
    ratio over 5%) and `AudioToolboxHighLatencyP95` (request p95 over 2s), both
    evaluated per namespace with a 5m window,
  - a **Grafana dashboard** (`ConfigMap` labelled `grafana_dashboard: "1"`)
    showing request rate, p95 latency, 5xx error rate, and analysis-duration p95,
    all derived from the app's `http_requests_total`,
    `http_request_duration_highr_seconds`, and `audio_analysis_duration_seconds`
    metrics. Latency uses the `highr` histogram (buckets up to 60 s): the
    per-handler `http_request_duration_seconds` stops at a 1 s bucket, so its p95
    can never exceed 1 s and a 2 s threshold on it would never fire.

The upstream chart versions in the two Applications are pinned; bump them with
`helm search repo <chart> --versions`. The stack Applications have automated
sync (`prune`/`selfHeal`); `monitoring-audio-toolbox` retries on first bootstrap
until the Operator's CRDs are established.

## Working with the modules

The AWS provider is not vendored, so `terraform init` (which downloads it from
the registry) is required before `validate`/`plan`. Formatting is checked
offline across all modules:

```sh
terraform -chdir=iac/terraform fmt -check -recursive
```
