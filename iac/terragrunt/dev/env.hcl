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
  node_instance_types = ["t4g.medium"]
  node_capacity_type  = "SPOT"
  node_desired_size   = 1
  node_min_size       = 1
  node_max_size       = 2

  # IAM principals to grant cluster-admin (kubectl/argocd access). Use IAM
  # role/user ARNs, NOT the `aws sts get-caller-identity` assumed-role ARN
  # (arn:aws:sts::...:assumed-role/.../<session>) — EKS access entries reject that
  # format, and cannot reference an Identity Center user id. An SSO user is
  # granted via the permission-set role they assume (below); this covers every
  # user of that permission set. Confirm the exact ARN (it may include a region
  # segment) with:
  #   aws iam list-roles --path-prefix /aws-reserved/sso.amazonaws.com/ \
  #     --query "Roles[?starts_with(RoleName,'AWSReservedSSO_AdministratorAccess')].Arn" --output text
  cluster_admin_principal_arns = ["arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/eu-west-1/AWSReservedSSO_AdministratorAccess_0123456789abcdef"]
}
