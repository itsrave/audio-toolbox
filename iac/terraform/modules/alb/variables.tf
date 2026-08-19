variable "name_prefix" {
  description = "Prefix for the load balancer and target group names, and their Name tags."
  type        = string

  validation {
    condition     = length(var.name_prefix) >= 1 && length(var.name_prefix) <= 28
    error_message = "name_prefix must be 1-28 characters so the derived ALB and target group names stay within the 32-character AWS limit."
  }
}

variable "vpc_id" {
  description = "ID of the VPC the target group is created in."
  type        = string
}

variable "subnet_ids" {
  description = "IDs of the (public) subnets the load balancer is attached to. At least two are required."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "Provide at least two subnets in different availability zones."
  }
}

variable "security_group_ids" {
  description = "IDs of the security groups attached to the load balancer."
  type        = list(string)

  validation {
    condition     = length(var.security_group_ids) >= 1
    error_message = "Provide at least one security group."
  }
}

variable "internal" {
  description = "Whether the load balancer is internal (no public IP) rather than internet-facing."
  type        = bool
  default     = false
}

variable "enable_deletion_protection" {
  description = "Whether to protect the load balancer from being deleted."
  type        = bool
  default     = false
}

variable "idle_timeout" {
  description = "Seconds a connection can be idle before the load balancer closes it."
  type        = number
  default     = 60
}

variable "target_port" {
  description = "Port the targets (ECS tasks) listen on."
  type        = number
  default     = 8000

  validation {
    condition     = var.target_port > 0 && var.target_port <= 65535
    error_message = "target_port must be between 1 and 65535."
  }
}

variable "target_protocol" {
  description = "Protocol the load balancer uses to reach the targets."
  type        = string
  default     = "HTTP"

  validation {
    condition     = contains(["HTTP", "HTTPS"], var.target_protocol)
    error_message = "target_protocol must be HTTP or HTTPS."
  }
}

variable "target_type" {
  description = "Target type for the target group. Use ip for Fargate/awsvpc tasks."
  type        = string
  default     = "ip"

  validation {
    condition     = contains(["instance", "ip", "alb", "lambda"], var.target_type)
    error_message = "target_type must be one of instance, ip, alb, or lambda."
  }
}

variable "deregistration_delay" {
  description = "Seconds the load balancer waits before deregistering a target that is draining."
  type        = number
  default     = 30
}

variable "health_check_path" {
  description = "Path the target group health check requests."
  type        = string
  default     = "/health"
}

variable "health_check_port" {
  description = "Port the health check uses. traffic-port reuses the target port."
  type        = string
  default     = "traffic-port"
}

variable "health_check_protocol" {
  description = "Protocol the health check uses."
  type        = string
  default     = "HTTP"

  validation {
    condition     = contains(["HTTP", "HTTPS"], var.health_check_protocol)
    error_message = "health_check_protocol must be HTTP or HTTPS."
  }
}

variable "health_check_matcher" {
  description = "HTTP status code(s) a target must return to be considered healthy (e.g. \"200\" or \"200-299\")."
  type        = string
  default     = "200"
}

variable "health_check_interval" {
  description = "Seconds between health checks."
  type        = number
  default     = 30
}

variable "health_check_timeout" {
  description = "Seconds to wait for a health check response before it counts as failed. Must be less than health_check_interval."
  type        = number
  default     = 5

  validation {
    condition     = var.health_check_timeout < var.health_check_interval
    error_message = "health_check_timeout must be less than health_check_interval."
  }
}

variable "health_check_healthy_threshold" {
  description = "Consecutive successful checks before an unhealthy target is marked healthy."
  type        = number
  default     = 3
}

variable "health_check_unhealthy_threshold" {
  description = "Consecutive failed checks before a healthy target is marked unhealthy."
  type        = number
  default     = 3
}

variable "http_port" {
  description = "Port the HTTP listener binds to."
  type        = number
  default     = 80
}

variable "https_port" {
  description = "Port the HTTPS listener binds to (only created when certificate_arn is set)."
  type        = number
  default     = 443
}

variable "certificate_arn" {
  description = "ARN of the ACM certificate for the HTTPS listener. When null, only an HTTP listener is created."
  type        = string
  default     = null
}

variable "ssl_policy" {
  description = "Predefined SSL security policy for the HTTPS listener."
  type        = string
  default     = "ELBSecurityPolicy-TLS13-1-2-2021-06"
}

variable "enable_http_to_https_redirect" {
  description = "When an HTTPS listener exists, whether the HTTP listener redirects to it instead of forwarding to the targets."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags applied to every resource this module creates."
  type        = map(string)
  default     = {}
}
