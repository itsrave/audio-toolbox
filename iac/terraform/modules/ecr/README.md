# ecr

Elastic Container Registry repository for the Audio Toolbox image, with
scan-on-push enabled and a lifecycle policy that keeps only the most recent
images.

## Behaviour

- **Scanning** — `scan_on_push = true` by default, so every pushed image is
  scanned for known vulnerabilities.
- **Lifecycle** — a single expire rule keeps the `max_image_count` (default 10)
  most recent images (`tagStatus = any`) and expires the rest.
- **Encryption** — `AES256` by default; set `encryption_type = "KMS"` and
  `kms_key` to use a customer-managed key.

## Usage

```hcl
module "ecr" {
  source = "../../modules/ecr"

  repository_name      = "audio-toolbox"
  image_tag_mutability = "IMMUTABLE"
  max_image_count      = 10

  tags = {
    Project = "audio-toolbox"
  }
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `repository_name` | `string` | — | Name of the ECR repository. |
| `image_tag_mutability` | `string` | `"MUTABLE"` | `MUTABLE` or `IMMUTABLE`. |
| `scan_on_push` | `bool` | `true` | Scan images on push. |
| `max_image_count` | `number` | `10` | Most-recent images to retain. |
| `encryption_type` | `string` | `"AES256"` | `AES256` or `KMS`. |
| `kms_key` | `string` | `null` | KMS key ARN when `encryption_type = "KMS"`. |
| `force_delete` | `bool` | `false` | Allow deleting a non-empty repository. |
| `tags` | `map(string)` | `{}` | Tags applied to the repository. |

## Outputs

| Name | Description |
|------|-------------|
| `repository_arn` | ARN of the repository. |
| `repository_url` | Push/pull URL of the repository. |
| `repository_name` | Name of the repository. |
| `registry_id` | Account ID of the registry. |
