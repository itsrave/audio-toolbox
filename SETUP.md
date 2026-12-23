# Setup

One-time configuration to make CI/CD work. Terragrunt provisions all AWS
infrastructure (VPC, ECR, EKS) **and** its own state backend (S3 bucket +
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
- [ ] GitHub: set `CLUSTER_ADMIN_PRINCIPAL_ARNS` in each environment whose cluster you want `kubectl` access to
- [ ] GitHub: add the `ARGOCD_REPO_TOKEN` secret **if this repo is private** (Argo CD chart access)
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
        "eks:*",
        "elasticloadbalancing:*",
        "logs:*",
        "cloudwatch:*",
        "secretsmanager:*"
      ],
      "Resource": "*"
    },
    {
      "Sid": "KmsForSecretsCmk",
      "Effect": "Allow",
      "Action": [
        "kms:CreateKey", "kms:CreateAlias", "kms:DeleteAlias", "kms:UpdateAlias",
        "kms:DescribeKey", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus",
        "kms:EnableKeyRotation", "kms:ScheduleKeyDeletion", "kms:ListResourceTags",
        "kms:ListAliases", "kms:TagResource", "kms:UntagResource"
      ],
      "Resource": "*"
    },
    {
      "Sid": "IamForClusterRoles",
      "Effect": "Allow",
      "Action": [
        "iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:TagRole", "iam:ListRoleTags",
        "iam:AttachRolePolicy", "iam:DetachRolePolicy",
        "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:GetRolePolicy",
        "iam:ListRolePolicies", "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole",
        "iam:CreateServiceLinkedRole", "iam:PassRole"
      ],
      "Resource": "*"
    },
    {
      "Sid": "IamForIrsaAndAddons",
      "Effect": "Allow",
      "Action": [
        "iam:CreateOpenIDConnectProvider", "iam:DeleteOpenIDConnectProvider",
        "iam:GetOpenIDConnectProvider", "iam:TagOpenIDConnectProvider",
        "iam:CreatePolicy", "iam:DeletePolicy", "iam:GetPolicy", "iam:TagPolicy",
        "iam:CreatePolicyVersion", "iam:DeletePolicyVersion",
        "iam:GetPolicyVersion", "iam:ListPolicyVersions"
      ],
      "Resource": "*"
    }
  ]
}
```

The `eks:*` grant is what lets Terragrunt run `CreateCluster`, manage the
managed node group and the `vpc-cni`/`kube-proxy`/`coredns` add-ons, and create
the cluster access entries. The `IamForClusterRoles` statement creates and
passes the two roles the module defines — the control-plane role
(`audio-toolbox-<env>-eks-cluster`, trusting `eks.amazonaws.com`) and the node
role (`audio-toolbox-<env>-eks-node`, trusting `ec2.amazonaws.com`) — and
`iam:CreateServiceLinkedRole` covers the `AWSServiceRoleForAmazonEKS*`
service-linked roles EKS provisions on first use. `IamForIrsaAndAddons` covers
the cluster's **IAM OIDC provider** (IRSA) and the customer-managed **IAM policy
+ role** for the AWS Load Balancer Controller (the `alb` stack) — it equally
covers the `secrets` stack's `-secrets-reader` IRSA role and policy, which the
same `iam:Create*` grants already permit. The controller itself is installed via
Helm during `terragrunt apply`, using the deploy role's bootstrap cluster-admin
access to reach the cluster.

The `secretsmanager:*` grant in `Platform` is what lets the `secrets` stack
create and tag the app secret and seed its initial version. `KmsForSecretsCmk`
is only exercised when that stack sets `create_kms_key = true` (a dedicated
customer-managed key); with the default `false` the secret uses the AWS-managed
`aws/secretsmanager` key and this statement is unused.

> **Re-apply this policy to roles you already created — it does not update
> itself.** This document is the source of truth for the deploy-role policy, but
> it only *describes* the roles; it does not provision them. When the policy
> grows, every existing role must be re-synced. In particular the
> `IamForIrsaAndAddons` statement was added when the cluster began creating its
> own **IAM OIDC provider** (IRSA) — a role minted before that fails with
> `AccessDenied ... iam:CreateOpenIDConnectProvider`. Likewise the
> `secretsmanager:*` grant and `KmsForSecretsCmk` were added with the `secrets`
> stack — a role minted before that fails with `AccessDenied ...
> secretsmanager:CreateSecret`. Save the JSON above as
> `deploy-policy.json` (fill in `<ACCOUNT_ID>`; the permissions are identical for
> all three environments) and re-apply to each role:
>
> ```sh
> for env in dev staging production; do
>   aws iam put-role-policy \
>     --role-name "audio-toolbox-deploy-$env" \
>     --policy-name audio-toolbox-deploy \
>     --policy-document file://deploy-policy.json
> done
> ```
>
> If the policy is attached as a **managed** policy instead of inline, publish a
> new version with `aws iam create-policy-version --set-as-default` instead.

> **Tighten before real production use.** `*` on EC2/EKS/etc. and `iam:PassRole`
> on `*` are broad. More importantly, `iam:CreateRole`, `iam:AttachRolePolicy`
> and `iam:PutRolePolicy` on `*` let the deploy role grant itself, or a new role
> it can assume, any permission, so in practice it is account admin. The fix is
> an IAM permissions boundary: require one on every role it creates
> (`iam:PermissionsBoundary` condition), scope the IAM actions to
> `arn:aws:iam::<ACCOUNT_ID>:role/audio-toolbox-*`, and scope `PassRole` to the
> EKS cluster, node and flow-log roles. The `Bootstrap` and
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

Optionally add a second variable, `CLUSTER_ADMIN_PRINCIPAL_ARNS`: a JSON list of
IAM role or user ARNs that get cluster-admin on that environment's EKS cluster,
for example
`["arn:aws:iam::<ACCOUNT_ID>:role/aws-reserved/sso.amazonaws.com/<region>/AWSReservedSSO_AdministratorAccess_<id>"]`.
Use the IAM role ARN, not the `arn:aws:sts::...:assumed-role/...` session ARN
that `aws sts get-caller-identity` prints; EKS rejects session ARNs. List SSO
roles with
`aws iam list-roles --path-prefix /aws-reserved/sso.amazonaws.com/ --query "Roles[].Arn"`.
If the variable is unset, only the deploy role can reach the cluster, and any
entries added earlier are removed on the next deploy. For a local
`task tf-plan`, export the same value in your shell.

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

No repository-level AWS secrets are required for AWS auth — that is entirely
OIDC + the environment `AWS_ROLE_ARN` variables. The one optional secret is the
Argo CD repository token below.

## 5. GitHub — Argo CD repository access (private repos only)

CD hands each deploy to Argo CD, which then **continuously polls this repo** for
the Helm chart. That needs a durable read-only credential — the per-run
`GITHUB_TOKEN` expires when the job ends, so it cannot be used. **Skip this
section entirely if the repo is public.**

For a private repo, create a read-only token and expose it to the workflows:

1. Create a **fine-grained PAT** (or a GitHub App installation token) scoped to
   this repository with **Contents: Read-only**.
2. Settings → Secrets and variables → Actions → **New repository secret**:
   `ARGOCD_REPO_TOKEN` = the token.
3. Optional: set a repository **variable** `ARGOCD_REPO_USERNAME` if your token
   needs a specific username. The default `x-access-token` works for fine-grained
   PATs and GitHub App tokens.

Each CD run then registers the credential on its cluster with
`argocd repo add <repo> --username … --password $ARGOCD_REPO_TOKEN --upsert`
(the step no-ops when the secret is unset). Equivalently, apply a
`argocd.argoproj.io/secret-type: repository` Secret into the `argocd` namespace
yourself — never commit the token to git.

## 6. GitHub — branch protection for `main`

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
| **dev** | merge/push to `main` | Builds `:${SHA}`, then Argo CD auto-syncs the chart onto EKS |
| **staging** | push a semver tag `vX.Y.Z` | `git tag v1.2.3 && git push origin v1.2.3`; the pipeline triggers Argo CD's manual sync of the tagged image |
| **production** | automatic after CD Staging succeeds → **approve** in the `production` environment | After approval the pipeline triggers Argo CD's manual sync; or run **CD Production** via *Run workflow* with a `version` input for a re-deploy/rollback |

Production never rebuilds — it promotes the exact multi-arch image staging
validated. All three CD workflows install Argo CD on first run and hand the
release to it (GitOps); the deploy role's bootstrap cluster-admin access entry —
granted because it created the cluster — is what lets the pipeline run `kubectl`
and `argocd` against EKS. No extra IAM beyond the `eks:*` grant in step 2.

**Teardown.** To stop all costs, run the **Destroy** workflow manually
(*Actions → Destroy → Run workflow*): pick the environment and type its name to
confirm. It removes the Argo CD Applications and Kubernetes load balancers, then
runs `terragrunt run --all -- destroy`. It runs under the chosen environment, so
only a production teardown waits for production approval. The state bucket and
lock table remain (negligible cost); delete them by hand for a fully clean
account.

## First run / what to expect

- The **first** `cd-dev` run creates the state bucket, lock table, and all dev
  infrastructure. Provisioning a VPC with NAT gateways and an EKS cluster with a
  managed node group takes several minutes; subsequent runs are incremental.
- Every Terragrunt command resolves the state bucket name from the account ID
  (`get_aws_account_id()`), so the assumed role must be valid — there is no
  offline/plan-without-credentials path.
- The generated provider sets `allowed_account_ids` from the same
  `get_aws_account_id()` call, so it always matches the current credentials. It
  does not protect against deploying with a role from the wrong account; check
  the account ID in each `AWS_ROLE_ARN` instead.

## Troubleshooting

| Symptom | Likely cause |
| --- | --- |
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Trust policy `sub` doesn't match `repo:<OWNER>/<REPO>:environment:<env>`, or the OIDC provider is missing |
| Production job never starts | Staging run didn't succeed, or no one approved the `production` environment |
| `AccessDenied` mid-apply | Deploy role is missing a service permission — widen the policy in step 2 |
| `AccessDenied ... iam:CreateOpenIDConnectProvider` | Role predates the `IamForIrsaAndAddons` statement (IRSA OIDC provider) — re-apply the step 2 policy to the existing role (see the note there) |
| `AccessDenied ... secretsmanager:CreateSecret` | Role predates the `secretsmanager:*` grant added with the `secrets` stack — re-apply the step 2 policy to the existing role (see the note there) |
| `docker buildx imagetools create` fails on production | Production role can't pull `audio-toolbox-staging`, or that version was never pushed to staging |
| Push rejected: file too large | A `.terraform/` provider binary got committed — it's gitignored; remove it from history before pushing |
