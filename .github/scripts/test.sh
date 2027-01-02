#!/usr/bin/env bash
# Checks the formatting, then vets and tests the plugin with the Dockerfile's Go version.
set -euo pipefail

go=$(sed -n 's/^FROM .*golang:\([0-9.]*\).*/\1/p' Dockerfile)
docker run --rm --pull always -v "$PWD:/repo:ro" -w /repo -e GOFLAGS=-buildvcs=false "golang:$go" sh -ec '
  unformatted=$(gofmt -l .)
  if [ -n "$unformatted" ]; then
    echo "These files need gofmt:"
    echo "$unformatted"
    exit 1
  fi
  go vet ./...
  # -race is not optional here: the whole design rests on swapping the
  # record snapshot underneath in-flight queries.
  go test -race -count=1 ./...'
