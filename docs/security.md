# Security

## 1. Principles

1. **No long-lived credentials.** GitHub Actions authenticates to Azure with
   OIDC → Workload Identity Federation. There is no client secret, no service
   principal password, no storage account key, no PAT in the repository.
2. **Least privilege by scope.** Every non-human permission is scoped to a
   resource group or a single state container. No subscription-scope assignment
   is created for any pipeline.
3. **Isolation by default.** DEV and PROD have separate identities, separate
   Key Vaults, separate Log Analytics workspaces, separate resource groups and
   separate state containers. The DEV identity has no permission that reaches PROD.
4. **Production is a deliberate act.** Merge review and environment approval are
   separate gates; both are mandatory.
5. **Anyone can audit it.** Permissions live in `bootstrap/terraform`, trust
   subjects are visible in the code, and every static-analysis suppression
   carries a written reason.

## 2. Credential model

| Actor | How it authenticates | Scope |
| --- | --- | --- |
| `gh-<repo>-plan` | GitHub OIDC, `sub = repo:<org>@<owner_id>/<repo>@<repo_id>:pull_request` | `Reader` on 3 RGs; custom `tlead-container-app-secrets-reader` (only `Microsoft.App/containerApps/listSecrets/action`) on DEV and PROD RGs; `Storage Blob Data Contributor` on `tfstate-dev`, `tfstate-prod`, `tfstate-shared` |
| `gh-<repo>-dev` | GitHub OIDC, `sub = repo:<org>@<owner_id>/<repo>@<repo_id>:environment:dev` | `Contributor` + RBAC admin on `tlead-dev-rg`; `Reader` on shared RG; `Storage Blob Data Contributor` on `tfstate-dev` |
| `gh-<repo>-prod` | GitHub OIDC, `sub = repo:<org>@<owner_id>/<repo>@<repo_id>:environment:prod` | `Contributor` + RBAC admin on `tlead-prod-rg`; `Reader` on shared RG; `Storage Blob Data Contributor` on `tfstate-prod` |
| Container App runtime | User-assigned managed identity (`tlead-dev-id`, `tlead-prod-id`) | `AcrPull` on the registry; `Key Vault Secrets User` on its own vault |
| Terraform backend | Same OIDC identity as the job | `Storage Blob Data Contributor` on its own state container |
| Bootstrap operator | Human `az login` | Subscription-level, one-time |

The `azurerm` backend lists blobs in the container during `terraform init`, so a
role scoped to a single blob returns `403 AuthorizationPermissionMismatch`.
One private state container per root is the smallest scope that works and keeps
DEV and PROD isolated: the DEV identity has no role on `tfstate-prod`.

GitHub repositories created after 2026-07-15 include the immutable owner and
repository IDs in the `sub` claim. `bootstrap` builds that format when
`github_owner_id` and `github_repository_id` are set, and the legacy
`repo:<org>/<repo>:...` format when they are null.

`ARM_CLIENT_SECRET` is never set. The workflows set `ARM_USE_OIDC=true` and let
`azure/login` exchange the GitHub token for a short-lived Azure access token.

### Why three identities and not one

The `sub` claim is the only discriminator. A single identity would let any
workflow that can request a token reach any environment. With per-environment
identities, the federated credential for PROD only accepts
`environment:prod`, so a job must declare that GitHub Environment — the same
environment that carries the required reviewer.

### Repository settings that the code cannot enforce

These are configured in GitHub and verified through the API (see
`docs/deployment.md` §2 for the exact commands and values):

- Environments `dev` and `prod` exist; `prod` has **one required reviewer** and a
  deployment branch policy restricted to `main`.
- Branch protection on `main`: pull request required (1 approving review, stale
  approvals dismissed, Code Owner review required), strict required status checks
  (`Terraform Validate` jobs, Checkov, `Terraform Plan` for dev/prod/shared and
  the plan-summary publisher), force pushes and deletions blocked. Merge commits
  and squash merges are allowed; rebase merge is disabled.
- **Single-collaborator limitation:** `enforce_admins` is `false` and
  `prevent_self_review` is `false` because the repository has one collaborator;
  the owner can bypass branch protection with `--admin` or approve their own
  environment deployment. Close this as soon as a second engineer has write
  access (`WORK_PLAN.md` T17).
- **The repository is public**, so fork PRs are possible. The Actions approval
  policy is `all_external_contributors` (verified: `GET
  /repos/<repo>/actions/permissions/fork-pr-contributor-approval`), so an
  external fork workflow requires maintainer approval before it runs. Workflows
  never use `pull_request_target`; fork jobs receive a read-only `GITHUB_TOKEN`
  and no repository secrets. The plan workflow requests `id-token: write` and
  uses the `pull_request` OIDC subject; the plan identity is read-only at the
  control plane except for its state-container permissions and the one-action
  `listSecrets` role. Keep fork approval enabled while this subject is trusted.

## 3. Terraform state protection

| Control | Implementation |
| --- | --- |
| Remote, durable state | Azure Storage account, GRS replication |
| Locking | Native Blob lease (azurerm backend) |
| No shared key | `shared_access_key_enabled = false`; backend uses `use_azuread_auth` |
| Private container | `container_access_type = "private"`, `allow_nested_items_to_be_public = false` |
| Recovery | Blob versioning + container/blob soft delete (30 days) |
| Separation | `tfstate-dev`, `tfstate-prod`, `tfstate-shared` containers (+ `tfstate` for bootstrap), each with its own RBAC |
| Encryption | TLS 1.2 minimum, Microsoft-managed keys at rest |
| Access audit | Azure Activity Log; container-level RBAC assignments |

The accept-risk item is the public network endpoint of the state account: GitHub
hosted runners have dynamic IPs, so an IP allow-list would break CI. The data
plane is Entra-only with no keys, and private endpoints are tracked in
`WORK_PLAN.md`.

## 4. Secret handling

- Application secrets live in Key Vault. Terraform references them by name:
  `key_vault_secrets = { DATABASE_PASSWORD = "database-password" }` produces a
  Container App secret with `key_vault_secret_id`, resolved at runtime by the
  managed identity. **No secret value is ever read by Terraform**, so none
  enters state.
- Plain environment variables (`env_vars`) are for non-sensitive configuration.
- The Key Vault uses the RBAC permission model (not access policies) so that
  access is visible in the same RBAC surface as everything else.
- Purge protection is enabled in every environment; soft delete is 7 days in DEV
  and 90 in PROD.
- The Terraform plan artifact is a workflow artifact with a 7-day retention.
  Terraform plans can contain sensitive attribute values; the repository is
  currently public, and GitHub exposes workflow artifacts to users with
  repository read access. The current configuration contains no application
  secret values (Key Vault references only), but plans expose resource metadata
  and identifiers. Make the repository private or move plan artifacts to a
  private artifact store before handling client secret material. Pull-request
  comments and job summaries contain **only resource addresses and actions**
  (`scripts/plan-summary.py` deliberately drops all attribute values).

## 5. Supply chain

| Control | Implementation |
| --- | --- |
| Terraform version | Pinned in `.terraform-version` (1.17.3), used by every workflow |
| Provider versions | `~> 4.81` (azurerm), `~> 3.10` (azuread) in every module and root |
| Lock files | `.terraform.lock.hcl` committed per root; `init -lockfile=readonly` in CI so a stale lock fails instead of silently upgrading |
| GitHub Actions | Pinned to commit SHAs (see the pinned SHAs in the workflow files) |
| Static analysis | Checkov on every PR, `soft_fail: false` |
| Workflow permissions | Explicit `permissions:` per job; `id-token: write` only where OIDC is needed |
| Workflow changes | `.github/CODEOWNERS` requires a DevOps reviewer |

GitHub currently annotates the pinned `actions/checkout@v4` and
`actions/upload-artifact@v4` SHAs with a Node.js 20 deprecation warning (they are
executed on Node.js 24). The workflows pass, so the pins were not churned blindly:
bumping a major version changes inputs, and the apply workflows cannot be verified
without Azure. Upgrade is tracked in `WORK_PLAN.md` T16.

## 6. Static analysis: suppressions register

Checkov runs with `soft_fail: false`, so the pipeline fails on any finding.
Accepting a finding is done with an inline `#checkov:skip=<id>:<reason>` comment
next to the resource — never with a global ignore list, which would also hide
future findings. Current suppressions:

| Check | Resource | Reason |
| --- | --- | --- |
| CKV_AZURE_59 | state storage account | GitHub-hosted runners need the public endpoint (see §3) |
| CKV_AZURE_33 | state storage account | Queue service is not used |
| CKV2_AZURE_33 | state storage account | Private endpoint out of scope (ADR-006) |
| CKV2_AZURE_1 | state storage account | Customer-managed keys out of scope |
| CKV2_AZURE_21 | state container | Storage Insights blob logging not enabled; Activity Log + versioning cover audit/recovery |
| CKV_AZURE_109 | Key Vault | Firewall/default-deny needs private networking |
| CKV_AZURE_189 | Key Vault | Public access required by the public Container Apps environment |
| CKV2_AZURE_32 | Key Vault | Private endpoint out of scope |
| CKV_AZURE_139 | ACR | Public pull endpoint required (ADR-006) |
| CKV_AZURE_163 | ACR | Defender for Containers is a subscription setting |
| CKV_AZURE_164 | ACR | Content trust requires Premium SKU |
| CKV_AZURE_165 | ACR | Geo-replication requires Premium + multi-region |
| CKV_AZURE_166 | ACR | Image quarantine requires Premium + Defender |
| CKV_AZURE_167 | ACR | Untagged-manifest retention requires Premium |
| CKV_AZURE_233 | ACR | Zone redundancy requires Premium |
| CKV_AZURE_237 | ACR | Data endpoints require Premium + Private Link |
| CKV_AZURE_249 | federated credential | Subject is composed from variables; static analysis cannot resolve it. No wildcards are used |

Every suppression is a cost/scope decision, not a defect: moving the registry to
Premium, adding private endpoints, and enabling Defender are the first items of
the hardening backlog (`WORK_PLAN.md`).

## 7. Accepted risks

| Risk | Impact | Mitigation / next step |
| --- | --- | --- |
| State storage has a public endpoint | Data-plane access limited to Entra identities with container-scoped RBAC; no keys | Private endpoint + self-hosted runner (`WORK_PLAN.md`) |
| Plan identity can obtain a token for any PR | Read-only in Azure; could corrupt state containers | Blob versioning, branch protection, CODEOWNERS on workflows, PR review |
| Plan identity can read Container App secret values | The azurerm provider calls `listSecrets` during refresh even when no secrets are configured; `Reader` is insufficient | Custom role with only that action, scoped to DEV/PROD RGs (not `Container Apps Operator`, whose wildcard also allows log streaming and exec). Re-evaluate when the provider stops reading secrets on refresh |
| Plan artifacts are downloadable by anyone with repository read access | The repository is public; artifacts contain Terraform plan data (no application secret values in current config, but resource metadata) | 7-day artifact retention; move to private repository/artifact store before handling secrets |
| ACR Basic SKU has no image scanning/signing | A compromised image could reach PROD | Defender for Containers, Content Trust on the backlog |
| No private networking for Key Vault / CAE | Traffic stays on Microsoft backbone over TLS 1.2, but is not VNet-isolated | Private CAE + private endpoints on the backlog |
| `Contributor` on the environment RG includes delete | A compromised PROD pipeline could delete PROD resources | Environment approval, branch protection, backup/DR on the backlog |
| Single collaborator admin bypass | The sole administrator can bypass branch protection (`enforce_admins=false`) and self-approve production deployments (`prevent_self_review=false`) | Enforced procedurally today; add the second engineer and tighten settings (`WORK_PLAN.md` T17) |
| GitHub Environment approval is not a PR review | Reviewers could approve without reading the plan | The apply job prints the plan summary; the runbook requires the approver to be the second engineer |
| `prevent_self_review` disabled on `prod` | The single collaborator can approve their own deployment; the approval is deliberate but not a second pair of eyes | Enable it once the second engineer has write access (`WORK_PLAN.md` T17) |
| Repository is public | Full commit history and `AGENTS.md` are publicly readable; Azure details (no IDs or secrets are committed) are visible | Verified no secrets in any revision; commit author/committer emails were rewritten to the GitHub noreply address; switch back to private and re-apply the environment rules if the client requires confidentiality |

## 8. What this repository does **not** claim

- **DEV has been deployed and verified** in Azure (bootstrap, shared, DEV), but
  **PROD has not been applied**. A successful plan for PROD is not evidence that
  PROD can be deployed without surprises; the first PROD apply is still pending
  (`WORK_PLAN.md` T3).
- The deployed DEV Container App serves the public placeholder sample image on
  port 80, not the client API; the real image, port, environment variables and
  Key Vault secrets are still placeholders (`WORK_PLAN.md` T2).
- Application build/push CI is not implemented; images must be pushed manually.
- Backup/restore, disaster recovery, alerting and private networking have not
  been implemented or tested.
- GitHub environments, variables, branch protection and fork approval are
  configured and verified through the API, but a real fork-PR approval and PROD
  approval drill have not been exercised end-to-end; the single-collaborator
  admin bypass remains (`WORK_PLAN.md` T17/T18).
- The repository is public and plan artifacts are accessible to anyone with
  repository read access until the repository is made private or artifacts moved
  to a private store.
