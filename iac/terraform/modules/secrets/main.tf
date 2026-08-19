data "aws_region" "current" {}

locals {
  secret_name  = coalesce(var.secret_name, "${var.name_prefix}/app")
  kms_key_arn  = var.create_kms_key ? aws_kms_key.this[0].arn : var.kms_key_arn
  uses_cmk     = local.kms_key_arn != null
  oidc_host    = var.oidc_issuer_url != null ? replace(var.oidc_issuer_url, "https://", "") : null
  sa_namespace = coalesce(var.service_account_namespace, var.name_prefix)
}

# --- Encryption key (optional customer-managed CMK) ---

resource "aws_kms_key" "this" {
  count = var.create_kms_key ? 1 : 0

  description             = "Encrypts the ${local.secret_name} Secrets Manager secret."
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = var.tags
}

resource "aws_kms_alias" "this" {
  count = var.create_kms_key ? 1 : 0

  name          = "alias/${var.name_prefix}-secrets"
  target_key_id = aws_kms_key.this[0].key_id
}

# --- Secret container ---
# Terraform owns the secret's metadata (name, encryption, rotation), not its
# value. The value is set out-of-band (console/CLI/rotation) so plaintext never
# lives in state or git. An optional initial version seeds the key schema only.

resource "aws_secretsmanager_secret" "this" {
  name                    = local.secret_name
  description             = var.description
  kms_key_id              = local.kms_key_arn
  recovery_window_in_days = var.recovery_window_in_days
  tags                    = var.tags
}

resource "aws_secretsmanager_secret_version" "initial" {
  count = length(var.initial_secret_keys) > 0 ? 1 : 0

  secret_id     = aws_secretsmanager_secret.this.id
  secret_string = jsonencode(var.initial_secret_keys)

  lifecycle {
    ignore_changes = [secret_string]
  }
}

# --- IRSA role: least-privilege read access for the app service account ---

data "aws_iam_policy_document" "assume" {
  count = var.create_irsa_role ? 1 : 0

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["system:serviceaccount:${local.sa_namespace}:${var.service_account_name}"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "app" {
  count = var.create_irsa_role ? 1 : 0

  name               = "${var.name_prefix}-secrets-reader"
  assume_role_policy = data.aws_iam_policy_document.assume[0].json
  tags               = var.tags
}

data "aws_iam_policy_document" "read" {
  count = var.create_irsa_role ? 1 : 0

  statement {
    sid    = "ReadAppSecret"
    effect = "Allow"

    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]

    resources = [aws_secretsmanager_secret.this.arn]
  }

  dynamic "statement" {
    for_each = local.uses_cmk ? [1] : []

    content {
      sid       = "DecryptWithCmk"
      effect    = "Allow"
      actions   = ["kms:Decrypt"]
      resources = [local.kms_key_arn]

      condition {
        test     = "StringEquals"
        variable = "kms:ViaService"
        values   = ["secretsmanager.${data.aws_region.current.region}.amazonaws.com"]
      }
    }
  }
}

resource "aws_iam_policy" "read" {
  count = var.create_irsa_role ? 1 : 0

  name        = "${var.name_prefix}-secrets-reader"
  description = "Least-privilege read access to the ${local.secret_name} secret."
  policy      = data.aws_iam_policy_document.read[0].json
  tags        = var.tags
}

resource "aws_iam_role_policy_attachment" "read" {
  count = var.create_irsa_role ? 1 : 0

  role       = aws_iam_role.app[0].name
  policy_arn = aws_iam_policy.read[0].arn
}

# --- Rotation (only when a rotation Lambda is supplied) ---

resource "aws_secretsmanager_secret_rotation" "this" {
  count = var.rotation_enabled ? 1 : 0

  secret_id           = aws_secretsmanager_secret.this.id
  rotation_lambda_arn = var.rotation_lambda_arn

  rotation_rules {
    automatically_after_days = var.rotation_schedule_expression == null ? var.rotation_automatically_after_days : null
    schedule_expression      = var.rotation_schedule_expression
  }
}
