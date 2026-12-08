#!/usr/bin/env bash
# Generate an SPDX JSON SBOM for this repository with Syft.
set -euo pipefail
if ! command -v syft >/dev/null 2>&1; then
  echo "syft is required: https://github.com/anchore/syft" >&2
  exit 1
fi
out="${1:-sbom.spdx.json}"
syft dir:. -o "spdx-json=$out"
echo "wrote $out"
