---
slug: ansible-repo-analysis-fixes
status: awaiting-approval
intent: clear
pending-action: plan written; present approval gate
approach: >
  ONE decision-complete plan, sequential phases A-then-B, repo-only commits (no push):
  (A) ANALYSIS + IMMEDIATE FIXES: committed docs/REPO-MAP.md (ground-truth map:
  roles/playbooks/inventories/vendor/repos/CI + "Ecosystem guidance" section) +
  findings report; FIX P0 encrypt staging vault.yml (plaintext committed+pushed to
  github remote); FIX P1 devture gitlinks (4 mode-160000 entries, NO .gitmodules
  mapping -> recursive CI checkout fatal); FIX P2 README drift (Matrix role/tag
  claimed but absent; traefik 22 vs "17+" templates; repo name/badges
  verified). ssh-rtg = docs-only.
  (B) NET-NEW ML/AI PLATFORM (user-chosen manifest): roles garage (FULL MinIO
  replacement; delete roles/minio + traefik template + deploy/health refs; verify
   no live data -> mc mirror conditional only), mlflow (default SQLite backend;
   pgvector DEFERRED until RAG/vector search actually needed), ollama (reconcile live manual
   /opt/services/open-webui), open-webui
  (reconcile; PRESERVE ALL_PROXY socks5://host.docker.internal:3128 + chat.zeitoven.ru),
  litellm, llama-factory, unsloth + service role meilisearch. Rest (Mastra,
  better-auth, Vercel AI SDK, Inngest, Drizzle, e5-small, Instructor) -> REPO-MAP
  "Ecosystem guidance". khoj + existing /opt services OUT of adopt.
  Repo-only authoring of roles; NO prod deploy; verified by CI-equivalent linters.
---

# Draft: ansible-repo-analysis-fixes

## Components (topology ledger)
| id | outcome (one line) | status | evidence path |
| --- | --- | --- | --- |
| analysis | docs/REPO-MAP.md + findings report P0-P3, committed | pending (awaiting approval) | .omo/evidence/task-<N>-ansible-repo-analysis-fixes.* |
| p0-vault | staging vault.yml encrypted (plaintext out of tree, history exposure documented) | pending | 同上 |
| p1-devture | devture gitlinks consistent (.gitmodules OR re-vendor), recursive checkout works | pending | 同上 |
| p2-readme | README/ansible-README drift corrected (Matrix planned-state, traefik 22, repo name) | pending | 同上 |
| b-garage | garage role replaces MinIO; minio role/template/refs removed; no-data verified | pending | 同上 |
| b-mlflow | mlflow tracking role (default SQLite backend, artifacts=garage s3) | pending | 同上 |
| b-ollama | ollama role reconciling live manual deploy (nomic-embed-text pull) | pending | 同上 |
| b-openwebui | open-webui role reconciling live manual deploy (ALL_PROXY+chat.zeitoven.ru kept) | pending | 同上 |
| b-litellm | litellm proxy role (models via ollama) | pending | 同上 |
| b-llamafactory | llama-factory training role | pending | 同上 |
| b-unsloth | unsloth training role | pending | 同上 |
| b-meilisearch | meilisearch service role | pending | 同上 |
| b-docs | REPO-MAP Phase B rows + README services/tags + backup.yml/health.yml extension | pending | 同上 |

## Open assumptions (announced defaults)
| assumption | adopted default | rationale | reversible? |
| --- | --- | --- | --- |
| MinIO data | NONE exists in homelab (minio_enable:false, no /opt/services/minio, no container). Task = verify-no-data then remove; `mc mirror` runs ONLY if unexpected data found | recon: mash_vars.yml:38; docker ps clean; volumes bot_miniodata etc. are other projects | no (removal is the point) |
| pgvector | DEFERRED until RAG/vector search actually needed; mlflow runs on its default SQLite backend (USER DECISION); authentik-postgresql never extended | nothing needs a vector store yet; only live homelab postgres is authentik's; supabase not deployed | yes |
| Submodule URLs | devture vendored from spantaleev/matrix-docker-ansible-deploy; if SHAs unresolvable upstream -> re-vendor as committed files instead of .gitmodules | CI recursive checkout must not fail | yes (gate) |
| History exposure | plaintext staging vault.yml IS in git history + pushed; encryption alone does not un-leak; staging-only creds, rotation flagged follow-up | honest security state | yes |
| Matrix drift | README states current reality + "planned (approved plan ansible-matrix-mda-vendor.md, unexecuted)" | keeps intent, no fake claims | yes |
| Push | NO push to github remote; local commits only | user controls remote sync | yes |
| Live /opt services | Plan only WRITES repo files; never touches /opt/services or runs playbooks (reconcile = read live compose -> author matching role) | no prod deploy constraint | — |
| Disk/GPU | Phase B roles reference disk budget + NVML reload caveat in REPO-MAP; no downloads in plan | host 459G/39G free (92% full) | — |

## Findings (cited - path:lines)
- **P0 Secrets leak**: `ansible/inventories/staging/group_vars/all/vault.yml` (3366B) PLAINTEXT (0 x `$ANSIBLE_VAULT`), git-tracked (git ls-files = vars.yml + vault.yml), NOT ignored. Pushed to `git@github.com:tensorov/homelab.git`. README claims ".gitignore enforces never commit vault.yml unencrypted" — claim false.
- **P1 Broken submodules**: `ansible/vendor/devture/` = 4 gitlinks (mode 160000) with NO .gitmodules entries -> `git submodule status` exits fatal. .gitmodules = 2 entries only (ssh-rtg @ 03e135c9, mash-playbook @ 7b06f141). `.github/workflows/lint.yml` (on push/PR main, paths [ansible/**, lint.yml, Makefile, .pre-commit-config.yaml], working-directory ansible, checkout@v4 submodules 'recursive') -> CI checkout of devture subtree fails/hangs.
- **P2 README drift**: README.md L45/L108/L122/L259 + ansible/README.md advertise Matrix role/tag `communication`; NO matrix role/playbook/tag exists (8 roles only). Approved-unexecuted `.omo/plans/ansible-matrix-mda-vendor.md` (2026-07-31) is intended resolution -> mark planned. Traefik: 22 dynamic-config .yml.j2 templates vs "17+" (README L~254). Badges `tensorov/homelab` vs local repo `home-datacenter`.
- **P3 hygiene** (report-only): 8 roles/8 playbooks/3 vendor dirs incl. `ansible/vendor/devture/{com.devture.ansible.role.docker_sdk_for_python, com.devture.ansible.role.playbook_help, com.devture.ansible.role.systemd_docker_base, com.devture.ansible.role.systemd_service_manager}` (gitlinks) + `mash-playbook` + `ssh-rtg` (real submodules). `services/templates/` = 6 static non-j2 subdirs (jupyter, mirotalk, opencode-web, opencode-webhook, searxng, smtp) + .j2 files. .omo artifacts untracked (convention).
- **P5 baseline**: `repos/infra-{data,devops,platform,traefik}` = live-compose mirrors validated by `.github/scripts/check-repo-consistency.sh` (strip comments/empty/ansible_managed, exit 0, non-blocking).
- **P6 ML absence**: grep mlflow/garage/ollama/litellm/llama-factory/unsloth/meilisearch/pgvector over ansible+repos = EMPTY (only searxng settings.yml:1489-1491 engine ollama + :1403-1405 commented meilisearch in repos/infra-data). Phase B fully net-new.
- **P7 live S3/DB truth**: no MinIO deploy (minio_enable:false, mash_vars.yml:35-40; compose template uses vault_minio_root_user/password; traefik router Host minio.{{domain}}). Only live postgres = `authentik-postgresql` (postgres:15-alpine, Up 2 weeks). Supabase NOT deployed (only repos/infra-data/supabase mirror). restic remote DISABLED (backup_remote_enable:false vars.yml:67; restic_repository only in vault.yml.sample:68 backblaze s3 sample). backup.yml = local dumps to /opt/services/backups (vars.yml:65).
- **P8 live open-webui manual deploy** (/opt/services/open-webui/docker-compose.yml): open-webui ghcr.io/open-webui/open-webui:main, container open-webui, ALL_PROXY socks5://host.docker.internal:3128, extra_hosts host.docker.internal:host-gateway, healthcheck python3 urllib /health (15s/10s/3/30s), volume open-webui-data:/app/backend/data, network traefik, depends_on ollama, router `openwebui` Host(`chat.zeitoven.ru`) web-secure tls certresolver=default :8080. ollama: ollama/ollama:latest, volume ollama-models:/root/.ollama, entrypoint pull nomic-embed-text.

## Decisions (with rationale)
- D1: ONE plan, A-then-B sequential (fixes cite REPO-MAP; avoids edit races on README).
- D2: Phase B = 8 units net-new (garage, mlflow, ollama, open-webui, litellm, llama-factory, unsloth + service role meilisearch); pgvector DEFERRED (USER DECISION, D4); rest -> "Ecosystem guidance" in REPO-MAP; khoj + existing /opt services OUT.
- D3: garage = FULL MinIO replacement (role+compose removed in same todo as garage creation). No migration expected (P7); conditional mc mirror only.
- D4: pgvector DEFERRED until RAG/vector search actually needed (USER DECISION); MLflow runs on its default SQLite backend; authentik-postgresql NOT extended.
- D5: ollama/open-webui = reconcile live manual compose into roles; PRESERVE ALL_PROXY, extra_hosts, chat.zeitoven.ru, nomic-embed-text.
- D6: ssh-rtg docs-only; P0/P1/P2 fixes; repo-only commits (no push); no secret rotation; no prod deploy; no .omo commits.

## Scope IN
- docs/REPO-MAP.md committed + findings P0-P3 report; fixes P0/P1/P2; ssh-rtg docs note.
- Phase B roles (garage, mlflow, ollama, open-webui, litellm, llama-factory, unsloth, meilisearch) authored repo-only, wired into deploy.yml tags + health.yml checks; MinIO fully removed; REPO-MAP/README updated; backup.yml extended for new DBs.
- Repo-only commits (no push), atomic per todo, `make lint`-equivalent verification + evidence files.

## Scope OUT (Must NOT have)
- NO push to github remote; NO prod run/deploy of playbooks; NO touching /opt/services live files.
- NO secret rotation execution (flag-only); NO refactor/restyle of existing roles beyond straight-line fixes; NO creating/deleting submodule content beyond consistency; NO committing .omo artifacts; NO model/downloads execution.

## Open questions
- (resolved) Deliverable shape: A-then-B single plan.
- (resolved by recon) MinIO data migration: none exists -> conditional.
- (resolved by USER DECISION) pgvector: DEFERRED until RAG needed; mlflow = default SQLite backend.
- (resolved) Live open-webui reconcile rules: preserve proxy/host/embed pull.

## Approval gate
status: awaiting-approval
<!-- Exploration exhausted; unknowns answered by recon + user decisions. On later turn read this and resume at the gate. -->
pending-action: present completed plan for explicit approval (no execution before `$start-work`)