#!/usr/bin/env bash
# Lists what a new build can pick up without a change to this repository: the Go version and the
# modules compiled into the binary.
#
#   contents.sh IMAGE
set -euo pipefail

dir=$(mktemp -d)
id=$(docker create "${1:?usage: contents.sh IMAGE}")
trap 'docker rm "$id" >/dev/null; rm -rf "$dir"' EXIT
docker cp -q "$id:/coredns" "$dir/coredns"
(cd "$dir" && go version -m coredns)
