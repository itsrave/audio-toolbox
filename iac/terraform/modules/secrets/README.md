# secrets

An AWS Secrets Manager secret for the Audio Toolbox service, plus a
least-privilege **IRSA** role the app's Kubernetes service account assumes to
read it. Rotation is wired but off until a rotatable credential exists.

The app has **no secrets today**; this module is the scaffolding so that the
first API key, token, or connection string the service needs has a secure home
(encrypted at rest, read-only to exactly one service account, auditable) rather
than an environment variable baked into an image or committed to git.

## What it creates

| Resource | Purpose |
| --- | --- |
| `aws_secretsmanager_secret` | The secret container — name, encryption, rotation config. Terraform owns the metadata, **not** the value. |
| `aws_secretsmanager_secret_version` | Optional. Seeds the key **schema** from `initial_secret_keys`; `secret_string` changes are then ignored so real values set out-of-band survive. |
| `aws_iam_role` + `aws_iam_policy` | IRSA role scoped to the app service account, granting `GetSecretValue`/`DescribeSecret` on **only this secret** (plus `kms:Decrypt` when a CMK is used). |
| `aws_kms_key` + `aws_kms_alias` | Optional customer-managed key (rotation enabled) to encrypt the secret. |
| `aws_secretsmanager_secret_rotation` | Only when `rotation_enabled` — binds a rotation Lambda + schedule. |

## Why Terraform never holds the value

Secret **values** must not live in state or git. Terraform manages the secret's
metadata only. Populate the value out-of-band once the secret exists:

```sh
aws secretsmanager put-secret-value \
  --secret-id audio-toolbox-dev/app \
  --secret-string '{"EXAMPLE_API_KEY":"..."}'
```

`initial_secret_keys` optionally seeds the JSON **keys** (with placeholder
values) so the secret documents its own shape; the `ignore_changes` on
`secret_string` means the placeholder is written once and never overwrites the
real value on later applies.

## How the app reads it (IRSA + SDK)

The pod's service account is annotated with the role ARN this module outputs;
the app then reads the secret directly with the AWS SDK — no CSI driver or
operator, and the plaintext never touches an image or a ConfigMap. In the
[Helm chart](../../../../helm/audio-toolbox/) set:

```yaml
serviceAccount:
  annotations:
    eks.amazonaws.com/role-arn: <irsa_role_arn>   # this module's output
```

The IRSA trust is scoped to the cluster's OIDC provider and the app service
account (`sub` = `system:serviceaccount:<service_account_namespace>:<service_account_name>`,
`aud` = `sts.amazonaws.com`), so no other pod can assume the role. The default
service account is `audio-toolbox` in the `<name_prefix>` namespace, matching the
chart's per-environment deployment.

## Rotation

Rotation is off by default because the service has no rotatable credential yet.
When one is introduced:

1. Provide a rotation Lambda appropriate to the credential (AWS ships templates
   for RDS/Redshift/DocumentDB; author one for a generic API key). No generic
   rotator ships with this module.
2. Set `rotation_enabled = true` and `rotation_lambda_arn`.
3. Tune the cadence with `rotation_automatically_after_days` (default 30) or a
   `rotation_schedule_expression`.

A customer-managed key (`create_kms_key = true`) additionally rotates the
**encryption** key yearly, independent of secret-value rotation.

## Prerequisites

The **`eks`** module, which creates the IAM OIDC provider and exposes
`oidc_provider_arn` / `oidc_issuer_url` (both required when `create_irsa_role`
is true).

## Usage

```hcl
module "secrets" {
  source = "../../modules/secrets"

  name_prefix = "audio-toolbox-dev"

  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_issuer_url   = module.eks.oidc_issuer_url

  # Optional: seed the expected key schema (placeholder values only).
  initial_secret_keys = {
    EXAMPLE_API_KEY = "replace-me"
  }

  tags = {
    Project = "audio-toolbox"
  }
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `name_prefix` | `string` | — | Prefix for the secret, role, and policy (e.g. `audio-toolbox-dev`). |
| `secret_name` | `string` | `null` | Full secret name; defaults to `<name_prefix>/app`. |
| `description` | `string` | `null` | Description attached to the secret. |
| `recovery_window_in_days` | `number` | `30` | Deletion recovery window; `0` (immediate) or 7–30. |
| `initial_secret_keys` | `map(string)` | `{}` | Seed the key schema with placeholder values; real values are never overwritten. |
| `create_kms_key` | `bool` | `false` | Create a customer-managed KMS key (with rotation) for the secret. |
| `kms_key_arn` | `string` | `null` | Existing CMK ARN; ignored when `create_kms_key` is true; `null` uses the AWS-managed key. |
| `create_irsa_role` | `bool` | `true` | Create the IRSA role + read policy. |
| `oidc_provider_arn` | `string` | `null` | Cluster OIDC provider ARN (required when `create_irsa_role`). |
| `oidc_issuer_url` | `string` | `null` | Cluster OIDC issuer URL (required when `create_irsa_role`). |
| `service_account_namespace` | `string` | `null` | SA namespace; defaults to `name_prefix`. |
| `service_account_name` | `string` | `"audio-toolbox"` | SA name the role trusts. |
| `rotation_enabled` | `bool` | `false` | Enable rotation (requires `rotation_lambda_arn`). |
| `rotation_lambda_arn` | `string` | `null` | ARN of the rotation Lambda. |
| `rotation_automatically_after_days` | `number` | `30` | Days between rotations (ignored if a schedule is set). |
| `rotation_schedule_expression` | `string` | `null` | `cron()`/`rate()` rotation schedule; overrides the day count. |
| `tags` | `map(string)` | `{}` | Tags applied to created resources. |

## Outputs

| Name | Description |
|------|-------------|
| `secret_arn` | ARN of the secret (use as the id for `GetSecretValue`). |
| `secret_name` | Name of the secret. |
| `kms_key_arn` | Encryption key ARN; `null` when the AWS-managed key is used. |
| `irsa_role_arn` | Role ARN to annotate the service account with. |
| `irsa_role_name` | Name of the IRSA role. |
| `policy_arn` | ARN of the least-privilege read policy. |
| `service_account_namespace` | Namespace the IRSA trust is scoped to. |
| `service_account_name` | Service account name the IRSA trust is scoped to. |
| `rotation_enabled` | Whether rotation is configured. |
