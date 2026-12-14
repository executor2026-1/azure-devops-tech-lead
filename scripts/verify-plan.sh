#!/usr/bin/env bash
# Verify that a downloaded plan artifact is the reviewed plan for this commit
# tree, this environment and this state, and that it has not expired.
#
# Every check fails closed: if anything cannot be verified, the apply stops.
#
# Usage: verify-plan.sh --dir <dir> --env <env> --backend-key <key> --max-age-hours <n>
# Required env: GITHUB_REPOSITORY (optional, checked when present)

set -euo pipefail

dir=""
env_name=""
backend_key=""
max_age_hours=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir) dir="$2"; shift 2 ;;
    --env) env_name="$2"; shift 2 ;;
    --backend-key) backend_key="$2"; shift 2 ;;
    --max-age-hours) max_age_hours="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ -n "$dir" && -n "$env_name" && -n "$backend_key" && -n "$max_age_hours" ]] || {
  echo "usage: $0 --dir <dir> --env <env> --backend-key <key> --max-age-hours <n>" >&2
  exit 2
}

fail() { echo "::error::$*"; exit 1; }

[[ -f "${dir}/tfplan" ]] || fail "Plan file ${dir}/tfplan is missing."
[[ -s "${dir}/tfplan" ]] || fail "Plan file ${dir}/tfplan is empty."
[[ -f "${dir}/metadata.json" ]] || fail "Plan metadata ${dir}/metadata.json is missing."

current_tree=$(git rev-parse 'HEAD^{tree}')
tf_version=$(terraform version -json | python3 -c 'import json,sys; print(json.load(sys.stdin)["terraform_version"])')

python3 - "$dir/metadata.json" "$env_name" "$backend_key" "$current_tree" "$tf_version" "$max_age_hours" "${GITHUB_REPOSITORY:-}" <<'PY'
import datetime
import hashlib
import json
import os
import sys

metadata_path, env_name, backend_key, current_tree, tf_version, max_age_hours, repo = sys.argv[1:8]

with open(metadata_path, encoding="utf-8") as handle:
    try:
        metadata = json.load(handle)
    except json.JSONDecodeError as exc:
        sys.exit(f"::error::metadata.json is not valid JSON: {exc}")

def fail(message):
    sys.exit(f"::error::{message}")

if metadata.get("schema") != 1:
    fail(f"Unsupported metadata schema: {metadata.get('schema')}")

checks = [
    ("environment", metadata.get("env"), env_name),
    ("backend key", metadata.get("backend_key"), backend_key),
    ("git tree", metadata.get("tree_sha"), current_tree),
    ("terraform version", metadata.get("tf_version"), tf_version),
]

if repo:
    checks.append(("repository", metadata.get("repository"), repo))

for label, actual, expected in checks:
    if actual != expected:
        fail(f"{label} mismatch: plan has '{actual}', expected '{expected}'. Regenerate the plan.")

plan_path = os.path.join(os.path.dirname(metadata_path), "tfplan")
digest = hashlib.sha256()
with open(plan_path, "rb") as handle:
    for chunk in iter(lambda: handle.read(1024 * 1024), b""):
        digest.update(chunk)
if digest.hexdigest() != metadata.get("plan_sha256"):
    fail("tfplan checksum does not match metadata. The artifact was modified or truncated.")

created_at = metadata.get("created_at")
try:
    created = datetime.datetime.fromisoformat(created_at.replace("Z", "+00:00"))
except (AttributeError, ValueError):
    fail(f"Invalid created_at timestamp: {created_at!r}")

age = datetime.datetime.now(datetime.timezone.utc) - created
max_age = datetime.timedelta(hours=float(max_age_hours))
if age > max_age:
    fail(
        f"Plan is stale: {age} old, limit is {max_age}. "
        "Re-run the pull-request plan workflow before applying."
    )

print(
    "Plan verified: env={env} tree={tree} run={run} age={age}".format(
        env=metadata.get("env"),
        tree=metadata.get("tree_sha"),
        run=metadata.get("run_id"),
        age=str(age).split(".")[0],
    )
)
PY

echo "All plan-integrity checks passed."
