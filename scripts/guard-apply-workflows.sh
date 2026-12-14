#!/usr/bin/env bash
# Guard: apply workflows must never generate a plan.
#
# This is the mechanical half of the "apply only what was reviewed" control.
# The other half is CODEOWNERS review on .github/workflows/**.
#
# The check looks at shell commands only: step names and comments are stripped
# first, so a step called "terraform apply (reviewed plan)" is not a false
# positive, while "terraform plan", "terraform -chdir=x plan" and
# "terraform apply tfplan" are distinguished correctly.
#
# Usage: guard-apply-workflows.sh

set -euo pipefail

shopt -s nullglob
files=(.github/workflows/terraform-apply-*.yml)

if [[ ${#files[@]} -eq 0 ]]; then
  echo "::error::No apply workflows found. Expected .github/workflows/terraform-apply-*.yml"
  exit 1
fi

# A Terraform plan invocation: 'terraform' as a word, then 'plan' as its own word.
plan_regex='(^|[[:space:];&|(])terraform[[:space:]]+([^[:space:]]+[[:space:]]+)*plan([[:space:]]|$)'

status=0
for file in "${files[@]}"; do
  commands=$(
    sed -e 's/#.*$//' "$file" \
      | grep -vE '^[[:space:]]*(-[[:space:]]+)?(name|description|with|uses):' || true
  )

  if matches=$(grep -nE "$plan_regex" <<<"$commands"); then
    echo "::error::${file} invokes 'terraform plan'. Apply workflows must apply the reviewed plan artifact only."
    echo "$matches"
    status=1
  fi

  if ! grep -qE "$(printf '%s' '(^|[[:space:];&|(])terraform[[:space:]]+([^[:space:]]+[[:space:]]+)*apply([[:space:]]|$)')" <<<"$commands"; then
    echo "::error::${file} does not appear to run 'terraform apply'."
    status=1
  fi
done

if [[ $status -ne 0 ]]; then
  exit 1
fi

echo "Apply workflows contain no plan commands."
