#!/bin/sh
# SPDX-FileCopyrightText: The renovate-config Authors
# SPDX-License-Identifier: 0BSD

# Every package rule that lifts the release-age soak for the container managers must be scoped to
# digest updates: a version-tag bump of a base image keeps the global soak like any third-party
# release.
set -eu
preset="${1:-default.json}"
offending=$(jq -r '
  .packageRules[]
  | select((.matchManagers // []) | any(. == "dockerfile" or . == "docker-compose"))
  | select(.minimumReleaseAge == "0 days")
  | select(((.matchUpdateTypes // []) | length == 0)
           or ((.matchUpdateTypes - ["digest", "pinDigest"]) | length > 0))
  | .description // .groupName // "unnamed rule"' "$preset")
if [ -n "$offending" ]; then
  echo "rules lift the soak for container updates beyond digests:" >&2
  echo "$offending" >&2
  exit 1
fi
echo "ok: container soak exemption covers digests only"
