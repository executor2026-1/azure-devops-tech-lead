# Bootstrap (platform foundation)

One-off root configuration that creates everything the CI pipelines need before
they can run:

| Resource | Why it lives here |
| --- | --- |
| Resource groups `tlead-dev-rg`, `tlead-prod-rg`, `tlead-shared-rg` | A resource group is the authorization boundary of the OIDC identities. An identity cannot create the scope it is authorized on (`docs/architecture.md`, ADR-004) |
| Storage account + `tfstate` bootstrap container + `tfstate-dev`, `tfstate-prod`, `tfstate-shared` | Remote state with blob-lease locking; one private container per root so container-scoped RBAC can isolate DEV and PROD |
| 3 Entra ID app registrations + service principals | One identity per trust relationship: plan (PR), dev (environment `dev`), prod (environment `prod`) |
| 3 federated identity credentials | GitHub OIDC trust, restricted by `sub` claim; no client secrets |
| Role assignments | RG-scoped and state-container-scoped permissions only (see below) |

## Permissions granted

| Identity | Scope | Role | Reason |
| --- | --- | --- | --- |
| `gh-<repo>-plan` | `tlead-dev-rg`, `tlead-prod-rg`, `tlead-shared-rg` | Reader | Plan needs to read remote resources (data sources) |
| `gh-<repo>-plan` | `tfstate-dev`, `tfstate-prod`, `tfstate-shared` | Storage Blob Data Contributor | Plan lists workspace blobs and acquires the state lease |
| `gh-<repo>-plan` | `tlead-dev-rg`, `tlead-prod-rg` | custom `tlead-container-app-secrets-reader` (`Microsoft.App/containerApps/listSecrets/action` only) | The azurerm provider refreshes Container Apps with `listSecrets`, even with no configured secrets; `Reader` does not include the action |
| `gh-<repo>-dev` | `tlead-dev-rg` | Contributor | Manages DEV resources |
| `gh-<repo>-dev` | `tlead-dev-rg` | Role Based Access Control Administrator | Creates the `Key Vault Secrets User` assignment on the DEV vault |
| `gh-<repo>-dev` | `tlead-shared-rg` | Reader | Reads the shared registry via data source |
| `gh-<repo>-dev` | `tfstate-dev` | Storage Blob Data Contributor | **Only** the DEV state container |
| `gh-<repo>-prod` | `tlead-prod-rg` | Contributor | Manages PROD resources |
| `gh-<repo>-prod` | `tlead-prod-rg` | Role Based Access Control Administrator | Creates the `Key Vault Secrets User` assignment on the PROD vault |
| `gh-<repo>-prod` | `tlead-shared-rg` | Reader | Reads the shared registry via data source |
| `gh-<repo>-prod` | `tfstate-prod` | Storage Blob Data Contributor | **Only** the PROD state container |

No subscription-scope role assignment is created. The bootstrap operator needs
subscription-level rights (`Owner` or `User Access Administrator` +
`Contributor`) *once*; the pipelines never do.

## Prerequisites

- The Azure subscription must have the required resource providers registered:
  `Microsoft.App`, `Microsoft.ContainerRegistry`, `Microsoft.KeyVault`,
  `Microsoft.OperationalInsights`, `Microsoft.ManagedIdentity` and
  `Microsoft.Storage`. On a fresh subscription, register them once before
  applying the layers, for example:
  `az provider register --namespace Microsoft.App --wait` (the first DEV apply
  failed with `409 MissingSubscriptionRegistration` until this was done).
- The operator needs permission to create Entra ID app registrations and to
  create role assignments on the target resource groups (or subscription).

## OIDC trust subjects

| Identity | Subject |
| --- | --- |
| plan | `repo:<org>@<owner_id>/<repo>@<repo_id>:pull_request` |
| dev | `repo:<org>@<owner_id>/<repo>@<repo_id>:environment:dev` |
| prod | `repo:<org>@<owner_id>/<repo>@<repo_id>:environment:prod` |

Repositories created after 2026-07-15 emit immutable OIDC subject claims with
the numeric owner and repository IDs embedded (`github_owner_id`,
`github_repository_id`). If both variables are null, bootstrap builds the legacy
name-based subjects `repo:<org>/<repo>:...` instead. The ID-bearing format cannot
be recycled if the owner or repository is renamed.

The `environment:` subjects only work because the apply workflows declare
`environment: dev` / `environment: prod`. A job without the environment
declaration cannot obtain those tokens. Wildcards are never used.

## Apply procedure (operator, once)

Requirements: Azure CLI logged in with subscription-level rights, Terraform
`1.17.3` (`tfenv`/`asdf` reads `.terraform-version`).

```bash
cd bootstrap/terraform
cp terraform.tfvars.example terraform.tfvars   # set state_storage_account_name, github_organization
```

1. **First apply with local state.** Bootstrap creates the state storage, so it
   cannot use it yet:

   ```bash
   terraform init            # no backend block yet -> local state
   terraform plan -out=bootstrap.tfplan
   terraform apply bootstrap.tfplan
   ```

   Local `terraform.tfstate` stays out of Git (`.gitignore`) and must be stored
   in the team password manager.

2. **Migrate bootstrap state to Azure Storage.**

   ```bash
   # add the backend block from backend.tf.example to versions.tf
   terraform init -migrate-state
   ```

3. **Export values for the GitHub configuration:**

   ```bash
   terraform output
   ```

   Map them to repository variables (see `docs/deployment.md`):

   | Output | GitHub variable |
   | --- | --- |
   | `tenant_id` | `AZURE_TENANT_ID` |
   | `subscription_id` | `AZURE_SUBSCRIPTION_ID` |
   | `client_id_plan` | `AZURE_CLIENT_ID_PLAN` |
   | `client_id_dev` | `AZURE_CLIENT_ID_DEV` |
   | `client_id_prod` | `AZURE_CLIENT_ID_PROD` |
   | `state_resource_group_name` | `TF_STATE_RG` |
   | `state_storage_account_name` | `TF_STATE_SA` |
   | `state_container_prefix` | `TF_STATE_CONTAINER` (prefix; env containers are `<prefix>-<env>`) |
   | `environment_resource_group_names` | `TF_DEV_RESOURCE_GROUP`, `TF_PROD_RESOURCE_GROUP`, `TF_SHARED_RESOURCE_GROUP` |

## Notes

- Storage keys are disabled (`shared_access_key_enabled = false`); all access is
  Entra ID. The backend therefore uses `use_azuread_auth = true`.
- State lives in one private container per root: `tfstate` for the bootstrap
  root itself, `tfstate-dev`, `tfstate-prod` and `tfstate-shared` for the other
  roots. Terraform's azurerm backend lists blobs in the container during
  `terraform init`, so RBAC is granted at container scope. State blobs are
  created by each root's backend on first use. Never place invalid bytes in a
  state blob: they would break `terraform init`.
- Blob versioning and soft delete are enabled; all state containers are private.
- Public network access stays enabled because GitHub-hosted runners have dynamic
  IPs. See `docs/security.md` for the accepted risk and the private-endpoint
  path.
- Changing the GitHub repository name or organisation invalidates the OIDC
  subjects. Re-apply bootstrap with the new values and update the workflow
  references. If the repository is recreated, `github_owner_id`/
  `github_repository_id` also change; update them and re-apply. Repositories
  created after 2026-07-15 use immutable subject claims by default, so both IDs
  are required to avoid `AADSTS700213` on `azure/login`.
- This configuration is **never** applied by CI. It is the layer that grants CI
  its permissions.
