# Environment: DEV

Root configuration for the development environment. Reuses the same modules as
PROD; differences come only from variables (`terraform.tfvars`).

## What this root manages

- Container Apps environment + Container App (`modules/container-app`)
- Key Vault (`modules/key-vault`)
- Log Analytics workspace (+ optional Application Insights) (`modules/monitoring`)
- `Key Vault Secrets User` role assignment for the runtime identity

## What this root does **not** manage

| Resource | Owner | Why |
| --- | --- | --- |
| Resource group `tlead-dev-rg` | `bootstrap/terraform` | The RG is the authorization boundary for the OIDC identity; the identity cannot create the scope it is authorized on |
| Managed identity `tlead-dev-id` | `shared/terraform` | The `AcrPull` grant on the shared registry must be created by the same state that knows the identity (ADR-004) |
| Shared registry `tleadacr` | `shared/terraform` | Shared between DEV and PROD, single owner |

## State

- Backend: Azure Storage container `tfstate-dev`, key `dev.tfstate`
- Locking: Azure Blob lease (native to the azurerm backend)
- Auth to state: Entra ID (`use_azuread_auth = true`), storage account keys are disabled

## Usage

```bash
cd environments/dev
cp backend.tfbackend.example backend.tfbackend   # then edit
cp terraform.tfvars.example terraform.tfvars     # then edit

terraform init -backend-config=backend.tfbackend
terraform plan -out=tfplan
terraform apply tfplan
```

Local static validation (no Azure credentials needed):

```bash
terraform init -backend=false
terraform validate
```

## CI

Deployed by `.github/workflows/terraform-apply-dev.yml` on merge to `main`,
using the plan reviewed in the pull request. See `docs/deployment.md`.

## Container image

The plan workflow sets `image_tag` to the pull request head SHA, so by default
the image is `<acr>/api:<head sha>`. When the application image does not exist
yet in the shared registry, set the repository variable
`DEV_CONTAINER_IMAGE` to a full public placeholder reference (no registry
credentials are configured for images outside the shared ACR). Remove the
override once CI publishes a real image to `tleadacr.azurecr.io`.

The default `target_port` for DEV is `80` because the placeholder sample image
listens on 80. Set it to the port your API actually listens on (commonly `8080`)
when the real image is wired in — the Container Apps ingress target port must
match, otherwise the revision never becomes ready.
