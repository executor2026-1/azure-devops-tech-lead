# AI usage

This document records **only sessions that actually happened**. Nothing here is
reconstructed from memory of "what an AI usually does", and no prompt, tool or
defect has been invented for illustration.

## 1. Tools used

| Tool | Model | Where it was used | What it could not do |
| --- | --- | --- | --- |
| OpenCode (terminal coding agent) | DeepSeek V4.1 Flash Free | Whole implementation: reading `AGENTS.md`, designing the architecture, writing Terraform modules and root configurations, writing the four GitHub Actions workflows and helper scripts, writing documentation, running local validation | No Azure credentials, no GitHub API write access to the client's repository: no `terraform plan/apply`, no resource creation, no commits or pushes |

No other AI tool was used for this delivery. No client data, credential,
subscription identifier or secret was given to any AI tool — the prompt contained
only the assignment text and technology choices.

## 2. What AI assisted with

| Task | AI role | Human role |
| --- | --- | --- |
| Reading and structuring the assignment | Extract requirements, map them to artefacts | Provided and approved the requirement interpretation |
| Architecture and ADRs | Drafted module boundaries, dependency order, plan-binding mechanism | Approved architecture, corrected defaults (prefix, region, TTL, approver count) |
| Terraform modules and roots | Full implementation | Reviewed the design decisions (ADR-004 deviation) |
| GitHub Actions workflows | Full implementation incl. plan-integrity gates | Reviewed the PROD protection model |
| Local validation | Ran `fmt`, `init -backend=false`, `validate`, Checkov, script tests | No Azure validation possible in this environment |
| Documentation | Drafted all Markdown | To be reviewed before delivery to the client |

AI acted as an implementation accelerator on a design that was explicitly
approved in conversation. The security-relevant decisions (OIDC trust subjects,
per-blob state RBAC, "apply the tree-bound plan", no subscription-scope RBAC)
were stated as requirements or agreed before code was written; they were not
delegated to the model.

## 3. Important prompts

Actual instructions from this delivery (translated from Russian for readability
of the record; the originals are the conversation history):

1. *"Read AGENTS.md and confirm that you have loaded the project instructions.
   Briefly describe your role, the architecture to be implemented, the security
   requirements, which actions need my prior authorisation, and your plan. Do not
   change, create or run anything yet."*
   — produced the requirement summary and the phased plan; no files were touched.
2. *"Architecture approved in general. Use these defaults: prefix `tlead`, region
   `westeurope`, a separate plan identity, PROD plan TTL 24 hours, one required
   approver. Before implementing, clarify and record in the architecture:
   (1) the order of Managed Identity, shared ACR and AcrPull creation without
   cyclic dependencies between Terraform states; (2) how the Terraform plan is
   handed from PR to Apply, given that the PR SHA and the merge commit SHA can
   differ; (3) how to guarantee that exactly the reviewed plan is applied and not
   a re-generated one. Keep the 3–4 hour limit, do not add redundant
   infrastructure. Then implement the local project files. Do not perform Azure
   login, do not create Azure resources or the GitHub repository, do not push,
   commit, apply or destroy. Work sequentially: skeleton and Terraform, then
   CI/CD, then documentation and checks."*
   — the three clarifications became ADR-004, ADR-005 and the gate table in
   `docs/deployment.md`.
3. *"implement"* — execution of the approved plan.

Prompts that will be needed for the remaining work (for example the PR review,
which requires the real PR URL) are **not** listed here, because they have not
happened.

## 4. AI-generated mistakes, and how they were detected

All of the following were produced by the model in this session and caught
before delivery. They are recorded because they illustrate the failure modes to
watch for, not to discredit the tooling.

| # | Mistake | How it was detected | Fix |
| --- | --- | --- | --- |
| 1 | Wrote a second `required_providers` block in `backend.tf` while `providers.tf` already had one | `terraform init` → `Error: Duplicate required providers configuration` | Split into `versions.tf` (constraints), `backend.tf` (backend only), `providers.tf` (provider config) |
| 2 | Overwrote `bootstrap/terraform/main.tf` by writing the file twice, silently losing the `terraform`/`provider` blocks | `terraform init` tried to download the *latest* provider (`Finding latest version ... 5.16.0`), which exposed that the version constraint had disappeared | Re-added the blocks in dedicated files; added the failure mode to the local validation routine |
| 3 | Used the deprecated argument `enable_rbac_authorization` | `terraform validate` warning: "renamed to `rbac_authorization_enabled`" | Renamed and re-validated |
| 4 | Guard script matched the *step name* `terraform apply (reviewed plan, no re-plan)` and reported a false violation | Ran the script — it failed on its own repository | Rewrote the matcher to ignore step names/comments, then proved it with a positive and a negative test |
| 5 | First design put the runtime managed identity in the environment root together with the `AcrPull` grant, which cannot be created without the registry and the identity in the same state | Caught during the dependency analysis the user asked for (before any code) | Moved identity lifecycle to `shared`, documented as ADR-004 |
| 6 | Assumed `terraform plan` output was safe to print in CI logs | Reviewed while writing the plan workflow: Terraform renders sensitive attribute values in plan output | Plan output is redirected to a file; only error lines are printed; the PR comment contains addresses and actions only |
| 7 | First Checkov run produced 19 findings; the initial instinct was to add a global skip list | Ran Checkov locally, read every check's implementation, classified them | One real defect fixed in code (Key Vault purge protection was `false` in DEV), the remaining 18 documented as inline suppressions with reasons plus a risk register |
| 8 | Referenced a non-existent version constraint assumption (`~> 4.81` while the installed provider resolved to 5.x) | The same `terraform init` output as #2 forced a check of the actual registry versions | Versions verified against the provider registry before pinning |

What was **not** mismanaged: no validation result was fabricated. The commands
in `README.md` §13 were actually executed, and `terraform plan/apply` are
explicitly reported as not executed.

## 5. Human review requirements

Non-negotiable for anything AI-assisted:

1. **Read the diff, not the summary.** The model can describe a change
   confidently and wrongly.
2. **Review the plan.** A one-line HCL change can be a resource replacement.
3. **Check every permission change.** New `azurerm_role_assignment`,
   `principal_id`, `scope` or OIDC subject must be read line by line and matched
   against `docs/security.md`.
4. **Check every suppression.** A new `#checkov:skip` without a written reason
   and a registry entry is a defect.
5. **Never trust "it validates".** `terraform validate` says nothing about
   deployability, quota, naming collisions or cost.
6. **Treat generated documentation as a claim to verify** against the code.

AI must never be the authority for an infrastructure security decision. It can
draft; a human decides and signs off.

## 6. Safe rollout inside the DevOps team

Start narrow, keep the review bar high:

| Phase | Scope | Rules |
| --- | --- | --- |
| 1 — Local assistance | Documentation drafts, `terraform fmt`/lint fixes, writing test data, code explanation | Output is reviewed like a junior engineer's work; nothing is committed unreviewed |
| 2 — Code suggestions | Boilerplate modules, workflow steps, scripts, test cases | PR description must state that AI assisted; the author runs the full local validation chain |
| 3 — Analysis | Log/`terraform plan` interpretation, dependency analysis, cost explanation | Only sanitised input; the conclusion is verified against the actual evidence |
| 4 — Not allowed | Applying to PROD, changing permissions unattended, handling secrets, making security policy decisions | No exceptions |

Practical guardrails:

- Add AI-assisted changes as a normal PR with the same review requirements. No
  "AI fast lane".
- Never paste into an AI tool: secrets, customer data, subscription/tenant IDs,
  internal hostnames, plan files or state files. If a prompt needs context, reduce
  it to the structure, not the values.
- Keep an `AI_USAGE.md` entry per non-trivial session (what was asked, what was
  produced, what was wrong).
- If a secret ever reaches an AI tool: rotate it first, then write the incident
  note. Do not "delete the chat".
- Two engineers must be able to explain any AI-assisted change without the AI.
