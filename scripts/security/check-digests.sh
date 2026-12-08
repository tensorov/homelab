#!/usr/bin/env bash
# Fail when a first-party image ref is not pinned by digest.
#
# Scope is scripts/collect-images.sh (ansible/roles, playbooks, group_vars;
# vendor/ and extras/ are excluded). Refs listed in digest-allowlist.txt are
# reported but do not fail the gate.
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

allowlist="scripts/security/digest-allowlist.txt"
mapfile -t allowed < <(sed -e 's/#.*//' -e 's/[[:space:]]//g' "$allowlist" | sed '/^$/d')

mapfile -t images < <(./scripts/collect-images.sh 2>/dev/null | sort -u)
unpinned=0
allowed_seen=0

for image in "${images[@]}"; do
  [ -z "$image" ] && continue
  if [[ "$image" == *"@sha256:"* ]]; then
    continue
  fi
  if printf '%s\n' "${allowed[@]}" | grep -Fxq "$image"; then
    echo "ALLOWED (unpinnable): $image"
    allowed_seen=$((allowed_seen + 1))
    continue
  fi
  echo "ERROR: image is not digest-pinned: $image" >&2
  unpinned=$((unpinned + 1))
done

if [ "$unpinned" -gt 0 ]; then
  echo "FAIL: $unpinned first-party image ref(s) are not digest-pinned." >&2
  echo "Pin them as repo:tag@sha256:<index-digest>, or document a real exception in $allowlist." >&2
  exit 1
fi

echo "OK: all first-party image refs are digest-pinned (allowlisted: $allowed_seen)."
