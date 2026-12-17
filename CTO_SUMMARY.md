# CTO summary

**What was built.** A complete infrastructure-as-code foundation for running the
client's containerised API on Microsoft Azure. Five reusable Terraform modules
drive two isolated environments — Development and Production — plus a separate
shared layer for the container registry. Every resource is declared in code,
versioned in Git and reproducible; adding an environment needs a copy of one
folder and no module changes. The platform uses Azure Container Apps, Azure
Container Registry, Key Vault, Log Analytics and managed identities. The
foundation, registry and DEV environment are deployed in a real Azure subscription;
DEV is healthy and reachable over HTTPS with a sample image while the client API
image is still pending.

**Security.** There are no long-lived credentials: pipelines use GitHub OIDC and
Microsoft Entra workload identity federation with three separate identities —
plan (read-only), DEV and PROD — each restricted to its own resource group.
DEV cannot reach production resources or production state; every environment has
its own private state container with separate permissions. The plan identity has
one documented narrow exception: a custom single-action role for Container App
secret metadata that the Terraform provider reads during planning. Application
secrets live in Key Vault and are resolved at runtime by the managed identity;
they never pass through Terraform. Checkov blocks unapproved static findings,
with every exception documented and tracked.

**Deployment process.** Each pull request runs validation and generates a
Terraform plan for every environment, publishing a summary with resource
addresses and actions only. Branch protection requires review, Code Owner
approval and the validation/plan checks; external fork workflows need maintainer
approval. Production requires a reviewed pull request plus explicit approval on
the protected `prod` GitHub Environment. The apply step uses the exact reviewed
plan, bound to the same code tree, environment and a 24-hour validity window;
stale, foreign or tampered plans are rejected, and apply pipelines cannot
generate plans. Rollback is a revert PR or a previous app revision. With one
collaborator today, self-review and admin bypass remain disabled by procedure and
close as soon as the second engineer joins.

**Scalability.** The design is deliberately small: one API, two environments, no
Kubernetes cluster, scale-to-zero in DEV and a minimum of one replica in PROD.
Both environments autoscale within configured bounds, and module boundaries make
adding services, environments or a second region straightforward.

**Remaining production readiness.** Wire the real API image, port, environment
variables and Key Vault secrets to replace the DEV sample image; then promote the
reviewed PROD plan through the approval flow, which has not been applied yet.
Next priorities are alerting, backup/recovery, a disaster-recovery decision,
private networking with a Premium registry, application build/push CI, and
making the repository private or moving plan artifacts to a private store. The
full plan with owners and acceptance criteria is in `WORK_PLAN.md`.
