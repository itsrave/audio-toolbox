# Setup

One-time configuration to make CI/CD work. Terragrunt provisions all AWS
infrastructure (VPC, ECR, ALB, ECS) **and** its own state backend (S3 bucket +
DynamoDB table) on first apply — so this guide covers only what you must create
by hand: the AWS trust relationship and the GitHub repository settings.

- Region: **eu-west-1** · Project prefix: **audio-toolbox** · Single AWS account.
- Pipelines: [`ci.yml`](.github/workflows/ci.yml),
  [`cd-dev.yml`](.github/workflows/cd-dev.yml),
  [`cd-staging.yml`](.github/workflows/cd-staging.yml),
  [`cd-production.yml`](.github/workflows/cd-production.yml).

Throughout, replace `<OWNER>/<REPO>` with your GitHub slug and `<ACCOUNT_ID>`
with your 12-digit AWS account ID.

---

## Checklist

- [ ] AWS: create the GitHub OIDC identity provider
- [ ] AWS: create one deploy IAM role per environment (`dev`, `staging`, `production`)
- [ ] GitHub: create Environments `dev`, `staging`, `production`
- [ ] GitHub: set the `AWS_ROLE_ARN` variable in each environment
- [ ] GitHub: add **required reviewers** to `production` (the approval gate)
- [ ] GitHub: branch protection on `main` requiring the `ci` check
- [ ] Verify with a dev deploy, then a tagged staging release, then approve production

---

## 1. AWS — GitHub OIDC provider

The workflows authenticate with short-lived OIDC tokens (no stored AWS keys).
Create the provider once per account:

```sh
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com
```

(If it already exists you'll get `EntityAlreadyExists` — that's fine.)

## 2. AWS — deploy IAM roles (one per environment)

Create three roles — `audio-toolbox-deploy-dev`, `-staging`, `-production` — each
trusting **only** its GitHub Environment. Because the CD jobs run with
`environment: <name>`, the OIDC token subject is
`repo:<OWNER>/<REPO>:environment:<name>`.

**Trust policy** (example for `dev` — change `environment:dev` for the others;
production's environment is named `production`):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
          "token.actions.githubusercontent.com:sub": "repo:<OWNER>/<REPO>:environment:dev"
        }
      }
    }
  ]
}
```

**Permissions.** The role provisions infrastructure, so it needs broad access.
Start from the policy below and tighten later. It covers the Terragrunt state
backend plus every service the stack manages:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "TerragruntState",
      "Effect": "Allow",
      "Action": ["s3:*"],
      "Resource": [
        "arn:aws:s3:::audio-toolbox-tfstate-<ACCOUNT_ID>-eu-west-1",
        "arn:aws:s3:::audio-toolbox-tfstate-<ACCOUNT_ID>-eu-west-1/*"
      ]
    },
    {
      "Sid": "TerragruntLock",
      "Effect": "Allow",
      "Action": ["dynamodb:*"],
      "Resource": "arn:aws:dynamodb:eu-west-1:<ACCOUNT_ID>:table/audio-toolbox-tflock"
    },
    {
      "Sid": "BootstrapStateResources",
      "Effect": "Allow",
      "Action": ["s3:CreateBucket", "s3:PutBucketVersioning", "s3:PutEncryptionConfiguration", "s3:PutBucketPublicAccessBlock", "dynamodb:CreateTable", "dynamodb:DescribeTable", "dynamodb:TagResource"],
      "Resource": "*"
    },
    {
      "Sid": "Platform",
      "Effect": "Allow",
      "Action": [
        "ec2:*",
        "ecr:*",
        "ecs:*",
        "elasticloadbalancing:*",
        "logs:*",
        "application-autoscaling:*",
        "cloudwatch:*",
        "servicediscovery:*"
      ],
      "Resource": "*"
    },
    {
      "Sid": "IamForEcsRoles",
      "Effect": "Allow",
      "Action": [
        "iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:TagRole",
        "iam:AttachRolePolicy", "iam:DetachRolePolicy",
        "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:GetRolePolicy",
        "iam:ListRolePolicies", "iam:ListAttachedRolePolicies",
        "iam:CreateServiceLinkedRole", "iam:PassRole"
      ],
      "Resource": "*"
    }
  ]
}
```

> **Tighten before real production use.** `*` on EC2/ECS/etc. and `iam:PassRole`
> on `*` are broad. Once resources exist, scope `PassRole` to the ECS
> execution/task role ARNs and add resource constraints. The `Bootstrap` and
> `s3:CreateBucket` statements are only needed for the very first apply that
> creates the state backend; you may remove them afterward.

**Production also promotes images across repos.** The `production` role copies the
staging-validated image, so it must be able to pull from the
`audio-toolbox-staging` repository as well as push to `audio-toolbox-production`. The
`ecr:*` above covers this in a single account; if you split environments into
separate accounts, add a cross-account ECR policy.

Record each role ARN — you'll paste it into GitHub next:
`arn:aws:iam::<ACCOUNT_ID>:role/audio-toolbox-deploy-<env>`.

## 3. GitHub — Environments

Settings → **Environments** → create three: `dev`, `staging`, `production`.

For each environment add a **variable** (not a secret) named `AWS_ROLE_ARN`:

| Environment | `AWS_ROLE_ARN` |
| --- | --- |
| `dev` | `arn:aws:iam::<ACCOUNT_ID>:role/audio-toolbox-deploy-dev` |
| `staging` | `arn:aws:iam::<ACCOUNT_ID>:role/audio-toolbox-deploy-staging` |
| `production` | `arn:aws:iam::<ACCOUNT_ID>:role/audio-toolbox-deploy-production` |

On **`production`** only, enable **Required reviewers** and add the people/team
who approve production. This is the manual approval gate `cd-production.yml` waits on — the
job pauses until someone approves. (Optionally set a deployment branch/tag rule
and a wait timer.)

## 4. GitHub — Actions permissions

Settings → Actions → General:

- **Actions permissions**: allow the actions used here (checkout, the AWS/Docker
  actions, setup-terraform, hadolint) — "Allow all" or add them to the allowlist.
- **Workflow permissions**: the default read-only token is fine; the workflows
  request `id-token: write` themselves for OIDC.

No repository-level AWS secrets are required — auth is entirely OIDC + the
environment `AWS_ROLE_ARN` variables.

## 5. GitHub — branch protection for `main`

Settings → **Branches** → add a rule for `main`:

- Require a pull request before merging.
- **Require status checks to pass** → select **`ci`** (the aggregate gate job in
  `ci.yml`). This is what keeps a PR from merging until Terraform validation,
  hadolint, black/isort, pytest, and the multi-arch build all pass.
- Recommended: require branches up to date, and disallow direct pushes.

---

## Deployment flow (how to trigger each)

| Environment | Trigger | Notes |
| --- | --- | --- |
| **dev** | merge/push to `main` | Builds `:${SHA}`, deploys automatically |
| **staging** | push a semver tag `vX.Y.Z` | `git tag v1.2.3 && git push origin v1.2.3` |
| **production** | automatic after CD Staging succeeds → **approve** in the `production` environment | Or run **CD Production** manually via *Run workflow* with a `version` input (e.g. `v1.2.3`) for a re-deploy/rollback |

Production never rebuilds — it promotes the exact multi-arch image staging validated.

**Teardown.** To stop all costs, run the **Destroy** workflow manually
(*Actions → Destroy → Run workflow*): pick the environment and type its name to
confirm. It empties the ECR repo and runs `terragrunt run-all destroy`; every
teardown (any environment) requires `production` approval. The state bucket and lock
table remain (negligible cost) — delete them by hand for a fully clean account.

## First run / what to expect

- The **first** `cd-dev` run creates the state bucket, lock table, and all dev
  infrastructure. Provisioning a VPC with NAT gateways and an ECS service takes
  several minutes; subsequent runs are incremental.
- Every Terragrunt command resolves the state bucket name from the account ID
  (`get_aws_account_id()`), so the assumed role must be valid — there is no
  offline/plan-without-credentials path.
- The generated provider pins `allowed_account_ids`, so a role in the wrong
  account fails fast instead of deploying somewhere unexpected.

## Troubleshooting

| Symptom | Likely cause |
| --- | --- |
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Trust policy `sub` doesn't match `repo:<OWNER>/<REPO>:environment:<env>`, or the OIDC provider is missing |
| Production job never starts | Staging run didn't succeed, or no one approved the `production` environment |
| `AccessDenied` mid-apply | Deploy role is missing a service permission — widen the policy in step 2 |
| `docker buildx imagetools create` fails on production | Production role can't pull `audio-toolbox-staging`, or that version was never pushed to staging |
| Push rejected: file too large | A `.terraform/` provider binary got committed — it's gitignored; remove it from history before pushing |
