---
slug: ansible-service-expansion
status: awaiting-approval
intent: clear
pending-action: write .omo/plans/ansible-service-expansion.md
approach: Add mash-playbook as a git submodule, wire its roles via roles_path, create group_vars configs, import into deploy.yml with tags, add Traefik dynamic configs and health checks per existing pattern.
---

# Draft: ansible-service-expansion

## Components (topology ledger)
| id | outcome | status | evidence path |
|----|---------|--------|---------------|
| mash-integration | mash submodule + roles_path + group_vars | deferred | ansible.cfg, .gitmodules, group_vars/all/mash_*.yml |
| minio-role | MinIO S3 storage deployed | deferred | roles/minio/ |
| redis-role | Standalone Redis (devture) | deferred | roles/galaxy/redis (from mash) |
| postgres-role | Standalone Postgres (devture) | deferred | roles/galaxy/postgres (from mash) |
| semaphore-role | Ansible web UI | deferred | roles/semaphore/ |
| ntfy-role | Push notifications | deferred | roles/ntfy/ |
| uptime-kuma-role | Uptime monitoring | deferred | roles/uptime_kuma/ |
| docker-registry-role | Private container registry | deferred | roles/docker_registry/ |
| traefik-configs | Dynamic config templates for public services | deferred | roles/traefik/templates/ |
| health-checks | Health check endpoints in health.yml | deferred | playbooks/health.yml |
| backup | DB dumps added to backup.yml | deferred | playbooks/backup.yml |

## Open assumptions (announced defaults)
| assumption | adopted default | rationale | reversible? |
|------------|----------------|-----------|-------------|
| mash-playbook added as submodule | checkouts at `ansible/vendor/mash-playbook` | Follows existing ssh-rtg pattern | Yes — remove submodule |
| Services behind Traefik with Authentik | Follow existing pattern | All current services use this | Per-service toggle |
| Single-host deployment | localhost inventory | Existing pattern | Yes — multi-host later |
| mash vars go in `group_vars/all/mash_*.yml` | Separate file from vars.yml | Follows mash docs convention; avoids conflicts | Yes — can inline |

## Findings (cited)
1. Server has 40+ services in `/opt/services/` — only 7 managed by current Ansible roles (traefik, authentik, gitlab, supabase, monitoring, services)
2. `ansible.cfg` already has `roles_path = roles:vendor/ssh-rtg/ansible/roles` — extendable for mash
3. Submodule pattern already proven: `ansible/vendor/ssh-rtg`
4. All Ansible services follow: Docker Compose role + Traefik labels + Authentik forwardAuth
5. Existing vars.yml has service toggles (`*_enable: true/false`) — follow same convention
6. mash-playbook uses devture roles for Postgres and Redis (`galaxy/postgres`, `galaxy/redis`)
7. mash uses `mash_` prefix for vars (e.g. `mash_minio_enabled`)

## Decisions (with rationale)
1. **Submodule over Galaxy**: mash-playbook is a playbook project, not a Galaxy collection. Submodule at vendor/mash-playbook matches existing ssh-rtg pattern.
2. **Separate group_vars file**: mash vars are extensive; keeping them in `group_vars/all/mash_vars.yml` prevents conflicts with existing vars.yml
3. **Per-service playbook includes in deploy.yml**: Each service gets its own `- name: Deploy X` block with `include_role`, tagged by service name — consistent with deploy.yml pattern
4. **Traefik templates alongside existing**: Each public-facing service gets a `traefik/templates/<service>.yml.j2` — follows existing pattern
5. **--tags granularity**: `base` for core infra (postgres, redis, minio), `devops` (semaphore, registry), `monitoring` (uptime-kuma), `notifications` (ntfy)
6. **Follow mash upstream defaults**: For mash-playbook role vars, use upstream defaults + override host paths and domain in mash_vars.yml

## Scope IN
- Add mash-playbook as git submodule at `ansible/vendor/mash-playbook`
- Add mash roles to `roles_path` in ansible.cfg
- Configure group_vars/all/mash_vars.yml (plaintext) and vault additions
- 7 services deployed: MinIO, Redis, Postgres, Semaphore, Ntfy, Uptime Kuma, Docker Registry
- Each service gets: Traefik dynamic config (where public), health check in health.yml
- Backup: Postgres dumps added to backup.yml
- Tags in deploy.yml for granular deployment

## Scope OUT (Must NOT have)
- Do NOT touch existing custom roles (traefik, authentik, gitlab, monitoring, services)
- Do NOT convert non-Ansible services to Ansible (they stay ad-hoc)
- Do NOT deploy matrix-docker-ansible-deploy (separate project)
- Do NOT deploy Supabase (not in mash-playbook)
- No changes to CI, Makefile, or pre-commit hooks

## Open questions
None — all forks resolved. User specified exact services.

## Approval gate
status: awaiting-approval
pending-action: write .omo/plans/ansible-service-expansion.md
