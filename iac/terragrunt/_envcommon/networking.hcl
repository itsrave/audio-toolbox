locals {
  project     = "audio-toolbox"
  env         = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  name_prefix = "${local.project}-${local.env.environment}"
}

terraform {
  source = "${get_repo_root()}/iac/terraform/modules/networking"
}

inputs = {
  name_prefix        = local.name_prefix
  vpc_cidr_block     = local.env.vpc_cidr_block
  availability_zones = local.env.availability_zones
  single_nat_gateway = local.env.single_nat_gateway
}
