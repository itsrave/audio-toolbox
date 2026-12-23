# Secrets management

The service has **no secrets today** — the analyzer takes an uploaded file and
returns BPM/key, with no database, third-party API, or credential in the path.
This page documents the scaffolding that is in place so the *first* secret the
app needs has a secure home, and the rules for adding one.

The mechanism is [AWS Secrets Manager](https://docs.aws.amazon.com/secretsmanager/)
plus **IRSA**: one secret per environment, read by exactly one Kubernetes
service account through a least-privilege IAM role. It is provisioned by the
[`secrets`](../iac/terraform/modules/secrets/) Terraform module, wired per
environment under [`iac/terragrunt/*/secrets`](../iac/terragrunt/).

## What exists

Per environment (`dev`, `staging`, `production`):

- A Secrets Manager secret named `audio-toolbox-<env>/app`, encrypted at rest
  (AWS-managed key by default; opt into a customer-managed KMS key).
- An IRSA role `audio-toolbox-<env>-secrets-reader` trusting **only** the app's
  service account (`audio-toolbox`, a fixed name set in the chart's
  `values.yaml`, in the `audio-toolbox-dev`, `-staging` or `-prod` namespace
  that Argo CD deploys to), with
  a policy allowing `secretsmanager:GetSecretValue` and `DescribeSecret` on
  **that one secret ARN** — nothing wildcarded.
- Rotation plumbing, disabled (no rotatable credential exists yet).
- A recovery window of 0 days in dev and staging, so a destroyed environment can
  be re-created at once (a deleted secret otherwise keeps its name reserved),
  and the default 30 days in production.

Terraform owns the secret's **metadata only** — never its value. The value is
put out-of-band, so plaintext never enters state or git.

## Adding a secret the app needs

When the service gains a real secret (say a third-party analysis API key):

1. **Declare the key.** Add it to `initial_secret_keys` on the `secrets` module
   (via `_envcommon/secrets.hcl`) with a placeholder value. This seeds the JSON
   schema so the secret documents its own shape; the placeholder is written once
   and never overwrites the real value.
2. **Set the real value** out-of-band (once per environment):

   ```sh
   aws secretsmanager put-secret-value \
     --secret-id audio-toolbox-dev/app \
     --secret-string '{"EXAMPLE_API_KEY":"<real-value>"}'
   ```

   > Do not read the value back with `get-secret-value` in an automated/agent
   > context — resolve it at runtime instead (see the AWS Secrets Manager safe
   > usage guidance). The app reads it in-process, below.
3. **Grant the pod access.** Annotate the app's service account with the IRSA
   role ARN (`irsa_role_arn` output), in the Helm values:

   ```yaml
   serviceAccount:
     annotations:
       eks.amazonaws.com/role-arn: arn:aws:iam::<account>:role/audio-toolbox-<env>-secrets-reader
   ```
4. **Read it in the app** with the AWS SDK (`boto3`). The pod exchanges its
   projected service-account token for the role's credentials automatically:

   ```python
   import boto3, json, os

   def load_secrets() -> dict:
       name = os.environ["APP_SECRET_NAME"]  # e.g. audio-toolbox-dev/app
       client = boto3.client("secretsmanager")
       resp = client.get_secret_value(SecretId=name)
       return json.loads(resp["SecretString"])
   ```

   Pass `APP_SECRET_NAME` (and `AWS_REGION`) through the non-secret
   [ConfigMap](../helm/audio-toolbox/templates/configmap.yaml); the **secret
   value itself never** goes into the ConfigMap, an image, or git.

## Why IRSA + SDK (not env vars or a synced Secret)

The role is federated to the cluster OIDC provider and scoped by the service
account `sub`, so only this app's pods can assume it — no node-wide credential,
no static IAM user. Reading in-process keeps the plaintext off the pod spec and
out of `kubectl describe`/etcd that an env-var or synced-Secret approach exposes.
If the app later needs secrets mounted as files or synced to a native Secret,
the External Secrets Operator or the Secrets Store CSI driver can consume the
same secret and role — the module output feeds either.

## Least privilege

- The read policy names the **exact secret ARN**; there is no `Resource: "*"`
  and no `secretsmanager:*`.
- The trust policy pins both `:sub` (the specific service account) and `:aud`
  (`sts.amazonaws.com`), so a different service account — even in the same
  cluster — cannot assume the role.
- With a customer-managed KMS key, the policy adds `kms:Decrypt` constrained by
  `kms:ViaService = secretsmanager.<region>.amazonaws.com`, so the grant only
  works when decrypting *through* Secrets Manager.
- Writing the value is a human/CI action (`put-secret-value`), not a permission
  held by the app role — the app can read, not overwrite.

## Rotation

Rotation is configured but **off**, because there is nothing rotatable yet.
Secrets Manager rotation needs a Lambda that knows how to mint a new credential
and update the source system; AWS ships templates for RDS/Redshift/DocumentDB,
and a generic secret (like an API key) needs a small custom rotator that calls
the provider's key-reissue API.

To turn it on once such a credential exists, set on the `secrets` module:

```hcl
rotation_enabled                  = true
rotation_lambda_arn               = "<arn of the rotation Lambda>"
rotation_automatically_after_days = 30            # or rotation_schedule_expression
```

The app needs no change — it always reads `AWSCURRENT`, which rotation advances
atomically after the new value is verified. Separately, a customer-managed KMS
key (`create_kms_key = true`) rotates the **encryption** key yearly, independent
of value rotation.

## Local development and CI

Local runs need no AWS secret — the app has none. If a future secret must be
present locally, provide it through the developer's own environment or a
`.env` file (git-ignored), never by committing it. CI reads secrets from GitHub
Actions secrets (see [`../SETUP.md`](../SETUP.md)); the in-cluster path above is
for the running service.
