# Architecture

## 1. Context

A SaaS company runs a containerised API. The platform team must deliver two
isolated Azure environments (DEV, PROD) from one repository, with no long-lived
credentials, a human approval gate in front of production, and a code base a
team of two Middle DevOps engineers can maintain.

Non-goals for this iteration: multi-region, private networking, application
CI (build/push), Kubernetes, and per-service granularity. Those are planned in
`WORK_PLAN.md`.

**Current deployment status:** `bootstrap`, `shared` and `environments/dev` have
been applied in a real Azure subscription and DEV is healthy; `environments/prod`
is planned but not applied.

## 2. Layers and ownership

```
┌──────────────────────────────────────────────────────────────────────┐
│ bootstrap/terraform        state: tfstate/bootstrap.tfstate          │
│ resource groups · state storage · OIDC identities · RBAC             │
│ applied manually, once, with subscription-level rights                │
└───────────────┬──────────────────────────────────────────────────────┘
                │ grants
┌───────────────▼──────────────────────────────────────────────────────┐
│ shared/terraform      state: tfstate-shared/shared.tfstate           │
│ Azure Container Registry · per-env runtime identities · AcrPull      │
│ applied manually by an operator (rare, deliberate change)            │
└───────────────┬──────────────────────────────────────────────────────┘
                │ read-only data sources
┌───────────────▼─────────────────────────┐   ┌────────────────────────┐
│ environments/dev   state: tfstate-dev/  │   │ environments/prod      │
│ CAE · Container App · Key Vault ·       │   │ state: tfstate-prod/   │
│ Log Analytics · MI role assignments     │   │ same modules, stricter │
│ applied by CI after PR review           │   │ applied after approval │
└─────────────────────────────────────────┘   └────────────────────────┘
```

| Concern | Owner | Rationale |
| --- | --- | --- |
| State storage | `bootstrap` | Must exist before any remote-backed root can initialise |
| Resource groups | `bootstrap` | Authorization boundary for CI identities (ADR-004) |
| Runtime identities | `shared` | Needed by the `AcrPull` grant in the same state (ADR-004) |
| Registry | `shared` | One owner for a resource used by both environments |
| Everything else per environment | `environments/*` | Isolated lifecycle, isolated permissions |

## 3. Environment parity

Both environments call the same modules; the only differences are variables:

| Variable | DEV | PROD |
| --- | --- | --- |
| `min_replicas` | 0 (scale to zero) | 1 |
| `max_replicas` | 3 | 5 |
| `kv_soft_delete_retention_days` | 7 | 90 |
| `log_retention_days` | 30 | 90 |
| `log_daily_quota_gb` | 1 | 5 |
| `container_image` | public placeholder / ACR | ACR only |

Adding a third environment (`staging`) requires:

1. `cp -r environments/dev environments/staging`
2. change `environment`, backend key and names in `terraform.tfvars`
3. add the environment name to the `bootstrap` variables (creates the OIDC
   identity and the resource group)
4. add one entry to the `terraform-plan.yml` matrix and create the GitHub
   Environment

No module changes.

## 4. Naming and tagging

`<prefix>-<env>-<suffix>`: `tlead-dev-cae`, `tlead-prod-kv`, `tlead-dev-law`.
Shared resources use the `shared` scope instead of an environment
(`tleadacr`, `tlead-shared-rg`). Terraform state uses one container per root
(`tfstate-dev`, `tfstate-prod`, `tfstate-shared`; `tfstate` for bootstrap)
with keys `dev.tfstate`, `prod.tfstate`, `shared.tfstate`.

Every resource carries `environment`, `managed_by=terraform`, `owner`,
`cost_center`. Tags drive cost reporting and are also the fastest way to spot a
resource that was created outside Terraform.

## 5. Architecture decision records

### ADR-001 — Reusable modules, thin environment roots

**Decision.** Five modules (`identity`, `container-registry`, `key-vault`,
`monitoring`, `container-app`), four root configurations, four state files.

**Why.** The assignment requires reusable modules and minimal changes to add an
environment. Duplicating resource definitions per environment would drift within
a month. A single root with workspaces was rejected: workspaces share the same
credential scope, which makes "DEV cannot touch PROD" unenforceable.

### ADR-002 — Remote state in Azure Storage, Entra-only, container per root

**Decision.** One storage account, one private container per root
(`tfstate-dev`, `tfstate-prod`, `tfstate-shared`; bootstrap state in `tfstate`).
Shared keys are disabled, the backend authenticates with Entra ID
(`use_azuread_auth`), blob versioning and soft delete are on, and each CI
identity has `Storage Blob Data Contributor` on **its own state container only**.

**Why.** Blob lease is the native locking mechanism of the azurerm backend; no
extra component to operate. The azurerm backend lists blobs in the container
during `terraform init`, so a role scoped to a single blob fails with
`403 AuthorizationPermissionMismatch`. A per-environment container is the
smallest scope that works and still enforces "separate permissions for DEV and
PROD state": `gh-tf-dev` has no role on `tfstate-prod` and cannot read
`prod.tfstate` even if a workflow is edited. Bootstrap creates the containers
and container-scoped role assignments because the scope must exist before a
role assignment can be created on it.

**Trade-off.** The plan identity needs `Storage Blob Data Contributor` on all
three environment containers (planning lists blobs and acquires the lease).
Granular "lock-only" permission does not exist. Mitigation: the plan identity
has `Reader` at the control plane, put table changes are visible in the Activity
Log, and blob versioning allows recovery from a corrupted state.

### ADR-003 — Three OIDC identities, no secrets

**Decision.** Separate app registrations for plan (`pull_request` subject), DEV
(`environment:dev` subject) and PROD (`environment:prod` subject). Workload
Identity Federation only; no client secrets, no service-principal passwords.
Subject matching uses the immutable format (`repo:<owner>@<owner_id>/<repo>@<repo_id>:...`)
for repositories created after 2026-07-15, and the legacy name-based format when
no IDs are configured.

**Why.** The `sub` claim is the only thing that distinguishes a DEV job from a
PROD job. Binding DEV to `environment:dev` and PROD to `environment:prod` means
a workflow must declare that environment to receive a token, and environment
protection rules are then impossible to bypass.

**Trade-off.** The plan identity uses the `pull_request` subject. It is
read-only at the control plane except for its state-container permissions and the
one-action `listSecrets` role, but a malicious approved PR could in theory
corrupt state (recoverable via versioning). Fork PR workflows require maintainer
approval (`all_external_contributors`), never use `pull_request_target`, and
receive no repository secrets. Branch protection requires review and checks
before merge. The same PR-accessible plan subject is a documented residual risk;
see `docs/security.md` §7.

### ADR-004 — Resource groups and runtime identities are platform-owned

**Decision.** `bootstrap` creates the resource groups; `shared` creates the two
runtime managed identities and the `AcrPull` grants. Environment roots reference
them read-only.

**Why.** Two dependency cycles would otherwise appear:

1. *RG cycle*: a CI identity needs `Contributor` on `tlead-dev-rg`, but the
   assignment must exist before the identity can create the RG. Granting
   subscription-wide `Contributor` to avoid the cycle was rejected as a violation
   of least privilege.
2. *AcrPull cycle*: `AcrPull` needs both the registry (`shared`) and the
   identity's principal ID (`environments/dev`). Whichever root owns one of them
   would have to depend on the other.

Keeping identity **lifecycle** in the platform layer does not weaken isolation:
the identities are still separate objects in separate resource groups, and the
permission to create them is held by a human operator, not by a CI pipeline. This
also prevents an environment pipeline from writing role assignments on the
shared registry (an image-push escalation path into PROD).

**Trade-off.** A deviation from the literal wording of the assignment (managed
identity listed as an environment resource). Documented here on purpose.

### ADR-005 — Plan binding by environment and git tree, 24h TTL

**Problem.** A PR plan is generated against `refs/pull/N/merge`; after merge the
commit on `main` has a different SHA. Binding the artifact to a commit SHA would
break on every PR.

**Decision.** The artifact is bound to `(environment, git tree SHA)` plus the
Terraform version, backend key and a 24-hour TTL. The apply workflow never runs
`terraform plan`; it downloads the reviewed artifact and applies it.

**Why it is sound.** For merge commits and squash merges the tree of the merge
ref equals the tree that lands on `main`, so "same tree" means "same
configuration". Rebase merges are prohibited by the branch protection ruleset
(they can rewrite trees when `main` moved). Terraform itself refuses to apply a
saved plan if the remote state serial changed, which closes the remaining
window.

**Enforcement.** See `docs/deployment.md` (gate table) and
`scripts/verify-plan.sh`.

### ADR-006 — Public endpoints, Basic registry, no private networking

**Decision.** Public Container Apps environment, public Key Vault and registry
endpoints, Basic ACR SKU, no VNet integration.

**Why.** Private endpoints require a private Container Apps environment
(`infrastructure_subnet_id`) plus a VNet, private DNS zones, and self-hosted
runners for Terraform state access. That is a materially larger platform than a
3-4 hour assignment, and it does not change the security properties that matter
most here (no static credentials, least privilege, isolated environments,
reviewed plans).

**Trade-off.** Acknowledged in `docs/security.md` (risk table) and tracked as a
hardening task in `WORK_PLAN.md`.

## 6. Runtime data flow

```
GitHub Actions (OIDC) ──► Azure RM ──► Terraform state (blob)
        │
        └─ terraform apply (saved plan)
                │
                ├─► Log Analytics workspace  ◄── Container Apps environment
                │                                      ▲
                ├─► Container App ─────────────────────┘
                │        │ user-assigned MI
                │        ├─► ACR (AcrPull)      image pull
                │        └─► Key Vault (Secrets User)  secret refs
                └─► Application Insights (optional, off by default)
```

The application never receives a credential from Terraform. Images are pulled
with the managed identity, secrets are resolved at runtime by the Container App
using the same identity, and the container sees them as ordinary environment
variables backed by `secretRef`.
