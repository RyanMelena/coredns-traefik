#!/usr/bin/env bash
# Opens a pull request when CoreDNS has a newer release than the Dockerfile pins.
# Run by .github/workflows/tooling-updates.yml; needs gh, authenticated by GH_TOKEN.
#
#   tooling-update.sh coredns
#   tooling-update.sh --list
#
# DRY_RUN=1 edits the Dockerfile and prints the diff and the PR body, with no git or
# GitHub writes. LATEST=<tag> stands in for the latest release (for testing).
set -euo pipefail

tool=${1:?usage: tooling-update.sh coredns|--list}
if [ "$tool" = --list ]; then echo coredns; exit; fi
[ "$tool" = coredns ] || { echo "unknown tool: $tool" >&2; exit 2; }

repo=coredns/coredns
current=$(sed -n 's/^ARG COREDNS_VERSION=//p' Dockerfile)
latest=${LATEST:-$(gh release view --repo "$repo" --json tagName --jq .tagName)}
if [ "$(printf '%s\n%s\n' "$current" "$latest" | sort -V | tail -n1)" = "$current" ]; then
  echo "CoreDNS $current: no newer release ($latest)"
  exit 0
fi

original=$(mktemp)
cp Dockerfile "$original"
sed -i "s|^ARG COREDNS_VERSION=.*|ARG COREDNS_VERSION=$latest|" Dockerfile
branch="tooling/$tool-$latest"
title="Update CoreDNS to $latest"
body="CoreDNS [$current → $latest](https://github.com/$repo/releases/tag/$latest) ([changes](https://github.com/$repo/compare/$current...$latest)). CI builds the plugin against it and runs the acceptance checks."

if [ -n "${DRY_RUN:-}" ]; then
  diff -u "$original" Dockerfile || true
  printf '\n--- %s (%s)\n%s\n' "$title" "$branch" "$body"
  exit 0
fi

# One PR per release: an open one is left alone, and a closed one means it was declined.
if [ "$(gh pr list --head "$branch" --state all --json number --jq length)" != 0 ]; then
  echo "$branch already has a pull request"
  exit 0
fi

git switch -q -c "$branch"
git commit -q -am "$title"
git push -q -f origin "$branch"
gh pr create --base main --head "$branch" --title "$title" --body "$body"
# A pull request opened with the workflow's own token starts no workflows, so start CI.
gh workflow run ci.yml --ref "$branch"
