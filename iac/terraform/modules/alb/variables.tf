variable "name_prefix" {
  description = "Prefix for the IAM role and policy this module creates (e.g. audio-toolbox-dev)."
  type        = string

  validation {
    condition     = length(var.name_prefix) > 0
    error_message = "name_prefix must not be empty."
  }
}

variable "cluster_name" {
  description = "Name of the EKS cluster the controller manages load balancers for."
  type        = string
}

variable "cluster_endpoint" {
  description = "EKS API server endpoint, for the Helm provider connection."
  type        = string
}

variable "cluster_certificate_authority_data" {
  description = "Base64-encoded cluster CA data, for the Helm provider connection."
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN of the cluster's IAM OIDC provider (federated principal for the IRSA role)."
  type        = string
}

variable "oidc_issuer_url" {
  description = "OIDC issuer URL of the cluster, used to scope the IRSA trust conditions."
  type        = string
}

variable "vpc_id" {
  description = "VPC the cluster (and its load balancers) run in."
  type        = string
}

variable "namespace" {
  description = "Namespace the controller and its service account run in."
  type        = string
  default     = "kube-system"
}

variable "service_account_name" {
  description = "Name of the controller's Kubernetes service account (also the Helm release name)."
  type        = string
  default     = "aws-load-balancer-controller"
}

variable "chart_version" {
  description = "aws-load-balancer-controller Helm chart version (chart 1.13.x installs controller v2.13.x)."
  type        = string
  default     = "1.13.0"
}

variable "tags" {
  description = "Tags applied to the IAM resources this module creates."
  type        = map(string)
  default     = {}
}
