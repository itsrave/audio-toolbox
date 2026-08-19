locals {
  project        = "audio-toolbox"
  container_port = 8000
  env            = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  name_prefix    = "${local.project}-${local.env.environment}"
  env_dir        = dirname(find_in_parent_folders("env.hcl"))
}

terraform {
  source = "${get_repo_root()}/iac/terraform/modules/alb"
}

dependency "networking" {
  config_path = "${local.env_dir}/networking"

  mock_outputs = {
    vpc_id                = "vpc-mock"
    public_subnet_ids     = ["subnet-mock0", "subnet-mock1"]
    alb_security_group_id = "sg-mock"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

inputs = {
  name_prefix        = local.name_prefix
  vpc_id             = dependency.networking.outputs.vpc_id
  subnet_ids         = dependency.networking.outputs.public_subnet_ids
  security_group_ids = [dependency.networking.outputs.alb_security_group_id]

  target_port       = local.container_port
  health_check_path = "/health"
}
