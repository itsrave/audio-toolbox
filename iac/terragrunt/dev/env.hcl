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

  # Compute: minimal EKS on small Graviton (ARM64) nodes.
  kubernetes_version  = null # EKS default (latest supported); pin e.g. "1.33" to lock
  node_instance_types = ["t4g.small"]
  node_capacity_type  = "SPOT"
  node_desired_size   = 1
  node_min_size       = 1
  node_max_size       = 2

  # IAM principals to grant cluster-admin (kubectl/argocd access). Add your own,
  # e.g. from `aws sts get-caller-identity`:
  # cluster_admin_principal_arns = ["arn:aws:iam::<ACCOUNT_ID>:role/<your-sso-or-user>"]
  cluster_admin_principal_arns = ["arn:aws:sts::111122223333:assumed-role/AWSReservedSSO_AdministratorAccess_0123456789abcdef/<session>"]
}
