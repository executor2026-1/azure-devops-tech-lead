# Environment: PROD

Root configuration for production. Same modules as DEV, stricter defaults:

| Setting | DEV | PROD | Reason |
| --- | --- | --- | --- |
| `min_replicas` | 0 | 1 | PROD must not cold-start |
| `max_replicas` | 3 | 5 | Higher headroom |
| `kv_soft_delete_retention_days` | 7 | 90 | Longer recovery window |
| `log_retention_days` | 30 | 90 | Incident analysis |
| `log_daily_quota_gb` | 1 | 5 | Cost guardrail sized for real traffic |

Key Vault purge protection is enabled in both environments: a deleted vault must
never be permanently purgeable, even in DEV.

## State

- Backend: Azure Storage container `tfstate-prod`, key `prod.tfstate`
- **Separate** from `tfstate-dev`, with separate OIDC identity and container-scoped RBAC.
- The DEV identity has no permission on `tfstate-prod` / `prod.tfstate` and no
  permission on `tlead-prod-rg`.

## Deployment rules

1. Change goes through a Pull Request; the Terraform plan is published to the PR.
2. Human review approves the PR (branch protection).
3. Merge to `main`.
4. `terraform-apply-prod.yml` is dispatched. It resolves the reviewed plan
   artifact, verifies commit-tree/env/TTL, then requests **GitHub Environment
   `prod` approval** from one required reviewer.
5. After approval the **exact reviewed plan file** is applied. No `terraform
   plan` runs in the apply workflow.

A stale (>24h) or foreign (different tree/env) plan is rejected.

## Usage (local, read-only)

```bash
cd environments/prod
terraform init -backend=false
terraform validate
```

Local `apply` against PROD is prohibited by team convention; see
`docs/team-conventions.md`.
