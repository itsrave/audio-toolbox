variable "name_prefix" {
  description = "Prefix for the cluster and all associated resource names."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes minor version for the cluster. null uses the EKS default (latest supported)."
  type        = string
  default     = null
  nullable    = true
}

variable "subnet_ids" {
  description = "Subnets for the control-plane ENIs and the worker nodes (private subnets recommended). Must span at least two availability zones."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "EKS requires at least two subnets in different availability zones."
  }
}

variable "endpoint_public_access" {
  description = "Whether the Kubernetes API server is reachable from the public internet."
  type        = bool
  default     = true
}

variable "endpoint_private_access" {
  description = "Whether the Kubernetes API server is reachable from within the VPC."
  type        = bool
  default     = true
}

variable "public_access_cidrs" {
  description = "CIDR blocks allowed to reach the public API endpoint. The default (0.0.0.0/0) exposes the Kubernetes API server to the entire internet; restrict it to your operator/CI egress ranges before any non-test use, or set endpoint_public_access = false and reach the API from inside the VPC."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "cluster_log_types" {
  description = "Control-plane log types shipped to CloudWatch Logs. The default enables the full audit trail (api, audit, authenticator, controllerManager, scheduler); set to [] to disable."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
}

variable "cluster_log_retention_days" {
  description = "Retention (days) for the control-plane CloudWatch log group."
  type        = number
  default     = 90
}

variable "enable_secrets_encryption" {
  description = "Envelope-encrypt Kubernetes secrets in etcd with a dedicated customer-managed KMS key (with rotation). Recommended for staging/production."
  type        = bool
  default     = false
}

variable "node_root_volume_type" {
  description = "EBS volume type for the node root volume."
  type        = string
  default     = "gp3"
}

variable "node_instance_types" {
  description = "EC2 instance types for the managed node group. Defaults to a small Graviton (ARM64) instance."
  type        = list(string)
  default     = ["t4g.small"]
}

variable "node_ami_type" {
  description = "AMI type for the node group. Must match the instance architecture (ARM64 instances need an *_ARM_64_* AMI)."
  type        = string
  default     = "AL2023_ARM_64_STANDARD"
}

variable "node_capacity_type" {
  description = "Purchase option for the node group."
  type        = string
  default     = "ON_DEMAND"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.node_capacity_type)
    error_message = "node_capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "node_disk_size" {
  description = "Root EBS volume size (GiB) for each node."
  type        = number
  default     = 20
}

variable "node_max_pods" {
  description = "kubelet --max-pods per node. The default suits vpc-cni prefix delegation; without prefix delegation, keep it at or below the instance's ENI-based limit."
  type        = number
  default     = 110
}

variable "node_desired_size" {
  description = "Desired number of nodes."
  type        = number
  default     = 1

  validation {
    condition     = var.node_desired_size >= var.node_min_size && var.node_desired_size <= var.node_max_size
    error_message = "node_desired_size must be between node_min_size and node_max_size (inclusive)."
  }
}

variable "node_min_size" {
  description = "Minimum number of nodes."
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Maximum number of nodes."
  type        = number
  default     = 2
}

variable "coredns_replica_count" {
  description = "CoreDNS replica count. Kept at 1 so a single-node cluster has no perpetually pending pod."
  type        = number
  default     = 1
}

variable "cluster_admin_principal_arns" {
  description = "Extra IAM principal ARNs to grant cluster-admin via EKS access entries. The creating principal is already made admin. Must be IAM role/user ARNs, not STS assumed-role session ARNs."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for a in var.cluster_admin_principal_arns : can(regex("^arn:aws[a-z-]*:iam::", a))])
    error_message = "Each ARN must be an IAM role/user ARN (arn:aws:iam::...), not an STS assumed-role session ARN from `aws sts get-caller-identity` (arn:aws:sts::...:assumed-role/.../<session>). For SSO, use the role ARN under /aws-reserved/sso.amazonaws.com/."
  }
}

variable "tags" {
  description = "Tags applied to all resources this module creates."
  type        = map(string)
  default     = {}
}
