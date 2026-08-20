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
  # can reach the cluster with kubectl/argocd. Optional per env (env.hcl); the
  # GitHub Actions deploy role already has admin as the cluster creator.
  cluster_admin_principal_arns = try(local.env.cluster_admin_principal_arns, [])

  # Envelope-encrypt Kubernetes secrets with a customer-managed KMS key. Opt-in
  # per env (env.hcl); recommended on for staging/production.
  enable_secrets_encryption = try(local.env.enable_secrets_encryption, false)
}
