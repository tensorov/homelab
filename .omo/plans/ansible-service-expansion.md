# ansible-service-expansion - Work Plan

## TL;DR (For humans)

**What you'll get:** 5 new self-hosted infrastructure services (MinIO S3 storage, Semaphore Ansible web UI, Docker private registry, Uptime Kuma health dashboard, Ntfy push notifications), all Ansible-managed behind your existing Traefik + Authentik stack with health checks.

**Why this approach:** Integrate mash-playbook as a git submodule (same pattern as ssh-rtg) so you get battle-tested, well-maintained roles without reinventing Docker Compose templates. Each service is independently deployable via tags, consistent with your current deployment model.

**What it will NOT do:** Touch your existing custom roles (traefik, authentik, gitlab, monitoring, services), convert ad-hoc services to Ansible, or deploy Supabase/matrix (those stay separate).

**Effort:** Medium — 5 new role configurations, following established patterns
**Risk:** Low — each service is additive, existing stack untouched, tag-gated deployment
**Decisions to sanity-check:** mash vars naming convention, which services get public Traefik routes vs internal-only

Your next move: approve this plan so I write the full execution detail below, then run a high-accuracy review automatically for all 10 todos.

---

> TL;DR (machine): Medium effort, Low risk. Add mash-playbook submodule → deploy 5 services → wire Traefik + health. 7 todos in 4 waves. No changes to existing roles.

## Scope
### Must have
- mash-playbook added as git submodule at `ansible/vendor/mash-playbook`
- `roles_path` extended to include mash roles
- `group_vars/all/mash_vars.yml` for role configuration
- All 5 services deployed via include_role in deploy.yml with individual tags
- Traefik dynamic config templates for public-facing services (MinIO console, Semaphore, Uptime Kuma, Docker Registry, Ntfy)
- Health checks in health.yml for each new service

### Must NOT have (guardrails, anti-slop, scope boundaries)
- Do NOT deploy Postgres, Redis, or any database services
- Do NOT modify existing roles (traefik/, authentik/, gitlab/, monitoring/, services/)
- Do NOT convert any ad-hoc /opt/services/ stacks to Ansible
- Do NOT deploy matrix-docker-ansible-deploy or Supabase
- Do NOT change CI, Makefile, pre-commit hooks, or .github/
- Do NOT change ssh-rtg submodule or tunnel playbooks

## Verification strategy
> Zero human intervention - all verification is agent-executed.
- Test decision: tests-after (syntax-check + ansible-lint + dry-run for each service)
- Evidence: .omo/evidence/task-<N>-ansible-service-expansion.<ext>

## Execution strategy
### Parallel execution waves
| Wave | Todos | Parallelism | Description |
|------|-------|-------------|-------------|
| 1 | T1 | sequential | mash foundation (prerequisite for all) |
| 2 | T2-T4 | fully parallel after T1 | All 5 services (MinIO, Semaphore, Registry, Ntfy, Kuma) |
| 3 | T5 | after T2-T4 | Traefik + health wiring |
| Final | F1-F4 | parallel | Verification |

### Dependency matrix
| Todo | Depends on | Blocks | Can parallelize with |
| --- | --- | --- | --- |
| T1. mash integration | — | T2-T4 | — |
| T2. MinIO | T1 | T5 | T3, T4 |
| T3. Semaphore + Registry | T1 | T5 | T2, T4 |
| T4. Ntfy + Uptime Kuma | T1 | T5 | T2, T3 |
| T5. Traefik + health | T2, T3, T4 | — | — |

## Todos

- [x] 1. Add mash-playbook submodule + configure integration
  What to do / Must NOT do:
    - `git submodule add https://github.com/mother-of-all-self-hosting/mash-playbook.git ansible/vendor/mash-playbook`
    - Append `vendor/mash-playbook/roles` to `roles_path` in ansible.cfg (current: `roles:vendor/ssh-rtg/ansible/roles` → `roles:vendor/ssh-rtg/ansible/roles:vendor/mash-playbook/roles`)
    - Create `group_vars/all/mash_vars.yml` with `mash_playbook_generated_markers_enabled: true` and per-service `_enabled: false` (opt-in per service)
    - Create `group_vars/all/mash_vault.yml.sample` from mash vault references
    - Run `make syntax-check` to validate no breakage
    - Do NOT deploy any service yet — this is infrastructure setup only
  Parallelization: Wave 1 | Blocked by: — | Blocks: T2-T4
  References:
    - ansible.cfg:16 — existing roles_path pattern (vendor/ssh-rtg)
    - .gitmodules — existing submodule pattern
    - vendor/ssh-rtg/ — existing submodule integration to copy
    - group_vars/all/vars.yml — existing vars pattern
    - group_vars/all/vault.yml.sample — existing vault sample pattern
  Acceptance criteria (agent-executable):
    - `git submodule status ansible/vendor/mash-playbook` returns a commit hash with no leading `-`
    - `grep -c 'mash-playbook/roles' ansible/ansible.cfg` ≥ 1
    - `ansible-playbook --syntax-check playbooks/deploy.yml` exits 0
    - `ls group_vars/all/mash_vars.yml` exists
  QA scenarios:
    - Happy: submodule cleanly cloned, ansible.cfg references valid path, syntax check passes
    - Failure: missing submodule → git submodule update --init --recursive; bad roles_path → syntax check catches it
    - Evidence: .omo/evidence/task-1-ansible-service-expansion.txt
  Commit: Y | feat(ansible): add mash-playbook submodule + roles_path + group_vars foundation

- [x] 2. Deploy MinIO S3-compatible object storage
  What to do / Must NOT do:
    - Add deploy.yml block for `minio` role with tags `[minio, storage]`
    - Configure in `mash_vars.yml`:
      - `mash_minio_enabled: true`
      - Data path: `/opt/services/minio/data`
      - Console port: 9001 (internal), API port: 9000 (internal)
      - Root credentials in vault: `vault_mash_minio_root_user`, `vault_mash_minio_root_password`
    - Add Traefik route for MinIO console UI (minio.{{ domain }})
    - Add Authentik forwardAuth protection on MinIO console
    - Add vault references to `vault.yml.sample`
  Parallelization: Wave 2 | Blocked by: T1 | Blocks: T5 | Can parallelize with: T3, T4
  References:
    - vendor/mash-playbook/roles/minio/defaults/main.yml — var reference
    - playbooks/deploy.yml:46-53 — existing services include_role pattern
    - roles/traefik/templates/ — existing config templates for reference
    - roles/services/templates/searxng.yml.j2 — existing Traefik + Authentik template pattern
  Acceptance criteria (agent-executable):
    - `docker ps --filter name=minio` shows running container
    - `curl -s -o /dev/null -w "%{http_code}" http://localhost:9001/minio/health/live` returns 200
    - `ansible-playbook playbooks/deploy.yml --tags minio --syntax-check` exits 0
  QA scenarios:
    - Happy: MinIO console reachable at minio.{{ domain }}, API works on port 9000
    - Failure: data directory permissions → check 1001:1001 ownership
    - Evidence: .omo/evidence/task-2-ansible-service-expansion.txt
  Commit: Y | feat(ansible): deploy MinIO S3 storage via mash role

- [x] 3. Deploy Semaphore (Ansible web UI) + Docker Registry
  What to do / Must NOT do:
    - Add deploy.yml block for `semaphore` role with tags `[semaphore, devops]`
    - Add deploy.yml block for `docker_registry` role with tags `[docker_registry, devops]`
    - Configure Semaphore in `mash_vars.yml`:
      - `mash_semaphore_enabled: true`
      - Use standalone SQLite (no external DB dependency)
      - Admin credentials in vault: `vault_mash_semaphore_admin_user`, `vault_mash_semaphore_admin_password`
      - Traefik route: semaphore.{{ domain }} with Authentik forwardAuth
    - Configure Docker Registry in `mash_vars.yml`:
      - `mash_docker_registry_enabled: true`
      - Storage path: `/opt/services/docker-registry/data`
      - Traefik route: registry.{{ domain }} (no Authentik — let Docker auth handle it, or behind Authentik with machine-to-machine flow)
      - Optionally configure MinIO as registry storage backend
    - Do NOT expose Semaphore or Registry outside Traefik
  Parallelization: Wave 2 | Blocked by: T1 | Blocks: T5 | Can parallelize with: T2, T4
  References:
    - vendor/mash-playbook/roles/semaphore/defaults/main.yml — var reference
    - vendor/mash-playbook/roles/docker_registry/defaults/main.yml — var reference
    - group_vars/all/vars.yml:27-38 — existing domain patterns
    - roles/traefik/templates/ — existing config templates
  Acceptance criteria (agent-executable):
    - `docker ps --filter name=semaphore` shows running container
    - `docker ps --filter name=registry` shows running container
    - `curl -s https://registry.{{ domain }}/v2/_catalog` returns valid JSON
    - `ansible-playbook playbooks/deploy.yml --tags semaphore --syntax-check` exits 0
  QA scenarios:
    - Happy: Semaphore web UI loads, Registry responds to v2 API
    - Failure: Semaphore SQLite permissions → check UID mapping
    - Evidence: .omo/evidence/task-3-ansible-service-expansion.txt
  Commit: Y | feat(ansible): deploy Semaphore + Docker Registry via mash roles

- [x] 4. Deploy Ntfy (push notifications) + Uptime Kuma (health dashboard)
  What to do / Must NOT do:
    - Add deploy.yml block for `ntfy` role with tags `[ntfy, notifications]`
    - Add deploy.yml block for `uptime_kuma` role with tags `[uptime_kuma, monitoring]`
    - Configure Ntfy in `mash_vars.yml`:
      - `mash_ntfy_enabled: true`
      - Data path: `/opt/services/ntfy/data`
      - Traefik route: ntfy.{{ domain }} (optional — can also be internal-only)
      - Auth: behind Authentik forwardAuth or open with token-based auth
    - Configure Uptime Kuma in `mash_vars.yml`:
      - `mash_uptime_kuma_enabled: true`
      - Data path: `/opt/services/uptime-kuma/data`
      - Traefik route: status.{{ domain }} with Authentik forwardAuth
    - Do NOT expose Ntfy publicly without auth
  Parallelization: Wave 2 | Blocked by: T1 | Blocks: T5 | Can parallelize with: T2, T3
  References:
    - vendor/mash-playbook/roles/ntfy/defaults/main.yml — var reference
    - vendor/mash-playbook/roles/uptime_kuma/defaults/main.yml — var reference
    - group_vars/all/vars.yml:32 — grafana_domain pattern for monitoring subdomain
    - roles/traefik/templates/ — existing config templates
  Acceptance criteria (agent-executable):
    - `docker ps --filter name=ntfy` shows running container
    - `docker ps --filter name=uptime-kuma` shows running container
    - `curl -s http://localhost:<ntfy-port>/v1/health` returns 200
    - `ansible-playbook playbooks/deploy.yml --tags ntfy --syntax-check` exits 0
  QA scenarios:
    - Happy: Ntfy publishes and delivers, Uptime Kuma dashboard loads
    - Failure: data directory permissions for Uptime Kuma → check UID
    - Evidence: .omo/evidence/task-4-ansible-service-expansion.txt
  Commit: Y | feat(ansible): deploy Ntfy + Uptime Kuma via mash roles

- [x] 5. Add Traefik dynamic configs + health checks + wire into deploy.yml
  What to do / Must NOT do:
    - Create Traefik dynamic config templates in `roles/traefik/templates/`:
      - `minio.yml.j2` — route minio.{{ domain }} to MinIO console
      - `semaphore.yml.j2` — route semaphore.{{ domain }} to Semaphore UI
      - `registry.yml.j2` — route registry.{{ domain }} to Docker Registry
      - `ntfy.yml.j2` — route ntfy.{{ domain }} to Ntfy (if public)
      - `uptime-kuma.yml.j2` — route status.{{ domain }} to Uptime Kuma
    - Each template follows existing pattern: router → Authentik forwardAuth middleware → service
    - Add health checks to `playbooks/health.yml`:
      - MinIO: `curl http://localhost:9001/minio/health/live`
      - Semaphore: `curl http://localhost:<port>/api/ping`
      - Docker Registry: `curl http://localhost:<port>/v2/`
      - Ntfy: `curl http://localhost:<port>/v1/health`
      - Uptime Kuma: `curl http://localhost:<port>/health`
    - Verify all new deploy.yml blocks are properly tagged and added
  Parallelization: Wave 3 | Blocked by: T2, T3, T4 | Blocks: — |
  References:
    - roles/traefik/templates/searxng.yml.j2 — existing Traefik + Authentik template (copy pattern)
    - playbooks/health.yml — existing health check patterns
    - group_vars/all/vars.yml:27-38 — domain variable patterns
  Acceptance criteria (agent-executable):
    - `ls roles/traefik/templates/*.yml.j2 | wc -l` ≥ 5 service templates
    - `ansible-playbook playbooks/health.yml --syntax-check` exits 0
    - `ansible-playbook playbooks/deploy.yml --tags minio,semaphore,uptime_kuma,ntfy --syntax-check` exits 0
  QA scenarios:
    - Happy: all 5 templates exist, syntax passes, health playbook includes new checks
    - Failure: template has incorrect Authentik forwardAuth URL → verify against authenticating middleware
    - Evidence: .omo/evidence/task-5-ansible-service-expansion.txt
  Commit: Y | feat(ansible): add Traefik dynamic configs + health checks for new mash services

## Final verification wave
> Runs in parallel after ALL todos. ALL must APPROVE. Surface results and wait for the user's explicit okay before declaring complete.

- [x] F1. Plan compliance audit
  - Verify every todo's acceptance criteria is met
  - Check all 5 services have deploy.yml entries with tags
  - Verify no existing role was modified (git diff --stat roles/ for traefik, authentik, gitlab, monitoring, services)

- [x] F2. Code quality review
  - `make syntax-check` — all playbooks valid
  - `make yamllint` — no YAML issues
  - `make ansible-lint` — no Ansible best-practice violations
  - `make shellcheck` — no shell script issues

- [x] F3. Real functionality verification
  - `ansible-playbook playbooks/deploy.yml --tags minio --check` — dry-run passes
  - Verify `mash_vars.yml` and `vault.yml.sample` have all required variables
  - Verify Traefik templates have correct Authentik middleware references

- [x] F4. Scope fidelity
  - Confirm no changes to ssh-rtg submodule or tunnels
  - Confirm no ad-hoc services were converted
  - Confirm Supabase/matrix not touched
  - Confirm CI, Makefile, pre-commit not modified

## Commit strategy
| Commit | Scope | Files |
|--------|-------|-------|
| 1. mash foundation | feat(ansible): add mash-playbook submodule + roles_path + group_vars | .gitmodules, ansible.cfg, group_vars/all/mash_vars.yml, group_vars/all/mash_vault.yml.sample |
| 2. MinIO | feat(ansible): deploy MinIO S3 storage | playbooks/deploy.yml (+1 block), group_vars/all/mash_vars.yml |
| 3. Semaphore + Registry | feat(ansible): deploy Semaphore + Docker Registry | playbooks/deploy.yml (+2 blocks), group_vars/all/mash_vars.yml |
| 4. Ntfy + Kuma | feat(ansible): deploy Ntfy + Uptime Kuma | playbooks/deploy.yml (+2 blocks), group_vars/all/mash_vars.yml |
| 5. Traefik + health | feat(ansible): add Traefik configs + health checks | roles/traefik/templates/*.yml.j2, playbooks/health.yml |

## Success criteria
1. All 5 services running in Docker on the homelab host
2. Each service independently deployable via its tag (--tags minio, etc.)
3. Public-facing services (MinIO console, Semaphore, Registry, Uptime Kuma, Ntfy) reachable via Traefik with Authentik forwardAuth
4. `make health` reports all new services as healthy
5. `make syntax-check && make yamllint && make ansible-lint` all pass
6. Zero changes to existing custom roles
