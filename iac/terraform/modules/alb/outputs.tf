output "controller_role_arn" {
  description = "ARN of the IRSA role the controller's service account assumes."
  value       = aws_iam_role.this.arn
}

output "policy_arn" {
  description = "ARN of the IAM policy granting the controller its permissions."
  value       = aws_iam_policy.this.arn
}

output "service_account_name" {
  description = "Name of the controller's Kubernetes service account."
  value       = var.service_account_name
}

output "helm_release_name" {
  description = "Name of the installed Helm release."
  value       = helm_release.this.name
}

output "helm_release_version" {
  description = "Installed aws-load-balancer-controller chart version."
  value       = helm_release.this.version
}
