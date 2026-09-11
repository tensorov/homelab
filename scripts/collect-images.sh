#!/usr/bin/env bash
# collect-images.sh — extract unique container image references from
# FIRST-PARTY ansible templates, playbooks, and group_vars.
#
# Scope guardrail (plan T25 / Metis F8): only ansible/roles, ansible/playbooks
# and ansible/group_vars are searched. vendor/** and extras/** are NEVER read.
#
# Output: one image reference per line, sorted, deduplicated. Templated refs
# ({{ var }}) are resolved from role defaults and group_vars where the
# variable is defined; refs that remain templated after resolution are
# skipped (they cannot be pulled deterministically).
#
# The script is a report input, not a gate: it must never fail the job on
# odd input — it fails only on structural errors (missing repo layout).

set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

ansible_dir="ansible"
if [ ! -d "$ansible_dir/roles" ]; then
  echo "collect-images.sh: $ansible_dir/roles not found — run from the repo" >&2
  exit 1
fi

# 1. Collect raw `image:` values from first-party paths only.
#    - .yml and .yml.j2 (jinja templates carry the compose definitions)
#    - strip inline comments, quotes, and trailing whitespace
#    - skip lines that are themselves comments
raw=$(
  grep -rhn --include='*.yml' --include='*.yml.j2' -E '^[[:space:]]*image:' \
    "$ansible_dir/roles" "$ansible_dir/playbooks" "$ansible_dir/group_vars" 2>/dev/null \
    | sed -E 's/^[0-9]+:[[:space:]]*image:[[:space:]]*//' \
    | sed -E 's/[[:space:]]*#.*$//' \
    | sed -E 's/^"(.*)"$/\1/; s/^'"'"'(.*)'"'"'$/\1/' \
    | sed -E 's/[[:space:]]+$//' \
    | grep -v '^$' || true
)

# 2. Build a variable->value map from role defaults, group_vars, and
#    playbook-level `vars:` blocks so that templated refs like
#    "{{ traefik_image }}" resolve to pullable strings.
declare -A varmap
while IFS= read -r line; do
  key="${line%%:*}"
  val="${line#*:}"
  # first definition wins (role defaults are overridden by group_vars only
  # when the role does not define the var; keeping first is conservative
  # and deterministic for a report)
  if [ -n "${key:-}" ] && [ -z "${varmap[$key]:-}" ]; then
    varmap["$key"]="${val# }"
  fi
done < <(
  grep -rhn --include='*.yml' -E '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*:[[:space:]]*\S' \
    "$ansible_dir/roles"/*/defaults/main.yml "$ansible_dir/group_vars" \
    "$ansible_dir/playbooks" 2>/dev/null \
    | sed -E 's/^[0-9]+:[[:space:]]*//' \
    | sed -E 's/[[:space:]]+#.*$//' \
    | sed -E 's/[[:space:]]+/ /g' || true
)

# 3. Resolve {{ var }} (with optional `| default('x')` filter) and emit
#    unique, fully-qualified refs.
resolve() {
  local ref="$1"
  # {{ var | default('value') }} -> value
  ref=$(printf '%s' "$ref" | sed -E "s/\{\{[[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*\|[[:space:]]*default\('([^']*)'\)[[:space:]]*\}\}/\1/g")
  # {{ var }} -> varmap value, one occurrence per pass (refs like {{ a }}:{{ b }})
  local prev="" name val
  while [ "$ref" != "$prev" ]; do
    prev="$ref"
    if [[ $ref =~ \{\{[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*\}\} ]]; then
      name="${BASH_REMATCH[1]}"
      val="${varmap[$name]:-}"
      if [ -n "$val" ]; then
        ref="${ref/"{{ $name }}"/$val}"
      fi
      # unknown var: leave {{ }} intact so the caller's skip check catches it
    fi
  done
  printf '%s' "$ref"
}

# The while-loop body must not feed a pipeline (subshell variable loss), so
# resolved refs and skip notices go to temp files, sorted at the end.
skiplog="$(mktemp)"
imglog="$(mktemp)"
trap 'rm -f "$skiplog" "$imglog"' EXIT

while IFS= read -r ref; do
  [ -z "$ref" ] && continue
  resolved="$(resolve "$ref")"
  if printf '%s' "$resolved" | grep -q '{{'; then
    # still templated — cannot be pulled deterministically; skip with notice
    printf 'SKIP (unresolved template): %s\n' "$ref" >> "$skiplog"
    continue
  fi
  printf '%s\n' "$resolved" >> "$imglog"
done <<< "$raw"

sort -u "$imglog"

if [ -s "$skiplog" ]; then
  cat "$skiplog" >&2
  printf 'NOTICE: %d templated image ref(s) skipped (no static default found)\n' \
    "$(wc -l < "$skiplog")" >&2
fi
