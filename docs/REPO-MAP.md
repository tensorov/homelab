# REPO-MAP — ground-truth topology + findings report

> **Purpose**: canonical, ground-truth description of this repository as it exists on
> disk and in git history. This document deliberately **replaces README.md claims** as
> the source of truth — README.md is a drifted baseline (see Finding P2). Every fix in
> the `ansible-repo-analysis-fixes` plan cites `path:lines` from this map.
>
> Verified: 2026-08-14, HEAD `702da5e`, branch `main`, remote `git@github.com:tensorov/homelab.git` (GitHub only).

## 1. Roles inventory (15 first-party roles)

All roles live in `ansible/roles/` and follow the **service-role pattern** (section 7):
one `defaults/main.yml` (feature gate `*_enable: false`), one `tasks/main.yml` (compose
render + `community.docker.docker_compose_v2`), one `handlers/main.yml` (same module,
`state: absent` for removal), optional `templates/` and `files/`.

| Role | tasks | defaults | handlers | templates | files | Notes |
|------|-------|----------|----------|-----------|-------|-------|
| `common` | 1 | 1 | 1 | 0 | 0 | Base: packages, Docker, UFW, sysctl |
| `traefik` | 1 | 1 | 1 | 23 | 0 | Reverse proxy v3; 22 `.yml.j2` dynamic configs + `env.j2` + `docker-compose.yml.j2` |
| `authentik` | 1 | 1 | 1 | 2 | 2 | Server + worker + Postgres + Redis |
| `gitlab` | 1 | 1 | 1 | 4 | 0 | CE + Runner + Postgres + Redis |
| `supabase` | 1 | 1 | 1 | 3 | 0 | Postgres + Auth + Storage + Realtime; `supabase_enable: false` (never deployed) |
| `services` | 1 | 1 | 1 | 21 | 0 | searxng, mirotalk, jupyter, smtp, opencode-web, opencode-webhook |
| `monitoring` | 1 | 1 | 1 | 3 | 0 | Prometheus + Grafana + Loki + node_exporter |
| `garage` | 1 | 1 | 1 | 2 | 0 | S3-compatible storage; replaces MinIO (removed in T5) |
| `mlflow` | 1 | 1 | 1 | 1 | 0 | Experiment tracking; SQLite backend, garage S3 artifacts |
| `ollama` | 1 | 1 | 1 | 1 | 0 | LLM runtime; CPU default, reconciles live stack |
| `open-webui` | 1 | 1 | 1 | 1 | 0 | Chat UI; reconciles live `chat.zeitoven.ru` stack |
| `litellm` | 1 | 1 | 1 | 2 | 0 | LLM gateway; models via ollama |
| `llama-factory` | 1 | 1 | 1 | 1 | 0 | Fine-tuning |
| `unsloth` | 1 | 1 | 1 | 1 | 0 | Fine-tuning; CPU default (GPU blocked by NVML mismatch) |
| `meilisearch` | 1 | 1 | 1 | 1 | 0 | Search; `search.{{ domain }}` |

Each role is a single `main.yml` per directory (counts above are file counts).

## 2. Playbooks (8)

`ansible/playbooks/`:

| Playbook | Purpose | Key tags / notes |
|----------|---------|------------------|
| `bootstrap.yml` | First-run host provisioning | base OS + Docker |
| `deploy.yml` | Full stack deployment | tags: `base`, `devops`, `communication`, `database`, `services`, `storage`, `monitoring`, `ml`, `search`, plus per-service tags (`semaphore`, `docker_registry`, `ntfy`, `uptime_kuma`, `garage` at `deploy.yml:113`); tunnel block commented out (lines 130–138) |
| `deploy-tunnels.yml` | Reverse SSH tunnels (vendor) | standalone tunnel deployment |
| `update.yml` | Pull latest images + restart | per-stack |
| `backup.yml` | DB dumps + restic remote sync | tags: `local`, `remote` |
| `restore.yml` | Restore from backup | manual recovery |
| `rotate-secrets.yml` | Service secret rotation (legacy vault wording) | |
| `health.yml` | HTTP health checks | 22 services; Garage + Phase B checks at lines 107–217 |

Plus support files: `logrotate.conf.j2`, `notify/` directory.

## 3. Vendor directories (submodules + gitlinks)

`ansible/vendor/` contains three vendor sources, but only **two** are mapped in
`.gitmodules`:

| Path | Mode | .gitmodules entry | Current ref |
|------|------|-------------------|-------------|
| `vendor/mash-playbook/` | submodule | ✅ mapped | `7b06f141` |
| `vendor/ssh-rtg/` | submodule | ✅ mapped | `03e135c9` |
| `vendor/devture/com.devture.ansible.role.docker_sdk_for_python/` | gitlink (160000) | ❌ NOT mapped | `542a2d68` |
| `vendor/devture/com.devture.ansible.role.playbook_help/` | gitlink (160000) | ❌ NOT mapped | `ea8c5cc7` |
| `vendor/devture/com.devture.ansible.role.systemd_docker_base/` | gitlink (160000) | ❌ NOT mapped | `9e72ba42` |
| `vendor/devture/com.devture.ansible.role.systemd_service_manager/` | gitlink (160000) | ❌ NOT mapped | `171edd6e` |

- `git submodule status` is **FATAL**: `no submodule mapping found in .gitmodules for path
  'ansible/vendor/devture/com.devture.ansible.role.docker_sdk_for_python'` — see Finding P1.
- `mash-playbook` provides galaxy roles used by deploy.yml: `docker_registry`, `ntfy`,
  `semaphore`, `uptime_kuma` (under `vendor/mash-playbook/roles/galaxy/`).
- `ssh-rtg` provides `ssh-tunnel-client` and `ssh-tunnel-server` roles
  (`vendor/ssh-rtg/ansible/roles/`); its playbooks (`deploy-server.yml`, `deploy-client.yml`)
  fail ansible-lint (see section 9 lint baseline).

## 4. group_vars

`ansible/group_vars/all/`:

| File | Size | Tracked | Content |
|------|------|---------|---------|
| `vars.yml` | 3008 B | ✅ | non-secret vars: domains, `service_list`, enable toggles, `backup_dir`, `docker_compose_version: v2.32.0` |
| `vault.yml.sample` | 2641 B | ✅ | legacy ansible-vault template (vendor roles) |
| `secrets.sops.yml.example` | — | ✅ | plaintext SOPS template for first-party secrets |
| `mash_vars.yml` | 2114 B | ✅ | mash-playbook role vars |
| `mash_vault.yml.sample` | 1595 B | ✅ | mash secret template |

⚠️ First-party secrets migrated to SOPS (2026-12-08): `ansible/secrets/staging.sops.yml`
(encrypted, placeholders) plus `secrets.sops.yml.example`. No plaintext `vault.yml` remains;
`vault-password` is legacy for vendor roles only. See Finding P0.

## 5. repos/ mirrors

`repos/` holds 4 git worktrees/mirrors used by operations: `infra-data`, `infra-devops`,
`infra-platform`, `infra-traefik`. All are **gitignored** (`.gitignore` line 26 `repos/`);
**0 files are git-tracked**. These are NOT part of the Ansible deployment; they are scratch
checkouts for infra-wide changes.

## 6. CI / tooling

- `.github/workflows/lint.yml` — GitHub Actions on push + PR against `main`; triggers on
  paths `["ansible/**", ".github/workflows/lint.yml", "Makefile", ".pre-commit-config.yaml"]`.
  Steps (from `working-directory: ansible`): yamllint `--strict .`; ansible-lint
  `--config-file .ansible-lint .`; `ansible-playbook --syntax-check` per playbook;
  pre-commit `run --all-files --show-diff-on-failure`; shellcheck on role scripts.
  Checkout uses `submodules: 'recursive'` — which is **broken for devture gitlinks** (P1).
- `.github/scripts/check-repo-consistency.sh` — consistency checks (vault sample hygiene etc.).
- `.github/dependabot.yml` — dependency updates.
- `Makefile` (repo **root**, not `ansible/`) — `lint: pre-commit ansible-lint yamllint shellcheck`;
  other targets: deploy/update/backup/restore/rotate-secrets/health/bootstrap/syntax-check.
  `ANSIBLE_DIR := ansible`.
- `ansible/ansible.cfg` — `roles_path = roles:vendor/ssh-rtg/ansible/roles:vendor/mash-playbook/roles:vendor/devture` (line 16). First-party secrets are loaded explicitly by `playbooks/_load-secrets.yml` via `community.sops.load_vars`; the community.sops vars plugin is intentionally disabled (host_group_vars precedence). `vault_password_file = vault-password` remains for legacy vendor roles.
- `.pre-commit-config.yaml` (repo root) — ansible-lint v25.1.0, yamllint v1.35.1,
  pre-commit-hooks v5.0.0 (trailing-whitespace, end-of-file-fixer, check-yaml, check-json,
  check-added-large-files 500 KB, detect-private-key), gitleaks v8.24.0.
- `ansible/.ansible-lint` — skip_list: fqcn-builtins, fqcn[action-core], role-name,
  name[casing], ignore-errors, yaml[truthy], yaml[octal-values], schema[ansible-lint-config],
  var-naming[no-role-prefix], schema[meta]. warn_list: command-instead-of-module,
  no-changed-when, unnamed-task. exclude_paths: `.git/`, `.github/`, `extras/`.

## 7. Service-role pattern (canonical reference: `garage`)

Every deployable service role follows this shape:

1. `defaults/main.yml` → `garage_enable: false` (feature gate, default OFF)
2. `tasks/main.yml` → render compose template `when: garage_enable | default(false)` →
   `community.docker.docker_compose_v2` (`ansible/roles/garage/tasks/main.yml:39`)
3. `handlers/main.yml` → same module with `state: absent`
4. template → `# {{ ansible_managed }}` header, `container_name: garage`,
   ports bound to `127.0.0.1` only, healthcheck via curl

`docker_compose_v2` appears in **28 places** across 14 roles (tasks+handlers):
`authentik` tasks:33 / handlers:3, `gitlab` tasks:44 / handlers:3, `garage` tasks:39 /
handlers:3, `monitoring` tasks:35 / handlers:3, `services` tasks:101 / handlers:3,
`supabase` tasks:41 / handlers:3, `traefik` tasks:66 / handlers:3, `mlflow` tasks:19 /
handlers:3, `ollama` tasks:19 / handlers:3, `open-webui` tasks:19 / handlers:3,
`litellm` tasks:27 / handlers:3, `llama-factory` tasks:28 / handlers:3, `unsloth`
tasks:19 / handlers:3, `meilisearch` tasks:19 / handlers:3.

This is the pattern every new service must follow — including Phase B services (section 11).

## 8. Findings (P0–P3)

### P0 — PLAINTEXT staging vault was git-tracked (security)

- **Evidence**: `ansible/inventories/staging/group_vars/all/vault.yml` (3366 B) contained
  **unencrypted** values — every secret is a commented placeholder:
  `# ...: "CHANGE_ME"`. It was tracked in git (`git ls-files` confirms), added in commit
  `8a6d9bb`.
- **Risk**: plaintext secrets in history; `.gitignore` (`ansible/group_vars/all/vault.yml`
  + `ansible/.gitignore`) covers only the *production* path, NOT the staging path.
  Anyone with repo access reads all secrets.
- **Impact**: HIGH (secret exposure). Rotation is flagged in the plan — **NOT executed here**.
- **Fix status**: ✅ **RESOLVED (2026-08-14, commit `fix: encrypt staging vault.yml`)** —
  file encrypted in place with the existing shared `ansible/vault-password`
  (AES256, `$ANSIBLE_VAULT;1.1`), values byte-identical (decrypt-compare SHA256 match
  `4f72d95f…`).
- **Migration (2026-12-08)**: staging vault replaced by `ansible/secrets/staging.sops.yml`
  (SOPS + age, placeholders) loaded explicitly by `playbooks/_load-secrets.yml`. The old
  shared `ansible/vault-password` still decrypts historical ciphertext, so **rotate all
  production secrets** before treating it as retired. Plaintext history (commit `8a6d9bb`
  and earlier) remains; contents were staging-only `CHANGE_ME` placeholders.

### P1 — devture vendor dirs were gitlinks, not submodules (broken checkout)

- **Evidence**: `.gitmodules` mapped only `ssh-rtg` and `mash-playbook`. The 4
  `vendor/devture/*` dirs were gitlinks (mode `160000`, `git ls-files -s`), unmapped.
- **Impact**: `git submodule status` FATAL — `no submodule mapping found in .gitmodules for
  path 'ansible/vendor/devture/com.devture.ansible.role.docker_sdk_for_python'`. CI
  `checkout@v4` with `submodules: 'recursive'` **cannot complete** → lint/syntax jobs cannot
  even run on a fresh clone. Local clones work only because gitlink dirs happen to be present
  from a pre-existing checkout.
- **Fix status**: ✅ **RESOLVED (2026-08-14, commit `fix: repair devture submodule mappings`)** —
  4 `.gitmodules` entries added pointing at the `devture` GitHub org
  (`https://github.com/devture/com.devture.ansible.role.<name>.git`), SHAs pinned to the
  existing index entries (verified resolvable upstream: `542a2d68`, `ea8c5cc7`, `9e72ba42`,
  `171edd6e`). `git submodule init` + `git submodule update --init --recursive` exit 0;
  `git submodule status` lists all 6 submodules cleanly.

### P2 — README.md drifted from ground truth

- **Evidence**: README claims at lines 45, 108, 122, 259 that **Matrix/Synapse** exists
  ("Matrix (Synapse + Element + Sliding Sync + Bridges)", tag `communication`) — **no
  `matrix` role or playbook exists** in this repo. README also claims **"17+ dynamic config
  templates"** for traefik; actual count is **22 `.yml.j2`** (23 template files incl. env.j2)
  — README undercounts, and the list has drifted (no ntfy/registry/semaphore/uptime-kuma/
  minio/x99-proxy/opencode-webhook in README).
- **Impact**: operators following README will look for services that don't exist and miss
  services that do. `ansible/README.md` also references Matrix-adjacent tag `communication`.
- **Fix path**: rewrite README from this REPO-MAP (drift-corrected), or point README at it.
- **Fix status**: ✅ **RESOLVED (2026-08-14, commit `docs: fix README drift`)** — Matrix
  rows (lines 45, 108, 122, 259) marked "planned, unexecuted"; traefik template count
  corrected to 22; repo URLs verified; `communication` tag marked Planned. Phase B roles are
  NOT in the README Services table (they are authored but disabled by default — see §11).

### P3 — MinIO role exists but is never deployed; no vector DB

- **Evidence**: role `minio` is complete (defaults/tasks/handlers/template, deploy tag at
  `deploy.yml:113`, health checks at `health.yml:107-115,170`, traefik dynamic config
  `minio.yml.j2`). However `/opt/services/minio` **does not exist** on the host and no
  `minio` container is running (only unrelated `fintesla-business-minio-*` containers).
- **Impact**: the "storage" tag is dead; no S3 backend available to services. For the
  analysis-fixes initiative: **no suitable vector DB is deployed** — `supabase_enable: false`
  (supabase never deployed), the only live Postgres is Authentik's (auth DB, not for app data).
  Any Phase B feature needing embeddings/vector storage has no backend to attach to.
- **Fix path**: deploy MinIO under `/opt/services/minio` (or defer vector needs until then).
- **Fix status**: ✅ **RESOLVED (2026-08-14, commit `feat(ansible): garage S3 role replaces minio`)** —
  MinIO role/templates **removed entirely** (dead role deleted, not deployed); `garage`
  (S3-compatible) role replaces it at `deploy.yml:113`, tag `storage` now live. Vector/embedding
  needs remain deferred (no pgvector; garage serves as plain S3 object store for mlflow
  artifacts).

## 9. Lint baseline (pre-existing, NOT caused by this document)

`make lint` (repo root) **exits 2** at HEAD with no changes. Verified components:

- **pre-commit**: `trailing-whitespace` and `end-of-file-fixer` FAIL — they auto-*fix*
  pre-existing trailing whitespace in tracked `.omo/` notepad files (e.g.
  `.omo/notepads/ansible-repo-improvements/learnings.md:163`) and `.json` files; the hooks
  report failure because they modified files. All other hooks pass (yamllint, check-yaml,
  check-json, large-files, private-key, gitleaks).
- **ansible-lint** (standalone): **102 failures / 34 warnings across 692 files**. Top
  categories: `name[missing]` 31, `yaml[line-length]` 25, `key-order[task]` 11,
  `jinja[spacing]` 7, `name[template]` 1, `args[module]` 1. First failure:
  `vendor/ssh-rtg/ansible/playbooks/deploy-server.yml:17:7` — "the role 'ssh-tunnel-server'
  was not found" (vendor playbook references a role that is not resolvable from that
  playbook's location; our own roles pass). Own-code lint (`roles/ playbooks/ group_vars/`)
  also shows pre-existing `key-order[task]` in `playbooks/backup.yml:115,134`.
- **yamllint** (standalone): fails on vendor content, e.g.
  `vendor/devture/.../restart_specified.yml:137:201` line too long (208 > 200).

**Conclusion**: lint was already red at HEAD. Fixing it requires editing files beyond the
T1 scope (`docs/REPO-MAP.md` only), so lint failures are recorded here and left for later
todos (T2+). This document introduces **zero new lint failures**.

## 10. Ecosystem guidance (out-of-scope adoptions — do NOT add)

The analysis-fixes plan explicitly **excludes** these from the current repo. Do not add
them as roles/services without reopening the plan:

| Item | Verdict | Reason |
|------|---------|--------|
| **Mastra** | ❌ out of scope | TS agent framework; no TS runtime in this Ansible stack |
| **better-auth** | ❌ out of scope | auth is Authentik (SSO/IdP); no app-level auth framework needed |
| **Vercel AI SDK** | ❌ out of scope | frontend SDK; no frontend app deployed via this repo |
| **Inngest** | ❌ out of scope | workflow/queue SaaS; no app-level jobs in scope |
| **Drizzle** | ❌ out of scope | ORM for app code; no app code in this repo |
| **e5-small** | ❌ out of scope | embedding model; no vector DB deployed yet (see P3) |
| **Instructor** | ❌ out of scope | structured-LLM lib; no LLM app in this repo |
| **khoj** | ❌ out of scope | existing /opt service, not adopted in repo (no `khoj` refs in `ansible/` or `/opt/services`) |

## 11. Phase B blueprint (planned / partially live, host truth)

Host constraints verified 2026-08-14:

- **Disk**: `/dev/mapper/luks-32908108-ded5-420f-b708-c3348c02eb67` — 459G total,
  **37G available (92% used)**. Any Phase B stack must fit in ~37G or add storage.
- **RAM**: 62 Gi total, ~48 Gi used (24.7 Gi free at check time).
- **GPU**: `nvidia-smi` → **"Failed to initialize NVML: Driver/library version mismatch"**
  (NVML lib 610.57). GPU unusable until driver reload/reboot. Phase B GPU work is blocked
  on this.
- **Live reference**: `/opt/services/open-webui/docker-compose.yml` (Phase A service,
  read-only): open-webui `ghcr.io/open-webui/open-webui:main` on `chat.zeitoven.ru`
  (container `open-webui`, healthcheck on `127.0.0.1:8080`, env_file `.env`,
  `ALL_PROXY=socks5://host.docker.internal:3128`, external `traefik` network) + `ollama`
  (auto-pulls `nomic-embed-text`) with volumes `open-webui-data`/`ollama-models`.

Phase B service roles (all authored in repo, all disabled by default via `*_enable: false`):
garage (S3-compatible storage, replaces MinIO; MinIO role/templates removed), mlflow
(experiment tracking, SQLite backend, artifacts to garage S3), ollama (LLM runtime, CPU
default), open-webui (chat UI, reconciles live `chat.zeitoven.ru` stack), litellm (LLM
gateway, models via ollama), llama-factory (fine-tuning), unsloth (fine-tuning, CPU
default — GPU blocked by NVML mismatch), meilisearch (search, `search.{{ domain }}`).
Each follows the service-role pattern (section 7) with the garage template as reference.
Backup coverage: mlflow SQLite dump + meilisearch data + garage data mirrored in
`playbooks/backup.yml`; health coverage in `playbooks/health.yml` for all of the above.

## 12. Security note (exposure recap)

1. **P0**: staging plaintext vault was tracked in git history (commit `8a6d9bb`) — now
   migrated to SOPS+age (`ansible/secrets/staging.sops.yml`, 2026-12-08). Plaintext history
   and the old shared `vault-password` still exist, and the latter decrypts historical
   ciphertext, so production secrets must be rotated. Contents were staging-only
   `CHANGE_ME` placeholders.
2. **Secret loading**: first-party secrets load via `playbooks/_load-secrets.yml`
   (`community.sops.load_vars`); `vault-password` is legacy for vendor roles only. CI is
   keyless (`SOPS_ANSIBLE_AWX_DISABLE_VARS_PLUGIN_TEMPORARILY=true`) and uses
   `.github/ci-check-vars.yml` placeholders.
3. **Ports**: all service ports bind `127.0.0.1` only (service-role pattern) — no
   unintended public exposure; public ingress is Traefik only.
