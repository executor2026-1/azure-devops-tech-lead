# Deployment

## 1. One-time setup order

The order is not optional; each layer grants permissions to the next.

```
1. bootstrap/terraform     (human, subscription rights)   -> RGs, state, OIDC identities
2. GitHub configuration    (human, repo admin)            -> variables + environments
3. shared/terraform        (human, operator)              -> ACR, runtime identities, AcrPull
4. environments/dev        (CI, after first PR)           -> DEV platform
5. environments/prod       (CI, after approval)           -> PROD platform
```

Steps 1 and 3 are manual by design (ADR-004). Steps 4-5 are the normal change
path.

### Current deployment state (verified)

| Layer | State |
| --- | --- |
| `bootstrap` | applied; resource groups `tlead-tfstate-rg`, `tlead-shared-rg`, `tlead-dev-rg`, `tlead-prod-rg`; state storage `tleadtfstate86af62` in Sweden Central; containers `tfstate`, `tfstate-dev`, `tfstate-prod`, `tfstate-shared`; 3 OIDC app registrations with immutable subjects; scoped RBAC; custom `tlead-container-app-secrets-reader` role |
| `shared` | applied; ACR `tleadacr.azurecr.io` (Basic), runtime identities `tlead-dev-id`/`tlead-prod-id`, `AcrPull`; state migrated to `tfstate-shared`, plan `No changes` |
| `environments/dev` | applied by CI; Container App `tlead-dev-ca` healthy and public HTTPS returns 200 with placeholder image `mcr.microsoft.com/azuredocs/containerapps-helloworld:latest` on port 80; apply run `50169181860` succeeded with a reviewed no-change plan |
| `environments/prod` | **not applied**; CI plan from PR #3 shows 5 resources to create; needs explicit approval and `Terraform Apply (prod)` dispatch |

Provider `Microsoft.App` had to be registered once in the subscription
(`az provider register --namespace Microsoft.App --wait`) before Container Apps
could be created. It is now registered; a fresh subscription needs the same
prerequisite (documented in `bootstrap/terraform/README.md`).

## 2. GitHub configuration

### Repository variables (Settings → Secrets and variables → Actions → Variables)

| Variable | Value | Source |
| --- | --- | --- |
| `AZURE_TENANT_ID` | Entra tenant ID | `bootstrap` output `tenant_id` |
| `AZURE_SUBSCRIPTION_ID` | Subscription ID | `bootstrap` output `subscription_id` |
| `AZURE_CLIENT_ID_PLAN` | Plan app registration client ID | `bootstrap` output `client_id_plan` |
| `AZURE_CLIENT_ID_DEV` | DEV app registration client ID | `bootstrap` output `client_id_dev` |
| `AZURE_CLIENT_ID_PROD` | PROD app registration client ID | `bootstrap` output `client_id_prod` |
| `TF_STATE_RG` | State resource group | `bootstrap` output |
| `TF_STATE_SA` | State storage account | `bootstrap` output |
| `TF_STATE_CONTAINER` | `tfstate` (prefix; env roots use `tfstate-dev`, `tfstate-prod`, `tfstate-shared`) | `bootstrap` output `state_container_prefix` |
| `TF_DEV_RESOURCE_GROUP` | `tlead-dev-rg` | `bootstrap` output |
| `TF_PROD_RESOURCE_GROUP` | `tlead-prod-rg` | `bootstrap` output |
| `TF_SHARED_RESOURCE_GROUP` | `tlead-shared-rg` | `bootstrap` output |
| `TF_PREFIX` | `tlead` (optional, default in workflow) | team convention |
| `AZURE_LOCATION` | `swedencentral` (optional, fallback in workflows) | eligible region: West Europe is closed to new subscriptions (`aka.ms/locationineligible`) |
| `TF_ACR_NAME` | `tleadacr` (optional) | `shared` output |
| `DEV_CONTAINER_IMAGE` | full image ref (optional) | placeholder override until the API image exists in ACR; empty = `<acr>/api:<head sha>` |
| `PROD_CONTAINER_IMAGE` | full image ref (optional) | same for PROD; leave empty to use `<acr>/api:<head sha>` |

Current placeholder: `DEV_CONTAINER_IMAGE=mcr.microsoft.com/azuredocs/containerapps-helloworld:latest`.
Remove it once CI publishes a real image to `tleadacr.azurecr.io`.

The DEV `target_port` default is `80` to match that public sample image; PROD
keeps the module default `8080` until the real API port is confirmed. If the
image listens on a different port, the active revision stays unhealthy and the
smoke check fails — change `target_port` through a normal PR.

None of these are secrets. There are **no repository secrets** in this design —
that is the point of OIDC.

### Environments

| Environment | Protection |
| --- | --- |
| `dev` | No required reviewer. Exists so the OIDC subject `environment:dev` resolves and so a future reviewer can be added without code changes |
| `prod` | **Required reviewers: 1**. Deployment branches: `main` only. Optionally "prevent self-review" |

Setting up `prod`:

1. Settings → Environments → New environment → `prod`.
2. Required reviewers → add one named engineer (the assignment asks for one
   approver).
3. Deployment branches → "Selected branches" → `main`.
4. Settings → Environments → `dev` → no protection rules.

### Current state of this repository (verified through the API, not assumed)

```
$ gh api /repos/<repo>/environments
dev:  (no protection rules)
prod: required_reviewers(executor2026-1), branch_policy
$ gh api /repos/<repo>/environments/prod/deployment-branch-policies
main (branch)
$ gh api /repos/<repo>/actions/permissions/fork-pr-contributor-approval
{"approval_policy":"all_external_contributors"}
$ gh api /repos/<repo>/branches/main/protection
required_status_checks: 11 checks, strict=true
required_pull_request_reviews: 1 approval, dismiss_stale_reviews=true,
  require_code_owner_reviews=true
enforce_admins=false, allow_force_pushes=false, allow_deletions=false
```

| Item | State |
| --- | --- |
| Environments `dev`, `prod` | created |
| Required reviewer on `prod` | **configured** — 1 user |
| Deployment branch policy on `prod` | **configured** — `main` only |
| Branch protection on `main` | **configured** — PR + 1 approval + Code Owner review, strict required checks, no force push/delete; admin bypass enabled because single collaborator |
| Required status checks | `Format check`, `Validate (bootstrap/dev/prod/shared)`, `Static security scan (Checkov)`, `Apply workflows must not plan`, `Plan (dev/prod/shared)`, `Publish plan summary to PR` |
| Fork PR approval policy | **configured** — `all_external_contributors` |
| Merge methods | merge commit + squash allowed; rebase disabled |
| Repository visibility | **public** |

Environment protection rules are only available on public repositories or paid
plans. The first attempt on a private free-plan repository was rejected with
`422 "Please ensure the billing plan supports the required reviewers protection
rule"`, so the repository was made public and both rules then applied without any
code change — the workflow already declared `environment: prod`.

**`prevent_self_review` is intentionally `false` and branch protection keeps
`enforce_admins=false`.** The repository has a single collaborator; enabling
either would make merges/deployments impossible to approve without an admin
bypass. The gates therefore guarantee a deliberate, explicit approval step and an
`environment: prod` OIDC token, but the same person can approve their own
deployment or merge with `--admin`. Add the second engineer and enable both
(`WORK_PLAN.md` T17) to turn them into true two-person controls.

The repository is public: the commit history and `AGENTS.md` are publicly
readable. Commit author and committer metadata uses the GitHub noreply address
`369106071+executor2026-1@users.noreply.github.com`. The original author email
was scrubbed by rewriting every commit and recreating the repository; the old
commit SHAs are no longer resolvable. Nothing sensitive was ever committed
(verified by scanning every revision for state/variable/backend files, private
keys and credential-shaped strings). The local clone sets `user.email` to the
noreply address; set it in any fresh clone before committing.

### Branch protection on `main` (configured and verified)

- Require a pull request before merging: 1 approval, dismiss stale approvals,
  require Code Owner review (`.github/CODEOWNERS`).
- Require status checks (strict: branch must be up to date):
  `Format check`, `Validate (bootstrap/dev/prod/shared)`,
  `Static security scan (Checkov)`, `Apply workflows must not plan`,
  `Plan (dev/prod/shared)`, `Publish plan summary to PR`.
- Both `terraform-validate.yml` and `terraform-plan.yml` run on every pull
  request, so docs-only PRs get "No changes" plans and all required checks are
  reported.
- **Allowed merge types: merge commit and squash only.** Rebase merging is
  disabled at repository level: the apply gate compares git tree SHAs (ADR-005)
  and rebase can rewrite the tree when `main` moved.
- Block force pushes and deletions.
- `enforce_admins=false` for the single-collaborator period; see T17.

## 3. The change flow

### Pull request (review)

`terraform-plan.yml` runs on every pull request with three jobs (DEV, PROD,
shared) using the read-only plan identity and publishes one comment with
per-environment summaries. The full `tfplan` is an artifact of that run; only
resource addresses and actions appear in the comment. The comment points to the
workflow run where the full plan artifact is attached.

### Merge to `main`

`terraform-apply-dev.yml` runs automatically. It resolves the plan artifact of
the merged PR by comparing git trees, and applies it. PROD is untouched.

### PROD deploy

`terraform-apply-prod.yml` is dispatched manually. It has two jobs:

1. `verify` — resolves the plan for the current `main` tree, verifies it, prints
   the summary to the job summary. No Azure write access.
2. `apply` — declares `environment: prod`, so GitHub blocks it until the
   required reviewer approves. Then it re-verifies the artifact and applies it.

Both apply workflows finish with `scripts/smoke-check.sh`: the latest revision
must be the ready revision with `runningState=Running` and
`healthState=Healthy`, and an external endpoint must return a non-5xx response.
`provisioningState=Succeeded` alone is not treated as a successful deployment.
If the ready revision is still unhealthy after two minutes (for example after
an ingress-only change that does not create a new revision), the script triggers
one revision restart and keeps waiting up to the 15-minute timeout.

Why manual: an infrastructure change to production must be a decision someone
takes, not a side effect of a merge. The approval is the same decision, made
with the plan in front of the reviewer.

### Approval is not review

| | Pull request review | GitHub Environment approval |
| --- | --- | --- |
| Protects | Merging code into `main` | Executing a deployment job |
| Who | Any reviewer with write access | Required reviewers of that environment |
| Sees | Diff + plan summary comment | Plan summary in the run + approval prompt |
| Prevents | Bad code reaching `main` | Unattended production change |

Neither replaces the other. Branch protection stops an unreviewed plan from being
merged; environment approval stops a merged plan from being applied without a
human saying so. A repository where only one of the two exists is not protected.

## 4. Plan integrity gates

Applied by `scripts/resolve-plan.sh` + `scripts/verify-plan.sh` on every apply:

| # | Gate | Failure mode |
| --- | --- | --- |
| 1 | Apply workflows contain no `terraform plan` (checked in CI by `scripts/guard-apply-workflows.sh`) | Pipeline fails on PR |
| 2 | Artifact checksum matches `metadata.plan_sha256` | Artifact modified/truncated |
| 3 | Artifact comes from a `success` run of `Terraform Plan`, event `pull_request` | Wrong source |
| 4 | `metadata.env` equals the target environment | DEV plan applied to PROD |
| 5 | `metadata.backend_key` equals `prod.tfstate` | Wrong state file |
| 6 | `metadata.tree_sha` equals `git rev-parse HEAD^{tree}` | Stale/foreign plan |
| 7 | `metadata.tf_version` equals the pinned Terraform version | Toolchain drift |
| 8 | `now - created_at <= 24h` (PROD, configurable) | Expired plan |
| 9 | `environment: prod` approval | No approval |
| 10 | Terraform refuses a plan whose state serial changed | Concurrent state change |

Gate 3 is the reason the artifact name is `plan-<env>-<tree_sha>`: the resolver
finds it with one API call and then proves its provenance.

## 5. Rollback

Terraform rollback is a revert PR, not `terraform destroy`:

1. Revert the offending commit on `main` via a PR.
2. Let the plan be reviewed, merge, apply.

For a broken image or config on PROD, the faster path is a redeploy:

```bash
az containerapp revision list -n tlead-prod-ca -g tlead-prod-rg -o table
az containerapp revision activate -n tlead-prod-ca -g tlead-prod-rg --revision <previous>
```

`terraform destroy` is forbidden by the engineering rules and is not wired into
any workflow.

## 6. Troubleshooting

| Symptom | Cause | Action |
| --- | --- | --- |
| `No non-expired plan artifact 'plan-prod-<tree>' found` | PR was merged without a successful plan for that tree, or the PR plan expired (7-day artifact retention) | Open a PR that touches the environment to regenerate the plan, then re-dispatch apply |
| `git tree mismatch` | `main` moved after the PR plan (e.g. a concurrent merge changed the same files) | Re-run the plan on the current `main` via a follow-up PR |
| `AADSTS70021: No matching federated identity record` | Wrong environment declared, or the repository was renamed | Check the job's `environment:` and re-apply `bootstrap` |
| `AADSTS700213: No matching federated identity record ... subject repo:<org>@<owner_id>/<repo>@<repo_id>:...` | Repository created after 2026-07-15 uses immutable subject claims, but bootstrap has name-based subjects | Set `github_owner_id` / `github_repository_id` in bootstrap and re-apply; `gh api repos/<org>/<repo> --jq '{owner_id: .owner.id, repo_id: .id}'` |
| `Error building account: ... 403` on `terraform init` | Missing state container permission for the identity | Compare with the RBAC table in `bootstrap/README.md` |
| `409 MissingSubscriptionRegistration` for `Microsoft.App` | Resource provider was never registered in a fresh subscription | `az provider register --namespace Microsoft.App --wait` (prerequisite for bootstrap/shared/DEV) |
| `Error: retrieving secrets for Container App ... listSecrets` during plan | Plan identity lacks the custom one-action role | Re-apply `bootstrap/terraform`; verify `tlead-container-app-secrets-reader` assignment on DEV/PROD RGs |
| Revision stays `ActivationFailed`/`Unhealthy`, startup probe fails, URL returns 504 | `target_port` does not match the port the container listens on (DEV sample image listens on 80) | Confirm the image's listening port; smoke check restarts an unhealthy revision once after an ingress-only change, otherwise fix `target_port` in a PR |
| Smoke check times out after apply although the app is healthy later | Old revision was not restarted after an ingress-only change | Re-run the apply workflow or check `scripts/smoke-check.sh`; it now waits up to 900 s and triggers one restart after 120 s |
| `BlobAlreadyExists` / lease error | Concurrent run or aborted run holding the lease | `terraform force-unlock <lock-id>` after confirming no run is active |
| `terraform validate` fails only in CI | `.terraform.lock.hcl` out of date (`-lockfile=readonly`) | Run `terraform init -upgrade` locally for that root and commit the lock file |

## 7. Local development

```bash
terraform fmt -recursive -check          # formatting
for d in bootstrap/terraform shared/terraform environments/dev environments/prod; do
  (cd "$d" && terraform init -backend=false -input=false -lockfile=readonly && terraform validate)
done
checkov -d . --config-file .checkov.yaml # optional, same config as CI
bash scripts/guard-apply-workflows.sh
```

`terraform plan` locally requires Azure credentials and is allowed for **DEV
read-only** investigations only. Planning PROD locally is not permitted: PROD
plans must come from a workflow run so that they are bound to a tree SHA and can
be audited.
