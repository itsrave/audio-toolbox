terraform {
  required_version = "~> 1.15"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region
}

module "networking" {
  source = "../../../networking"

  name_prefix    = "audio-toolbox-example"
  vpc_cidr_block = "10.0.0.0/16"

  availability_zones = {
    "${var.region}a" = {
      public_subnet_cidr  = "10.0.0.0/24"
      private_subnet_cidr = "10.0.10.0/24"
    }
    "${var.region}b" = {
      public_subnet_cidr  = "10.0.1.0/24"
      private_subnet_cidr = "10.0.11.0/24"
    }
  }

  single_nat_gateway = true

  tags = local.tags
}

module "ecr" {
  source = "../../../ecr"

  repository_name = "audio-toolbox-example"

  tags = local.tags
}

module "alb" {
  source = "../../../alb"

  name_prefix        = "audio-toolbox-example"
  vpc_id             = module.networking.vpc_id
  subnet_ids         = module.networking.public_subnet_ids
  security_group_ids = [module.networking.alb_security_group_id]

  target_port       = 8000
  health_check_path = "/health"

  tags = local.tags
}

module "ecs" {
  source = "../.."

  name_prefix     = "audio-toolbox-example"
  container_image = "${module.ecr.repository_url}:latest"
  container_port  = 8000

  subnet_ids         = module.networking.private_subnet_ids
  security_group_ids = [module.networking.ecs_tasks_security_group_id]
  target_group_arn   = module.alb.target_group_arn

  cpu                      = 256
  memory                   = 512
  desired_count            = 1
  autoscaling_min_capacity = 1
  autoscaling_max_capacity = 2

  tags = local.tags
}

locals {
  tags = {
    Project     = "audio-toolbox"
    Environment = "example"
  }
}

variable "region" {
  description = "AWS region to deploy the example into."
  type        = string
  default     = "eu-west-1"
}

output "alb_dns_name" {
  description = "Public DNS name of the load balancer."
  value       = module.alb.alb_dns_name
}

output "cluster_name" {
  description = "Name of the ECS cluster."
  value       = module.ecs.cluster_name
}

output "service_name" {
  description = "Name of the ECS service."
  value       = module.ecs.service_name
}
