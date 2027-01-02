#!/usr/bin/env bash
# Runs the acceptance checks against an image.
#
#   smoke-test.sh IMAGE
set -euo pipefail

bash test/integration.sh "${1:?usage: smoke-test.sh IMAGE}"
