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
  source = "../.."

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

variable "region" {
  description = "AWS region to deploy the example into."
  type        = string
  default     = "eu-west-1"
}

output "vpc_id" {
  description = "ID of the VPC created by the module."
  value       = module.networking.vpc_id
}

output "public_subnet_ids" {
  description = "Public subnet IDs created by the module."
  value       = module.networking.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Private subnet IDs created by the module."
  value       = module.networking.private_subnet_ids
}
