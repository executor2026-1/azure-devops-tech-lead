# Bootstrap (platform foundation)

One-off root configuration that creates everything the CI pipelines need before
they can run:

| Resource | Why it lives here |
| --- | --- |
| Resource groups `tlead-dev-rg`, `tlead-prod-rg`, `tlead-shared-rg` | A resource group is the authorization boundary of the OIDC identities. An identity cannot create the scope it is authorized on (`docs/architecture.md`, ADR-004) |
| Storage account + `tfstate` container + pre-created state blobs | Remote state with blob-lease locking; blobs are pre-created so blob-scoped RBAC can be assigned before the first CI run |
| 3 Entra ID app registrations + service principals | One identity per trust relationship: plan (PR), dev (environment `dev`), prod (environment `prod`) |
| 3 federated identity credentials | GitHub OIDC trust, restricted by `sub` claim; no client secrets |
| Role assignments | RG-scoped and blob-scoped permissions only (see below) |

## Permissions granted

| Identity | Scope | Role | Reason |
| --- | --- | --- | --- |
| `gh-<repo>-plan` | `tlead-dev-rg`, `tlead-prod-rg`, `tlead-shared-rg` | Reader | Plan needs to read remote resources (data sources) |
| `gh-<repo>-plan` | each state blob | Storage Blob Data Contributor | Plan acquires the state lease |
| `gh-<repo>-dev` | `tlead-dev-rg` | Contributor | Manages DEV resources |
| `gh-<repo>-dev` | `tlead-dev-rg` | Role Based Access Control Administrator | Creates the `Key Vault Secrets User` assignment on the DEV vault |
| `gh-<repo>-dev` | `tlead-shared-rg` | Reader | Reads the shared registry via data source |
| `gh-<repo>-dev` | `dev.tfstate` | Storage Blob Data Contributor | **Only** the DEV state blob |
| `gh-<repo>-prod` | `tlead-prod-rg` | Contributor | Manages PROD resources |
| `gh-<repo>-prod` | `tlead-prod-rg` | Role Based Access Control Administrator | Creates the `Key Vault Secrets User` assignment on the PROD vault |
| `gh-<repo>-prod` | `tlead-shared-rg` | Reader | Reads the shared registry via data source |
| `gh-<repo>-prod` | `prod.tfstate` | Storage Blob Data Contributor | **Only** the PROD state blob |

No subscription-scope role assignment is created. The bootstrap operator needs
subscription-level rights (`Owner` or `User Access Administrator` +
`Contributor`) *once*; the pipelines never do.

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
   | `state_container_name` | `TF_STATE_CONTAINER` |
   | `environment_resource_group_names` | `TF_DEV_RESOURCE_GROUP`, `TF_PROD_RESOURCE_GROUP`, `TF_SHARED_RESOURCE_GROUP` |

## Notes

- Storage keys are disabled (`shared_access_key_enabled = false`); all access is
  Entra ID. The backend therefore uses `use_azuread_auth = true`.
- State blobs (`dev.tfstate`, `prod.tfstate`, `shared.tfstate`) are created
  **empty on purpose**. The azurerm backend treats an empty blob as "no state
  yet" and initialises it on first use, while the blob has to exist so that
  blob-scoped role assignments can be created before the first CI run. Never put
  placeholder bytes in them: a non-empty invalid state file would break
  `terraform init`. After creation, blob content is owned by each root's
  backend: bootstrap ignores `content_md5`/`content_type`/`size` and sets
  `prevent_destroy` so a later bootstrap plan never replaces a live state blob.
- Blob versioning and soft delete are enabled; the container is private.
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
