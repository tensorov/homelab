---
slug: ansible-matrix-mda-vendor
status: approved
intent: clear
pending-action: none (plan written 2026-08-16; execution only on explicit user command)
approach: REPO-ONLY. Vendor matrix-docker-ansible-deploy (mda) as git submodule pinned to commit 41dffae7 (verified = upstream master HEAD), write matrix_vars.yml (non-secret, from evidence + mda defaults) + matrix_vault.yml.sample (placeholders, NO real secrets), add wrapper playbook playbooks/matrix.yml (imports mda setup.yml, target=homelab, tag pass-through) + future-facing health/backup/update stanzas, CI lint gates. NOTHING executes against the homelab host; repo is the self-contained source of truth for a FUTURE deployment.
---

# Draft: ansible-matrix-mda-vendor

## Components (topology ledger)
<!-- id | outcome (one line) | status: active|deferred | evidence path -->
| id | outcome | status | evidence |
|----|---------|--------|---------|
| C1 Vendoring | mda submodule at `ansible/vendor/matrix-docker-ansible-deploy` pinned to 41dffae7 (verified = upstream master HEAD, no tags); .gitmodules entry; ansible.cfg roles_path extended | active | .gitmodules (mash-playbook pattern); `git ls-remote https://github.com/spantaleev/matrix-docker-ansible-deploy.git` → HEAD=41dffae7a06783dbb840a9ef2be869ee64a40630, no tags; local `-master` dir is a tarball (not a git repo) |
| C2 Role install | mda galaxy roles installed into vendor/.../roles/galaxy (gitignored by mda) via ansible-galaxy -r requirements.yml | active | mda .gitignore `/roles/galaxy/*`; justfile `roles:` target; repo has no agru |
| C3 Config capture | New group_vars/all/matrix_vars.yml + matrix_vault.yml (+ samples) mirroring mash_vars.yml/mash_vault.yml.sample; live /matrix config snapshot (sudo) as source of truth | active | group_vars/all/ listing; mda layout confirmed by container names/networks |
| C4 Playbook integration | Wrapper playbook (e.g. playbooks/matrix.yml) driving mda setup.yml with target=homelab; tag wiring | active | deploy.yml pattern; mda setup.yml hosts `{{ target if target is defined else 'matrix_servers' }}` |
| C5 Ops integration | health.yml matrix checks; backup.yml matrix-postgres dump; update.yml matrix stanza; monitoring already live (matrix prometheus exporters) | active | health.yml/backup.yml/update.yml conventions; systemd matrix-*.service enabled |
| C6 Safety & non-destruction | Plan must NOT recreate/restart live containers; validation is dry-run/diff-only in the recommended posture | active (pending Q1) | 25 live containers Up 3 days; root-owned /matrix data |

## Open assumptions (announced defaults)
<!-- assumption | adopted default | rationale | reversible? -->
| assumption | adopted default | rationale | reversible? |
|------------|-----------------|----------|-------------|
| mda version pin | Commit 41dffae7a06783dbb840a9ef2be869ee64a40630 (master HEAD, no published tags) | git ls-remote --tags empty; CHANGELOG latest 2026-02-07 | yes — unpin later |
| Role installer | ansible-galaxy install -r vendor/.../requirements.yml (roles into roles/galaxy, gitignored) | repo has no agru; mda justfile falls back to ansible-galaxy; mash-playbook precedent | yes |
| Reverse proxy mode | matrix_playbook_reverse_proxy_type=external; repo's main traefik fronts matrix (publishes 8008/8080/8448); certs via traefik-certs-dumper | live evidence: traefik container ports, matrix-traefik-certs-dumper running, matrix containers join `traefik` network | yes |
| Data dirs | Must NOT be touched by validation; reads only with become:true; /matrix root-owned (ls empty without sudo) | observed: `ls -la /matrix/` empty w/o sudo; bind mounts confirmed via docker inspect | no — hard constraint |
| Var file naming | matrix_vars.yml + matrix_vault.yml + .sample, mirroring mash_* | repo convention | yes |
| mda galaxy roles not committed | roles/galaxy stays gitignored (mda .gitignore); install step is idempotent and re-runnable | mda design; keeps repo clean | yes |

## Findings (cited - path:lines)
- Live stack: 25 containers, all Up 3 days (created ~2026-07-28), systemd units `matrix-*.service` enabled. Worker split = 13 synapse workers + synapse (all ghcr.io/element-hq/synapse:v1.144.0) + MAS 1.8.0 + valkey 9.0.1-alpine + postgres 18.1-alpine + element v1.12.7 + hookshot 7.2.0 + baibot v1.12.0 + exim-relay + static-web-server + nginx reverse-proxy-companion + traefik-certs-dumper v2.10.0. (docker ps)
- Bind mounts (docker inspect matrix-synapse / matrix-synapse-reverse-proxy-companion): /matrix/synapse/config→/data, /matrix/synapse/storage→/matrix-media-store-parent, /matrix/postgres/data→/data, /matrix/hookshot/registration.yml, /matrix/appservice-double-puppet/config/registration.yaml; companion mounts /matrix/synapse/reverse-proxy-companion/{nginx.conf,conf.d}.
- Networks: per-component (matrix-homeserver, matrix-postgres, matrix-valkey, matrix-exim-relay) + join of shared `traefik` network. (docker inspect matrix-synapse)
- Main traefik (v3.6.7) publishes 0.0.0.0:80/443/8008/8080/8448 — matrix is behind the repo's traefik, not an mda-managed one. (docker ps)
- mda upstream: canonical git remote `https://github.com/spantaleev/matrix-docker-ansible-deploy.git` → `git ls-remote` shows HEAD = 41dffae7a06783dbb840a9ef2be869ee64a40630, **no tags** (git ls-remote --tags empty). The local `/home/izyabretatel/gits/schweigstruktur/matrix-docker-ansible-deploy-master/` is a **downloaded tarball, NOT a git repo** (git -C fails) — use it only as a content reference (setup.yml, requirements.yml, examples/vars.yml, justfile, .gitignore all confirmed present). setup.yml uses `galaxy/`/`custom/` role prefixes, hosts `{{ target if target is defined else 'matrix_servers' }}`; .gitignore ignores /roles/galaxy/*; requirements.yml lists auxiliary/backup_borg/cinny/container_socket_proxy/docker/docker_sdk_for_python/etherpad/exim_relay/grafana/jitsi/livekit_server/ntfy/...; examples/vars.yml sets `matrix_playbook_reverse_proxy_type: playbook-managed-traefik` (default) — we override to external.
- Our repo: deploy.yml = one play per service (hosts: all, become, include_role, tags); ansible.cfg roles_path = `roles:vendor/ssh-rtg/ansible/roles:vendor/mash-playbook/roles:vendor/devture`; requirements.yml = collections only; .gitmodules = ssh-rtg + mash-playbook submodules.
- Old Matrix removal recorded in .omo/plans/three-initiatives-plan.md (roles/matrix/, 7 vars, traefik TCP routers, health/update refs, vault matrix secrets removed). Re-adoption must re-add what was removed.

## Decisions (with rationale)
- D1: Adopt mda as submodule (user's stated outcome), not a rewrite of a custom matrix role.
- D2: Pin commit 41dffae7 (no tags exist).
- D3: External reverse proxy = repo's traefik (evidence).
- D4: New matrix_vars.yml/matrix_vault.yml mirroring mash_* convention.
- D5: **REPO-ONLY (user, 2026-07-31): "Ни в коем случае не запускай все эти изменения на сервере, однако внеси всё в репозиторий."** No playbook is EVER executed against the homelab host in this plan — not setup-all, not install-all, not --check/--diff. The repo becomes the complete self-contained source of truth; the live stack is untouched.
- D6 (user, Q1 + 2026-07-31 clarification): **"этот репозиторий будет развёрнут на нашем сервере в БУДУЩЕМ, а не в настоящем."** The repo is the self-contained source of truth for a FUTURE Matrix deployment on the server (likely replacing the current ad-hoc stack). Live-stack reading is therefore OPTIONAL reference-gathering, never a dependency; secrets are NOT extracted from live — the repo ships matrix_vault.yml.sample with placeholders, and fresh secrets are generated at future deploy time.
- D7 (user, Q2): wrapper playbook `playbooks/matrix.yml` that imports mda `setup.yml` with `target=homelab` and tag pass-through (--tags setup-all etc.). Never invoked in this plan; exists as the future deployment entry point.
- D8 (user, Q3): CI gates (ansible-lint, yamllint, --syntax-check) + local-only verification — file-content assertions on generated vars/sample-vault structure; NO live dry-run (conflicts with D5).

## Scope IN
- Submodule + roles_path + role install (idempotent).
- matrix_vars.yml / matrix_vault.yml + samples capturing live stack (homeserver, workers, MAS, valkey, postgres, element, hookshot, baibot, exim-relay, certs-dumper, companion, networks).
- Wrapper playbook matrix.yml driving mda setup.yml (target=homelab) with validate/dry-run capability.
- health.yml + backup.yml + update.yml integration for matrix.
- CI: ansible-lint + yamllint + --syntax-check on new files.

## Scope OUT (Must NOT have)
- No container recreate/restart of the live stack during this plan (pending Q1 — if full adoption chosen, that becomes a separate, explicitly-tagged wave with its own approval).
- No touching /matrix data dirs (read-only via become only).
- No removal of existing systems (traefik, authentik, etc.).
- No commit of mda roles/galaxy/* into git.
- No rewriting of mda upstream files (submodule stays pristine; overrides live in our group_vars/playbooks).

## Open questions (all RESOLVED 2026-07-31 via interview)
- Q1 (foggiest gap): apply depth — validate/snapshot-only vs full setup-all adoption. → **REPO-ONLY** (user: "Ни в коем случае не запускай... внеси всё в репозиторий"; "репозиторий будет развёрнут... в БУДУЩЕМ"). No execution of any playbook against homelab.
- Q2: integration shape — wrapper playbook importing mda setup.yml vs folding roles into deploy.yml. → **Wrapper playbook** (user accepted recommendation).
- Q3: test/QA strategy confirmation. → **CI gates + local-only verification** (lint/yamllint/syntax-check + file-content assertions; NO live dry-run per D5).

## Approval gate
status: approved (2026-07-31, user "Да, пиши план")
pending-action: none (plan file written; execution only on explicit user command e.g. `$start-work`)
approach: submodule (pin 41dffae7) + matrix_vars.yml/matrix_vault.yml.sample + wrapper playbook + ops stanzas + CI gates; REPO-ONLY, zero execution against live host.
