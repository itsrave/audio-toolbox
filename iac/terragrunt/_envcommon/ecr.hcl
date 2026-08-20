locals {
  project     = "audio-toolbox"
  env         = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  name_prefix = "${local.project}-${local.env.environment}"
}

terraform {
  source = "${get_repo_root()}/iac/terraform/modules/ecr"
}

inputs = {
  repository_name      = local.name_prefix
  image_tag_mutability = local.env.ecr_image_tag_mutability
  max_image_count      = 10
  force_delete         = true
}
