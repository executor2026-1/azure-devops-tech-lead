# Work plan

Practical remaining work after this delivery, sized for two Middle DevOps
engineers. Two roles are used for assignment: **A** = platform/infrastructure
owner, **B** = delivery/operations owner (`docs/team-conventions.md` §1).

Estimates assume one engineer working with normal interruptions; pair on the
risky tasks.

---

## 0. Already implemented

Everything below exists in this repository and passes local static validation.

| Area | Delivered |
| --- | --- |
| Terraform | 5 modules, 4 root configurations, 4 states, pinned versions + lock files |
| DEV / PROD | full environment configuration, shared modules, variable-driven differences |
| State | Azure Storage backend (partial config), blob-lease locking, per-environment container RBAC, versioning + soft delete |
| OIDC | 3 federated identities (plan / dev / prod), RG- and state-container-scoped RBAC, no secrets |
| CI/CD | validate, plan (PR + artifact + summary), apply-dev (on merge), apply-prod (approval + exact plan) |
| Plan integrity | tree-bound artifacts, checksum/env/backend/version/TTL gates, no-plan-in-apply guard |
| Security | Checkov blocking, pinned Actions, minimal `permissions`, documented suppressions and risks |
| Docs | architecture + 6 ADRs, security, deployment, team conventions, PR checklist, AI usage, CTO summary |

**Not delivered:** any Azure deployment. Nothing has been applied to a
subscription; see `README.md` §13.

---

## 1. Priority legend

| Priority | Meaning |
| --- | --- |
| P0 | Blocks first production deployment |
| P1 | Required for a defensible production platform |
| P2 | Hardening / efficiency |
| P3 | Nice to have |

---

## T1 — First DEV deployment (P0, A, 0.5 day)

**Description.** Run bootstrap and shared manually in a real subscription,
configure the GitHub variables and environments, merge a trivial PR and let
`terraform-apply-dev.yml` create DEV.

**Depends on:** Azure subscription, rights to create app registrations, GitHub
repository admin rights.

**Expected outcome.** DEV platform exists: container registry, environment,
Container App, Key Vault, workspace, identity.

**Acceptance criteria.**
- `bootstrap` outputs are recorded in the runbook and GitHub variables.
- `terraform-apply-dev.yml` succeeds applying the reviewed plan.
- `az containerapp show ... provisioningState` is `Succeeded`.
- A second run produces an empty plan (no drift).
- No stored credential exists: `az ad app credential list` is empty for all three
  identities.

---

## T2 — Real image + application configuration (P0, B, 1 day)

**Description.** Wire the actual API image: build/push pipeline (or first manual
push), correct `target_port`, env vars, and secrets in Key Vault.

**Depends on:** T1, application repository access, application team input.

**Expected outcome.** The Container App serves real traffic from a real image.

**Acceptance criteria.**
- Image pushed to `<acr>.azurecr.io/api:<git-sha>`, pulled via managed identity.
- `target_port` matches the application; placeholder removed from tfvars.
- `key_vault_secrets` populated with names only; no value in Terraform.
- Health endpoint returns 200 through the Container App FQDN.
- Placeholders in `modules/container-app/README.md` updated or removed.

---

## T3 — First PROD deployment (P0, A, 0.5 day)

**Description.** Provision PROD through the approval flow: PR, reviewed plan,
merge, dispatch, approve, apply.

**Depends on:** T1, T2, `prod` environment with one required reviewer.

**Expected outcome.** PROD runs the same image as DEV, with stricter settings.

**Acceptance criteria.**
- `prod` environment enforces 1 required reviewer and `main`-only deployment
  (already configured; verified through the API).
- Apply used the plan artifact whose `tree_sha` equals `main`'s tree.
- A tampered artifact and a >24h old artifact were both rejected in a drill.
- PROD Key Vault has purge protection on and 90-day soft delete.

---

## T4 — Application CI (build, scan, push) (P1, B, 1 day)

**Description.** Add build/push workflow using OIDC with `AcrPush` on the
registry only (a fourth identity, or a workflow-scoped job), image scan, and
`image_tag` promotion to the environments.

**Depends on:** T2.

**Expected outcome.** Images are built and pushed by CI; Terraform references the
resulting tag or digest.

**Acceptance criteria.**
- Push identity has `AcrPush` only, scoped to the registry.
- Image is scanned before push; a failing scan blocks the build.
- Environments consume an immutable tag or digest, not `latest`.
- No registry admin credential is used anywhere.

---

## T5 — Monitoring and alerting (P1, B, 1.5 days)

**Description.** Define the signals that matter for the API and implement them:
Container App 5xx rate, restart count, replica saturation, Key Vault and ACR
availability. Add an action group with a real notification target.

**Depends on:** T2 (real traffic baseline).

**Expected outcome.** A failing deployment or a degraded API is noticed without a
customer report.

**Acceptance criteria.**
- Alert rules exist in Terraform (`monitoring` module extension).
- Action group points to a monitored mailbox/on-call channel; test alert
  delivered.
- One dashboard (or saved query) per environment for the four signals.
- No alert fires during a normal deploy (noise check over 7 days).

---

## T6 — Backup and recovery (P1, A, 1 day)

**Description.** Define RPO/RTO with the client and implement what is missing:
state recovery drill, Key Vault secret recovery procedure, image retention.

**Depends on:** T3.

**Expected outcome.** A written, tested recovery path for state and secrets.

**Acceptance criteria.**
- Documented restore of a state blob from a previous version, tested in DEV.
- Key Vault soft-delete recovery documented and tested once.
- ACR retention policy (or documented image retention) in place.
- RPO/RTO agreed in writing with the client.

---

## T7 — Disaster recovery (P1, A, 2 days)

**Description.** Decide the DR posture for one regional failure: redeploy from
code into a second region vs accept the outage. Implement only what is agreed.

**Depends on:** T6.

**Expected outcome.** A stated, justified DR position instead of an untested
assumption.

**Acceptance criteria.**
- DR decision recorded as an ADR (`docs/architecture.md`).
- If redeploy-in-region-B is chosen: parameterised region, documented runbook,
  measured redeploy time.
- If outage is accepted: documented business impact and RTO.
- State storage replication (`GRS`/`GZRS`) matches the decision.

---

## T8 — Network hardening (P2, A, 3 days)

**Description.** Move to private networking: private Container Apps environment,
private endpoints for ACR and Key Vault, private endpoint for the state account
plus self-hosted (or VNet-attached) runners. Removes the largest cluster of
Checkov suppressions.

**Depends on:** T3, networking input from the client.

**Expected outcome.** No public data-plane endpoint on registry, vault or state.

**Acceptance criteria.**
- `CKV_AZURE_59`, `CKV_AZURE_109`, `CKV_AZURE_189`, `CKV2_AZURE_32`,
  `CKV2_AZURE_33`, `CKV_AZURE_139` suppressions removed.
- CI still works (runners can reach state).
- Application ingress decision documented (internal vs public).

---

## T9 — Registry and supply-chain hardening (P2, A, 1 day)

**Description.** Move ACR to Premium and enable the capabilities the current SKU
cannot provide: private link data endpoints, retention policy for untagged
manifests, zone redundancy, content trust. Enable Defender for Containers.

**Depends on:** T4.

**Expected outcome.** Image supply chain is verifiable, not just plausible.

**Acceptance criteria.**
- `CKV_AZURE_163`, `164`, `165`, `166`, `167`, `233`, `237` suppressions removed
  or explicitly re-justified after a cost review.
- Defender for Containers enabled at subscription level and confirmed in the
  portal.
- Cost delta accepted by the client in writing.

---

## T10 — Shared and bootstrap pipelines (P2, A, 1.5 days)

**Description.** Add a `gh-tf-shared` identity (OIDC, `environment: platform`) and
a workflow for `shared/`, with the same plan-artifact and approval model. Keep
`bootstrap` manual, but script the operator steps and record outputs.

**Depends on:** T3, an ADR revision for ADR-004.

**Expected outcome.** No routine change requires a human with elevated rights.

**Acceptance criteria.**
- Shared changes go through PR + plan + approval; no manual `apply`.
- The new identity cannot write role assignments beyond the registry scope.
- Runbook for bootstrap reduced to a single scripted command sequence.

---

## T11 — Cost optimisation (P2, B, 0.5 day)

**Description.** Review actual spend after two weeks of PROD traffic: replica
bounds, log ingestion, retention, SKUs. Set budgets and alerts.

**Depends on:** T3 + 2 weeks of data.

**Expected outcome.** Cost is known and bounded; anomalies notify someone.

**Acceptance criteria.**
- Azure budget with 50/80/100% alerts to a real recipient.
- Replica and log-quota values justified by metrics, not guesses.
- Documented monthly cost estimate per environment.

---

## T12 — Drift detection (P2, B, 0.5 day)

**Description.** Scheduled `terraform plan` (read-only identity) per environment
with a notification on any non-empty plan.

**Depends on:** T3.

**Expected outcome.** Portal changes are detected within a day.

**Acceptance criteria.**
- Daily schedule runs; failure or drift notifies the team channel.
- Runbook explains reconciliation of detected drift.

---

## T13 — Documentation and knowledge transfer (P1, A+B, 0.5 day)

**Description.** Walk both engineers through a full change cycle; verify every
document against reality after T1–T3.

**Depends on:** T1, T3.

**Expected outcome.** Someone outside this delivery can deploy, roll back and
debug without help.

**Acceptance criteria.**
- Both engineers perform one DEV deploy and one PROD deploy supervised.
- `README.md` §13 updated with real deployment evidence.
- Any doc statement proven wrong is fixed in the same session.

---

## T14 — PR review of the Middle DevOps engineer (P0, A+B, 0.5 day)

**Description.** The assignment requires reviewing a real pull request. The URL
has not been provided, so **no review has been performed and none is claimed**.

**Depends on:** the PR URL from the client.

**Expected outcome.** Actionable review comments with severity, using
`docs/pr-review-checklist.md`.

**Acceptance criteria.**
- Every checklist section answered.
- Each comment has severity, reasoning and a concrete suggestion.
- A follow-up list of accepted risks, if any, is agreed with the author.

---

## T15 — Restore the PROD approval gate — **RESOLVED**

**Description.** GitHub rejected the `required reviewers` rule for the `prod`
environment with HTTP 422 ("billing plan supports the required reviewers
protection rule") and the deployment-branch-policy endpoint returned 404, because
the repository was private on a free plan.

**Resolution.** The repository was made public; both rules then applied without
any code change:

```
$ gh api /repos/<repo>/environments
dev:  (no protection rules)
prod: required_reviewers(executor2026-1), branch_policy
$ gh api /repos/<repo>/environments/prod/deployment-branch-policies
main (branch)
```

**Acceptance criteria.**
- [x] `gh api /repos/<repo>/environments/prod` lists a `required_reviewers` rule.
- [ ] A deployment attempt pauses until the reviewer approves (verified in a drill)
      — needs a real Azure identity, so it belongs to T3.
- [x] `docs/deployment.md` "Current state" table updated to the verified state.

**Follow-up:** `prevent_self_review` is still `false` (single collaborator) — see T17.

---

## T16 — Upgrade pinned GitHub Actions majors (P3, A, 0.5 day)

**Description.** The pinned `actions/checkout@v4`, `actions/upload-artifact@v4`
and `actions/download-artifact@v4` SHAs trigger a Node.js 20 deprecation warning
in CI. Newer majors exist (`checkout` v7, `upload-artifact` v7,
`download-artifact` v8, `setup-terraform` v4, `azure/login` v3) but their inputs
changed and the apply workflows cannot be exercised without Azure.

**Depends on:** T1/T3 (a real environment to test apply paths).

**Expected outcome.** All Actions pinned to current majors by commit SHA, no
deprecation annotations.

**Acceptance criteria.**
- Each action's inputs re-read against its documentation before bumping.
- `Terraform Validate` and one full DEV apply run green with the new pins.
- `docs/security.md` §5 updated with the new SHAs and no deprecation warning in
  the run summary.

---

## T17 — Enable `prevent_self_review` on `prod` (P0, A, 0.25 day)

**Description.** The `prod` environment now requires one reviewer, but
`prevent_self_review` is `false` because the repository has a single collaborator
— enabling it today would make every PROD deployment impossible to approve. The
gate guarantees an explicit approval step but not a second pair of eyes.

**Depends on:** the second engineer having write access to the repository.

**Expected outcome.** PROD deployments require approval from a person other than
the one who dispatched the deploy.

**Acceptance criteria.**
- A second collaborator exists and is a required reviewer on `prod`.
- `prevent_self_review` is `true` and verified through the API
  (`gh api /repos/<repo>/environments/prod`).
- A drill confirms the dispatcher cannot self-approve.
- `docs/security.md` §7 risk row removed; `docs/deployment.md` updated.

---

## T18 — Tighten fork-PR approval for the public repository (P1, A, 0.1 day)

**Description.** The repository is public, so fork PRs are possible. The Actions
approval policy is currently `first_time_contributors` (verified through the
API); it should be `all_external_contributors` so no outside fork can run a
workflow without a maintainer approving it.

**Depends on:** nothing (repository admin rights).

**Expected outcome.** Any fork PR workflow requires maintainer approval.

**Acceptance criteria.**
- `gh api /repos/<repo>/actions/permissions/fork-pr-contributor-approval` reports
  `approval_policy: all_external_contributors`.
- A fork PR is confirmed to wait for approval before any job runs.
- `docs/security.md` §2 updated to the verified setting.

---

## Sequencing

```
T1 ──► T2 ──► T3 ──┬─► T6 ──► T7
 │                 ├─► T8 (needs networking input)
 │                 ├─► T9
 │                 ├─► T10
 │                 ├─► T11 (after 2 weeks)
 │                 ├─► T12
 │                 └─► T13
 └─► T14 (when the PR URL is available, any time)

T2 ──► T4 ──► T16 (after T3 too)

T17 ──► second engineer has write access (independent of T1–T3)

T15 ──► RESOLVED (repository made public; rules applied and verified)
```

Rough effort: P0 ≈ 2 days, P1 ≈ 5.5 days, P2 ≈ 6.5 days. With two engineers in
parallel, the production-ready milestone (P0 + P1) is about one working week.
