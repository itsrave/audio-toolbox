locals {
  project     = "audio-toolbox"
  env         = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  name_prefix = "${local.project}-${local.env.environment}"
  env_dir     = dirname(find_in_parent_folders("env.hcl"))
}

terraform {
  source = "${get_repo_root()}/iac/terraform/modules/eks"
}

dependency "networking" {
  config_path = "${local.env_dir}/networking"

  mock_outputs = {
    private_subnet_ids = ["subnet-mock0", "subnet-mock1"]
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "destroy"]
}

inputs = {
  name_prefix        = local.name_prefix
  kubernetes_version = local.env.kubernetes_version
  subnet_ids         = dependency.networking.outputs.private_subnet_ids

  node_instance_types = local.env.node_instance_types
  node_capacity_type  = local.env.node_capacity_type
  node_desired_size   = local.env.node_desired_size
  node_min_size       = local.env.node_min_size
  node_max_size       = local.env.node_max_size

  # Extra IAM principals granted cluster-admin via EKS access entries, so people
  # can reach the cluster with kubectl/argocd. A JSON list in the
  # CLUSTER_ADMIN_PRINCIPAL_ARNS env var (a GitHub Environment variable in CD),
  # kept out of git because the ARNs carry the account ID. The deploy role is
  # already admin as the cluster creator. An unset or empty variable removes
  # existing extra entries on the next apply.
  cluster_admin_principal_arns = jsondecode(coalesce(get_env("CLUSTER_ADMIN_PRINCIPAL_ARNS", ""), "[]"))

  # Envelope-encrypt Kubernetes secrets with a customer-managed KMS key. Opt-in
  # per env (env.hcl); recommended on for staging/production.
  enable_secrets_encryption = try(local.env.enable_secrets_encryption, false)
}
