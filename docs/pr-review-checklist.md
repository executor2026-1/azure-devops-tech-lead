# Pull request review checklist

The assignment requires reviewing a pull request from a Middle DevOps engineer.
**No review has been performed yet: the PR URL has not been provided.** This
document is the checklist that will be applied to it, and that the team uses for
every infrastructure PR.

## How to review

1. Read the PR description. If it does not state what changes in Azure, stop and
   ask.
2. Open the `Terraform Plan` comment. For each `replace` (`+/-`) and `delete`,
   answer: *is this expected and is it safe?*
3. Read the diff with the checklist below.
4. Approve, or request changes with a concrete suggestion. "This looks risky" is
   not a review comment.

## Severity

| Level | Meaning | Action |
| --- | --- | --- |
| **Blocker** | Security hole, data loss risk, broken production gate | Must be fixed before merge |
| **Major** | Will cause an incident or make future changes dangerous | Fix in this PR or justify in writing |
| **Minor** | Convention, naming, clarity | Fix or follow-up ticket |
| **Nit** | Preference | Author's call |

## A. Terraform quality

- [ ] `terraform fmt -check` clean; no unrelated reformatting in the diff.
- [ ] Variables have type + description; defaults are sensible, not accidental.
- [ ] No hardcoded subscription IDs, tenant IDs, regions, or resource names that
      should be variables.
- [ ] No `terraform.workspace`, no `terraform_remote_state` across roots.
- [ ] Provider and Terraform version constraints unchanged, or the change is
      explained and lock files are updated.
- [ ] Module boundaries respected: no environment logic leaking into `modules/`.
- [ ] Resource `for_each` over collections rather than duplicated blocks.
- [ ] `depends_on` used only with a stated race condition.

## B. Security

- [ ] No secret, key, token, password or connection string in the diff (including
      tfvars, workflow files, README examples).
- [ ] No new long-lived credential (client secret, storage key, PAT, registry
      password).
- [ ] New secrets go through Key Vault references, not plain env vars.
- [ ] Storage accounts: TLS 1.2+, public blob access disabled, keys disabled
      where possible.
- [ ] Key Vault: RBAC model, purge protection, retention set.
- [ ] Container Apps: managed identity for pull and secrets, no registry admin.
- [ ] `public_network_access_enabled = true` or a new public endpoint is
      justified.
- [ ] Every new `#checkov:skip` has a reason **and** a row in
      `docs/security.md`.
- [ ] No new global check suppression in `.checkov.yaml`.

## C. IAM and identity

- [ ] New role assignments are scoped to a resource, resource group or blob — not
      a subscription.
- [ ] Role is the narrowest built-in role that works (`Reader` before
      `Contributor`, `Key Vault Secrets User` before `Key Vault Administrator`).
- [ ] `principal_type = "ServicePrincipal"` set to avoid AAD lookup failures and
      guest/directory ambiguity.
- [ ] Any new GitHub OIDC subject is restricted (`environment:` or a specific
      ref) and contains no wildcard.
- [ ] DEV identity cannot reach PROD resources; PROD identity cannot reach DEV
      resources.
- [ ] A new permission does not let a CI identity escalate itself (for example
      writing role assignments on the shared registry).

## D. State management

- [ ] Backend key unchanged unless the PR is explicitly a state migration.
- [ ] A state migration is documented with the exact commands.
- [ ] No state file, plan file, or backend config committed.
- [ ] New root configuration has its own state container (and key) and container-scoped RBAC.
- [ ] Locking and versioning remain enabled.

## E. GitHub Actions

- [ ] `permissions:` declared explicitly and minimal; `id-token: write` only
      where OIDC is needed.
- [ ] Actions pinned to a commit SHA (not a floating tag).
- [ ] No `pull_request_target` with checkout of untrusted code.
- [ ] Terraform version comes from `.terraform-version`.
- [ ] No secret printed in logs; `terraform plan` output not echoed.
- [ ] Apply workflows contain no `terraform plan` (guard job must pass).
- [ ] Plan artifact naming and metadata fields unchanged, or the resolver and
      verifier scripts are updated together.
- [ ] PROD apply still declares `environment: prod` and still applies a saved
      plan.

## F. Azure architecture

- [ ] Names follow the convention table; tags present on every resource.
- [ ] SKUs are intentional (Basic vs Standard vs Premium) and cost impact is
      mentioned.
- [ ] `target_port`, CPU/memory, replica bounds make sense for the workload.
- [ ] Observability: logs still land in the environment's Log Analytics
      workspace.
- [ ] Isolation preserved: separate Key Vault, identity, workspace per
      environment.
- [ ] Shared resources still owned by one state.

## G. Maintainability

- [ ] A newcomer can understand the change from the diff + description.
- [ ] Documentation updated in the same PR (`docs/`, module README, this
      checklist if conventions changed).
- [ ] No new one-off script without a usage comment.
- [ ] Placeholders (image, port, secrets) are marked as placeholders.

## H. Operational risk

- [ ] Destructive actions (`delete`, `replace` of stateful resources) are called
      out in the description.
- [ ] Downtime expected? Stated with duration.
- [ ] Rollback path described (revert PR, previous revision, restore state).
- [ ] If the change modifies `bootstrap/` or `shared/`, both engineers reviewed
      it and the manual apply procedure was followed.
- [ ] No `terraform destroy`, no `force-unlock` without confirming no run is
      active.

## Review comment template

```
**[Blocker|Major|Minor|Nit]** <file:line>

What: <the problem, in one sentence>
Why it matters: <impact>
Suggestion: <concrete change or alternative>
```

## Checklist for the reviewer of a *production* change

Additional, on top of the above:

- [ ] Plan summary shows only intended resources; no surprise `replace`.
- [ ] `min_replicas >= 1`, no scale-to-zero in PROD.
- [ ] Key Vault purge protection still `true`.
- [ ] Retention and cost knobs unchanged, or the change is deliberate.
- [ ] The person who will approve the `prod` environment has read the plan.
