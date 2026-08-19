# alb — AWS Load Balancer Controller

Installs the [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/)
into an EKS cluster and wires up the IAM it needs. With the controller running,
a Kubernetes `Ingress` with `ingressClassName: alb` provisions a real
application load balancer; without it such an Ingress never gets an address.

> Renamed in spirit, not on disk: this module slot previously held a static
> `aws_lb` built for the ECS deployment. On EKS the controller creates and
> reconciles ALBs dynamically from `Ingress` objects, so the static resources
> were replaced by this controller install.

## What it creates

| Resource | Purpose |
| --- | --- |
| `aws_iam_policy` | The controller's permissions ([`iam-policy.json`](iam-policy.json), the upstream v2 policy). |
| `aws_iam_role` | IRSA role assumed by the `kube-system/aws-load-balancer-controller` service account. |
| `helm_release` | The controller chart from `https://aws.github.io/eks-charts`. |

The IRSA trust is scoped to the cluster's OIDC provider and the controller's
service account (`sub` = `system:serviceaccount:<namespace>:<service_account_name>`,
`aud` = `sts.amazonaws.com`).

## Prerequisites

- The **`eks`** module, which now creates the IAM OIDC provider and exposes
  `oidc_provider_arn` / `oidc_issuer_url` and the cluster connection outputs.
- The **`networking`** module tags public subnets with `kubernetes.io/role/elb`
  and private subnets with `kubernetes.io/role/internal-elb`, plus
  `kubernetes.io/cluster/<name>=shared`, so the controller auto-discovers where
  to place load balancers.

## Providers

Besides `aws`, this module configures the `helm` provider itself (via
`aws eks get-token` exec auth) from the cluster connection inputs, so the
Terragrunt stack does not need to generate a Kubernetes/Helm provider.

## Inputs

`name_prefix`, `cluster_name`, `cluster_endpoint`,
`cluster_certificate_authority_data`, `oidc_provider_arn`, `oidc_issuer_url`,
and `vpc_id` are required (all wired from the `eks` and `networking` outputs in
Terragrunt). `namespace` (`kube-system`), `service_account_name`
(`aws-load-balancer-controller`), `chart_version`, and `tags` have defaults.

## Ingress annotations

Once installed, annotate the app's Ingress (see `helm/audio-toolbox`):

```yaml
alb.ingress.kubernetes.io/scheme: internet-facing
alb.ingress.kubernetes.io/target-type: ip
alb.ingress.kubernetes.io/healthcheck-path: /health
alb.ingress.kubernetes.io/listen-ports: '[{"HTTP":80}]'
```

`target-type: ip` registers pod IPs directly (the VPC CNI gives pods routable
addresses), which is the recommended mode on EKS.
