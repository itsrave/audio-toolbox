locals {
  project = "audio-toolbox"

  container_port = 8000

  env_vars    = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  env         = local.env_vars.locals
  environment = local.env.environment
  aws_region  = local.env.aws_region

  account_id  = get_aws_account_id()
  name_prefix = "${local.project}-${local.environment}"

  state_bucket = "${local.project}-tfstate-${local.account_id}-${local.aws_region}"
  lock_table   = "${local.project}-tflock"
}

remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket         = local.state_bucket
    key            = "${local.environment}/${basename(get_terragrunt_dir())}/terraform.tfstate"
    region         = local.aws_region
    encrypt        = true
    dynamodb_table = local.lock_table
  }
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"

  contents = <<-EOF
    provider "aws" {
      region              = "${local.aws_region}"
      allowed_account_ids = ["${local.account_id}"]

      default_tags {
        tags = {
          Project     = "${local.project}"
          Environment = "${local.environment}"
          ManagedBy   = "terragrunt"
        }
      }
    }
  EOF
}
