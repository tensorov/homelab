#!/usr/bin/env bash
# Create a new encrypted secrets file from the plaintext example.
# Usage: scripts/secrets/init.sh [dest]
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
example="$repo_root/ansible/group_vars/all/secrets.sops.yml.example"
dest=${1:-"$repo_root/ansible/secrets/production.sops.yml"}

command -v sops >/dev/null || { echo 'sops not found on PATH' >&2; exit 1; }
[ -f "$example" ] || { echo "missing example: $example" >&2; exit 1; }
[ -e "$dest" ] && { echo "refusing to overwrite existing $dest" >&2; exit 1; }

mkdir -p "$(dirname "$dest")"
cp "$example" "$dest"
sops --encrypt --in-place "$dest"
echo "created $dest (edit with: sops $dest)"
