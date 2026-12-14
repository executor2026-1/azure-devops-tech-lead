# Module: container-app

Creates a Container Apps environment and one Container App.

## Why the environment and the app share one module

The environment exists only to host this app: it is bound to the environment's
Log Analytics workspace and to the app's identity. Splitting them would add a
module boundary with no reuse benefit for a single-API platform. If a second
app is ever added to the same environment, extract
`azurerm_container_app_environment` into its own module then.

## Security decisions

- The app runs with a **user-assigned managed identity** (`identity_id`). The
  same identity is used for ACR pull (`registry.identity`) and for Key Vault
  secret references (`secret.identity`), so no registry password or secret
  value is ever configured here.
- Application secrets are passed only as **Key Vault references**:
  `key_vault_secrets = { DB_PASSWORD = "db-password" }` creates a Container App
  secret bound to `<key_vault_id>/secrets/db-password` and exposes it to the
  container as the `DB_PASSWORD` environment variable via `secretRef`.
  Terraform never reads the secret value, so it never enters state.
- `env_vars` is for non-sensitive configuration only.
- `enable_ingress` / `external_enabled` let an internal-only service stay
  private.

## Placeholders

The assignment does not include application-specific configuration. The
following are **placeholders** and must be confirmed with the application team:

- `target_port` (default `8080`)
- `image`
- CPU / memory / replica bounds

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | — | Container App name |
| `environment_name` | `string` | — | Container Apps environment name |
| `resource_group_name` | `string` | — | Resource group |
| `location` | `string` | — | Azure region |
| `log_analytics_workspace_id` | `string` | — | Workspace for logs |
| `identity_id` | `string` | — | User-assigned identity |
| `image` | `string` | — | Image reference |
| `registry` | `object({server})` | `null` | Private registry to pull from |
| `cpu` | `number` | `0.5` | CPU cores |
| `memory` | `string` | `1Gi` | Memory |
| `min_replicas` | `number` | `0` | Min replicas |
| `max_replicas` | `number` | `3` | Max replicas |
| `enable_ingress` | `bool` | `true` | Enable HTTP ingress |
| `external_enabled` | `bool` | `true` | Public ingress |
| `target_port` | `number` | `8080` | Container port |
| `env_vars` | `map(string)` | `{}` | Non-secret env vars |
| `key_vault_secrets` | `map(string)` | `{}` | Env var => Key Vault secret name |
| `key_vault_id` | `string` | `null` | Vault for secret references |
| `tags` | `map(string)` | `{}` | Tags |

## Outputs

| Name | Description |
| --- | --- |
| `container_app_id` | Container App resource ID |
| `container_app_name` | Container App name |
| `environment_id` | Environment resource ID |
| `environment_default_domain` | Environment default domain |
| `fqdn` | Public FQDN or `null` |
| `latest_revision_name` | Active revision name |
