#!/bin/sh
# SPDX-FileCopyrightText: The renovate-config Authors
# SPDX-License-Identifier: 0BSD

# Every workflow and YAML file that README.md and CLAUDE.md name must exist. A bare `X.yml` names a
# workflow of this repository; a path under another directory (metio/ci/...) belongs to another
# repository and is skipped.
set -eu
root="${1:-.}"
missing=$(grep -ohE '[A-Za-z0-9._/-]+\.ya?ml' "$root/README.md" "$root/CLAUDE.md" | sort -u |
  while read -r token; do
    case "$token" in
      (.github/workflows/*) path="$token" ;;
      (*/*) continue ;;
      (.*) path="$token" ;;
      (*) path=".github/workflows/$token" ;;
    esac
    [ -e "$root/$path" ] || echo "$path"
  done | sort -u)
if [ -n "$missing" ]; then
  echo "workflows named in README.md or CLAUDE.md do not exist:" >&2
  echo "$missing" >&2
  exit 1
fi
echo "ok: every workflow named in README.md and CLAUDE.md exists"
