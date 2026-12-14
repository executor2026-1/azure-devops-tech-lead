#!/usr/bin/env python3
"""Render a Terraform plan JSON file as a reviewer-friendly Markdown summary.

Design constraint: this summary is posted to a pull request comment, so it must
never contain attribute values. Only resource addresses and the planned action
are emitted. Full plan output stays in the (private, short-retention) artifact.
"""

import collections
import json
import sys

ACTION_LABELS = {
    ("create",): ("create", "+"),
    ("update",): ("update", "~"),
    ("delete",): ("delete", "-"),
    ("delete", "create"): ("replace", "+/-"),
    ("create", "delete"): ("replace", "+/-"),
    ("read",): ("read", "r"),
    ("no-op",): ("no-op", "="),
}


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: plan-summary.py <plan.json> [env]", file=sys.stderr)
        return 2

    path = sys.argv[1]
    env_name = sys.argv[2] if len(sys.argv) > 2 else "unknown"

    with open(path, encoding="utf-8") as handle:
        plan = json.load(handle)

    counts: collections.Counter = collections.Counter()
    rows = []

    for change in plan.get("resource_changes", []):
        actions = tuple(change.get("change", {}).get("actions", []))
        label, symbol = ACTION_LABELS.get(actions, ("/".join(actions) or "unknown", "?"))
        if label in ("no-op", "read"):
            continue
        counts[label] += 1
        rows.append((label, symbol, change.get("address", "?")))

    rows.sort(key=lambda row: (row[2], row[0]))

    lines = ["### Terraform plan: `%s`" % env_name, ""]
    tf_version = plan.get("terraform_version")
    if tf_version:
        lines.append("Terraform version: `%s`" % tf_version)
        lines.append("")

    if not rows:
        lines.append("**No infrastructure changes.**")
        return_code = 0
    else:
        lines.append("| Action | Count |")
        lines.append("| --- | --- |")
        for label in ("create", "update", "replace", "delete"):
            if counts[label]:
                lines.append("| %s | %d |" % (label, counts[label]))
        lines.append("")
        lines.append("<details><summary>Affected resources (%d)</summary>" % len(rows))
        lines.append("")
        for label, symbol, address in rows:
            lines.append("- `%s` %s `%s`" % (symbol, label, address))
        lines.append("")
        lines.append("</details>")
        return_code = 0

    lines.append("")
    lines.append(
        "_Resource addresses only: this summary is intentionally free of attribute "
        "values. The full plan is attached to the workflow run as an artifact._"
    )

    print("\n".join(lines))
    return return_code


if __name__ == "__main__":
    sys.exit(main())
