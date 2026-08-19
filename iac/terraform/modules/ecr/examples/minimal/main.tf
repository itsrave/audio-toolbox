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

module "ecr" {
  source = "../.."

  repository_name = "audio-toolbox-example"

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

output "repository_url" {
  description = "URL of the repository created by the module."
  value       = module.ecr.repository_url
}
