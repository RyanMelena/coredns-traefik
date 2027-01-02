#!/usr/bin/env bash
# Prints the version from each place that stores it. A release tag must match them all.
#
#   version.sh                  print them
#   version.sh --check [X.Y.Z]  fail unless they agree with each other, and with X.Y.Z if given
set -euo pipefail

versions() {
  cat VERSION
}

if [ "${1:-}" != --check ]; then versions; exit; fi
found=$(versions)
want=${2:-$(head -n1 <<<"$found")}
if [ -z "$want" ] || [ "$(wc -l <<<"$found")" != 1 ] || grep -qvxF "$want" <<<"$found"; then
  echo "::error::Expected version ${want:-X.Y.Z} everywhere, but found: $(tr '\n' ' ' <<<"$found")"
  exit 1
fi
echo "Version $want"
