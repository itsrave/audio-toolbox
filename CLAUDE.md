# General
Do not add redundant code comments. Write clean, self-documenting code and omit comments entirely unless explaining a non-obvious core constraint.

## References

- [`docs/`](docs/) — documentation of what currently exists in the repo:
  - [`docs/README.md`](docs/README.md) — index and current repo layout.
  - [`docs/architecture.md`](docs/architecture.md) — the FastAPI service and the BPM/key analysis core.
  - [`docs/development.md`](docs/development.md) — local setup, running the API, and the test suite (via `Taskfile.yml`).
  - [`docs/docker.md`](docs/docker.md) — the multi-stage image and the local Compose stack.
- [`PROJECT.md`](PROJECT.md) — the full target design (largely aspirational; most infra is not built yet).

Keep the `docs/` files in sync when you change the code or configuration they describe. Update the docs alongside every major change — if needed (i.e. when the change affects what the docs describe); skip it for minor changes that don't alter documented behavior.

## Tooling & plugins

These plugins are installed for this repo — prefer them for the work they cover:

- **`terraform-skill@antonbabenko`** — use for all Terraform / Terragrunt / HCL work under `iac/` (authoring modules, `fmt`, `validate`, provider and module conventions).
- **`aws-core@claude-plugins-official`** — use for AWS service design and resource decisions (VPC, ECS, ALB, ECR, IAM, CloudWatch, etc.). Its `aws-*` skills carry post-training service corrections; consult the relevant one before making AWS choices.
- **`code-intelligence@antonbabenko`** — use for navigating and refactoring code with a language server (semantic LSP lookups, exact-text and fuzzy search).

## Operating constraints

- Do not perform any git state-modifying operations yourself (no `commit`, `add`, `push`, `merge`, `rebase`, `reset`, `checkout`/branch changes, tag, or config edits). Read-only git (`status`, `diff`, `log`) is fine. Leave staging and committing to the user.
- Do not connect to any server on your own — no deploys, no `docker push`, no `terraform`/`terragrunt apply`, no calls to AWS or other remote services, and no uploading or sending data anywhere. Local-only actions (running the app, tests, local Docker builds) are fine.
- Respect [`.editorconfig`](.editorconfig): match its charset, line endings, final-newline, trailing-whitespace, and indentation rules for every file you create or edit.
