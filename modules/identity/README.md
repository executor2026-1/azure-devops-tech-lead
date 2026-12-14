# Module: identity

Creates a single user-assigned managed identity.

Used for:

- the runtime identity of a Container App (image pull + Key Vault access).

## Why this is a separate module

The identity is consumed by `container-app` (as `identity_id`) and by role
assignments that live in the environment root configuration. Keeping it in a
module makes the identity reusable and keeps the environment root declarative.

## Inputs

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `name` | `string` | yes | Name of the identity |
| `resource_group_name` | `string` | yes | Owning resource group |
| `location` | `string` | yes | Azure region |
| `tags` | `map(string)` | no | Tags |

## Outputs

| Name | Description |
| --- | --- |
| `id` | Resource ID |
| `name` | Identity name |
| `client_id` | Client ID |
| `principal_id` | Object ID, used for RBAC |

## Notes

- No secrets are involved: managed identities have no client secret.
- The identity is created by the `shared` root configuration, because the
  `AcrPull` grant on the shared registry must be created by the same state that
  knows the identity's principal ID (see `docs/architecture.md`, ADR-004).
