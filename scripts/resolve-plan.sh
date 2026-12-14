#!/usr/bin/env bash
# Resolve the reviewed plan artifact for a given environment and git tree.
#
# The plan is identified by (environment, git tree SHA), not by commit SHA:
# a PR plan is generated against the pull-request merge ref, and the commit that
# lands on main is a different commit with the same tree. Binding to the tree is
# what makes "the reviewed plan is the applied plan" verifiable (ADR-005).
#
# Required env: GH_TOKEN, GITHUB_REPOSITORY
# Usage: resolve-plan.sh --env dev --tree-sha <sha>
# Outputs: run_id and artifact_name (via $GITHUB_OUTPUT when available).

set -euo pipefail

env_name=""
tree_sha=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) env_name="$2"; shift 2 ;;
    --tree-sha) tree_sha="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ -n "$env_name" && -n "$tree_sha" ]] || { echo "usage: $0 --env <env> --tree-sha <sha>" >&2; exit 2; }
: "${GH_TOKEN:?GH_TOKEN is required}"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"

artifact_name="plan-${env_name}-${tree_sha}"
expected_workflow="Terraform Plan"

payload=$(gh api --paginate "/repos/${GITHUB_REPOSITORY}/actions/artifacts?per_page=100&name=${artifact_name}")

run_id=$(jq -r --arg name "$artifact_name" '
  [.artifacts[] | select(.name == $name and .expired == false)]
  | sort_by(.created_at)
  | reverse
  | .[0].workflow_run.id // empty' <<<"$payload")

if [[ -z "$run_id" ]]; then
  echo "::error::No non-expired plan artifact '${artifact_name}' found."
  echo "::error::A plan must be produced by the pull-request workflow for this exact tree before apply."
  exit 1
fi

# Gate: the artifact must come from a successful pull_request run of the plan workflow.
run_json=$(gh api "/repos/${GITHUB_REPOSITORY}/actions/runs/${run_id}")
run_name=$(jq -r '.name' <<<"$run_json")
run_event=$(jq -r '.event' <<<"$run_json")
run_conclusion=$(jq -r '.conclusion' <<<"$run_json")

[[ "$run_name" == "$expected_workflow" ]] || { echo "::error::Artifact came from unexpected workflow '${run_name}'."; exit 1; }
[[ "$run_event" == "pull_request" ]] || { echo "::error::Artifact came from event '${run_event}', expected pull_request."; exit 1; }
[[ "$run_conclusion" == "success" ]] || { echo "::error::Plan run ${run_id} concluded '${run_conclusion}'."; exit 1; }

echo "Resolved plan artifact '${artifact_name}' from run ${run_id}"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    echo "run_id=${run_id}"
    echo "artifact_name=${artifact_name}"
  } >>"$GITHUB_OUTPUT"
else
  echo "run_id=${run_id}"
  echo "artifact_name=${artifact_name}"
fi
