#!/bin/sh
# SPDX-FileCopyrightText: The renovate-config Authors
# SPDX-License-Identifier: 0BSD

# Renovate extracts every ;; renovate: member of a breto group file (@NAME.edn) in the fixture and
# nothing from other .edn files. The Containerfile control is extracted by the preset's existing
# manager, so a failure here means a missing extraction, not a broken Renovate run. The preset is
# read from the checkout as Renovate's global config, so the test covers the working tree rather
# than the published preset. Needs renovate, jq and git on PATH; no network.
set -eu
preset="${1:-default.json}"
case "$preset" in
  /*) ;;
  *) preset="$PWD/$preset" ;;
esac
fixture="$(cd "$(dirname "$0")/breto-groups" && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/repo"
cp -R "$fixture/." "$tmp/repo/"
(
  cd "$tmp/repo"
  git init -q
  git add -A
  git -c user.name=test -c user.email=test@localhost -c commit.gpgsign=false commit -q -m fixture
)
if ! (cd "$tmp/repo" && RENOVATE_CONFIG_FILE="$preset" RENOVATE_ONBOARDING=false \
  RENOVATE_REQUIRE_CONFIG=optional LOG_LEVEL=error \
  renovate --platform=local --dry-run=extract --report-type=file \
  --report-path="$tmp/report.json") >"$tmp/renovate.log" 2>&1; then
  cat "$tmp/renovate.log" >&2
  exit 2
fi
jq -r '.repositories[].packageFiles[][] | .packageFile as $f | .deps[]
  | "\($f) \(.depName) \(.datasource) \(.currentValue) \(.extractVersion // "-")"' \
  "$tmp/report.json" | sort >"$tmp/actual"
sort >"$tmp/expected" <<'EXPECTED'
@go.edn go golang-version 1.27.5 -
@go.edn golang.org/x/vuln go 1.9.0 ^v(?<version>.+)$
@go.edn securego/gosec github-releases 2.30.0 ^v(?<version>.+)$
@jdk25.edn adoptium/temurin25-binaries github-releases 25.0.5+8 ^jdk-(?<version>.+)$
Containerfile helm/helm github-releases 4.3.1 ^v(?<version>.+)$
EXPECTED
if ! diff -u "$tmp/expected" "$tmp/actual"; then
  echo "breto group members are not extracted as expected" >&2
  exit 1
fi
echo "ok: breto group members are extracted"
