variable "name_prefix" {
  description = "Prefix for the secret, IAM role, and policy this module creates (e.g. audio-toolbox-dev)."
  type        = string

  validation {
    condition     = length(var.name_prefix) > 0
    error_message = "name_prefix must not be empty."
  }
}

variable "secret_name" {
  description = "Full Secrets Manager secret name. Defaults to \"<name_prefix>/app\" when null."
  type        = string
  default     = null
}

variable "description" {
  description = "Human-readable description attached to the secret."
  type        = string
  default     = null
}

variable "recovery_window_in_days" {
  description = "Days AWS retains a deleted secret before permanent deletion. 0 deletes immediately (dev only); otherwise 7-30."
  type        = number
  default     = 30

  validation {
    condition     = var.recovery_window_in_days == 0 || (var.recovery_window_in_days >= 7 && var.recovery_window_in_days <= 30)
    error_message = "recovery_window_in_days must be 0 or between 7 and 30."
  }
}

variable "initial_secret_keys" {
  description = "Optional schema seed. When non-empty, an initial version is created holding these keys mapped to placeholder values, so the secret documents its own shape; real values are set out-of-band and are never overwritten by Terraform (secret_string changes are ignored)."
  type        = map(string)
  default     = {}
}

# --- Encryption ---

variable "create_kms_key" {
  description = "Create a dedicated customer-managed KMS key (with rotation) to encrypt the secret. When false, kms_key_arn (or the AWS-managed aws/secretsmanager key) is used."
  type        = bool
  default     = false
}

variable "kms_key_arn" {
  description = "ARN of an existing customer-managed KMS key to encrypt the secret. Ignored when create_kms_key is true; null uses the AWS-managed aws/secretsmanager key."
  type        = string
  default     = null
}

# --- IRSA (least-privilege read access for the app service account) ---

variable "create_irsa_role" {
  description = "Create the IRSA role and least-privilege read policy for the app service account. Disable to attach the policy elsewhere."
  type        = bool
  default     = true
}

variable "oidc_provider_arn" {
  description = "ARN of the cluster's IAM OIDC provider (federated principal for the IRSA role). Required when create_irsa_role is true."
  type        = string
  default     = null
}

variable "oidc_issuer_url" {
  description = "OIDC issuer URL of the cluster, used to scope the IRSA trust conditions. Required when create_irsa_role is true."
  type        = string
  default     = null
}

variable "service_account_namespace" {
  description = "Namespace of the app's Kubernetes service account. Defaults to name_prefix (the app's per-environment namespace, e.g. audio-toolbox-dev)."
  type        = string
  default     = null
}

variable "service_account_name" {
  description = "Name of the app's Kubernetes service account the IRSA role trusts."
  type        = string
  default     = "audio-toolbox"
}

# --- Rotation (plumbing; disabled until a rotatable credential exists) ---

variable "rotation_enabled" {
  description = "Enable managed rotation for the secret. Requires rotation_lambda_arn."
  type        = bool
  default     = false

  validation {
    condition     = !var.rotation_enabled || var.rotation_lambda_arn != null
    error_message = "rotation_lambda_arn must be set when rotation_enabled is true."
  }
}

variable "rotation_lambda_arn" {
  description = "ARN of the Lambda that performs rotation. No generic rotator ships with this module; supply one appropriate to the credential being rotated."
  type        = string
  default     = null
}

variable "rotation_automatically_after_days" {
  description = "Rotate this many days after the last rotation. Ignored when rotation_schedule_expression is set."
  type        = number
  default     = 30
}

variable "rotation_schedule_expression" {
  description = "cron()/rate() schedule for rotation. Takes precedence over rotation_automatically_after_days when set."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to the resources this module creates."
  type        = map(string)
  default     = {}
}
