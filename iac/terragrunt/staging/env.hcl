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

  # Compute: minimal EKS on Graviton (ARM64) nodes. t4g.medium, like dev: a 2 GiB
  # t4g.small cannot hold Argo CD, the monitoring stack and the app together.
  kubernetes_version  = null # EKS default (latest supported); pin e.g. "1.33" to lock
  node_instance_types = ["t4g.medium"]
  node_capacity_type  = "SPOT"
  node_desired_size   = 1
  node_min_size       = 1
  node_max_size       = 2

  secrets_recovery_window_in_days = 0
}
