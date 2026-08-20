variable "name_prefix" {
  description = "Prefix applied to the Name tag and name_prefix of every resource this module creates."
  type        = string

  validation {
    condition     = length(var.name_prefix) > 0
    error_message = "name_prefix must not be empty."
  }
}

variable "vpc_cidr_block" {
  description = "IPv4 CIDR block for the VPC."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr_block))
    error_message = "vpc_cidr_block must be a valid IPv4 CIDR block."
  }
}

variable "availability_zones" {
  description = "Map of availability zone name to the public and private subnet CIDR blocks to create in that zone. At least two zones are required for high availability."
  type = map(object({
    public_subnet_cidr  = string
    private_subnet_cidr = string
  }))

  validation {
    condition     = length(var.availability_zones) >= 2
    error_message = "Provide at least two availability zones for high availability."
  }

  validation {
    condition = alltrue(flatten([
      for zone in var.availability_zones : [
        can(cidrnetmask(zone.public_subnet_cidr)),
        can(cidrnetmask(zone.private_subnet_cidr)),
      ]
    ]))
    error_message = "Every public_subnet_cidr and private_subnet_cidr must be a valid IPv4 CIDR block."
  }
}

variable "enable_dns_support" {
  description = "Whether DNS resolution is supported in the VPC."
  type        = bool
  default     = true
}

variable "enable_dns_hostnames" {
  description = "Whether instances launched into the VPC receive public DNS hostnames."
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "Provision a single NAT gateway shared by all private subnets instead of one per availability zone. Cheaper, but not zone-fault tolerant."
  type        = bool
  default     = false
}

variable "alb_ingress_cidr_blocks" {
  description = "IPv4 CIDR blocks allowed to reach the ALB security group."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "alb_ingress_ports" {
  description = "TCP ports the ALB security group accepts inbound traffic on."
  type        = list(number)
  default     = [80, 443]
}

variable "container_port" {
  description = "TCP port the ECS tasks listen on and that the ALB security group is allowed to reach."
  type        = number
  default     = 8000

  validation {
    condition     = var.container_port > 0 && var.container_port <= 65535
    error_message = "container_port must be between 1 and 65535."
  }
}

variable "egress_cidr_blocks" {
  description = "IPv4 CIDR blocks the security groups are allowed to send outbound traffic to."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "enable_flow_logs" {
  description = "Capture VPC flow logs to CloudWatch Logs for network auditing and forensics."
  type        = bool
  default     = true
}

variable "flow_log_retention_days" {
  description = "Retention (days) for the VPC flow log group."
  type        = number
  default     = 90
}

variable "flow_log_traffic_type" {
  description = "Which traffic to capture in the flow logs: ACCEPT, REJECT, or ALL."
  type        = string
  default     = "ALL"

  validation {
    condition     = contains(["ACCEPT", "REJECT", "ALL"], var.flow_log_traffic_type)
    error_message = "flow_log_traffic_type must be ACCEPT, REJECT, or ALL."
  }
}

variable "tags" {
  description = "Tags applied to every resource this module creates."
  type        = map(string)
  default     = {}
}
