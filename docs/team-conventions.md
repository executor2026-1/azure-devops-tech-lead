# Team conventions

Written for two Middle DevOps engineers who will own this platform. Keep it
short, keep it enforceable. If a rule cannot be checked in review or in CI, it
should not be a rule.

## 1. Responsibilities

| Area | Engineer A (platform) | Engineer B (delivery & operations) |
| --- | --- | --- |
| Terraform modules, `bootstrap`, `shared` | Owner | Reviewer |
| `environments/*` and CI workflows | Reviewer | Owner |
| Secrets, RBAC, security review | Owner | Reviewer |
| On-call, incident response, runbooks | Backup | Primary |
| Cost review, monitoring dashboards | Primary | Backup |
| Documentation upkeep | Both (same PR as the change) | Both |

Both are required reviewers for `.github/workflows/**` (see `.github/CODEOWNERS`).
One person must never be able to merge a production-affecting change alone.

## 2. Branching and commits

- `main` is protected and always deployable.
- Branch names: `feat/<short-slug>`, `fix/<short-slug>`, `chore/<short-slug>`.
- Commit messages: imperative, scoped, e.g. `feat(container-app): add startup
  probe`. One logical change per commit.
- Squash or merge commit only. Rebase merge is blocked because the PROD plan gate
  binds to the git tree (ADR-005).
- No direct pushes to `main`, including for "typo" fixes.

## 3. Pull requests

Every PR must have:

1. A description stating **what changes in Azure** and **why**.
2. The plan summary comment produced by `Terraform Plan` (wait for it — do not
   merge on a red or missing plan).
3. Passing checks: `Format check`, `Terraform Validate`, `Static security scan
   (Checkov)`, `Apply workflows must not plan`.
4. One approval from the other engineer.

Review rules:

- Review the **plan**, not only the diff. A one-line HCL change can replace a
  resource (`-/+`), which is a destructive operation on PROD.
- Reject any change that adds a resource without a tag block.
- Reject any new `#checkov:skip` without a written reason and an entry in
  `docs/security.md`.
- Reject new provider or module versions without an explanation in the PR.
- Anything touching `bootstrap/`, `shared/` or `.github/workflows/` needs both
  engineers to look at it.

## 4. Terraform conventions

- Terraform >= 1.9, pinned in `.terraform-version`. Do not run a different
  version locally; `tfenv install` reads that file.
- `terraform fmt -recursive` before every commit.
- Variables: `type` always, `description` always, `default` only when the value
  is genuinely optional.
- Set types only where the exact shape matters (e.g. `object({server = string})`);
  otherwise use `map(string)`/`string` to stay flexible.
- No `count` where `for_each` works; no `terraform.workspace` — environments are
  separate root configurations.
- Secrets never appear in `.tf`, `.tfvars`, workflow files or state. Key Vault
  references only.
- Every module has `main.tf`, `variables.tf`, `outputs.tf`, `README.md` with an
  input/output table.
- Providers: version constraints in every module *and* root; commit the lock
  file.
- Avoid `depends_on` unless you can explain the race it prevents.
- Never commit `terraform.tfvars`, `*.tfbackend`, `*.tfstate` or plan files.

## 5. Naming

| Object | Pattern | Example |
| --- | --- | --- |
| Resource group | `<prefix>-<env>-rg` | `tlead-dev-rg` |
| Shared resource group | `<prefix>-shared-rg` | `tlead-shared-rg` |
| Container Apps environment | `<prefix>-<env>-cae` | `tlead-prod-cae` |
| Container App | `<prefix>-<env>-ca` | `tlead-prod-ca` |
| Key Vault | `<prefix>-<env>-kv` | `tlead-dev-kv` |
| Log Analytics | `<prefix>-<env>-law` | `tlead-dev-law` |
| Managed identity | `<prefix>-<env>-id` | `tlead-prod-id` |
| Registry | `<prefix>acr` | `tleadacr` |
| Terraform state key | `<env>.tfstate` | `prod.tfstate` |
| GitHub workflow secret/variable | `TF_*` / `AZURE_*` | `AZURE_CLIENT_ID_PROD` |

Azure naming limits are enforced by variable validation where they bite
(ACR: 5-50 lowercase alphanumeric, Key Vault: 3-24).

## 6. Module standards

A new module is justified when a resource is used by more than one root
configuration, or when it has a set of invariants that must not be re-typed.
Do not create a module for a single resource used once — a variable is cheaper.

Every module must:

- be independently `terraform init -backend=false && terraform validate`-able;
- declare its own provider constraints;
- avoid any reference to environment-specific state (no `terraform_remote_state`);
- document every security-relevant default in its README.

## 7. Security requirements

- No new long-lived credential. If a task seems to need one, it needs a design
  discussion first.
- New permissions must be RG-scoped or narrower and documented in
  `docs/security.md`.
- Never add subscription-scope RBAC unless both engineers agree **and** the
  justification is written down.
- Do not disable a Checkov check globally; only inline, with a reason.
- Do not paste secrets into a PR description, a chat, an AI tool or an issue. If
  it happened, rotate the secret immediately — it is not an "oops".
- Production changes go through the flow in `docs/deployment.md`. There is no
  "quick fix in the portal". If an incident forces a portal change, it must be
  described as drift and reconciled by Terraform within 24 hours.

## 8. Documentation requirements

A PR is incomplete without documentation when it:

- changes a variable's meaning or default → module README;
- adds a resource or permission → `docs/architecture.md` or `docs/security.md`;
- changes the deploy flow → `docs/deployment.md`;
- introduces an accepted risk → risk table in `docs/security.md` + `WORK_PLAN.md`.

## 9. Incident and change management

Keep this lightweight; the platform is small.

- **Change types:** standard (PR + plan + review), production (adds environment
  approval), emergency (incident, can use portal, must be reconciled within 24h
  and reviewed the next working day).
- **Freeze windows:** no PROD apply on Friday afternoons or during a client
  release window. Documented in the team calendar, not in the repo.
- **Incident flow:** detect → confirm scope (DEV only? PROD?) → mitigate (revert
  PR or reactivate previous Container App revision) → preserve evidence (run IDs,
  plan artifacts) → post-incident note in the team channel → follow-up task in
  `WORK_PLAN.md`.
- **Escalation:** if a change is needed outside the normal flow, both engineers
  must agree in writing (PR comment or ticket) before acting.

## 10. Knowledge transfer

- `docs/` is the source of truth; chat history is not.
- Every repeated manual step must become a script under `scripts/` the second
  time it is done.
- Anything that requires Azure portal clicks should have a documented reason why
  it is not in Terraform.
