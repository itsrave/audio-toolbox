locals {
  environment = "staging"
  aws_region  = "eu-west-1"

  vpc_cidr_block = "10.1.0.0/16"
  availability_zones = {
    "eu-west-1a" = {
      public_subnet_cidr  = "10.1.0.0/24"
      private_subnet_cidr = "10.1.10.0/24"
    }
    "eu-west-1b" = {
      public_subnet_cidr  = "10.1.1.0/24"
      private_subnet_cidr = "10.1.11.0/24"
    }
  }
  single_nat_gateway = true

  ecr_image_tag_mutability = "MUTABLE"
  image_tag                = get_env("IMAGE_TAG", "staging")

  # Compute: mid-size Graviton (ARM64) Fargate task.
  task_cpu      = 512
  task_memory   = 1024
  desired_count = 2
  min_capacity  = 2
  max_capacity  = 4

  enable_container_insights = true
}
