# AGENTS.md
# Azure DevOps Tech Lead — Technical Assignment

## 1. Project Context

You are acting as a Senior DevOps Engineer / DevOps Tech Lead.

Your task is to implement the technical assignment provided by 2ops for the DevOps Tech Lead position.

The client is a SaaS company migrating a containerized API to Microsoft Azure.

Application source code is hosted on GitHub.

The client requires two environments:
- Development (DEV)
- Production (PROD)

Two Middle DevOps engineers will continue maintaining the platform after the initial implementation.

The solution must be maintainable, secure, reusable, and well documented.

The estimated implementation time is 3–4 hours.

Do not attempt to build an unnecessarily complex enterprise platform.

Prioritize working code, architectural quality, security, and clear documentation.

## 2. Mandatory Requirements

The implementation MUST satisfy all requirements below.

### Infrastructure as Code
- Use Terraform.
- All infrastructure must be defined as code.
- Infrastructure code must be stored in GitHub.
- Use reusable Terraform modules.
- Support DEV and PROD environments.
- Adding another environment must require minimal code changes.

### Security
- No long-lived credentials.
- Never store credentials in Git.
- Never hardcode secrets in Terraform.
- Use GitHub OIDC with Azure Workload Identity Federation.
- Use Azure Managed Identities where appropriate.
- Follow the principle of least privilege.
- Separate DEV and PROD permissions.

### Production Protection
- Production changes require explicit human approval.
- Terraform Plan must be available to reviewers before infrastructure changes are merged.
- Production Apply must require GitHub Environment approval.
- Apply must use the exact reviewed Terraform Plan.
- Never automatically deploy infrastructure to PROD without approval.

### Maintainability
- Use reusable Terraform modules.
- Follow consistent naming conventions.
- Keep environment-specific configuration separate.
- Document architectural decisions.
- Avoid unnecessary duplication.

### AI Usage
- Document AI tools used.
- Document important prompts.
- Describe AI-generated mistakes and how they were detected.
- Define safe AI usage conventions for the DevOps team.
- Never send secrets or confidential client information to AI tools.

## 3. Technology Stack

Use the following technology stack unless a technical limitation requires a documented alternative.

Cloud:
- Microsoft Azure

Compute:
- Azure Container Apps

Container Registry:
- Azure Container Registry

Secrets:
- Azure Key Vault

Monitoring:
- Azure Log Analytics Workspace
- Azure Monitor
- Application Insights where appropriate

Infrastructure:
- Terraform

Terraform State:
- Azure Storage Account
- Azure Blob Storage

CI/CD:
- GitHub Actions

Authentication:
- GitHub OIDC
- Azure Workload Identity Federation

Authorization:
- Azure RBAC

Security validation:
- Terraform validation
- Checkov or equivalent static security scanning

Documentation:
- Markdown

## 4. Repository Structure

Create and maintain the following structure:

azure-devops-tech-lead/
│
├── .github/
│   └── workflows/
│       ├── terraform-validate.yml
│       ├── terraform-plan.yml
│       ├── terraform-apply-dev.yml
│       └── terraform-apply-prod.yml
│
├── bootstrap/
│   └── terraform/
│
├── modules/
│   ├── container-registry/
│   ├── container-app/
│   ├── key-vault/
│   ├── monitoring/
│   └── identity/
│
├── environments/
│   ├── dev/
│   └── prod/
│
├── docs/
│   ├── architecture.md
│   ├── security.md
│   └── deployment.md
│
├── README.md
├── AI_USAGE.md
├── WORK_PLAN.md
├── CTO_SUMMARY.md
├── .gitignore
└── AGENTS.md

You may introduce additional files when technically justified.

Do not create unnecessary abstractions.

## 5. Terraform Architecture

Implement reusable Terraform modules.

Each module must contain, where appropriate:

- main.tf
- variables.tf
- outputs.tf
- README.md

Use separate root configurations for DEV and PROD.

Both environments must reuse the same modules.

Environment-specific settings must be provided through variables.

Use consistent naming conventions.

Use explicit provider version constraints.

Use a committed dependency lock file.

Pin Terraform and GitHub Actions dependencies to reviewed versions.

### Terraform State

Design remote state using Azure Storage Account.

Use separate state keys:

- dev.tfstate
- prod.tfstate

Configure:
- Blob versioning.
- State locking using Azure Blob Lease.
- Restricted access to the state storage.
- Separate permissions for DEV and PROD.

Bootstrap infrastructure must be documented separately.

Do not introduce circular dependencies between bootstrap and application infrastructure.

The initial Terraform configuration must support local validation without requiring an existing Azure backend.

## 6. Azure Infrastructure

Implement the following resources:

### Shared Infrastructure
- Azure Container Registry.

### DEV Environment
- Resource Group.
- Container Apps Environment.
- Container App.
- Key Vault.
- Log Analytics Workspace.
- Managed Identity.

### PROD Environment
- Resource Group.
- Container Apps Environment.
- Container App.
- Key Vault.
- Log Analytics Workspace.
- Managed Identity.

Keep DEV and PROD isolated.

Use separate Key Vaults and Managed Identities.

The Container Registry may be shared.

Configure Container Apps to pull images securely using Managed Identity where supported.

Do not put application secrets directly into container environment variables through Terraform configuration.

Use Key Vault references or appropriate secret integration.

Use configurable CPU, memory, scaling parameters, and container image references.

Do not invent application-specific configuration.

If application details are unavailable, provide clearly documented placeholders.

## 7. GitHub Actions

Implement GitHub Actions workflows.

### Workflow 1: Terraform Validation

Trigger:
- Pull Request.
- Push to development branches.

Execute:
- terraform fmt -check
- terraform init
- terraform validate
- Security scanning

Validation must not require Azure credentials.

### Workflow 2: Terraform Plan

Trigger:
- Pull Request affecting Terraform files.

Execute:
- Authenticate using OIDC.
- Initialize the correct backend.
- Generate Terraform Plan.
- Save Plan as an artifact.
- Publish a readable Plan summary to the PR.

Reviewers must be able to understand:
- Resources to create.
- Resources to modify.
- Resources to destroy.

Never expose secrets or sensitive Terraform output in PR comments.

### Workflow 3: DEV Apply

Trigger:
- Merge into protected main branch.

Requirements:
- Use DEV identity.
- Apply the reviewed Plan.
- Validate deployment results.

### Workflow 4: PROD Apply

Trigger:
- Approved production deployment.

Requirements:
- Use PROD identity.
- Use GitHub Environment named prod.
- Require human approval.
- Apply the exact reviewed Plan.
- Reject stale or expired Plans.
- Never use DEV credentials for PROD.

Configure GitHub Environment protection requirements in documentation.

Remember that GitHub Environment approval is not automatically equivalent to Pull Request approval.

Document the distinction.

## 8. OIDC and Azure Permissions

Use separate identities for:

- Terraform DEV.
- Terraform PROD.

Configure Workload Identity Federation.

Do not use:
- Client secrets.
- Service Principal passwords.
- Static access tokens.
- Credentials committed to Git.

Use GitHub repository and environment claims to restrict federated identity trust.

Apply least privilege.

Do not assign Owner or Contributor at subscription scope unless strictly necessary and explicitly justified.

Document the required Azure role assignments and their scopes.

Bootstrap identity configuration must be documented.

Do not pretend that OIDC works without the corresponding Azure federated credentials and GitHub configuration.

## 9. Team Setup

Prepare onboarding conventions for two Middle DevOps engineers.

Define:

- Git branching strategy.
- Pull Request requirements.
- Code review rules.
- Terraform conventions.
- Naming conventions.
- Module development standards.
- Security requirements.
- Documentation requirements.
- Incident and change management basics.

Assign responsibilities between two engineers.

Avoid creating unnecessary management processes.

## 10. AI Usage Policy

Create AI_USAGE.md.

Document:

1. AI tools used.
2. What tasks AI assisted with.
3. Important prompts.
4. AI-generated mistakes.
5. How mistakes were detected.
6. Human review requirements.
7. Safe rollout of AI across the DevOps team.

Recommended tools:
- Claude Code.
- OpenAI Codex.
- OpenCode.

AI must never be treated as an authority for infrastructure security decisions.

All AI-generated infrastructure changes require human review and Terraform validation.

Never paste secrets, credentials, or confidential client information into AI tools.

Only document AI sessions that actually occurred.

Do not fabricate prompts, tool usage, or discovered mistakes.

## 11. Work Plan

Create WORK_PLAN.md.

Prepare a practical remaining-work plan for two Middle DevOps engineers.

Include:

- Task description.
- Assigned engineer.
- Priority.
- Dependencies.
- Expected outcome.
- Acceptance criteria.

Cover production readiness:

- Infrastructure validation.
- CI/CD completion.
- Security hardening.
- Monitoring and alerting.
- Application deployment.
- Backup and recovery.
- Disaster recovery.
- Cost optimization.
- Documentation.

Clearly distinguish implemented functionality from future work.

## 12. PR Review

The assignment requires reviewing a Pull Request from a Middle DevOps engineer.

The actual PR URL must be provided separately.

Do not invent a PR or claim that a review was performed.

Prepare a review checklist covering:

- Terraform quality.
- Security.
- IAM permissions.
- State management.
- GitHub Actions.
- Azure architecture.
- Maintainability.
- Operational risks.

Once the actual PR is available, provide actionable review comments with severity and reasoning.

## 13. Documentation

Create README.md containing:

- Project overview.
- Architecture.
- Technology choices.
- Infrastructure design.
- Repository structure.
- Terraform usage.
- DEV and PROD configuration.
- CI/CD workflow.
- OIDC authentication.
- Security considerations.
- Production deployment procedure.
- Team conventions.
- AI usage.
- Known limitations.
- Future improvements.

Explain why architectural decisions were made.

Create CTO_SUMMARY.md.

The CTO summary must be approximately half a page and written in business-oriented English.

Focus on:
- What was built.
- Security.
- Deployment process.
- Scalability.
- Remaining production readiness tasks.

## 14. Engineering Rules

Follow these rules throughout implementation:

1. Inspect the repository before modifying files.
2. Never overwrite existing user work without permission.
3. Never commit secrets.
4. Never deploy real Azure resources without explicit authorization.
5. Never run destructive Terraform commands.
6. Never execute terraform destroy.
7. Never fabricate successful validation results.
8. Do not hide Terraform warnings or errors.
9. Prefer simple, maintainable implementations.
10. Explain important architectural decisions.
11. Keep documentation synchronized with implementation.
12. Make small, logically grouped Git commits.
13. Do not fabricate commit history.
14. Do not claim that external GitHub settings have been configured unless verified.

Do not install unnecessary tools or dependencies.

## 15. Validation Requirements

Before considering implementation complete, run:

terraform fmt -recursive -check

terraform init -backend=false

terraform validate

Also run security checks where possible.

For Azure-specific configuration:
- Validate Terraform resource schemas.
- Check provider compatibility.
- Review RBAC scopes.
- Check GitHub OIDC trust conditions.
- Verify workflow permissions.
- Check environment protection assumptions.

If Azure credentials are unavailable, clearly report which checks could not be performed.

A successful terraform validate does not prove that the infrastructure can be deployed successfully.

Do not claim a successful Azure deployment without actually performing one.

## 16. Definition of Done

The assignment is complete when:

[ ] Terraform modules are implemented.

[ ] DEV environment is configured.

[ ] PROD environment is configured.

[ ] Infrastructure is reusable.

[ ] Terraform State architecture is documented.

[ ] GitHub Actions workflows are implemented.

[ ] OIDC authentication is configured in code and documented.

[ ] PROD requires human approval.

[ ] Terraform Plan is visible to reviewers before merge.

[ ] Security checks are implemented.

[ ] README.md is complete.

[ ] AI_USAGE.md is complete and truthful.

[ ] WORK_PLAN.md is complete.

[ ] CTO_SUMMARY.md is complete.

[ ] Terraform formatting passes.

[ ] Terraform validation passes.

[ ] Security review is performed.

[ ] Remaining limitations are documented.

## 17. Final Reporting

At the end, provide a concise implementation report containing:

1. Files created.
2. Architecture implemented.
3. Terraform modules implemented.
4. GitHub Actions workflows implemented.
5. Security controls implemented.
6. Validation commands executed and their actual results.
7. Known limitations.
8. Required manual GitHub configuration.
9. Required Azure bootstrap operations.
10. Remaining work before production readiness.

Do not stop after generating files.

Inspect the implementation, test it, fix issues, and provide evidence of validation.

Your goal is to deliver a realistic, maintainable DevOps platform that can be presented to a CTO and maintained by two Middle DevOps engineers.

## 18. Additional Engineering Guardrails

### Shared Infrastructure and Terraform State

- Shared infrastructure must have a clearly defined ownership model.
- Azure Container Registry may be shared between DEV and PROD.
- Shared resources must not be independently managed by both environment states.
- Use a dedicated Terraform root configuration and state for shared infrastructure where appropriate.
- DEV and PROD must maintain separate state files and independent deployment permissions.

### Terraform Plan Integrity

- Every production deployment must use the exact Terraform Plan reviewed before merge.
- Associate every Plan artifact with:
  - Git commit SHA;
  - GitHub Actions workflow run ID;
  - Terraform environment;
  - creation timestamp.
- Reject plans generated from a different commit or environment.
- Reject expired or stale plans.
- Do not expose sensitive Plan contents in public logs or PR comments.
- Store Plan artifacts securely and use a limited retention period.

### Validation Without Azure Credentials

Distinguish between:

1. Static validation:
   - terraform fmt;
   - terraform init -backend=false;
   - terraform validate;
   - static security scanning.

2. Azure-backed validation:
   - terraform plan;
   - provider authentication;
   - remote state access;
   - Azure resource data-source checks.

Never report an Azure-backed Plan as successful unless it was actually executed.

### GitHub Pull Request Protection

- Production Terraform changes must undergo human Pull Request review before merge.
- Reviewers must have access to the Terraform Plan summary.
- GitHub branch protection and required reviewers must be documented.
- GitHub Environment approval is an additional deployment protection mechanism, not a replacement for Pull Request review.

### AI Agent Permissions

- The agent may inspect files and execute non-destructive local validation commands.
- The agent must request explicit user authorization before:
  - Azure authentication;
  - creating or modifying cloud resources;
  - modifying GitHub repository settings;
  - creating or modifying GitHub secrets and environments;
  - pushing commits;
  - merging Pull Requests;
  - executing Terraform apply or destroy.
- Terraform apply and destroy must never be executed autonomously.
- Never request or expose credentials unnecessarily.
- Report every action that requires external authorization.