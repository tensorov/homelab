#!/usr/bin/env bash
# check-repo-consistency.sh
# Compare ansible template docker-compose files with repo counterparts (if any).
# Non-blocking — reports warnings only.
set -eo pipefail

cd "$(git rev-parse --show-toplevel)"

warn_count=0

# Find all ansible role docker-compose templates
for template in ansible/roles/*/templates/docker-compose.yml.j2; do
  role_name=$(basename "$(dirname "$(dirname "$template")")")
  repo_dir="repos/infra-${role_name}"

  if [[ -d "$repo_dir" ]]; then
    repo_compose="$repo_dir/docker-compose.yml"
    if [[ -f "$repo_compose" ]]; then
      # Compare structure (ignore ansible_managed headers and blank lines)
      if ! diff <(grep -v '^#\|^$\|{{ ansible_managed }}' "$template" 2>/dev/null) \
                <(grep -v '^#\|^$\|{{ ansible_managed }}' "$repo_compose" 2>/dev/null) >/dev/null 2>&1; then
        echo "⚠ WARNING: $template differs from $repo_compose"
        warn_count=$((warn_count + 1))
      else
        echo "✓ $template matches $repo_compose"
      fi
    else
      echo "ℹ  $repo_dir exists but has no docker-compose.yml (template-only role)"
    fi
  else
    echo "ℹ  No repos/ mirror for $role_name (template-only role)"
  fi
done

if [[ $warn_count -gt 0 ]]; then
  echo ""
  echo "⚠  $warn_count template mismatch(es) found (non-blocking)"
fi

exit 0
