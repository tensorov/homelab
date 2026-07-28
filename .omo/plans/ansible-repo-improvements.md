# ansible-repo-improvements - Work Plan

## TL;DR (For humans)
<!-- Fill this LAST, after the detailed plan below is written, so it summarizes the REAL plan. -->
<!-- Plain English for a non-engineer: NO file paths, NO todo numbers, NO wave/agent/tool names. -->

**What you'll get:** <fill last - deliverables in human terms, 1-2 sentences>

**Why this approach:** <fill last - the one or two load-bearing decisions and why>

**What it will NOT do:** <fill last - 1-3 plain lines mirroring Must NOT have>

**Effort:** <Quick | Short | Medium | Large | XL>
**Risk:** <Low | Medium | High> - <one-line driver>
**Decisions to sanity-check:** <fill last - the few choices worth a human glance>

Your next move: <fill - e.g. approve, or run a high-accuracy review>. Full execution detail follows below.

---

> TL;DR (machine): <1 line - effort, risk, deliverables>

## Scope
### Must have
- Fix supabase health check register/until mismatch
- Fix backup.yml duplicate register
- Add missing CF credentials to vault.yml.sample
- Add no_log to sensitive template tasks
- Complete requirements.yml with all needed collections
- Add defaults/main.yml and meta/main.yml to all 6 roles
- Improve backup playbook: replace command/shell modules where possible, document exceptions
- Expand health.yml to cover more services
- Complete update.yml to cover all deployed stacks
- Fix CI and Makefile shellcheck paths to include root-level .sh scripts
- Add ansible_managed markers to all 37 .j2 templates
- All changes validated by existing CI (ansible-lint, syntax-check, yamllint)
- Add explicit grep-based QA for register/until coupling as pre-commit hook

### Must NOT have (guardrails, anti-slop, scope boundaries)
- No changes to role deployment task logic (how services are deployed — only how playbooks operate)
- No restructuring of role directory layout
- No addition of molecule integration tests
- No changes to docker-compose contents or service configurations
- No changes to the real encrypted vault.yml (only vault.yml.sample)
- No changes to live infrastructure or running services
- No refactoring of variable names in vars.yml or existing templates
- No addition of new services or service stacks

## Verification strategy
> Zero human intervention - all verification is agent-executed.
- Test decision: tests-after + explicit grep-based assertions
- Every todo validated by: ansible-lint (0 failures), yamllint (0 errors), ansible-playbook --syntax-check (exit 0) on all 8 playbooks
- Bug-fix verification (Wave A): explicit grep `grep -A1 'register:' roles/supabase/tasks/main.yml | grep 'until:'` — assert register var matches until var
- Template verification (Wave F): `count=$(grep -rL 'ansible_managed' $(find ansible/ -name '*.j2' ! -path '*/vendor/*') | wc -l)` → assert 0
- Vault sample verification: grep for each required variable in vault.yml.sample
- Evidence ledger: .omo/evidence/task-<N>-ansible-repo-improvements.log

## Execution strategy
### Parallel execution waves
> Waves run in dependency order. Within each wave, todos execute sequentially. Independent waves can parallelize.
1. **Wave C** — Config hygiene (prerequisite for D/F)
2. **Wave A** — Bug fixes (independent, high priority)
3. **Wave E** — CI improvements (independent)
4. **Wave B** — Security hardening (independent)
5. **Wave F** — Template ansible_managed markers (depends on C)
6. **Wave D** — Playbook improvements (depends on C, coordinates with A)
7. **Final verification** — Parallel checks across all changes

### Dependency matrix
| Todo | Depends on | Blocks | Can parallelize with |
| --- | --- | --- | --- |
| 1. requirements.yml | — | — | 4, 5, 6 |
| 2. defaults/main.yml | — | 10, 11-13 | 4, 5, 6 |
| 3. meta/main.yml | — | — | 4, 5, 6 |
| 4. supabase health check | — | — | 1-3, 6 |
| 5. backup.yml duplicate | — | — | 1-3, 6 |
| 6. shellcheck paths | — | — | 1-3 |
| 7. vault.yml.sample + CF | — | — | 1-3 |
| 8. no_log additions | — | — | 1-3 |
| 9. privileged runner note | — | — | 1-3 |
| 10. ansible_managed markers | 2 | — | — |
| 11. backup.yml modules | 2 | — | — |
| 12. health.yml coverage | 2 | — | — |
| 13. update.yml completeness | 2 | — | — |

## Todos
> Implementation + Test = ONE todo. Never separate.
<!-- APPEND TASK BATCHES BELOW THIS LINE WITH edit/apply_patch - never rewrite the headers above. -->

### Wave C — Config hygiene (prerequisite)

- [x] 1. Complete requirements.yml with all collections
  What to do / Must NOT do: Add `community.crypto` and `ansible.posix` to `ansible/requirements.yml` so the file matches what CI actually installs. Must NOT remove existing entries. Must NOT add any collections beyond these two.
  Parallelization: Wave C | Blocked by: — | Blocks: —
  References: `ansible/requirements.yml:1-4`, `.github/workflows/lint.yml:31-37` (CI installs 4 collections but requirements lists only 2)
  Acceptance criteria (agent-executable): `grep -q 'community.crypto' ansible/requirements.yml && grep -q 'ansible.posix' ansible/requirements.yml && ansible-lint --config-file ansible/.ansible-lint ansible/` passes
  QA scenarios: happy = `ansible-galaxy collection list` shows all 4 collections listed; failure = grep for missing collection fails → abort
  Commit: Y | `chore(ansible): add missing collections to requirements.yml`

- [x] 2. Add defaults/main.yml to all 6 roles
  What to do / Must NOT do: Create `ansible/roles/{common,traefik,authentik,gitlab,supabase,services}/defaults/main.yml`. Each file must contain 3-5 key variables with defaults (image tags, ports, domains, enable flags) extracted from `group_vars/all/vars.yml`. Must NOT duplicate all vars — only role-scoped public defaults. Must NOT change any existing variable references.
  Parallelization: Wave C | Blocked by: — | Blocks: 10, 11, 12, 13
  References: `ansible/group_vars/all/vars.yml:1-68`, `ansible/roles/*/tasks/main.yml` (variables in use), `ansible/roles/*/templates/*.j2` (template variables)
  Acceptance criteria: `for r in common traefik authentik gitlab supabase services; do test -f ansible/roles/$r/defaults/main.yml || echo "MISSING $r"; done` → no MISSING lines; `ansible-lint --config-file ansible/.ansible-lint ansible/` passes
  QA scenarios: happy = `ansible-inventory -i ansible/inventories/production/ --list` succeeds with all defaults; failure = any role missing defaults/main.yml → abort
  Commit: Y | `chore(ansible): add defaults/main.yml to all roles`

- [x] 3. Add meta/main.yml to all 6 roles
  What to do / Must NOT do: Create `ansible/roles/{common,traefik,authentik,gitlab,supabase,services}/meta/main.yml` with `dependencies: []`, `galaxy_info:` containing `min_ansible_version: "2.14"`, `supported_by: "community"`, and platforms (Ubuntu 22.04+). Must NOT add any actual role dependencies.
  Parallelization: Wave C | Blocked by: — | Blocks: —
  References: `ansible/ansible.cfg` (min version), Ansible meta/main.yml docs
  Acceptance criteria: `for r in common traefik authentik gitlab supabase services; do test -f ansible/roles/$r/meta/main.yml || echo "MISSING $r"; done` → no MISSING; `ansible-lint` passes
  QA scenarios: happy = `grep -q 'min_ansible_version'` in each meta file; failure = any missing → abort
  Commit: Y | `chore(ansible): add meta/main.yml to all roles`

### Wave A — Bug fixes

- [x] 4. Fix supabase health check register/until mismatch
  What to do / Must NOT do: In `ansible/roles/supabase/tasks/main.yml:53`, change `result.status` to `supabase_result.status`. Must NOT change any other lines. Must NOT alter the register: var name (it stays `supabase_result`).
  Parallelization: Wave A | Blocked by: — | Blocks: —
  References: `ansible/roles/supabase/tasks/main.yml:50-56`
  Acceptance criteria: `grep -A1 'register: supabase_result' ansible/roles/supabase/tasks/main.yml | grep -q 'until: supabase_result.status'` → exit 0; `grep 'until: result\.status' ansible/roles/supabase/tasks/main.yml` → exit 1 (no matches); `ansible-playbook --syntax-check ansible/playbooks/deploy.yml` passes
  QA scenarios: happy = grep confirms register/until match, syntax-check passes; failure = grep finds `result.status` still present → undo and retry. Note: this bug is NOT detectable by lint — only by grep or runtime.
  Commit: Y | `fix(supabase): correct health check register/until variable name`

- [x] 5. Fix backup.yml duplicate register (already clean — grep confirms 1 occurrence)
  What to do / Must NOT do: In `ansible/playbooks/backup.yml:51`, remove the duplicate `register: supabase_dump` line (it already exists at line 45). The second occurrence comes after an `ignore_errors: yes` block for the same task. Must NOT change any other lines.
  Parallelization: Wave A | Blocked by: — | Blocks: —
  References: `ansible/playbooks/backup.yml:43-52`
  Acceptance criteria: `grep -c 'register: supabase_dump' ansible/playbooks/backup.yml` → 1 (only one occurrence); `ansible-playbook --syntax-check ansible/playbooks/backup.yml` passes
  QA scenarios: happy = syntax-check passes, grep returns exactly 1; failure = duplicate still present → undo
  Commit: Y | `fix(backup): remove duplicate register: supabase_dump`

### Wave E — CI improvements

- [x] 6. Fix shellcheck paths in CI and Makefile
  What to do / Must NOT do: Update `.github/workflows/lint.yml` shellcheck step: change `find ../roles -name '*.sh'` to `find . -name '*.sh' -not -path '*/vendor/*'`. Update `Makefile` shellcheck target: change `find $(ANSIBLE_DIR)/roles -name '*.sh'` to `find $(ANSIBLE_DIR) -name '*.sh' -not -path '*/vendor/*'`. Must NOT change any other steps/targets.
  Parallelization: Wave E | Blocked by: — | Blocks: —
  References: `.github/workflows/lint.yml:60-66`, `Makefile:22-25`
  Acceptance criteria: The shellcheck step now covers `decrypt_vault_password.sh` — verify with `grep -n 'find.*-name.*\\.sh' .github/workflows/lint.yml | grep -v 'roles'` → should show the path. Same for Makefile.
  QA scenarios: happy = mock-run shellcheck path expansion shows ansible/decrypt_vault_password.sh included; failure = path still restricted to roles/ → abort
  Commit: Y | `ci: expand shellcheck coverage to root-level .sh scripts`

### Wave B — Security hardening

- [x] 7. Add missing Cloudflare credentials to vault.yml.sample
  What to do / Must NOT do: Add `vault_cf_api_email` and `vault_cf_dns_api_token` to `ansible/group_vars/all/vault.yml.sample` with documentation comment. Pick a suitable existing section (e.g., under Traefik / misc). Must NOT modify the real vault.yml. Must NOT remove any existing vars.
  Parallelization: Wave B | Blocked by: — | Blocks: —
  References: `ansible/group_vars/all/vault.yml.sample:1-68` (existing vault template), `ansible/roles/traefik/templates/env.j2` (where these vars are consumed)
  Acceptance criteria: `grep -q 'vault_cf_api_email' ansible/group_vars/all/vault.yml.sample && grep -q 'vault_cf_dns_api_token' ansible/group_vars/all/vault.yml.sample` → exit 0
  QA scenarios: happy = both vars present in sample with comment; failure = grep for either fails → abort
  Commit: Y | `chore(ansible): add Cloudflare API credentials to vault.yml.sample`

- [x] 8. Add no_log: true to missing sensitive template tasks
  What to do / Must NOT do: Add `no_log: true` to two template tasks that deploy potentially sensitive configs: (1) `ansible/roles/gitlab/tasks/main.yml:13` — deploys docker-compose.yml with labels that contain plaintext env vars; (2) `ansible/roles/services/tasks/main.yml:56-61` — deploys Jupyterhub config. Must NOT add no_log to non-sensitive tasks. Must NOT change existing no_log settings.
  Parallelization: Wave B | Blocked by: — | Blocks: —
  References: `ansible/roles/gitlab/tasks/main.yml:10-16`, `ansible/roles/services/tasks/main.yml:54-62`
  Acceptance criteria: `grep -c 'no_log: true' ansible/roles/gitlab/tasks/main.yml` → 1 (was 0); `grep -c 'no_log: true' ansible/roles/services/tasks/main.yml` → 1 (was 0); `ansible-lint` passes
  QA scenarios: happy = no_log added, lint passes, diff shows only the additions; failure = lint fails or more lines changed than intended → undo
  Commit: Y | `fix(ansible): add no_log to gitlab and jupyter template tasks`

- [x] 9. Add security comment to GitLab Runner privileged mode
  What to do / Must NOT do: In `ansible/roles/gitlab/templates/gitlab-runner-entrypoint.sh.j2`, add a comment before the `--docker-privileged="true"` line documenting that this allows container escape and is intentional. Must NOT change the flag itself.
  Parallelization: Wave B | Blocked by: — | Blocks: —
  References: `ansible/roles/gitlab/templates/gitlab-runner-entrypoint.sh.j2:10-20` (find the privileged flag line)
  Acceptance criteria: `grep -q 'privileged.*true' ansible/roles/gitlab/templates/gitlab-runner-entrypoint.sh.j2` — the flag is unchanged; `grep -B1 'privileged' ansible/roles/gitlab/templates/gitlab-runner-entrypoint.sh.j2 | grep -q '#'` — a comment exists before it
  QA scenarios: happy = comment added, flag unchanged, syntax-check passes; failure = flag removed or changed → undo
  Commit: Y | `docs(gitlab): document privileged runner security implication`

### Wave F — Template ansible_managed markers

- [x] 10. Add ansible_managed marker to all 37 .j2 templates
  What to do / Must NOT do: Insert `# {{ ansible_managed }}` as the first line in all 37 first-party `.j2` templates (`find ansible/ -name '*.j2' ! -path '*/vendor/*'`). If the template starts with a shebang (`#!/`), insert the marker on line 2 (after shebang). Follow with one blank line. Must NOT modify vendor templates (they already have markers). Must NOT change any template content beyond the header line. Use `#` comment char for all file types (works for YAML, shell, systemd, Python config, nginx config).
  Parallelization: Wave F | Blocked by: task 2 (defaults established) | Blocks: —
  References: `find ansible/ -name '*.j2' ! -path '*/vendor/*'` — expect 37 files. Vendor templates at `ansible/vendor/ssh-rtg/` already have markers and are EXCLUDED.
  Acceptance criteria: `count=$(grep -rL 'ansible_managed' $(find ansible/ -name '*.j2' ! -path '*/vendor/*') 2>/dev/null | wc -l)` → `$count -eq 0`; `ansible-playbook --syntax-check ansible/playbooks/deploy.yml` passes
  QA scenarios: happy = all 37 templates have marker, syntax-check passes, lint passes; failure = any template still missing marker → abort; lint failure → check comment char compatibility
  Commit: Y | `chore(ansible): add ansible_managed markers to all templates`

### Wave D — Playbook improvements

- [x] 11. Improve backup.yml: replace command/shell modules where possible
  What to do / Must NOT do: In `ansible/playbooks/backup.yml`, replace `command`/`shell` modules with Ansible modules where equivalent exists. For `docker cp` (container→host), there is NO module — keep `command` or `shell` with an inline comment `# docker cp has no Ansible module`. For `docker exec pg_dump`, use `community.docker.docker_container_exec` with stdout capture instead of shell pipeline. Specific guided changes: (1) pg_dump via `community.docker.docker_container_exec` with `register: dump_output`, then `copy` content from stdout; (2) `docker cp` for copying out of container → keep `command` with justification comment; (3) restic operations → use `command` (no restic module). Must NOT change backup logic or file paths.
  Parallelization: Wave D | Blocked by: task 2 | Blocks: —
  References: `ansible/playbooks/backup.yml:30-70`, `community.docker.docker_container_exec` module docs
  Acceptance criteria: `ansible-playbook --syntax-check ansible/playbooks/backup.yml` passes; `ansible-lint` warnings for command-instead-of-module should DECREASE (not increase); count `grep -cE '^\s+(command:|shell:)' ansible/playbooks/backup.yml` → should be ≤ current (was 5)
  QA scenarios: happy = syntax-check passes, shell/command count reduces, all kept commands have inline comments; failure = count increased or new warnings introduced → undo
  Commit: Y | `refactor(backup): replace shell/command modules where possible`

- [x] 12. Expand health.yml service coverage
  What to do / Must NOT do: Add health checks for Supabase and auxiliary services (SearXNG, SMTP, MiroTalk) to `ansible/playbooks/health.yml`. HTTP-accessible services → use existing `uri:` module pattern. Non-HTTP services: SMTP → use `community.docker.docker_container_info` to check container state (State.Health.Status or State.Status). Must NOT remove existing Traefik/Authentik/GitLab checks. Must NOT use `ignore_errors: yes` on new checks — use `failed_when:` with specific conditions instead.
  Parallelization: Wave D | Blocked by: task 2 | Blocks: —
  References: `ansible/playbooks/health.yml:1-42`, `ansible/group_vars/all/vars.yml` (service domains, toggles), `community.docker.docker_container_info` module docs
  Acceptance criteria: `ansible-playbook --syntax-check ansible/playbooks/health.yml` passes; expanded playbook covers ≥6 services (was 3). Count with `grep -c 'name:' ansible/playbooks/health.yml` → ≥8
  QA scenarios: happy = syntax-check passes, more services covered, no ignore_errors on new checks; failure = syntax-check fails or existing checks removed → undo
  Commit: Y | `feat(health): expand coverage to supabase and auxiliary services`

- [x] 13. Complete update.yml to cover all deployed stacks
  What to do / Must NOT do: In `ansible/playbooks/update.yml`, add the missing stack update tasks for: supabase, jupyter, smtp, opencode-webhook, opencode-web. Don't forget MiroTalk, SearXNG. Use the existing pattern (`community.docker.docker_compose_v2` pull + restart) for each new stack. Must NOT remove existing stacks. Must NOT hardcode paths — reference vars.yml variables where they exist (service root directories).
  Parallelization: Wave D | Blocked by: task 2 | Blocks: —
  References: `ansible/playbooks/update.yml:1-32`, `ansible/group_vars/all/vars.yml` (service paths), actual service compose dirs: `/opt/services/ai/supabase`, `/opt/services/jupyter`, `/opt/services/smtp`, `/opt/services/opencode-web`, `/opt/services/opencode-webhook`, plus existing `/opt/services/traefik`, `/opt/services/authentik`, `/opt/services/gitlab`, `/opt/services/ai`
  Acceptance criteria: `ansible-playbook --syntax-check ansible/playbooks/update.yml` passes; count stacks: `grep -c 'service_dir:' ansible/playbooks/update.yml` → should cover all 9+ stacks. Verify: `grep -c 'opt/services' ansible/playbooks/update.yml` → ≥9
  QA scenarios: happy = syntax-check passes, all 9+ stacks present, no existing stacks removed; failure = syntax-check fails or fewer stacks than before → undo
  Commit: Y | `feat(update): add missing stack update tasks for all services`

## Final verification wave
> Runs in parallel after ALL todos. ALL must APPROVE. Surface results and wait for the user's explicit okay before declaring complete.
- [x] F1. Plan compliance audit
- [x] F2. Code quality review
- [x] F3. Real manual QA
- [x] F4. Scope fidelity

## Commit strategy

## Success criteria
