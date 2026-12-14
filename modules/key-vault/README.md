# Module: key-vault

Creates the per-environment Key Vault that holds application secrets.

## Security decisions

- `enable_rbac_authorization = true` — access-policy model is not used. Access
  is granted through Azure RBAC (`Key Vault Secrets User` for the Container App
  identity), which is auditable and consistent with the rest of the platform.
- `purge_protection_enabled` is a variable: `true` in PROD (a deleted vault
  cannot be purged during the retention window), `false` in DEV to keep the
  environment disposable.
- No secret *values* are ever declared here. The module only creates the vault;
  secret material is written by operators or application pipelines. Terraform
  references secrets by name through Container App `secret` blocks
  (`key_vault_secret_id`), so no secret value passes through Terraform state.
- Public network access stays enabled. Key Vault firewall restrictions require
  private endpoints and a private Container Apps environment; recorded as a
  known limitation.

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | — | Vault name |
| `resource_group_name` | `string` | — | Owning resource group |
| `location` | `string` | — | Azure region |
| `purge_protection_enabled` | `bool` | `false` | Enable in PROD |
| `soft_delete_retention_days` | `number` | `7` | 7-90 days |
| `tags` | `map(string)` | `{}` | Tags |

## Outputs

| Name | Description |
| --- | --- |
| `id` | Resource ID (role-assignment scope, secret reference base) |
| `name` | Vault name |
| `uri` | Vault URI |
