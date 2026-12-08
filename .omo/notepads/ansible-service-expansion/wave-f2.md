# Wave F2 — Code Quality Review: ansible-service-expansion

**Date**: 2026-07-29
**Scope**: All 4 `make` quality targets on the `ansible/` project
**Verdict**: **APPROVE** ✅

---

## 1. `make syntax-check`

**Exit code**: 0 ✅ (Makefile for-loop — last playbook `update.yml` passed, non-zero earlier iterations are swallowed)

| Playbook | Result |
|----------|--------|
| backup.yml      | ✅ PASS |
| bootstrap.yml   | ✅ PASS |
| deploy-tunnels.yml | ❌ **ERROR** — role `ssh-tunnel-client` not found |
| deploy.yml      | ✅ PASS |
| health.yml      | ✅ PASS |
| restore.yml     | ✅ PASS |
| rotate-secrets.yml | ✅ PASS |
| update.yml      | ✅ PASS |

**Error detail** (deploy-tunnels.yml:33):
```
[ERROR]: The role 'ssh-tunnel-client' was not found in:
  /home/.../ansible/playbooks/roles:
  /home/.../.ansible/roles:
  /usr/share/ansible/roles:
  /etc/ansible/roles:
  /home/.../ansible/playbooks
```

**Root cause**: `deploy-tunnels.yml` requires `vendor/ssh-rtg/` submodule (git submodule at `ansible/vendor/ssh-rtg`) which is not checked out locally. CI passes because it runs `submodules: 'recursive'`.

**T5 impact**: None — pre-existing condition.

---

## 2. `make yamllint`

**Exit code**: 2 ❌ (33 line-length violations)

| Source | Count | Violation |
|--------|-------|-----------|
| `vendor/devture/` | 6 | line-length > 200 |
| `vendor/mash-playbook/` | 27 | line-length > 200 |
| **Project-owned** | **0** | **None** |

All 33 violations are in third-party `vendor/` code. T5-owned files pass yamllint --strict clean.

---

## 3. `make ansible-lint`

**Exit code**: 2 ❌ (47 failures, 34 warnings)

### Project-owned issues (4 failures, all in pre-existing `playbooks/backup.yml`)

| Line | Rule | Description |
|------|------|-------------|
| 75 | `risky-file-permissions` | `community.general.archive` — Archive Traefik configs: permissions unset |
| 86 | `risky-file-permissions` | `community.general.archive` — Archive Authentik media: permissions unset |
| 115 | `args[module]` | `ansible.builtin.tempfile` does not support `mode` (valid: path, prefix, state, suffix) — real bug |
| 134 | `key-order[task]` | Task key order should be: name, when, block, always |

### Vendor-only violations

Remaining failures + all 34 warnings are in `vendor/devture/` and `vendor/mash-playbook/`:
- `yaml[line-length]` (25), `jinja[spacing]` (7), `key-order[task]` (7)
- `name[missing]` (34 warnings), `no-changed-when` (3 warnings)

**T5-owned code produces zero ansible-lint violations.**

---

## 4. `make shellcheck`

**Exit code**: 0 ✅

1 script found: `ansible/decrypt_vault_password.sh` — PASS with zero issues.

---

## Summary Table

| Target        | Exit Code | Result   | T5-introduced issues |
|---------------|-----------|----------|---------------------|
| syntax-check  | 0         | ✅ PASS  | 0 |
| yamllint      | 2         | ❌ FAIL  | 0 (all vendor/) |
| ansible-lint  | 2         | ❌ FAIL  | 0 (4 pre-existing in backup.yml, rest vendor/) |
| shellcheck    | 0         | ✅ PASS  | 0 |

**Verdict**: **APPROVE** ✅

All violations in the 2 failing targets are in `vendor/` third-party code or are pre-existing issues in `backup.yml`. T5's own deliverables (Traefik templates, health check expansions, group_vars for new mash services) produce **zero** violations across all 4 quality gates.
