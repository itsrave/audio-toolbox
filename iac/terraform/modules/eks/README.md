# eks

A deliberately **minimal** EKS cluster for running the service on Kubernetes —
sized for testing, not production. It creates:

- an EKS control plane (`authentication_mode = API`, the creating principal
  bootstrapped as cluster admin),
- the control-plane and node IAM roles with the AWS-managed policies EKS
  requires,
- one **managed node group** (small Graviton / ARM64 by default, on-demand or
  spot), in the subnets you pass,
- the core add-ons (`vpc-cni`, `kube-proxy`, `coredns`) — CoreDNS pinned to a
  single replica so a one-node cluster has no perpetually pending pod, and
  `vpc-cni` run with **prefix delegation** (paired with a raised `node_max_pods`)
  so a small node fits far more pods than its ENI-based default ceiling,
- optional extra cluster-admin access entries,
- baseline hardening: control-plane logs to a retention-bounded CloudWatch log
  group, a node launch template that **requires IMDSv2** and **encrypts the root
  volume**, and opt-in etcd secrets envelope-encryption
  (`enable_secrets_encryption`) with a dedicated rotating KMS key.

It intentionally leaves out anything not needed to stand a cluster up and talk
to it: no IRSA/OIDC IAM provider, no AWS Load Balancer Controller, no cluster
autoscaler, no observability add-ons. Add them when the test cluster graduates.

## Usage

```hcl
module "eks" {
  source = "../../modules/eks"

  name_prefix = "audio-toolbox-dev"
  subnet_ids  = module.networking.private_subnet_ids

  node_instance_types = ["t4g.small"]
  node_capacity_type  = "SPOT"
  node_desired_size   = 1
  node_min_size       = 1
  node_max_size       = 2
}
```

## Reaching the app

Provision the cluster with this module, then deploy the app with the Helm chart
under [`helm/audio-toolbox/`](../../../../helm/audio-toolbox/):

```sh
aws eks update-kubeconfig --name audio-toolbox-dev --region eu-west-1
helm upgrade --install audio-toolbox helm/audio-toolbox \
  -f helm/audio-toolbox/values-dev.yaml \
  --set image.repository=<account>.dkr.ecr.eu-west-1.amazonaws.com/audio-toolbox-dev
kubectl port-forward svc/audio-toolbox 8080:80
```

## Notes

- **`kubernetes_version` defaults to `null`**, which uses the EKS default
  (latest supported) version. Pin it to a specific minor (e.g. `"1.33"`) to lock
  upgrades.
- **`upgrade_policy.support_type = "STANDARD"`.** When a version leaves standard
  support, EKS upgrades the cluster instead of moving it to extended support,
  which bills the control plane at roughly six times the standard rate. Plan
  upgrades yourself before that date if you need control over timing.
- **`node_ami_type` must match the instance architecture.** The defaults pair
  `t4g` (Graviton) with `AL2023_ARM_64_STANDARD`; switch both together to run on
  x86.
- **`public_access_cidrs` defaults to `0.0.0.0/0`** for easy test access.
  Restrict it before any real use.
- **`node_max_pods` defaults to `110`**, which assumes the `vpc-cni` prefix
  delegation this module enables. If you ever disable prefix delegation, lower it
  to the instance's ENI-based limit (≈11 on `t4g.small`) or nodes will schedule
  pods they have no IPs for.
