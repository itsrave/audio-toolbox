locals {
  environment = "production"
  aws_region  = "eu-west-1"

  vpc_cidr_block = "10.2.0.0/16"
  availability_zones = {
    "eu-west-1a" = {
      public_subnet_cidr  = "10.2.0.0/24"
      private_subnet_cidr = "10.2.10.0/24"
    }
    "eu-west-1b" = {
      public_subnet_cidr  = "10.2.1.0/24"
      private_subnet_cidr = "10.2.11.0/24"
    }
  }
  # One NAT gateway per AZ for zone-fault tolerance.
  single_nat_gateway = false

  ecr_image_tag_mutability = "IMMUTABLE"
  image_tag                = get_env("IMAGE_TAG", "stable")

  # Compute: larger Graviton (ARM64) Fargate task, scaled wider.
  task_cpu      = 1024
  task_memory   = 2048
  desired_count = 3
  min_capacity  = 3
  max_capacity  = 10

  enable_container_insights = true
}
