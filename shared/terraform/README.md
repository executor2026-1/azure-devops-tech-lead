# Shared (cross-environment) infrastructure

Root configuration and state (`tfstate-shared` / `shared.tfstate`) for resources that DEV and PROD
must not own independently.

| Resource | Why here |
| --- | --- |
| Azure Container Registry `tleadacr` | One registry for both environments, one owner, one state |
| Runtime managed identity `tlead-dev-id` | Must be known by the same state that grants `AcrPull` on the registry (ADR-004) |
| Runtime managed identity `tlead-prod-id` | Same |
| `AcrPull` assignments on the registry | Binds each runtime identity to the shared registry |

The identities themselves are per-environment and isolated (separate identity,
separate resource group, separate Key Vault). Only their **lifecycle** is owned
by the shared state, because the registry grant needs both the registry and the
identity's principal ID in one apply. This keeps the dependency graph acyclic:

```
bootstrap  ->  shared (ACR + identities + AcrPull)  ->  environments/dev
                                                    ->  environments/prod
```

The environment roots consume the identity and the registry **read-only** through
data sources. They never manage them.

## Apply procedure (operator)

The shared layer changes rarely and deliberately. It is applied by an operator
with rights on the shared, DEV and PROD resource groups; it is not part of the
PR pipeline because a CI identity able to write role assignments on the shared
registry could escalate its own image-pull permissions into image-push
permissions — a supply-chain risk for PROD. Moving this to a dedicated
`gh-tf-shared` identity and workflow is tracked in `WORK_PLAN.md`.

```bash
cd shared/terraform
cp backend.tfbackend.example backend.tfbackend   # edit
cp terraform.tfvars.example terraform.tfvars     # edit
terraform init -backend-config=backend.tfbackend
terraform plan -out=shared.tfplan
terraform apply shared.tfplan
```

Pull requests that touch `shared/**` still get a read-only plan published by
`terraform-plan.yml` (plan identity has `Reader` on all three resource groups),
so reviewers see the change before merge.

## Outputs

| Output | Used by |
| --- | --- |
| `acr_login_server` | Documentation, image references |
| `dev_identity_name` | `TF_VAR_identity_name`-style lookups in `environments/dev` |
| `prod_identity_name` | `environments/prod` |
| `*_identity_principal_id` | Verification / audit |

## Local validation

```bash
terraform init -backend=false
terraform validate
```
