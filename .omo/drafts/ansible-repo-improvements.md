---
slug: ansible-repo-improvements
status: awaiting-approval
intent: clear
pending-action: write .omo/plans/ansible-repo-improvements.md
approach: Fix all P0+P1 findings across 6 waves (A-F), validated by existing CI (ansible-lint, syntax-check, yamllint). One commit per wave.
---

# Draft: ansible-repo-improvements

## Components (topology ledger)
| id | outcome | status | evidence path |
|----|---------|--------|---------------|
| A | Bug fixes: supabase health check register mistake, backup.yml duplicate register | active | Analysis report: supabase/tasks/main.yml:53, backup.yml:51 |
| B | Security hardening: vault sample completeness, no_log coverage, CF credentials | active | vault.yml.sample, traefik/templates/env.j2, gitlab/tasks/main.yml:13, services/tasks/main.yml:56-61 |
| C | Config hygiene: requirements.yml, defaults/main.yml, meta/main.yml | active | requirements.yml, roles/*/ |
| D | Playbook improvements: backup.yml modules, health.yml coverage, update.yml completeness | active | playbooks/backup.yml, health.yml, update.yml |
| E | CI improvements: shellcheck for decrypt_vault_password.sh | active | .github/workflows/lint.yml |
| F | Template ansible_managed markers in all 37 .j2 files | active | roles/**/templates/*.j2 |

## Open assumptions (announced defaults)
| assumption | adopted default | rationale | reversible? |
|-----------|-----------------|-----------|-------------|
| Commit strategy | one wave = one commit | clean history, parallel-able | yes |
| Test strategy | tests-after, agent-executed via syntax-check + lint | CI already validates these; no runtime tests without real hosts | yes |
| defaults/main.yml scope | minimal: 3-5 lines per role documenting key variables | documentation-only, no behavioral change | yes |
| meta/main.yml scope | minimal: supported_by + min_ansible_version only | galaxy metadata best practice | yes |

## Findings (cited - path:lines)
- Supabase health check: `until: result.status` should be `until: supabase_result.status` — roles/supabase/tasks/main.yml:53
- Backup.yml duplicate register: `register: supabase_dump` used twice (lines 45 and 51) — playbooks/backup.yml:45-51
- Missing vault vars: `cf_api_email`, `cf_dns_api_token` not in vault.yml.sample — roles/traefik/templates/env.j2
- Missing no_log: gitlab docker-compose env (tasks/main.yml:13), jupyter config (services/tasks/main.yml:56-61)
- requirements.yml missing community.crypto and ansible.posix — CI installs them separately
- No defaults/main.yml in any of 6 roles
- No meta/main.yml in any of 6 roles
- backup.yml uses shell/command modules (4 occurrences) — lines 33-37, 40-44, 55-58, 64-70
- `docker cp` (container→host) has NO Ansible module — must keep command/shell for copy-out
- health.yml only checks 3/6+ services (Traefik/Authentik/GitLab) — misses Supabase, services
- Non-HTTP services (SMTP, tunnels) need port/process checks, not uri module
- update.yml has hardcoded 5 stacks — misses supabase, jupyter, smtp, opencode-web*, tunnels
- CI shellcheck `find ../roles -name '*.sh'` — misses decrypt_vault_password.sh and any root-level .sh
- Makefile shellcheck has same `roles/`-only limitation
- ansible_managed marker absent from all 37 first-party .j2 templates
- Adding ansible_managed to 37 templates will fire notify handlers → cascade restarts
- Various comment chars needed across template types (shebang vs # vs no-comment formats)

## Metis gap analysis results (2026-07-18)
**Accepted findings integrated:**
1. Wave A: register/until mismatch UNDETECTABLE by lint/syntax-check → add explicit grep QA step
2. Wave B: CF credentials must be explicitly added to vault.yml.sample
3. Wave C: need exact scope for defaults/main.yml (which vars) and meta/main.yml (which fields)
4. Wave D: docker cp has no module — accept command/shell stays; use pipe-to-stdout approach where possible
5. Wave D: non-HTTP services need port/process checks — specify per-service strategy
6. Wave D: update.yml must list all missing stacks explicitly
7. Wave E: update BOTH CI and Makefile, not just CI
8. Wave F: 37 template changes will trigger handlers — consolidate with `listen` or document expected restarts
9. Wave F: specify marker format per template type (shebang vs no shebang, comment char)
10. Wave reorder: C must precede D and F
11. Scope constraint rephrase: "no deployment TASK logic changes" (roles stay same), but playbook OPERATIONS (backup/health/update) can change

## Decisions (with rationale)
- **Scope P0+P1 only**: P2 items (cosmetic) deferred to avoid noise. Rationale: 13 P0+P1 items already address real bugs, security gaps, and maintainability.
- **No defaults/main.yml refactor**: add minimal files only. Rationale: variables work fine via |default(); adding full defaults is scope creep.
- **No molecule tests**: existing CI + syntax-check sufficient for a single-host homelab.

## Scope IN
- Bug fixes (component A)
- Security hardening (component B)
- Config hygiene (component C)
- Playbook improvements (component D)
- CI improvements (component E)
- Template markers (component F)

## Scope OUT (Must NOT have)
- No changes to deployment logic or service configuration values
- No restructuring of role directory layout
- No addition of molecule integration tests
- No refactoring of live infrastructure
- No changes to docker-compose contents (only template markers)
- No changes to vault.yml (only vault.yml.sample)

## Open questions
None — all surviving forks resolved via approved defaults.

## Approval gate
status: approved
user: tensorov
decision: "Да" (2026-07-18)
