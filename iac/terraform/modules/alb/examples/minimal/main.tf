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

  tags = {
    Project     = "audio-toolbox"
    Environment = "example"
  }
}

module "alb" {
  source = "../.."

  name_prefix        = "audio-toolbox-example"
  vpc_id             = module.networking.vpc_id
  subnet_ids         = module.networking.public_subnet_ids
  security_group_ids = [module.networking.alb_security_group_id]

  target_port       = 8000
  health_check_path = "/health"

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

output "alb_arn" {
  description = "ARN of the load balancer."
  value       = module.alb.alb_arn
}

output "target_group_arn" {
  description = "ARN of the target group for the ECS service."
  value       = module.alb.target_group_arn
}
