#!/usr/bin/env bash
# Migrate one ansible-vault file to SOPS+age with a verified round-trip.
# Usage: SOPS_AGE_RECIPIENT=age1... scripts/secrets/migrate-vault-to-sops.sh <vault.yml> <out.sops.yml>
set -euo pipefail

src=${1:?usage: $0 <vault.yml> <out.sops.yml>}
dst=${2:?usage: $0 <vault.yml> <out.sops.yml>}
recipient=${SOPS_AGE_RECIPIENT:-}

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
export ANSIBLE_CONFIG="${ANSIBLE_CONFIG:-$repo_root/ansible/ansible.cfg}"

command -v sops >/dev/null || { echo 'sops not found on PATH' >&2; exit 1; }
command -v ansible-vault >/dev/null || { echo 'ansible-vault not found on PATH' >&2; exit 1; }
[ -n "$recipient" ] || { echo 'set SOPS_AGE_RECIPIENT to an age public key' >&2; exit 1; }
mkdir -p "$(dirname "$dst")"

tmp=$(mktemp)
trap 'shred -u "$tmp" 2>/dev/null || rm -f "$tmp"' EXIT
chmod 600 "$tmp"

ansible-vault view "$src" > "$tmp"
sops --encrypt --age "$recipient" --input-type yaml --output-type yaml "$tmp" > "$dst"

if ! sops --decrypt "$dst" | diff -u "$tmp" - >/dev/null; then
  echo 'ERROR: SOPS round-trip does not match the vault plaintext' >&2
  exit 1
fi

echo "migrated $src -> $dst (round-trip verified)"
echo "next: remove $src, then commit $dst"
