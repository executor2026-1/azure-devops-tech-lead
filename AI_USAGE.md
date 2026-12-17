# AI usage

This document records **only sessions that actually happened**. Nothing here is
reconstructed from memory of "what an AI usually does", and no prompt, tool or
defect has been invented for illustration.

## 1. Tools used

| Tool | Model | Where it was used | What it could not do |
| --- | --- | --- | --- |
| OpenCode (terminal coding agent) | DeepSeek V4.1 Flash Free | Whole implementation: reading `AGENTS.md`, designing the architecture, writing Terraform modules and root configurations, writing the four GitHub Actions workflows and helper scripts, writing documentation, running local validation. Later deployment session: inspecting the local Azure CLI session and real Terraform plans, running bootstrap/shared applies and CI-triggered DEV applies **only after explicit per-step user approval**, diagnosing provider/CI errors, fixing smoke-check and drift issues, configuring GitHub protection settings after explicit approval | Could not initiate Azure login on its own; never allowed to apply, merge or destroy without explicit user authorization; never saw state files or secret values; PROD not applied |

No other AI tool was used for this delivery. During the deployment stage the
agent used the operator's existing Azure CLI and GitHub CLI sessions on the
workstation. Subscription, tenant, repository and OIDC client IDs appeared in
tool output (they are identifiers, not secrets). No client secret, access token,
Terraform state file content or Key Vault secret was sent to the model.

## 2. What AI assisted with

| Task | AI role | Human role |
| --- | --- | --- |
| Reading and structuring the assignment | Extract requirements, map them to artefacts | Provided and approved the requirement interpretation |
| Architecture and ADRs | Drafted module boundaries, dependency order, plan-binding mechanism | Approved architecture, corrected defaults (prefix, region, TTL, approver count) |
| Terraform modules and roots | Full implementation | Reviewed the design decisions (ADR-004 deviation) |
| GitHub Actions workflows | Full implementation incl. plan-integrity gates | Reviewed the PROD protection model |
| Local validation | Ran `fmt`, `init -backend=false`, `validate`, Checkov, script tests | No Azure validation possible in this environment |
| Documentation | Drafted all Markdown | Reviewed/tracked against the real repository and deployment evidence |
| First real deployment | Prepared gitignored tfvars/backend, reviewed plans, executed bootstrap, shared and CI-driven DEV applies after explicit approval, diagnosed provider/CI errors | Approved each apply/merge step, selected `swedencentral` after West Europe returned `RequestDisallowedByAzure`, approved GitHub repository variables, federated credential update and custom role |
| CI failure diagnosis | Read the failed plan run log, identified immutable OIDC subject format for a repository created after 2026-07-15 | Confirmed the cause against GitHub/Microsoft documentation and approved the credential update |

AI acted as an implementation accelerator on a design that was explicitly
approved in conversation. The security-relevant decisions (OIDC trust subjects,
per-environment state container RBAC, "apply the tree-bound plan", no
subscription-scope RBAC) were stated as requirements or agreed before code was
written; they were not delegated to the model.

## 3. Important prompts

Actual instructions from this delivery (translated from Russian for readability
of the record; the originals are the conversation history):

1. *"Read AGENTS.md and confirm that you have loaded the project instructions.
   Briefly describe your role, the architecture to be implemented, the security
   requirements, which actions need my prior authorisation, and your plan. Do not
   change, create or run anything yet."*
   — produced the requirement summary and the phased plan; no files were touched.
2. *"Architecture approved in general. Use these defaults: prefix `tlead`, region
   `westeurope`, a separate plan identity, PROD plan TTL 24 hours, one required
   approver. Before implementing, clarify and record in the architecture:
   (1) the order of Managed Identity, shared ACR and AcrPull creation without
   cyclic dependencies between Terraform states; (2) how the Terraform plan is
   handed from PR to Apply, given that the PR SHA and the merge commit SHA can
   differ; (3) how to guarantee that exactly the reviewed plan is applied and not
   a re-generated one. Keep the 3–4 hour limit, do not add redundant
   infrastructure. Then implement the local project files. Do not perform Azure
   login, do not create Azure resources or the GitHub repository, do not push,
   commit, apply or destroy. Work sequentially: skeleton and Terraform, then
   CI/CD, then documentation and checks."*
   — the three clarifications became ADR-004, ADR-005 and the gate table in
   `docs/deployment.md`.
3. *"implement"* — execution of the approved plan.
4. *"Yes, apply bootstrap (recommended)"* — explicit approval to apply the
   32-resource bootstrap plan to the real Azure subscription. The apply stopped
   on the West Europe region restriction; the remaining resources were applied
   after the next approval below.
5. *"Sweden Central (recommended)"* — chosen replacement region for the state
   storage account and all workload resources. Resource groups already created
   in `westeurope` were kept (their location is metadata only).
6. *"Yes, apply shared (recommended)"* — explicit approval for the shared root
   plan (ACR `tleadacr`, DEV/PROD runtime managed identities, `AcrPull` grants).
7. *"Yes, set the variables (recommended)"* — explicit approval to set the
   GitHub repository variables and to add the optional `DEV_CONTAINER_IMAGE` /
   `PROD_CONTAINER_IMAGE` override to the plan workflow.
8. *"Yes, update credentials (recommended)"* — explicit approval to apply the
   bootstrap plan that changed the three federated identity credentials to the
   immutable OIDC subject format.
9. *"Yes, apply and migrate (recommended)"* — explicit approval to create the
   per-environment state containers, switch state RBAC to container scope, grant
   the operator access to `tfstate-shared`, and migrate `shared` state into it.
10. *"Yes, merge PR #1 (recommended)"* — explicit approval to merge the pull
    request into `main`, which triggered the DEV apply workflow.
11. *"Yes, register Microsoft.App (recommended)"* — explicit approval to
    register the missing resource provider in the subscription after the first
    DEV apply failed with `MissingSubscriptionRegistration`.
12. *"Yes, create the custom role (recommended)"* — explicit approval to add
    the one-action `tlead-container-app-secrets-reader` role definition and
    assign it to the plan identity on the DEV/PROD resource groups.
13. *"Yes, merge PR #2 (recommended)"* — explicit approval to merge the fix
    for the DEV target port and smoke check into `main` and apply the reviewed
    plan to DEV.
14. *"Yes, merge PR #3 (recommended)"* — explicit approval to merge the smoke-check
    recovery and Consumption workload-profile fix; the merge triggered the green
    DEV apply run `50169181860`.
15. *"Yes, configure protection (recommended)"* — explicit approval to set the
    fork PR approval policy (`all_external_contributors`), branch protection on
    `main` (PR review, Code Owner review, required status checks, no force
    push/delete) and merge settings (merge/squash only, no rebase).

Prompts that will be needed for the remaining work (for example the PR review,
which requires the real PR URL) are **not** listed here, because they have not
happened.

## 4. AI-generated mistakes, and how they were detected

All of the following were produced by the model in this session and caught
before delivery. They are recorded because they illustrate the failure modes to
watch for, not to discredit the tooling.

| # | Mistake | How it was detected | Fix |
| --- | --- | --- | --- |
| 1 | Wrote a second `required_providers` block in `backend.tf` while `providers.tf` already had one | `terraform init` → `Error: Duplicate required providers configuration` | Split into `versions.tf` (constraints), `backend.tf` (backend only), `providers.tf` (provider config) |
| 2 | Overwrote `bootstrap/terraform/main.tf` by writing the file twice, silently losing the `terraform`/`provider` blocks | `terraform init` tried to download the *latest* provider (`Finding latest version ... 5.16.0`), which exposed that the version constraint had disappeared | Re-added the blocks in dedicated files; added the failure mode to the local validation routine |
| 3 | Used the deprecated argument `enable_rbac_authorization` | `terraform validate` warning: "renamed to `rbac_authorization_enabled`" | Renamed and re-validated |
| 4 | Guard script matched the *step name* `terraform apply (reviewed plan, no re-plan)` and reported a false violation | Ran the script — it failed on its own repository | Rewrote the matcher to ignore step names/comments, then proved it with a positive and a negative test |
| 5 | First design put the runtime managed identity in the environment root together with the `AcrPull` grant, which cannot be created without the registry and the identity in the same state | Caught during the dependency analysis the user asked for (before any code) | Moved identity lifecycle to `shared`, documented as ADR-004 |
| 6 | Assumed `terraform plan` output was safe to print in CI logs | Reviewed while writing the plan workflow: Terraform renders sensitive attribute values in plan output | Plan output is redirected to a file; only error lines are printed; the PR comment contains addresses and actions only |
| 7 | First Checkov run produced 19 findings; the initial instinct was to add a global skip list | Ran Checkov locally, read every check's implementation, classified them | One real defect fixed in code (Key Vault purge protection was `false` in DEV), the remaining 18 documented as inline suppressions with reasons plus a risk register |
| 8 | Referenced a non-existent version constraint assumption (`~> 4.81` while the installed provider resolved to 5.x) | The same `terraform init` output as #2 forced a check of the actual registry versions | Versions verified against the provider registry before pinning |
| 9 | Defaulted everything to `westeurope`, which is closed to new subscriptions (`aka.ms/locationineligible`) | The first real bootstrap apply returned `403 RequestDisallowedByAzure` on the state storage account; the Microsoft troubleshooting page confirmed the cause | Added `state_location`, reused existing resource groups in `westeurope`, moved workload roots and workflow fallbacks to `swedencentral` |
| 10 | Bootstrap provider used key-based auth for storage data-plane calls while `shared_access_key_enabled = false` | Interrupted bootstrap apply: `403 KeyBasedAuthenticationNotPermitted` while waiting for the Blob Service | Set `storage_use_azuread = true` in the bootstrap `azurerm` provider |
| 11 | Used `azurerm_storage_blob.*.id` as an Azure RBAC scope for blob-level state permissions | `terraform apply` failed with `404 MissingSubscription`; the ID turned out to be a data-plane URL, not an ARM resource ID | Compose the ARM blob scope from the storage account ID, container name and blob name |
| 12 | Used deprecated `storage_account_name`/`storage_container_name` on container/blob resources | `terraform plan` deprecation warnings in azurerm 4.x | Replaced with `storage_account_id` / `storage_container_id` |
| 13 | Plan workflow always set `image_tag` to the PR head SHA, producing a non-existent `tleadacr.azurecr.io/api:<sha>` for the first DEV deploy | Detected while preparing the first real DEV plan because no application image exists in ACR yet | Added optional `DEV_CONTAINER_IMAGE`/`PROD_CONTAINER_IMAGE` repository variables passed as `TF_VAR_container_image`; unset keeps the old ACR behaviour |
| 14 | Bootstrap federated credentials used the legacy OIDC subject `repo:<org>/<repo>:...`, but the recreated repository (after 2026-07-15) emits immutable subjects with owner/repo IDs | First real CI plan run failed at `azure/login` with `AADSTS700213` showing the subject `repo:owner@id/repo@id:...` | Added `github_owner_id`/`github_repository_id` and immutable subject formatting; updated the 3 credentials in Azure |
| 15 | `azurerm_storage_blob` with `source_content = ""` planned to replace `shared.tfstate` after the shared root wrote its state, risking destruction of live state | Detected by inspecting the bootstrap plan before apply (`replace_paths: content_md5`), never applied | Added `lifecycle` `ignore_changes = [content_md5, content_type, size]` and `prevent_destroy = true` on state blobs; re-planned to 3 credential updates only |
| 16 | Assumed blob-scoped `Storage Blob Data Contributor` would let the azurerm backend operate on a single state blob | First real CI plan run authenticated via OIDC and then failed in `terraform init` with `403 AuthorizationPermissionMismatch` on `listing blobs`: the backend lists the container during init | Replaced blob-scoped RBAC with one dedicated state container per root (`tfstate-dev`, `tfstate-prod`, `tfstate-shared`; `tfstate` for bootstrap), container-scoped roles, removed the obsolete blob resources from bootstrap state without deleting data, migrated `shared` state with `terraform init -migrate-state`, and re-verified `No changes` |
| 17 | DEV used the module default `target_port = 8080` with the public placeholder image, which listens on 80; the smoke check only asserted `provisioningState == Succeeded` | After the first successful DEV apply the Container App was `Succeeded` but the revision stayed `Activating`, startup probes failed, and the public URL returned 504; the weak smoke check still passed | Changed the DEV default target port to 80 for the placeholder image, documented the real-port requirement, and replaced the smoke check with `scripts/smoke-check.sh` (ready revision, `Running`, `Healthy`, non-5xx endpoint). A first version of the script read only the first line of a multi-value `az -o tsv` query and was corrected before commit |
| 18 | Assumed the read-only plan identity (`Reader` on the resource groups) could refresh a deployed Container App | The next PR plan failed with `Error: retrieving secrets for Container App ... listSecrets`: the azurerm provider calls `listSecrets` during refresh even when no secrets are configured | Added a subscription-scoped custom role definition with only `Microsoft.App/containerApps/listSecrets/action` and assigned it to the plan identity on DEV/PROD RGs. Rejected the broader `Container Apps Operator` role because its wildcard also grants log streaming and exec |
| 19 | The first version of `scripts/smoke-check.sh` gave up after 600 s, but an ingress-only change (`target_port`) does not create a new revision; the old failed revision stayed `ActivationFailed` until Azure's next reconciliation cycle | The PR #2 DEV apply step succeeded, then the smoke check failed after 600 s while the revision was still `ActivationFailed`; a manual check minutes later showed `Running`/`Healthy` and HTTP 200 | Increased the timeout to 900 s and added one guarded `az containerapp revision restart` after 120 s if the ready revision is still unhealthy. The restart is operational recovery, does not change infrastructure, and cannot make a broken image healthy |
| 20 | The `container-app` module omitted the default `Consumption` workload profile, so Azure created it but the provider planned to remove it on every plan (and `workload_profile_name` on the Container App drifted with it) | The post-fix PR #3 plan still showed updates for DEV even though PR #2 had just applied the same changes; inspecting the plan JSON showed only `workload_profile` and then `workload_profile_name` | Added an explicit `workload_profile { name = "Consumption", workload_profile_type = "Consumption" }` block without min/max counts (not supported for Consumption and otherwise a source of drift) and pinned `workload_profile_name = "Consumption"` on the Container App. Re-planned to confirm no changes |
| 21 | Assumed the subscription was already registered for `Microsoft.App` like the other providers | First DEV apply failed with `409 MissingSubscriptionRegistration: The subscription is not registered to use namespace 'Microsoft.App'` | Registered the provider once after explicit approval (`az provider register --namespace Microsoft.App --wait`) and documented the provider prerequisites in `bootstrap/terraform/README.md` and `docs/deployment.md` |
| 22 | Documentation described branch protection and fork hardening as requirements, but the repository actually had no protection on `main` and the fork approval policy was `first_time_contributors` (public repository) | A read-only API check (`branches/main/protection`, `fork-pr-contributor-approval`) returned `Branch not protected` and `first_time_contributors`; caught while preparing the final deployment-state documentation | After explicit approval, configured `all_external_contributors`, branch protection on `main` (PR + Code Owner review + required checks, no force push/delete), merge methods merge/squash only, and documented the single-collaborator admin bypass as T17 |

What was **not** mismanaged: no validation result was fabricated. The commands
in `README.md` §13 were actually executed; every real deployment step (bootstrap,
shared, DEV apply, GitHub settings) was run only after explicit approval, and
failed steps/errors are recorded above. `terraform destroy` was never executed,
the dangerous state-blob replacement plan (#15) was rejected before apply, and
PROD was never applied.

## 5. Human review requirements

Non-negotiable for anything AI-assisted:

1. **Read the diff, not the summary.** The model can describe a change
   confidently and wrongly.
2. **Review the plan.** A one-line HCL change can be a resource replacement.
3. **Check every permission change.** New `azurerm_role_assignment`,
   `principal_id`, `scope` or OIDC subject must be read line by line and matched
   against `docs/security.md`.
4. **Check every suppression.** A new `#checkov:skip` without a written reason
   and a registry entry is a defect.
5. **Never trust "it validates".** `terraform validate` says nothing about
   deployability, quota, naming collisions or cost.
6. **Treat generated documentation as a claim to verify** against the code.

AI must never be the authority for an infrastructure security decision. It can
draft; a human decides and signs off.

## 6. Safe rollout inside the DevOps team

Start narrow, keep the review bar high:

| Phase | Scope | Rules |
| --- | --- | --- |
| 1 — Local assistance | Documentation drafts, `terraform fmt`/lint fixes, writing test data, code explanation | Output is reviewed like a junior engineer's work; nothing is committed unreviewed |
| 2 — Code suggestions | Boilerplate modules, workflow steps, scripts, test cases | PR description must state that AI assisted; the author runs the full local validation chain |
| 3 — Analysis | Log/`terraform plan` interpretation, dependency analysis, cost explanation | Only sanitised input; the conclusion is verified against the actual evidence |
| 4 — Not allowed | Applying to PROD, changing permissions unattended, handling secrets, making security policy decisions | No exceptions |

Practical guardrails:

- Add AI-assisted changes as a normal PR with the same review requirements. No
  "AI fast lane".
- Never paste into an AI tool: secrets, customer data, subscription/tenant IDs,
  internal hostnames, plan files or state files. If a prompt needs context, reduce
  it to the structure, not the values.
- Keep an `AI_USAGE.md` entry per non-trivial session (what was asked, what was
  produced, what was wrong).
- If a secret ever reaches an AI tool: rotate it first, then write the incident
  note. Do not "delete the chat".
- Two engineers must be able to explain any AI-assisted change without the AI.
