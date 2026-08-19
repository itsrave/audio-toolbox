locals {
  environment = "dev"
  aws_region  = "eu-west-1"

  vpc_cidr_block = "10.0.0.0/16"
  availability_zones = {
    "eu-west-1a" = {
      public_subnet_cidr  = "10.0.0.0/24"
      private_subnet_cidr = "10.0.10.0/24"
    }
    "eu-west-1b" = {
      public_subnet_cidr  = "10.0.1.0/24"
      private_subnet_cidr = "10.0.11.0/24"
    }
  }
  single_nat_gateway = true

  ecr_image_tag_mutability = "MUTABLE"
  image_tag                = get_env("IMAGE_TAG", "latest")

  # Compute: small Graviton (ARM64) Fargate task.
  task_cpu      = 256
  task_memory   = 512
  desired_count = 1
  min_capacity  = 1
  max_capacity  = 2

  enable_container_insights = false
}
