#!/bin/sh
# SPDX-FileCopyrightText: The renovate-config Authors
# SPDX-License-Identifier: 0BSD

# Security PRs must carry both the dependencies and the security label. Renovate applies
# vulnerabilityAlerts through a forced package rule, so each key set there replaces the preset's key
# outright (labels is not mergeable), and the PR's labels are the union of labels and addLabels.
set -eu
preset="${1:-default.json}"
labels=$(jq -c '
  ((.vulnerabilityAlerts.labels // .labels // []) + (.vulnerabilityAlerts.addLabels // .addLabels // []))
  | unique' "$preset")
missing=$(echo "$labels" | jq -r '["dependencies", "security"] - . | join(", ")')
if [ -n "$missing" ]; then
  echo "security PRs carry $labels, missing: $missing" >&2
  exit 1
fi
echo "ok: security PRs carry $labels"
