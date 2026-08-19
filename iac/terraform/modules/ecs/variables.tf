variable "name_prefix" {
  description = "Prefix for the cluster, service, task family, roles, and their Name tags."
  type        = string

  validation {
    condition     = length(var.name_prefix) > 0
    error_message = "name_prefix must not be empty."
  }
}

variable "container_image" {
  description = "Fully qualified container image, including tag or digest (e.g. <repo-url>:<tag>)."
  type        = string
}

variable "container_name" {
  description = "Name of the container in the task definition. Defaults to name_prefix when null. Must match the ALB target group's container name."
  type        = string
  default     = null
}

variable "container_port" {
  description = "Port the container listens on and the ALB forwards traffic to."
  type        = number
  default     = 8000

  validation {
    condition     = var.container_port > 0 && var.container_port <= 65535
    error_message = "container_port must be between 1 and 65535."
  }
}

variable "cpu" {
  description = "Task-level CPU units (Fargate). 256 = 0.25 vCPU."
  type        = number
  default     = 256
}

variable "memory" {
  description = "Task-level memory in MiB (Fargate). Must be a valid pairing with cpu."
  type        = number
  default     = 512
}

variable "cpu_architecture" {
  description = "CPU architecture for the Fargate runtime platform. ARM64 runs on Graviton."
  type        = string
  default     = "ARM64"

  validation {
    condition     = contains(["ARM64", "X86_64"], var.cpu_architecture)
    error_message = "cpu_architecture must be ARM64 or X86_64."
  }
}

variable "operating_system_family" {
  description = "Operating system family for the Fargate runtime platform."
  type        = string
  default     = "LINUX"
}

variable "desired_count" {
  description = "Initial number of tasks to run. Ignored on subsequent applies so autoscaling can own it."
  type        = number
  default     = 2
}

variable "subnet_ids" {
  description = "IDs of the (private) subnets the tasks run in."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 1
    error_message = "Provide at least one subnet."
  }
}

variable "security_group_ids" {
  description = "IDs of the security groups attached to the task ENIs."
  type        = list(string)

  validation {
    condition     = length(var.security_group_ids) >= 1
    error_message = "Provide at least one security group."
  }
}

variable "assign_public_ip" {
  description = "Whether task ENIs receive a public IP. Keep false for tasks in private subnets behind a NAT gateway."
  type        = bool
  default     = false
}

variable "target_group_arn" {
  description = "ARN of the ALB target group the service registers tasks with."
  type        = string
}

variable "health_check_grace_period_seconds" {
  description = "Seconds the service ignores ALB health checks after a task starts."
  type        = number
  default     = 60
}

variable "deployment_minimum_healthy_percent" {
  description = "Lower bound, as a percent of desired_count, on healthy tasks during a deployment."
  type        = number
  default     = 100
}

variable "deployment_maximum_percent" {
  description = "Upper bound, as a percent of desired_count, on running tasks during a deployment."
  type        = number
  default     = 200
}

variable "enable_execute_command" {
  description = "Whether ECS Exec (interactive shell into a task) is enabled on the service."
  type        = bool
  default     = false
}

variable "enable_container_insights" {
  description = "Whether CloudWatch Container Insights is enabled on the cluster."
  type        = bool
  default     = false
}

variable "log_retention_days" {
  description = "Retention for the task's CloudWatch log group, in days."
  type        = number
  default     = 30
}

variable "environment_variables" {
  description = "Plain environment variables injected into the container."
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Secrets injected into the container, mapping the env var name to a Secrets Manager or SSM Parameter Store ARN."
  type        = map(string)
  default     = {}
}

variable "task_role_policy_arns" {
  description = "IAM policy ARNs attached to the task role (application permissions)."
  type        = list(string)
  default     = []
}

variable "execution_role_policy_arns" {
  description = "Extra IAM policy ARNs attached to the execution role, beyond the managed AmazonECSTaskExecutionRolePolicy."
  type        = list(string)
  default     = []
}

variable "enable_autoscaling" {
  description = "Whether to create Application Auto Scaling for the service desired count."
  type        = bool
  default     = true
}

variable "autoscaling_min_capacity" {
  description = "Minimum task count when autoscaling is enabled."
  type        = number
  default     = 1
}

variable "autoscaling_max_capacity" {
  description = "Maximum task count when autoscaling is enabled."
  type        = number
  default     = 4
}

variable "autoscaling_cpu_target" {
  description = "Target average CPU utilization (percent) for the scaling policy."
  type        = number
  default     = 60
}

variable "autoscaling_memory_target" {
  description = "Target average memory utilization (percent) for an optional memory scaling policy. Null disables it."
  type        = number
  default     = null
}

variable "tags" {
  description = "Tags applied to every resource this module creates."
  type        = map(string)
  default     = {}
}
