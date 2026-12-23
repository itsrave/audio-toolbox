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
  # Single NAT gateway for now — cost-reduced while this is a test cluster.
  # Set to false for one-per-AZ zone-fault tolerance when it goes production-grade.
  single_nat_gateway = true

  ecr_image_tag_mutability = "IMMUTABLE"

  # Compute: minimal EKS (not production-grade yet) on Graviton nodes, sized for
  # Argo CD, the monitoring stack and 3-6 app replicas at 512Mi each.
  kubernetes_version  = null # EKS default (latest supported); pin e.g. "1.33" to lock
  node_instance_types = ["t4g.medium"]
  node_capacity_type  = "ON_DEMAND"
  node_desired_size   = 2
  node_min_size       = 2
  node_max_size       = 3

  enable_secrets_encryption = true

  # Argo CD deploys production into audio-toolbox-prod (see argocd/), not into
  # the name_prefix namespace the secrets module would otherwise assume.
  app_namespace = "audio-toolbox-prod"
}
