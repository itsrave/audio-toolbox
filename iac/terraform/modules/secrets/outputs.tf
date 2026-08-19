output "secret_arn" {
  description = "ARN of the Secrets Manager secret (use as the secret id for GetSecretValue)."
  value       = aws_secretsmanager_secret.this.arn
}

output "secret_name" {
  description = "Name of the Secrets Manager secret."
  value       = aws_secretsmanager_secret.this.name
}

output "kms_key_arn" {
  description = "ARN of the KMS key encrypting the secret; null when the AWS-managed key is used."
  value       = local.kms_key_arn
}

output "irsa_role_arn" {
  description = "ARN of the IRSA role the app service account assumes to read the secret. Annotate the service account with this (eks.amazonaws.com/role-arn)."
  value       = one(aws_iam_role.app[*].arn)
}

output "irsa_role_name" {
  description = "Name of the IRSA role granting read access to the secret."
  value       = one(aws_iam_role.app[*].name)
}

output "policy_arn" {
  description = "ARN of the least-privilege read policy attached to the IRSA role."
  value       = one(aws_iam_policy.read[*].arn)
}

output "service_account_namespace" {
  description = "Kubernetes namespace the IRSA trust is scoped to."
  value       = local.sa_namespace
}

output "service_account_name" {
  description = "Kubernetes service account name the IRSA trust is scoped to."
  value       = var.service_account_name
}

output "rotation_enabled" {
  description = "Whether managed rotation is configured on the secret."
  value       = var.rotation_enabled
}
