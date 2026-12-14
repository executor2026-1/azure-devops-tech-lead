# Module: monitoring

Creates the Log Analytics workspace used by the Container Apps environment and,
optionally, a workspace-based Application Insights instance.

## Design notes

- Container Apps sends console/system logs to Log Analytics through the
  environment's `log_analytics_workspace_id`. That is the primary observability
  signal and it is always enabled.
- Application Insights is opt-in (`enable_app_insights`). It is useful for
  request-level telemetry and distributed tracing, but it adds cost and requires
  an SDK/agent in the application. Enabling it without an instrumented app adds
  no value, so the default is `false`.
- `daily_quota_gb` is a blunt but effective cost guardrail for a small platform.
- Alert rules (metric alerts + action groups) are intentionally **not** created
  here. They need real traffic baselines and an on-call destination, which are
  client decisions. Tracked in `WORK_PLAN.md`.

## Inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | — | Workspace name |
| `resource_group_name` | `string` | — | Owning resource group |
| `location` | `string` | — | Azure region |
| `sku` | `string` | `PerGB2018` | Log Analytics SKU |
| `retention_in_days` | `number` | `30` | 30-730 days |
| `daily_quota_gb` | `number` | `1` | Daily ingestion cap |
| `enable_app_insights` | `bool` | `false` | Create Application Insights |
| `tags` | `map(string)` | `{}` | Tags |

## Outputs

| Name | Description |
| --- | --- |
| `workspace_id` | Workspace resource ID |
| `workspace_name` | Workspace name |
| `app_insights_id` | Application Insights ID or `null` |
| `app_insights_connection_string` | Sensitive connection string or `null` |
