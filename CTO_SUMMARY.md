# CTO summary

**What was built.** A complete infrastructure-as-code foundation for running the
client's containerised API on Microsoft Azure. Five reusable Terraform modules
drive two isolated environments — Development and Production — plus a separate
shared layer for the container registry. Every Azure resource is declared in
code, versioned in Git, and reproducible: adding a third environment needs a
copy of one folder and no module changes. The platform uses Azure Container Apps,
Azure Container Registry, Key Vault, Log Analytics and managed identities.

**Security.** There are no long-lived credentials anywhere: the pipelines
authenticate with GitHub OpenID Connect and Microsoft Entra workload identity
federation, and use three distinct identities — read-only for planning, DEV, and
PROD — each restricted to its own resource group. The DEV identity cannot reach
production resources or production state; production state is a separate blob
with separate permissions. Application secrets never pass through Terraform:
they live in Key Vault and are resolved at runtime by the Container App's managed
identity. Static security scanning (Checkov) blocks any pull request that
introduces an unapproved weakness; every accepted exception is documented with a
reason and tracked.

**Deployment process.** A pull request automatically produces a Terraform plan
for each environment and publishes a readable summary — resources to create,
change, replace or destroy — without exposing sensitive values. Production
changes require both a reviewed pull request and an explicit human approval on a
protected GitHub Environment; the deployment then applies exactly the plan that
was reviewed, verified against the same code tree, the same environment and a
24-hour validity window. A stale, foreign or tampered plan is rejected, and the
pipelines are structurally unable to generate a new plan at deploy time. Rollback
is a revert pull request or a previous application revision.

**Scalability.** The design is intentionally small: one API, two environments,
no Kubernetes cluster to operate, scale-to-zero in development and a minimum of
one replica in production. Both environments autoscale within configured bounds,
and the module boundaries make it straightforward to add services, environments
or a second region later.

**Remaining production readiness.** Nothing has been deployed to a live
subscription yet — the code has passed formatting, schema validation and static
security analysis, but only a real deployment proves it. The first three tasks
are therefore: deploy Development, wire the real application image and
configuration, and promote to Production through the approval flow. After that
come operational essentials: alerting, backup and recovery, a disaster-recovery
decision, and network hardening with a Premium registry. The full plan, with
owners, dependencies and acceptance criteria, is in `WORK_PLAN.md`.
