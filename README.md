# Azure DevOps Tech Lead — platform as code

Containerised API platform on Azure: Terraform modules, DEV/PROD environments,
GitHub Actions with OIDC and a production gate that applies exactly the plan a
human reviewed.

- **Client need:** migrate a containerised API to Azure with two isolated
  environments, no long-lived credentials, and a maintainable code base.
- **Delivered here:** infrastructure as code, four pipelines, security controls,
  and documentation written for a team of two Middle DevOps engineers.
- **Not delivered here:** any Azure deployment. Nothing has been applied to a
  subscription; see [Validation](#13-validation-status).

---

## 1. Repository structure

```
.
├── .github/
│   ├── workflows/
│   │   ├── terraform-validate.yml     # fmt + validate + checkov + apply guard (no Azure creds)
│   │   ├── terraform-plan.yml         # OIDC plan, artifact + PR summary
│   │   ├── terraform-apply-dev.yml    # applies the reviewed plan to DEV on merge
│   │   └── terraform-apply-prod.yml   # applies the reviewed plan to PROD after approval
│   └── CODEOWNERS
├── bootstrap/terraform/               # state storage, resource groups, OIDC identities, RBAC
├── shared/terraform/                  # container registry, runtime identities, AcrPull
├── modules/
│   ├── identity/                      # user-assigned managed identity
│   ├── container-registry/            # ACR (admin account disabled)
│   ├── container-app/                 # Container Apps environment + app
│   ├── key-vault/                     # Key Vault (RBAC model)
│   └── monitoring/                    # Log Analytics (+ optional App Insights)
├── environments/
│   ├── dev/                           # root configuration, tfstate-dev/dev.tfstate
│   └── prod/                          # root configuration, tfstate-prod/prod.tfstate
├── scripts/
│   ├── plan-summary.py                # secret-free plan summary for PR comments
│   ├── resolve-plan.sh                # finds the reviewed plan for a git tree
│   ├── verify-plan.sh                 # integrity/env/tree/TTL gates
│   └── guard-apply-workflows.sh       # fails if an apply workflow plans
├── docs/
│   ├── architecture.md                # design + ADRs
│   ├── security.md                    # credential model, RBAC, accepted risks
│   ├── deployment.md                  # setup order, gates, rollback, troubleshooting
│   ├── team-conventions.md            # branching, review, naming, on-call split
│   └── pr-review-checklist.md         # review checklist (no PR reviewed yet)
├── README.md
├── AI_USAGE.md
├── WORK_PLAN.md
├── CTO_SUMMARY.md
├── .checkov.yaml
└── .terraform-version
```

## 2. Architecture

Four root configurations, four independent state files, one linear dependency
chain:

```
bootstrap ──► shared ──► environments/dev
                     └─► environments/prod
```

| Layer | State | Contents | Applied by |
| --- | --- | --- | --- |
| `bootstrap` | `tfstate/bootstrap.tfstate` | state storage + per-environment containers, 3 resource groups, 3 OIDC identities and their RBAC | human, once |
| `shared` | `tfstate-shared/shared.tfstate` | ACR, per-environment runtime identities, `AcrPull` grants | human operator |
| `environments/dev` | `tfstate-dev/dev.tfstate` | CAE, Container App, Key Vault, Log Analytics, identity role assignments | CI on merge |
| `environments/prod` | `tfstate-prod/prod.tfstate` | same, stricter | CI after approval |

Each environment has its own resource group, Key Vault, Log Analytics workspace
and managed identity. Only the registry is shared.

Full design, module boundaries and six ADRs: [`docs/architecture.md`](docs/architecture.md).

### Why this shape

- **Why separate root configurations instead of workspaces:** workspaces share
  one credential scope, so "DEV cannot touch PROD" could not be enforced. Separate
  roots + separate OIDC identities make it structural.
- **Why the resource groups and runtime identities are platform-owned:** two
  dependency cycles (identity needs a scope to be authorized on; `AcrPull` needs
  registry + identity in one state). Explained in ADR-004.
- **Why the plan binds to a git tree, not a commit SHA:** the PR plan is
  generated against the PR merge ref; the merged commit has a different SHA but
  the same tree (ADR-005).

## 3. Technology choices

| Requirement | Choice | Why |
| --- | --- | --- |
| Cloud | Azure | client platform |
| Compute | Azure Container Apps | managed, scale-to-zero, no cluster to operate |
| Registry | Azure Container Registry (Basic) | cheapest SKU that supports managed-identity pull |
| Secrets | Azure Key Vault (RBAC model) | references resolved at runtime, no secret in state |
| Logs | Log Analytics workspace per environment | native Container Apps destination |
| APM | Application Insights, **opt-in** | adds no value without an instrumented app |
| IaC | Terraform ≥ 1.9 (pinned 1.17.3), azurerm `~> 4.81` | mature Azure provider, plan-based review |
| State | Azure Storage + blob lease | native locking, no extra component |
| CI/CD | GitHub Actions | source of truth already in GitHub |
| Auth | GitHub OIDC → Workload Identity Federation | no stored credential |
| Scanning | Checkov (`soft_fail: false`) | Terraform-aware, fast, no Azure creds |

Rejected alternatives: AKS (operational overhead for one API), Terraform
workspaces (shared credential scope), access-policy Key Vaults (not auditable in
the same RBAC surface), Vault/Consul (another system to run).

## 4. Terraform usage

```bash
# static validation, no Azure credentials required
terraform fmt -recursive -check

for d in bootstrap/terraform shared/terraform environments/dev environments/prod; do
  (cd "$d" && terraform init -backend=false -input=false -lockfile=readonly \
     && terraform validate)
done

checkov -d . --config-file .checkov.yaml     # optional local equivalent of CI
bash scripts/guard-apply-workflows.sh
```

Planning requires Azure credentials and a real backend:

```bash
cd environments/dev
cp backend.tfbackend.example backend.tfbackend   # edit: storage account, container=tfstate-dev, key=dev.tfstate
cp terraform.tfvars.example terraform.tfvars     # edit
terraform init -backend-config=backend.tfbackend
terraform plan -out=tfplan
```

Local `apply` against PROD is prohibited by team convention (`docs/team-conventions.md`);
PROD plans must come from a workflow run so they are bound to a tree SHA.

## 5. DEV vs PROD

| Setting | DEV | PROD |
| --- | --- | --- |
| Identity | `gh-<repo>-dev`, `environment:dev` | `gh-<repo>-prod`, `environment:prod` |
| RBAC scope | `tlead-dev-rg` | `tlead-prod-rg` |
| State container / key | `tfstate-dev` / `dev.tfstate` | `tfstate-prod` / `prod.tfstate` |
| `min_replicas` / `max_replicas` | 0 / 3 | 1 / 5 |
| Key Vault purge protection | on | on |
| Key Vault soft delete | 7 days | 90 days |
| Log retention | 30 days | 90 days |
| Log daily quota | 1 GB | 5 GB |
| Apply trigger | merge to `main` | manual dispatch + 1 approver |

Adding a third environment: copy `environments/dev`, change `environment` and the
backend key, add it to the bootstrap variables and the plan matrix. No module
changes.

## 6. CI/CD

| Workflow | Trigger | Credentials | Result |
| --- | --- | --- | --- |
| `terraform-validate.yml` | PR, push to any non-`main` branch | **none** | fmt, validate, Checkov, apply guard |
| `terraform-plan.yml` | PR touching Terraform | plan identity (read-only) | `plan-<env>-<tree>` artifact + PR comment |
| `terraform-apply-dev.yml` | push to `main` | DEV identity, `environment: dev` | DEV updated |
| `terraform-apply-prod.yml` | manual dispatch | PROD identity, `environment: prod` | PROD updated after approval |

`terraform-apply-prod.yml` has two jobs: `verify` (no write access, prints the
plan summary) and `apply` (environment `prod`, so GitHub blocks it until the
required reviewer approves).

### Production protection chain

1. **PR review** — branch protection requires an approval and the plan summary
   comment; rebase merges are blocked.
2. **Plan binding** — the apply job resolves the artifact by git tree, checks the
   checksum, environment, backend key, Terraform version and a 24-hour TTL.
3. **Environment approval** — one required reviewer on `prod`, deployment
   branches limited to `main`.
4. **Exact plan** — `terraform apply <saved plan>`; no `terraform plan` exists in
   the apply workflow, and `scripts/guard-apply-workflows.sh` fails CI if one is
   added.

PR review and environment approval are different controls and neither replaces
the other (`docs/deployment.md` §3).

## 7. OIDC authentication

```
GitHub Actions job ──(id-token: write)──► github.com OIDC ──► Entra ID
                                                             (federated credential)
                                                                     │
                                                             short-lived token
                                                                     ▼
                                                              Azure RBAC
```

| Identity | `sub` claim | Control-plane access |
| --- | --- | --- |
| plan | `repo:<owner>@<owner_id>/<repo>@<repo_id>:pull_request` | `Reader` on 3 RGs; custom `tlead-container-app-secrets-reader` (one action: `listSecrets`) on `tlead-dev-rg` and `tlead-prod-rg`; `Storage Blob Data Contributor` on state containers |
| dev | `repo:<owner>@<owner_id>/<repo>@<repo_id>:environment:dev` | `Contributor` + RBAC admin on `tlead-dev-rg` |
| prod | `repo:<owner>@<owner_id>/<repo>@<repo_id>:environment:prod` | `Contributor` + RBAC admin on `tlead-prod-rg` |

GitHub repositories created after 2026-07-15 use immutable OIDC subjects that
embed the owner and repository IDs (`github_owner_id`, `github_repository_id`
in bootstrap). Legacy name-based subjects are supported by leaving both null.

No client secret, no storage key, no PAT. The `environment:` subjects only match
when a job declares that GitHub Environment — which is the same object that holds
the required reviewer.

## 8. Security

Detailed in [`docs/security.md`](docs/security.md). Summary:

- OIDC only; zero long-lived credentials in the repository or in Azure.
- State: Entra-only access, no shared key, private container per environment,
  container-scoped RBAC, versioning + soft delete, blob lease locking.
- Secrets: Key Vault references, never values in Terraform.
- Least privilege: RG-scoped RBAC, per-environment state container permissions,
  no subscription-scope assignment for pipelines.
- Supply chain: pinned Terraform and provider versions, committed lock files,
  Actions pinned by commit SHA, minimal workflow `permissions`.
- Static analysis: Checkov blocking; 17 checks pass, 19 documented suppressions
  (all cost/scope decisions, listed in `docs/security.md` §6).

## 9. Production deployment procedure

1. Open a PR with the change; wait for `Terraform Plan` and read the PROD summary.
2. Get one approval; merge with **squash or merge commit** (not rebase).
3. Actions → `Terraform Apply (prod)` → Run workflow on `main`.
4. `verify` job resolves and validates the plan for the current tree and prints it.
5. Approve the `prod` environment deployment as the required reviewer.
6. `apply` re-validates and applies the exact plan, then runs a smoke check:
   latest revision is the ready revision, `runningState=Running`,
   `healthState=Healthy`, and the public endpoint stops returning 5xx
   (`scripts/smoke-check.sh`).

Rollback is a revert PR, or `az containerapp revision activate` for a bad image.
`terraform destroy` is not part of any workflow.

## 10. Team conventions

[`docs/team-conventions.md`](docs/team-conventions.md): branching, PR and review
rules, Terraform and naming conventions, module standards, security rules,
documentation requirements, incident/change management, and the split of
responsibilities between the two engineers.

## 11. AI usage

[`AI_USAGE.md`](AI_USAGE.md): tools used, the tasks AI assisted with, the review
that was required, and the working rules for the team. Only sessions that
actually happened are described.

## 12. Known limitations

| Limitation | Impact | Path forward |
| --- | --- | --- |
| Nothing deployed to Azure | Schema-valid, not proven deployable | deploy DEV from a real subscription (`WORK_PLAN.md` T1) |
| `shared/` and `bootstrap/` are applied manually | Operator needs elevated rights | `gh-tf-shared` identity + workflow |
| Public network endpoints (registry, Key Vault, state account, CAE) | Not VNet-isolated | private CAE + private endpoints + self-hosted runner |
| ACR Basic: no scanning, signing, geo-replication, retention | Weaker image supply chain | Premium SKU + Defender for Containers + Content Trust |
| Application placeholders (`target_port=8080`, image, no env vars, no secrets) | App may not start as-is | confirm with the application team |
| No alert rules, no dashboards, no backup/DR | Detection and recovery are manual | `WORK_PLAN.md` T5, T6, T7 |
| No application CI (build, scan, push image) | Images must be pushed manually | `WORK_PLAN.md` T4 |
| Plan artifacts contain sensitive values | 7-day retention, private repo only | move to a dedicated artifact store if required |
| Checkov suppressions for ACR/Premium features | Some controls not enforced | hardening backlog |
| `prevent_self_review` is disabled on `prod` (single collaborator) | The one engineer can approve their own deployment | enable it when the second engineer has write access (`WORK_PLAN.md` T17) |

## 13. Validation status

Executed in this delivery (commands and real results):

```
terraform fmt -recursive -check                       -> clean
terraform init -backend=false + terraform validate    -> Success! x4 (bootstrap, shared, dev, prod)
checkov -d . --config-file .checkov.yaml              -> Passed 17, Failed 0, Skipped 19
bash scripts/guard-apply-workflows.sh                 -> "Apply workflows contain no plan commands."
bash -n scripts/*.sh                                  -> syntax OK
python3 -m yaml on all workflow files                 -> parse OK
scripts/plan-summary.py on a synthetic plan           -> correct counts, no attribute values
scripts/verify-plan.sh unit checks                    -> happy path + env/tree/TTL/checksum
                                                         mismatches all fail closed
```

**Not executed, therefore not claimed:** `terraform plan`, `terraform apply`,
any Azure API call, Checkov for a live subscription, and any GitHub repository
configuration. `terraform validate` proves the configuration is structurally
valid; it does not prove it can be deployed.

## 14. Future improvements

Tracked with owners and acceptance criteria in [`WORK_PLAN.md`](WORK_PLAN.md):
real DEV/PROD deployment, application CI, private networking + Premium ACR
hardening, monitoring and alerting, backup/DR, cost optimisation, migration of
shared/bootstrap to pipelines, and the outstanding PR review task.
