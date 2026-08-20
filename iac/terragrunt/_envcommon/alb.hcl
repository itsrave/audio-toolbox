locals {
  project     = "audio-toolbox"
  env         = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  name_prefix = "${local.project}-${local.env.environment}"
  env_dir     = dirname(find_in_parent_folders("env.hcl"))
}

terraform {
  source = "${get_repo_root()}/iac/terraform/modules/alb"
}

dependency "networking" {
  config_path = "${local.env_dir}/networking"

  mock_outputs = {
    vpc_id = "vpc-mock0"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "destroy"]
}

dependency "eks" {
  config_path = "${local.env_dir}/eks"

  mock_outputs = {
    cluster_name                       = "audio-toolbox-mock"
    cluster_endpoint                   = "https://mock.eks.amazonaws.com"
    cluster_certificate_authority_data = "bW9jaw=="
    oidc_provider_arn                  = "arn:aws:iam::000000000000:oidc-provider/mock"
    oidc_issuer_url                    = "https://oidc.eks.eu-west-1.amazonaws.com/id/MOCK"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "destroy"]
}

inputs = {
  name_prefix  = local.name_prefix
  cluster_name = dependency.eks.outputs.cluster_name
  vpc_id       = dependency.networking.outputs.vpc_id

  cluster_endpoint                   = dependency.eks.outputs.cluster_endpoint
  cluster_certificate_authority_data = dependency.eks.outputs.cluster_certificate_authority_data
  oidc_provider_arn                  = dependency.eks.outputs.oidc_provider_arn
  oidc_issuer_url                    = dependency.eks.outputs.oidc_issuer_url
}
