# repo-analysis-improvements - Work Plan

## TL;DR (For humans)

**What you'll get:** Исправление 5 проблем безопасности (Dependabot, устаревшие vault-переменные, конфликт имён с Ansible facts, незащищённые секреты), 5 улучшений качества кода (чистка мусора, унификация стиля, loop вместо копипасты), новая роль мониторинга (Prometheus + Grafana + Loki), усиление backup/restore, и архитектурная расчистка монолитного конфига Traefik.

**What it will NOT do:** Не мигрирует на Kubernetes/Terraform, не добавляет новые сервисы, не меняет live-инфраструктуру, не запрашивает твоего участия в исполнении.

**Effort:** Large — 23 задачи, 5 волн, ~4-6 часов
**Risk:** Low — все изменения идемпотентны и валидируются CI (ansible-lint + syntax-check + check mode)
**Decisions I made for you:** (1) Все волны сразу — от безопасности к архитектуре; (2) Одна волна = один коммит; (3) Мониторинг — минимальный стек (Prom+Grafana+Loki) без алертов

Your next move: approve или укажи, какие волны исключить. После утверждения — `$start-work`.

---

> TL;DR (machine): 5 waves / 23 tasks / Low risk — P0 security fixes, P1-P2 code quality, P3 monitoring (new role), P3 operability, P5 architecture debt.

## Scope
### Must have
- Wave 1 (P0): Dependabot matrix fix, staging vault cleanup, `ansible_services` rename, `:-changeme` removal, supabase `no_log`, health.yml error handling unify
- Wave 2 (P1-P2): services docker_compose_v2 loop, common unused packages + become:true, traefik_network var, health.yml unify, restic password via tmp file
- Wave 3 (P3): New `monitoring` role — Prometheus + Grafana + Loki + node_exporter, health.yml prometheus endpoint, monitoring section in README
- Wave 4 (P3): backup.yml — Traefik + Authentik configs, restore.yml validation, CI `--check`, playbook-level tags
- Wave 5 (architecture): Split config.yml.j2, IPs → variables, repos/templates consistency CI, Molecule for all roles

### Must NOT have (guardrails, scope boundaries)
- No migration to Terraform/Pulumi
- No new application services (S3, Vaultwarden, etc.)
- No rewriting existing roles from scratch
- No changes to live infrastructure (deploy only in CI check mode)
- No Kubernetes/Nomad migration
- No multi-region DR
- No Prometheus alerting rules (role stub only)
- No external monitoring targets (self-monitoring only)

## Verification strategy
> Zero human intervention - all verification is agent-executed.
- Test decision: tests-after + CI validation (ansible-lint 0 failures, yamllint 0 errors, ansible-playbook --syntax-check, ansible-playbook --check)
- Every task validated by: `make lint` (0 failures), `make syntax-check` (exit 0), `ansible-playbook --check` for affected playbooks
- Evidence: .omo/evidence/<task-id>.log (grep-based assertions for bug fixes)
- Wave 5 molecule verification: `molecule test` for each role (must pass)

## Execution strategy
### Parallel execution waves
> Waves run sequentially (W1 → W2 → W3 → W4 → W5). Within each wave: tasks execute sequentially. Within each task: edit + verify in one step.

### Dependency matrix
| Todo | Depends on | Blocks | Can parallelize with |
| --- | --- | --- | --- |
| W1.1-W1.6 | None | W2 | None (same wave) |
| W2.1-W2.5 | W1 | W3 | None (same wave) |
| W3.1-W3.3 | W2 | W4 | None (same wave) |
| W4.1-W4.4 | W3 | W5 | None (same wave) |
| W5.1-W5.4 | W4 | Final review | None (same wave) |

## Todos

- [x] 1. [W1.1] `.github/dependabot.yml`: Remove stale `matrix` directory entry
  What to do: Delete lines 27-31 (the `matrix` role directory entry) from `.github/dependabot.yml`. The matrix role was removed from the repo but dependabot still references it.
  Parallelization: Wave 1 | Blocked by: none | Blocks: none
  References: `.github/dependabot.yml:27-31`
  Acceptance criteria: `grep -c 'matrix' .github/dependabot.yml` returns 0
  QA: `make lint` passes; evidence: `grep` assertion log
  Commit: Y | `fix(ci): remove stale dependabot entry for deleted matrix role`

- [x] 2. [W1.2] `inventories/staging/group_vars/all/vault.yml`: Remove stale `vault_matrix_*` variables
  What to do: Remove lines 33-42 (vault_matrix_* variables). These are leftover from the deleted matrix role and cause confusion if staging inventory is used.
  Parallelization: Wave 1 | Blocked by: none | Blocks: none
  References: `ansible/inventories/staging/group_vars/all/vault.yml:33-42`
  Acceptance criteria: `grep -c 'vault_matrix_' ansible/inventories/staging/group_vars/all/vault.yml` returns 0
  QA: `ansible-playbook --syntax-check` on all playbooks; evidence: grep assertion
  Commit: Y | `fix(staging): remove stale vault_matrix_* variables from staging inventory`

- [x] 3. [W1.3] `group_vars/all/vars.yml` + `services/tasks/main.yml`: Rename `ansible_services` → `service_list`
  What to do: `ansible_services` shadows the built-in Ansible fact `ansible_services` (list of active systemd services). Rename to `service_list` in both vars.yml (definition) and services/tasks/main.yml (usage).
  Parallelization: Wave 1 | Blocked by: none | Blocks: W2-W5
  References: `ansible/group_vars/all/vars.yml:41`, `ansible/roles/services/tasks/main.yml:10`
  Acceptance criteria: `grep -c 'ansible_services' ansible/roles/services/tasks/main.yml ansible/group_vars/all/vars.yml` returns 0 (only `service_list` remains)
  QA: `make syntax-check` passes; evidence: grep assertion
  Commit: Y | `fix(services): rename ansible_services to service_list to avoid shadowing built-in fact`

- [x] 4. [W1.4] `gitlab/templates/docker-compose.yml.j2`: Remove `:-changeme` fallback passwords
  What to do: Lines 37-39 set fallback passwords to `changeme` via Jinja2 default filter `:-changeme`. Change to require explicit variable (remove the fallback) so deployment fails if .env is missing instead of silently using weak credentials.
  Parallelization: Wave 1 | Blocked by: none | Blocks: none
  References: `ansible/roles/gitlab/templates/docker-compose.yml.j2:37-39`
  Acceptance criteria: `grep 'changeme' ansible/roles/gitlab/templates/docker-compose.yml.j2` returns 1 (the comment about it, not the value)
  QA: `ansible-playbook --syntax-check playbooks/deploy.yml --tags gitlab` passes; evidence: grep assertion
  Commit: Y | `fix(gitlab): remove :-changeme fallback passwords from docker-compose template`

- [x] 5. [W1.5] `supabase/tasks/main.yml`: Add `no_log: true` to docker-compose deploy task
  What to do: Task at lines 25-30 deploys `docker-compose.yml.j2` which inlines vault secrets in `environment:` blocks. Should have `no_log: true` just like gitlab role does.
  Parallelization: Wave 1 | Blocked by: none | Blocks: none
  References: `ansible/roles/supabase/tasks/main.yml:25-30`
  Acceptance criteria: grep shows `no_log: true` on the `community.docker.docker_compose_v2` task for supabase
  QA: `ansible-lint ansible/roles/supabase/tasks/main.yml` passes; evidence: grep assertion
  Commit: Y | `fix(supabase): add no_log to docker-compose deploy task (secrets in rendered file)`

- [x] 6. [W1.6] `playbooks/health.yml`: Unify error handling — replace `ignore_errors: yes` with `failed_when: false`
  What to do: Lines 15, 24, 33 use `ignore_errors: yes` while lines 43, 52, 61, 71 use `failed_when: false`. Change all to `failed_when: false` for consistency (failed_when is preferred as it preserves task result data).
  Parallelization: Wave 1 | Blocked by: none | Blocks: none
  References: `ansible/playbooks/health.yml:15,24,33`
  Acceptance criteria: `grep 'ignore_errors' ansible/playbooks/health.yml` returns 0
  QA: `ansible-playbook --syntax-check playbooks/health.yml` passes; evidence: grep assertion
  Commit: Y | `fix(health): unify error handling - replace ignore_errors with failed_when`

- [x] 7. [W2.1] `services/tasks/main.yml`: Consolidate 6 docker_compose_v2 tasks into a loop
  What to do: Lines 100-134 contain 6 nearly identical `community.docker.docker_compose_v2` tasks, one per service. Consolidate into a single loop task using `{{ item }}` and the service's enable flag as conditional.
  Parallelization: Wave 2 | Blocked by: W1 | Blocks: W3
  References: `ansible/roles/services/tasks/main.yml:100-134`
  Acceptance criteria: `grep 'community.docker.docker_compose_v2' ansible/roles/services/tasks/main.yml | wc -l` returns 1
  QA: `ansible-playbook --syntax-check playbooks/deploy.yml --tags services` passes; `ansible-lint` passes; evidence: grep assertion
  Commit: Y | `refactor(services): consolidate 6 docker_compose_v2 tasks into loop`

- [x] 8. [W2.2] `common`: Remove unused packages, fix `become: yes` → `become: true`
  What to do: (a) Remove `python3-pip`, `python3-venv`, `openssl` from common/tasks/main.yml (lines 13-15) — these are not used by any subsequent task in any role. (b) Fix `become: yes` → `become: true` in common/handlers/main.yml line 3 for consistency with rest of codebase.
  Parallelization: Wave 2 | Blocked by: W1 | Blocks: none
  References: `ansible/roles/common/tasks/main.yml:13-15`, `ansible/roles/common/handlers/main.yml:3`
  Acceptance criteria: `grep -E 'python3-pip|python3-venv|openssl' ansible/roles/common/tasks/main.yml` returns 0; `grep 'become: yes' ansible/roles/common/handlers/main.yml` returns 0
  QA: `ansible-playbook --syntax-check playbooks/bootstrap.yml` passes; evidence: grep assertions
  Commit: Y | `chore(common): remove unused packages, fix become: yes → become: true`

- [x] 9. [W2.3] `common/tasks/main.yml`: Use `{{ traefik_network | default('traefik') }}` instead of hardcoded network
  What to do: Line 68 hardcodes `traefik` as the Docker network name. Use the existing `traefik_network` variable from traefik/defaults/main.yml to reference the network, with a fallback default.
  Parallelization: Wave 2 | Blocked by: W1 | Blocks: none
  References: `ansible/roles/common/tasks/main.yml:68`, `ansible/roles/traefik/defaults/main.yml:5`
  Acceptance criteria: grep at line 68 shows `traefik_network` reference instead of hardcoded 'traefik'
  QA: `ansible-playbook --syntax-check playbooks/bootstrap.yml` passes
  Commit: Y | `fix(common): use traefik_network variable instead of hardcoded network name`

- [x] 10. [W2.4] `playbooks/health.yml`: Unify error handling across all 8 service checks
  What to do: Already partially done in W1.6. Additionally: ensure all checks use consistent `register:` naming pattern (`health_<service>`) and consistent `failed_when: false` + `changed_when: false`. The current file has mixed naming.
  Parallelization: Wave 2 | Blocked by: W1.6 | Blocks: none
  References: `ansible/playbooks/health.yml` (all lines)
  Acceptance criteria: All 8 checks follow pattern `register: health_<service>`, `failed_when: false`, `changed_when: false`
  QA: `ansible-playbook --syntax-check playbooks/health.yml` passes; evidence: grep assertion
  Commit: Y | `refactor(health): consistent register naming and error handling across all checks`

- [x] 11. [W2.5] `playbooks/backup.yml`: Pass restic password via temp file instead of environment
  What to do: Lines 101-102, 115-116 pass `RESTIC_PASSWORD` via `environment:` dict. Create a tmpfile with restricted permissions (0700) using `tempfile` module, write the password there, and pass `--password-file=<tmpfile>` to restic commands. Clean up with `file: state=absent` in `always` block.
  Parallelization: Wave 2 | Blocked by: W1 | Blocks: none
  References: `ansible/playbooks/backup.yml:101-102,115-116`
  Acceptance criteria: `grep 'RESTIC_PASSWORD' ansible/playbooks/backup.yml` returns 0; `grep 'password-file' ansible/playbooks/backup.yml` returns >0
  QA: `ansible-playbook --syntax-check playbooks/backup.yml` passes; evidence: grep assertions
  Commit: Y | `fix(backup): pass restic password via tmpfile instead of environment variable`

- [x] 12. [W3.1] `roles/monitoring/`: Create new role — Prometheus + Grafana + Loki + node_exporter
  What to do: Create new role `monitoring` at `ansible/roles/monitoring/` with:
  - `tasks/main.yml`: Deploy 4 services via docker-compose, create `/opt/services/monitoring/` dir
  - `templates/docker-compose.yml.j2`: Prometheus + Grafana + Loki + node_exporter (minimal config)
  - `templates/prometheus.yml.j2`: Scrape localhost (node_exporter + cadvisor if available), self-monitoring only
  - `templates/datasources.yml.j2`: Grafana Loki datasource auto-provisioned
  - `defaults/main.yml`: Image versions, enable flag, ports, retention, domain for Grafana ingress
  - `meta/main.yml`: Same format as other roles
  - `handlers/main.yml`: Restart monitoring handler
  - Wire into `playbooks/deploy.yml` as `monitoring` tag
  - All services on `monitoring` Docker network (internal, no traefik route for Prometheus/Loki; Grafana gets traefik route if enabled)
  Parallelization: Wave 3 | Blocked by: W2 | Blocks: W4
  References: `ansible/roles/*/` (existing role patterns), `ansible/playbooks/deploy.yml`
  Acceptance criteria: Role exists with all expected files; `ansible-lint` passes; `ansible-playbook --syntax-check playbooks/deploy.yml` passes
  QA: `ansible-lint ansible/roles/monitoring/` + `ansible-playbook --syntax-check playbooks/deploy.yml` with `--tags monitoring`
  Commit: Y | `feat(monitoring): add Prometheus + Grafana + Loki + node_exporter role`

- [x] 13. [W3.2] `playbooks/health.yml`: Extend with Prometheus health endpoint check
  What to do: Add 2 additional health checks after the 8 existing service checks: (a) Prometheus `/api/v1/status/runtimeinfo` endpoint, (b) Grafana `/api/health` endpoint — only when monitoring is deployed. Both use `uri` module with `failed_when: false`.
  Parallelization: Wave 3 | Blocked by: W3.1 | Blocks: none
  References: `ansible/playbooks/health.yml` (end of file)
  Acceptance criteria: health.yml has 10 checks (8 existing + 2 new) when monitoring_enable=true
  QA: `ansible-playbook --syntax-check playbooks/health.yml` passes
  Commit: Y | `feat(health): add monitoring health endpoint checks`

- [x] 14. [W3.3] `README.md`: Add monitoring section
  What to do: Add a "## Monitoring" section to the project README.md documenting: deployment (`ansible-playbook playbooks/deploy.yml --tags monitoring`), stack components (Prometheus, Grafana, Loki, node_exporter), access (Grafana domain), data retention defaults.
  Parallelization: Wave 3 | Blocked by: W3.1 | Blocks: none
  References: `README.md`
  Acceptance criteria: README contains a "## Monitoring" section with deployment and access info
  QA: grep for "## Monitoring" in README.md returns >0
  Commit: Y | `docs(readme): add monitoring section`

- [x] 15. [W4.1] `playbooks/backup.yml`: Add Traefik and Authentik config backup
  What to do: Add backup tasks for: (a) Traefik dynamic configs (`/opt/services/traefik/dynamic/`), (b) Traefik letsencrypt dir (`/opt/services/traefik/letsencrypt/`), (c) Authentik media files (`/opt/services/authentik/media/`). Use `community.general.archive` to create tarballs, then add to restic backup set. Add `db-traefik-config`, `db-authentik-media` tags.
  Parallelization: Wave 4 | Blocked by: W3 | Blocks: W5
  References: `ansible/playbooks/backup.yml` (whole file)
  Acceptance criteria: `grep -c 'traefik\|authentik' ansible/playbooks/backup.yml` > 0
  QA: `ansible-playbook --syntax-check playbooks/backup.yml` passes; evidence: grep assertion
  Commit: Y | `feat(backup): add Traefik config and Authentik media backup`

- [x] 16. [W4.2] `playbooks/restore.yml`: Add validation, remove bare `ignore_errors`
  What to do: (a) Add `stat` check before restore to verify backup_file exists. (b) Replace `ignore_errors: yes` on GitLab restore task with `failed_when` condition. (c) Add debug output showing what will be restored before executing.
  Parallelization: Wave 4 | Blocked by: W3 | Blocks: none
  References: `ansible/playbooks/restore.yml` (whole file)
  Acceptance criteria: restore.yml has `stat` check for backup file, no bare `ignore_errors: yes`
  QA: `ansible-playbook --syntax-check playbooks/restore.yml` passes; evidence: grep assertions
  Commit: Y | `fix(restore): add backup file validation, remove bare ignore_errors`

- [x] 17. [W4.3] `.github/workflows/lint.yml`: Add `ansible-playbook --check`
  What to do: Add a CI step that runs `ansible-playbook --check` on all 8 playbooks (separate step, not blocking the main lint matrix). Use `ansible-playbook --check --syntax-check` for a dry-run validation.
  Parallelization: Wave 4 | Blocked by: W3 | Blocks: none
  References: `.github/workflows/lint.yml`
  Acceptance criteria: lint.yml has a step running `--check` on all playbooks
  QA: `yamllint .github/workflows/lint.yml` passes; evidence: grep assertion
  Commit: Y | `ci(lint): add ansible-playbook --check to workflow`

- [x] 18. [W4.4] `playbooks/backup.yml`: Add playbook-level tags
  What to do: Add `tags: [backup]` at playbook level (first `hosts:` line). Individual tasks keep their specific tags (`db-gitlab`, `db-supabase`, `remote`, etc.) for granular control. Add `tags: [never]` on the cleanup task to prevent accidental runs.
  Parallelization: Wave 4 | Blocked by: W3 | Blocks: none
  References: `ansible/playbooks/backup.yml:1-10`
  Acceptance criteria: backup.yml has playbook-level `tags: [backup]`
  QA: `ansible-playbook --syntax-check playbooks/backup.yml` passes; evidence: grep assertion
  Commit: Y | `refactor(backup): add playbook-level tags`

- [x] 19. [W5.1] `traefik/templates/config.yml.j2`: Split into service-specific files
  What to do: `config.yml.j2` (58 lines) contains Traefik dynamic config that should be in service-specific files. However, some of these already exist (amadeus-api.yml.j2, etc). Audit what's in config.yml.j2 vs the service files, move any duplicated/overlapping configs into the appropriate service files, and leave only truly shared config (middleware defaults, global rate limiting) in config.yml.j2.
  This is an audit + minimal extract — NOT a full rewrite.
  Parallelization: Wave 5 | Blocked by: W4 | Blocks: F1-F4
  References: `ansible/roles/traefik/templates/config.yml.j2`, `ansible/roles/traefik/templates/amadeus-api.yml.j2`, `ansible/roles/traefik/templates/distil*.yml.j2`, `ansible/roles/traefik/tasks/main.yml:36-52`
  Acceptance criteria: config.yml.j2 reduced to only middleware defaults + shared config; no overlap with service-specific files
  QA: `ansible-playbook --syntax-check playbooks/deploy.yml --tags traefik` passes; `ansible-lint` passes
  Commit: Y | `refactor(traefik): split config.yml.j2 scope, remove overlap with service files`

- [x] 20. [W5.2] Traefik templates: Replace hardcoded IPs with variables
  What to do: In all 17 Traefik templates, find hardcoded IP addresses (`172.22.0.*`, `172.17.0.1`, `10.0.1.2`, etc.) and replace with named variables. Add defaults in `traefik/defaults/main.yml` with current values as defaults. Affected templates: `config.yml.j2`, `amadeus-api.yml.j2`, `onlybridge.yml.j2`, `polymarket.yml.j2`, `guacamole.yml.j2`, `renderfarm.yml.j2`, `x99-proxy.yml.j2`, `distill-app.yml.j2`.
  Parallelization: Wave 5 | Blocked by: W4 | Blocks: F1-F4
  References: `ansible/roles/traefik/templates/*.yml.j2` (all with IPs), `ansible/roles/traefik/defaults/main.yml`
  Acceptance criteria: grep for `172\.22\.0\.\|172\.17\.0\.\|10\.0\.1\.` in traefik/templates returns 0
  QA: `ansible-playbook --syntax-check playbooks/deploy.yml --tags traefik` passes; evidence: grep assertion
  Commit: Y | `refactor(traefik): replace hardcoded IPs with configurable variables`

- [x] 21. [W5.3] CI: Add consistency check between `repos/` and `templates/` Docker configs
  What to do: Add a CI script (`.github/scripts/check-repo-consistency.sh`) that: (a) For each `repos/infra-*/docker-compose.yml`, checks if an equivalent `ansible/roles/*/templates/docker-compose.yml.j2` exists; (b) If both exist, uses `diff --ignore-matching-lines` (skip ansible_managed/copyright lines) to compare structure; (c) Reports mismatches as warnings (non-blocking). Wire into lint.yml as optional step.
  Parallelization: Wave 5 | Blocked by: W4 | Blocks: F1-F4
  References: `ansible/roles/*/templates/docker-compose.yml.j2`, `repos/infra-*/`
  Acceptance criteria: Script exists, is executable, and runs without errors (warns if repos/ not present)
  QA: `.github/scripts/check-repo-consistency.sh --help` runs; `shellcheck` passes
  Commit: Y | `ci: add repos/templates consistency checker script`

- [x] 22. [W5.4] Molecule tests for all 6 roles (common, traefik, authentik, gitlab, supabase, services)
  What to do: Create `molecule/` scenarios for each role with:
  - `molecule.yml`: Use `docker` driver with appropriate base image (e.g., `geerlingguy/docker-ubuntu2404-ansible:latest`)
  - `converge.yml`: Minimal playbook that applies the role
  - `verify.yml`: Assertions (service dir exists, template rendered correctly, Docker network created)
  - `cleanup.yml` (optional)
  - Reuse existing common molecule scenario as template (fix its `command: docker --version` → proper `community.docker.docker_version` assertion)
  Parallelization: Wave 5 | Blocked by: W4 | Blocks: F1-F4
  References: `ansible/extras/molecule/common/`, `ansible/roles/common/tasks/main.yml`, `ansible/roles/traefik/tasks/main.yml`, etc.
  Acceptance criteria: `molecule test -s common && molecule test -s traefik && ...` all pass
  QA: Each role: `molecule test` exit 0; evidence: per-role test logs
  Commit: Y | `test(molecule): add molecule scenarios for all 6 roles`

## Final verification wave
> Runs in parallel after ALL todos. ALL must APPROVE. Surface results and wait for user's explicit okay before declaring complete.
- [ ] F1. Plan compliance audit — verify all 22 todos implemented, check scope boundaries not violated
- [ ] F2. Code quality review — `make lint` (ansible-lint 0, yamllint 0), `make syntax-check` (exit 0), `ansible-playbook --check` on all playbooks
- [ ] F3. Structural tests — molecule test for roles that got new molecule scenarios (W5.4); grep-based assertions for all W1 bug fixes
- [ ] F4. Scope fidelity — verify Must NOT have list: no Terraform, no new services, no live infra changes, no Kubernetes

## Commit strategy
- One commit per wave (5 commits + 1 for final review fixes if needed)
- Format: `<type>(<scope>): <description>` — conventional commits
- Wave 1: `fix:` (security/stability fixes)
- Wave 2: `refactor:` / `chore:` (code quality)
- Wave 3: `feat:` + `docs:` (new monitoring role)
- Wave 4: `feat:` / `fix:` / `refactor:` / `ci:` (operability)
- Wave 5: `refactor:` / `ci:` / `test:` (architecture debt)
- All commits pushed to `main` (linear history per project convention)

## Success criteria
1. `make lint` — 0 failures
2. `make syntax-check` — exit 0 on all 8 playbooks
3. `ansible-playbook --check` — exit 0 (new CI step)
4. `grep -r 'changeme' ansible/roles/gitlab/` returns 0 (unless in a comment)
5. `grep -r 'ansible_services' ansible/roles/services/ ansible/group_vars/` returns 0
6. `grep 'RESTIC_PASSWORD' ansible/playbooks/backup.yml` returns 0
7. `molecule test -s common && molecule test -s traefik && molecule test -s authentik && molecule test -s gitlab && molecule test -s supabase && molecule test -s services` — all pass
8. `grep 'ignore_errors' ansible/playbooks/health.yml` returns 0
9. `.github/scripts/check-repo-consistency.sh` exists and is executable
10. README.md has "## Monitoring" section
