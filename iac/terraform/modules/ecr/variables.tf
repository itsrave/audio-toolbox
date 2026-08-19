variable "repository_name" {
  description = "Name of the ECR repository."
  type        = string

  validation {
    condition     = length(var.repository_name) > 0
    error_message = "repository_name must not be empty."
  }
}

variable "image_tag_mutability" {
  description = "Whether image tags can be overwritten. IMMUTABLE prevents an existing tag from being repushed."
  type        = string
  default     = "MUTABLE"

  validation {
    condition     = contains(["MUTABLE", "IMMUTABLE"], var.image_tag_mutability)
    error_message = "image_tag_mutability must be either MUTABLE or IMMUTABLE."
  }
}

variable "scan_on_push" {
  description = "Whether images are scanned for vulnerabilities automatically on push."
  type        = bool
  default     = true
}

variable "max_image_count" {
  description = "Number of most-recent images to retain; older images are expired by the lifecycle policy."
  type        = number
  default     = 10

  validation {
    condition     = var.max_image_count >= 1
    error_message = "max_image_count must be at least 1."
  }
}

variable "encryption_type" {
  description = "Encryption applied to images at rest. Use KMS to supply your own key via kms_key."
  type        = string
  default     = "AES256"

  validation {
    condition     = contains(["AES256", "KMS"], var.encryption_type)
    error_message = "encryption_type must be either AES256 or KMS."
  }
}

variable "kms_key" {
  description = "ARN of the KMS key used when encryption_type is KMS. Ignored otherwise; null uses the default AWS managed key."
  type        = string
  default     = null
}

variable "force_delete" {
  description = "Whether the repository can be deleted while it still contains images."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to the repository."
  type        = map(string)
  default     = {}
}
