#!/usr/bin/env bash
# Fail if any given file matches *.sops.yml but is not SOPS-encrypted.
set -euo pipefail

status=0
for f in "$@"; do
  [ -f "$f" ] || continue
  if ! sops filestatus "$f" 2>/dev/null | grep -q '"encrypted":true'; then
    printf 'ERROR: %s is not SOPS-encrypted\n' "$f" >&2
    status=1
  fi
done
exit "$status"
