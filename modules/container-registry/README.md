# Module: container-registry

Creates the Azure Container Registry shared by DEV and PROD.

## Security decisions

- `admin_enabled = false` — the registry admin account is a long-lived static
  credential, so it stays off. Pulls are authenticated with the Container App's
  user-assigned managed identity (`AcrPull`).
- `public_network_access_enabled` defaults to `true`. Making the registry
  private requires private endpoints plus a private Container Apps environment
  (`infrastructure_subnet_id`), which is deliberately out of scope. This is
  recorded as a known limitation.

## Ownership

The registry is deployed by the `shared` root configuration and its state is
separate from `dev.tfstate` / `prod.tfstate`, so DEV and PROD can never
independently manage the same resource.

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | — | Globally unique registry name |
| `resource_group_name` | `string` | — | Owning resource group |
| `location` | `string` | — | Azure region |
| `sku` | `string` | `Basic` | `Basic`, `Standard` or `Premium` |
| `admin_enabled` | `bool` | `false` | Keep the admin account disabled |
| `public_network_access_enabled` | `bool` | `true` | Public endpoint |
| `tags` | `map(string)` | `{}` | Tags |

## Outputs

| Name | Description |
| --- | --- |
| `id` | Resource ID (role-assignment scope) |
| `name` | Registry name |
| `login_server` | `*.azurecr.io` hostname |
