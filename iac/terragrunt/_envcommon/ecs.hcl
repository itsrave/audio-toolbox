locals {
  project        = "audio-toolbox"
  container_port = 8000
  env            = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  name_prefix    = "${local.project}-${local.env.environment}"
  env_dir        = dirname(find_in_parent_folders("env.hcl"))
}

terraform {
  source = "${get_repo_root()}/iac/terraform/modules/ecs"
}

dependency "networking" {
  config_path = "${local.env_dir}/networking"

  mock_outputs = {
    private_subnet_ids          = ["subnet-mock0", "subnet-mock1"]
    ecs_tasks_security_group_id = "sg-mock"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

dependency "ecr" {
  config_path = "${local.env_dir}/ecr"

  mock_outputs = {
    repository_url = "000000000000.dkr.ecr.${local.env.aws_region}.amazonaws.com/${local.name_prefix}"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

dependency "alb" {
  config_path = "${local.env_dir}/alb"

  mock_outputs = {
    target_group_arn = "arn:aws:elasticloadbalancing:${local.env.aws_region}:000000000000:targetgroup/mock/0000000000000000"
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

inputs = {
  name_prefix     = local.name_prefix
  container_image = "${dependency.ecr.outputs.repository_url}:${local.env.image_tag}"
  container_port  = local.container_port

  subnet_ids         = dependency.networking.outputs.private_subnet_ids
  security_group_ids = [dependency.networking.outputs.ecs_tasks_security_group_id]
  target_group_arn   = dependency.alb.outputs.target_group_arn

  cpu           = local.env.task_cpu
  memory        = local.env.task_memory
  desired_count = local.env.desired_count

  enable_autoscaling       = true
  autoscaling_min_capacity = local.env.min_capacity
  autoscaling_max_capacity = local.env.max_capacity

  enable_container_insights = local.env.enable_container_insights
}
