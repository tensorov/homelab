#!/usr/bin/env bash
# Fail if age private key material is present in the given files.
set -euo pipefail

[ "$#" -eq 0 ] && exit 0

existing=()
for f in "$@"; do
  [ -f "$f" ] && existing+=("$f")
done
[ "${#existing[@]}" -eq 0 ] && exit 0

if grep -nHE 'AGE-SECRET-KEY-1' "${existing[@]}"; then
  echo 'ERROR: age private key material detected (never commit it)' >&2
  exit 1
fi
