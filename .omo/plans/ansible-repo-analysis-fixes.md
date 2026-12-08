# ansible-repo-analysis-fixes - Work Plan

## TL;DR (For humans)

**What you'll get:** A clean, trustworthy state of the homelab's Ansible repo. First, a committed "ground truth" map of what actually lives in `ansible/` (roles, playbooks, vendor submodules, mirrors, CI), plus three concrete fixes: your staging secrets file gets encrypted (it is currently plain text and was pushed to GitHub), the broken devture submodule links get repaired so CI can check out the repo again, and the README stops claiming a Matrix service that was never deployed. Then the second phase adds the AI/ML platform as ready-to-deploy Ansible roles: Garage (S3 storage replacing MinIO), MLflow, Ollama, Open WebUI, LiteLLM, LLaMA-Factory, Unsloth, and Meilisearch (MLflow runs on its default SQLite backend - pgvector is deferred until RAG/vector search is actually needed).

**Why this approach:** Two reasons. (1) "Map first, then change" - every fix and every new role is written against one authoritative REPO-MAP, so nothing drifts again. (2) Reconnaissance proved two things that reshape the plan: the homelab never actually ran MinIO (the role exists but was never deployed, so there is nothing to migrate), and no existing database is suitable for vector storage (the only live Postgres is Authentik's shared auth DB; Supabase was never deployed) - so pgvector is deferred (nothing needs a vector store yet) and MLflow runs on its default SQLite backend.

**What it will NOT do:** No deployment to the live host, no playbook runs against `/opt/services`, no pushes to the GitHub remote (local commits only), no secret rotation, and no touching of live service files - the existing hand-run Open WebUI/Ollama compose stays untouched until you explicitly run the new roles.

**Effort:** Large
**Risk:** Medium - no live systems are touched, but a real (staging-only) secret exposure exists in git history that encryption alone cannot erase; rotation is flagged as a follow-up.
**Decisions to sanity-check:** (1) pgvector deferred until RAG/vector search is needed - MLflow uses its default SQLite backend for now, (2) Garage replaces MinIO entirely with zero migration expected, (3) README states Matrix as "planned, not deployed" rather than removing it, (4) staging vault history exposure documented as known limitation.

Your next move: approve this plan (or request changes). Full execution detail follows below.

---

> TL;DR (machine): Large effort, Medium risk, repo-only (no push/no prod/no rotation); Phase A = docs/REPO-MAP.md + P0 encrypt staging vault.yml + P1 devture gitlinks + P2 README drift; Phase B = net-new roles garage/mlflow/ollama/open-webui/litellm/llama-factory/unsloth/meilisearch with MinIO fully removed (pgvector deferred); verified via make lint + syntax-check + grep assertions, evidence .omo/evidence/task-N-ansible-repo-analysis-fixes.*

## Scope
### Must have
- `docs/REPO-MAP.md` committed (ground-truth topology: roles/playbooks/inventories/vendor/repos/CI + "Ecosystem guidance" section + Phase B blueprint) + findings report (P0-P3) in .omo/evidence.
- FIX P0: staging `vault.yml` encrypted with ansible-vault (plaintext replaced in working tree; history exposure documented in commit message + REPO-MAP).
- FIX P1: devture 4 gitlinks consistent - either .gitmodules entries added (URLs resolved from spantaleev/matrix-docker-ansible-deploy) or roles re-vendored as committed files; `git submodule update --init --recursive` and CI recursive checkout must succeed.
- FIX P2: README.md + ansible/README.md drift corrected (Matrix = planned-state; traefik 22 dynamic templates; repo name/badges).
- Phase B roles authored repo-only, each wired into `deploy.yml` (tags) + `health.yml` + vars: garage (S3, replaces MinIO; MinIO role/template/refs removed after verify-no-data), mlflow (backend=SQLite - pgvector deferred until RAG, artifacts=garage S3), ollama (reconcile live compose, nomic-embed-text), open-webui (reconcile live compose; PRESERVE ALL_PROXY + chat.zeitoven.ru), litellm (models via ollama), llama-factory, unsloth, meilisearch (service role).
- ssh-rtg docs note; backup.yml extended for new DBs (mlflow sqlite db/meilisearch/garage) in final docs wave.
- Atomic commits per todo (repo-only, NO push); `make lint` + `ansible-playbook --syntax-check` green; grep assertions per todo; evidence files `.omo/evidence/task-<N>-ansible-repo-analysis-fixes.<ext>`.

### Must NOT have (guardrails, anti-slop, scope boundaries)
- NO push to github remote; NO prod deployment / playbook runs against hosts; NO modification of `/opt/services/*` live files (reconcile = read live compose, author matching role in repo only).
- NO secret rotation execution (flag-only follow-up in REPO-MAP); NO refactor/restyle of existing roles beyond straight-line fixes; NO change to ssh-rtg/mash-playbook submodule content; NO committing .omo artifacts; NO model weights downloads / disk writes on host; NO adopting khoj or other existing /opt services.
- NO extending Authentik's or any shared Postgres with pgvector.

## Verification strategy
> Zero human intervention - all verification is agent-executed.
- Test decision: none (infra code) + gate: `make lint` (pre-commit + ansible-lint + yamllint + shellcheck) and `ansible-playbook --syntax-check playbooks/*.yml` from `ansible/`, plus grep-based assertions per todo (e.g. encrypted vault marker, zero residual `minio` refs, 4 devture mappings present).
- Evidence: .omo/evidence/task-<N>-ansible-repo-analysis-fixes.<ext> (one .txt per todo, plus task-final for F3).

## Execution strategy
### Parallel execution waves
- Wave 0: T1 (docs/REPO-MAP.md + findings) - foundation, everything cites it.
- Wave 1: T2 (P0 vault) || T3 (P1 devture) || T4 (P2 README) - disjoint file sets.
- Wave 2: T5 (garage + MinIO removal) -> T6 (mlflow) - serial: both touch deploy.yml/health.yml/vars.yml/backup.yml.
- Wave 3: T7 (ollama) -> T8 (open-webui) -> T9 (litellm) - serial: shared wiring files; T8/T9 depend on T7.
- Wave 4: T10 (llama-factory) -> T11 (unsloth) -> T12 (meilisearch) - serial: shared wiring files.
- Wave 5: T13 (final docs + backup.yml/health.yml extension + REPO-MAP Phase B rows).

### Dependency matrix
| Todo | Depends on | Blocks | Can parallelize with |
| --- | --- | --- | --- |
| T1 REPO-MAP + findings | - | T2,T3,T4 (cite it) | - |
| T2 P0 vault encrypt | T1 | T13 | T3, T4 |
| T3 P1 devture gitlinks | T1 | T13 | T2, T4 |
| T4 P2 README drift | T1 | T13 | T2, T3 |
| T5 garage + MinIO removal | T1 | T6 | - (wires deploy/health/vars) |
| T6 mlflow | T5 | T13 | - |
| T7 ollama | T1 | T8, T9 | - (wires same files) |
| T8 open-webui | T7 | T13 | - |
| T9 litellm | T7 | T13 | - |
| T10 llama-factory | T1 | T13 | - |
| T11 unsloth | T1 | T13 | - |
| T12 meilisearch | T1 | T13 | - |
| T13 final docs + backup | T2..T12 | - | - |

## Todos
> Implementation + Test = ONE todo. Never separate.
<!-- APPEND TASK BATCHES BELOW THIS LINE WITH edit/apply_patch - never rewrite the headers above. -->

- [x] 1. Write and commit `docs/REPO-MAP.md` + findings report
  What to do / Must NOT do: Create `docs/REPO-MAP.md` from recon truth (NOT from README claims): inventory of all 8 roles (common/traefik/authentik/gitlab/supabase/services/monitoring/minio) + 8 playbooks (backup/bootstrap/deploy-tunnels/deploy/health/restore/rotate-secrets/update) + 3 vendor dirs (devture 4 gitlinks, mash-playbook, ssh-rtg) + `group_vars/all/{vars,vault.yml.sample,mash_vars,mash_vault.yml.sample}` (NO vault.yml in staging) + `repos/` 4 mirrors + `.github/workflows/lint.yml` CI + service-role pattern (defaults `*_enable: false` -> `when: *_enable` -> docker_compose_v2 present -> `# {{ ansible_managed }}` -> container_name -> 127.0.0.1:ports -> healthcheck) per `ansible/roles/minio/` + `ansible/roles/services/`. Include sections: findings P0-P3 (with path:lines), "Ecosystem guidance" (Mastra, better-auth, Vercel AI SDK, Inngest, Drizzle, e5-small, Instructor - explicitly OUT of adopt), Phase B blueprint (garage/mlflow/ollama/open-webui/litellm/llama-factory/unsloth/meilisearch + disk/GPU constraints: host 459G/39G free, NVML reload pending), security note (staging vault history exposure, follow-up rotation). Must NOT include claims not backed by the repo; must NOT commit .omo artifacts. Commit BEFORE any fix todo (T2-T4 cite it).
  Parallelization: Wave 0 | Blocked by: - | Blocks: T2, T3, T4, T5..T13
  References (executor has NO interview context - be exhaustive): repo root README.md (drifted baseline - do NOT copy); ansible/ansible.cfg, ansible/.ansible-lint, ansible/.yamllint, ansible/requirements.yml, ansible/Makefile; ansible/roles/{common,traefik,authentik,gitlab,supabase,services,monitoring,minio}/ (each: defaults/main.yml, tasks/main.yml, templates/, handlers/); ansible/playbooks/{backup,bootstrap,deploy-tunnels,deploy,health,restore,rotate-secrets,update}.yml; ansible/group_vars/all/{vars.yml,vault.yml.sample,mash_vars.yml,mash_vault.yml.sample}; ansible/inventories/{production,staging}/hosts.yml + staging/group_vars/all/vault.yml (plaintext until T2 encrypts it); ansible/vendor/devture/ (4 gitlinks: com.devture.ansible.role.docker_sdk_for_python, com.devture.ansible.role.playbook_help, com.devture.ansible.role.systemd_docker_base, com.devture.ansible.role.systemd_service_manager), ansible/vendor/mash-playbook, ansible/vendor/ssh-rtg; .gitmodules (2 entries: ssh-rtg @ 03e135c9, mash-playbook @ 7b06f141); repos/infra-{data,devops,platform,traefik}/; .github/workflows/lint.yml; .github/scripts/check-repo-consistency.sh; .gitignore; /opt/services/open-webui/docker-compose.yml (live truth, read-only).
  Acceptance criteria (agent-executable): `git status` shows only docs/REPO-MAP.md added; `grep -c 'docker_compose_v2' docs/REPO-MAP.md` >= 3; findings P0-P3 present with `path:lines` citations; Ecosystem guidance section lists the 8 out-of-scope items; `make lint` (from ansible/) exit 0.
  QA scenarios: happy - REPO-MAP renders, headings match repo reality (spot-check 5 claims against files); failure - any README-claim-only statement found -> fix. Evidence .omo/evidence/task-1-ansible-repo-analysis-fixes.txt
  Commit: Y | docs: add REPO-MAP ground-truth topology + findings report

- [x] 2. FIX P0 - encrypt staging vault.yml
  What to do / Must NOT do: (1) Add `vault_password_file = vault-password` to the EXISTING tracked `ansible/ansible.cfg` (27 lines, [defaults] section; currently has NO vault_password_file key). (2) Before encrypting, preserve the plaintext for verification: `cp ansible/inventories/staging/group_vars/all/vault.yml /tmp/staging-vault.yml.plain && sha256sum /tmp/staging-vault.yml.plain` (keep the /tmp copy for the decrypt-compare in Acceptance; NEVER commit it). (3) Encrypt `ansible/inventories/staging/group_vars/all/vault.yml` (currently 3366B plaintext, git-tracked, NOT ignored) with `ansible-vault encrypt --vault-password-file ansible/vault-password` using the EXISTING `ansible/vault-password` (staging shares the main vault-password). Do NOT change any secret VALUES; do NOT rotate keys; do NOT delete the file from git history (impossible) - instead document the exposure in the commit message and REPO-MAP (staging-only creds, rotation = flagged follow-up). Verify no other plaintext vault files exist in inventories/ (grep `$ANSIBLE_VAULT` across staging/group_vars).
  Parallelization: Wave 1 | Blocked by: T1 | Blocks: T13
  References: ansible/inventories/staging/group_vars/all/vault.yml (plaintext, 3366B, git-tracked); ansible/group_vars/all/vault.yml.sample + mash_vault.yml.sample (shape reference - NOTE: group_vars/all has NO encrypted vault.yml; only the two .sample files); README.md "Vault & Secrets" section (false claim ".gitignore enforces"); .gitignore (ansible/.gitignore:5 vault-password pattern); ansible/vault-password (exists, 30B, gitignored, SHARED by staging + production); ansible/ansible.cfg (27L tracked, NO vault_password_file yet - add it in this todo).
  Acceptance criteria (agent-executable): `head -1 ansible/inventories/staging/group_vars/all/vault.yml | grep -c '^\$ANSIBLE_VAULT;1.1'` == 1; `ansible-vault view --vault-password-file ansible/vault-password ansible/inventories/staging/group_vars/all/vault.yml | sha256sum` matches `sha256sum /tmp/staging-vault.yml.plain` (decrypt-compare roundtrip, A8); `grep -rl '^\$ANSIBLE_VAULT' ansible/group_vars/all/ ansible/inventories/ | wc -l` >= 1 (== 1 expected: only staging vault.yml - group_vars/all holds samples only, none encrypted); `grep -c 'vault_password_file' ansible/ansible.cfg` == 1; `git status` shows ONLY ansible/inventories/staging/group_vars/all/vault.yml + ansible/ansible.cfg modified (nothing else).
  QA scenarios: happy - ansible-vault decrypt+view roundtrip content identical; failure - plaintext grep finds leftover `password:` in staging dir -> encrypt. Evidence .omo/evidence/task-2-ansible-repo-analysis-fixes.txt
  Commit: Y | fix: encrypt staging vault.yml (plaintext history exposure documented)

- [x] 3. FIX P1 - devture gitlinks consistency
  What to do / Must NOT do: Resolve the 4 devture gitlinks (`ansible/vendor/devture/*`, mode 160000, no .gitmodules mapping -> `git submodule status` fatal, CI recursive checkout broken). Announced default: add 4 `.gitmodules` entries with URLs resolved from `spantaleev/matrix-docker-ansible-deploy` (roles live under `roles/custom/com.devture.ansible.role.*`; pin exact SHAs matching current index entries, verify via `git ls-tree`); if upstream SHAs are unresolvable (deleted/rewritten), re-vendor each role as committed files under `ansible/vendor/devture/<name>/` and `git rm --cached` the gitlinks. Must NOT break the 2 working submodules (ssh-rtg, mash-playbook); must NOT modify their content; must NOT change role references in playbooks.
  Parallelization: Wave 1 | Blocked by: T1 | Blocks: T13
  References: `git submodule status` (fatal: no submodule mapping found for path 'ansible/vendor/devture/com.devture.ansible.role.docker_sdk_for_python'); .gitmodules (2 entries: ssh-rtg @ 03e135c9, mash-playbook @ 7b06f141); `git ls-tree HEAD ansible/vendor/devture/` (4 mode-160000 entries - ACTUAL NAMES + SHAs verified on disk: com.devture.ansible.role.docker_sdk_for_python @ 542a2d68db4e9a8e9bb4b508052760b900c7dce6, com.devture.ansible.role.playbook_help @ ea8c5cc750c4e23d004c9a836dfd9eda82d45ff4, com.devture.ansible.role.systemd_docker_base @ 9e72ba4230795ea5b0713b62810c437d02a587df, com.devture.ansible.role.systemd_service_manager @ 171edd6e661767e6abd7d6a67eb21e790b9317c5); .github/workflows/lint.yml (checkout@v4, submodules: 'recursive', working-directory: ansible, paths [ansible/**, .github/workflows/lint.yml, Makefile, .pre-commit-config.yaml], on push/PR main); upstream roles: spantaleev/matrix-docker-ansible-deploy roles/custom/ com.devture.ansible.role.docker_sdk_for_python, com.devture.ansible.role.playbook_help, com.devture.ansible.role.systemd_docker_base, com.devture.ansible.role.systemd_service_manager (pin the 4 SHAs above; if any SHA 404s upstream, take the re-vendor path).
  Acceptance criteria (agent-executable): `git submodule status` exit 0 (no fatal); `git submodule update --init --recursive` exit 0; `.gitmodules` has 4 devture entries (or `git ls-files ansible/vendor/devture` shows committed trees, not gitlinks); `grep -c 'devture' .gitmodules` >= 4 (re-vendor case: 0 gitlinks + files present); `make lint` (from ansible/) still exit 0.
  QA scenarios: happy - fresh `git clone --recursive` checkout completes; failure - upstream SHA 404 -> re-vendor path taken and documented. Evidence .omo/evidence/task-3-ansible-repo-analysis-fixes.txt
  Commit: Y | fix: repair devture submodule mappings for recursive CI checkout

- [x] 4. FIX P2 - README drift correction
  What to do / Must NOT do: Correct README.md + ansible/README.md to repo reality: (a) Matrix role/tag `communication` -> state "planned (approved plan ansible-matrix-mda-vendor.md, unexecuted)", remove from Services/Tags tables or mark explicitly Planned; (b) Traefik "17+ dynamic config templates" -> actual count 22 (`ls ansible/roles/traefik/templates/*.yml.j2 | wc -l`; dir has 23 entries incl. non-yml `env.j2`); (c) repo identity: README clone URLs + badge links reference `github.com/tensorov/homelab` - verified CORRECT (remote = git@github.com:tensorov/homelab.git, GitHub only); keep as-is, local checkout dir `home-datacenter` is only a directory name - do NOT rewrite to any gitlab URL (no gitlab remote exists); (d) Services table: add monitoring row (prom/grafana/loki/node_exporter per Monitoring section). Must NOT invent services; must NOT restructure unrelated sections; must NOT touch .github badge semantics beyond URLs.
  Parallelization: Wave 1 | Blocked by: T1 | Blocks: T13
  References: README.md lines: ~45 (Layer 3 "Matrix (Synapse + Element + Sliding Sync + Bridges)" in Architecture ASCII), "Services" table (matrix row), "Tags" table (`communication` tag), ~L205/L254 "traefik/ Reverse proxy, 17+ dynamic config templates", badges block (github.com/tensorov/homelab/actions), "Vault & Secrets" (never-commit claim), Project Structure (~L230, matrix/ role listed); ansible/README.md (same claims); `ls ansible/roles/` (8 dirs, NO matrix); `ls ansible/roles/traefik/templates/*.yml.j2 | wc -l` (22 .yml.j2; dir total 23 incl. env.j2); `.omo/plans/ansible-matrix-mda-vendor.md` (2026-07-31, approved, unexecuted); `git remote -v` (git@github.com:tensorov/homelab.git, fetch+push - GitHub only).
  Acceptance criteria (agent-executable): every `Matrix` mention in README.md adjacent to "planned"/"Planned" or absent from live tables; `grep -n '17+' README.md` empty; `grep -c 'gitlab.zeitoven.ru' README.md` == 0 (no gitlab references - remote is GitHub-only) AND clone URLs + badges reference `github.com/tensorov/homelab` (matches verified remote); `grep -c 'communication' README.md` == 0 or marked Planned; `make lint` exit 0.
  QA scenarios: happy - grep assertions pass; failure - a "planned" marker missing -> add. Evidence .omo/evidence/task-4-ansible-repo-analysis-fixes.txt
  Commit: Y | docs: fix README drift (Matrix planned-state, traefik template count, repo URLs)

- [x] 5. Phase B - garage role (S3) + full MinIO removal
  What to do / Must NOT do: Author `ansible/roles/garage/` (defaults `garage_enable: false`, tasks `when: garage_enable`, docker_compose_v2 present, `# {{ ansible_managed }}` markers, container_name `garage`, ports bound 127.0.0.1, healthcheck) mirroring the minio role pattern. Wire into deploy.yml (tags `[garage, storage]`), health.yml (curl 127.0.0.1:garage_admin_port/_health or equivalent), vars.yml (`garage_domain`), traefik dynamic template `garage.yml.j2` (Host garage.zeitoven.ru). REMOVE MinIO: delete `ansible/roles/minio/`, `ansible/roles/traefik/templates/minio.yml.j2`, deploy.yml:109-118 block (tags `[minio, storage]`), health.yml:107-115,170 curl checks, `minio_domain` (vars.yml:43), mash_vars.yml:35-40 minio block, mash_vault.yml.sample:8-12 comments. Verify-no-data FIRST: `docker ps -a --format '{{.Names}}' | grep -i minio | grep -v fintesla | wc -l` (expect 0 - verified on host: only `fintesla-business-minio-1` + `fintesla-business-minio-init-1` exist, belonging to the SEPARATE fintesla-business compose project, NOT homelab), `ls /opt/services/minio` (expect absent - verified: no /opt/services/minio dir; THIS is the decisive homelab-MinIO check). ONLY if unexpected live homelab data found run `mc mirror` conditional (else document "zero buckets migrated"). Must NOT migrate volumes belonging to other projects (bot_miniodata, fintesla-business_miniodata, motiv-bot_minio_data, n8n_minio-data); must NOT start containers; must NOT push.
  Parallelization: Wave 2 | Blocked by: T1 | Blocks: T6
  References: ansible/roles/minio/ (defaults/main.yml minio_enable, tasks/main.yml, templates/docker-compose.yml.j2 using vault_minio_root_user/password, handlers/); ansible/roles/traefik/templates/minio.yml.j2 (Host minio.{{ domain }}); ansible/playbooks/deploy.yml:109-118 (Deploy MinIO block, tags [minio, storage]); ansible/playbooks/health.yml:107-115,170 (curl 127.0.0.1:9001/minio/health/live); ansible/group_vars/all/vars.yml:43 (minio_domain); ansible/group_vars/all/mash_vars.yml:35-40 (minio_enable: false, minio_hostname, minio_data_path: /opt/services/minio/data); ansible/group_vars/all/mash_vault.yml.sample:8-12; role pattern exemplars: ansible/roles/services/ + ansible/roles/ntfy/ + ansible/roles/registry/ (from ansible-service-expansion plan); garage image/API docs: https://garagehq.deuxfleurs.fr (net-new; use pinned stable image e.g. dxflrs/garage:v1).
  Acceptance criteria (agent-executable): `grep -ri 'minio' ansible/ --include='*.yml' --include='*.j2' -l` returns empty (except REPO-MAP history note); `ls ansible/roles/ | grep -c minio` == 0; `ls ansible/roles/garage/` has defaults/tasks/templates/handlers; `grep -c 'garage' ansible/playbooks/deploy.yml` >= 3; `docker ps -a --format '{{.Names}}' | grep -i minio | grep -v fintesla | wc -l` == 0 (fintesla-business minio containers are a different project - expected to remain) AND `ls /opt/services/minio` reports absent (both verified, nothing created); `make lint` exit 0; syntax-check exit 0.
  QA scenarios: happy - all minio refs gone, garage role consistent; failure - a minio ref survived grep -> remove; live minio data found -> conditional mc mirror executed + documented. Evidence .omo/evidence/task-5-ansible-repo-analysis-fixes.txt
  Commit: Y | feat(ansible): garage S3 role replaces minio (full removal, zero migration)

- [x] 6. Phase B - mlflow role
  What to do / Must NOT do: USER DECISION - mlflow runs on its DEFAULT SQLITE backend (pgvector deferred until RAG/vector search is actually needed). Author `ansible/roles/mlflow/` (defaults `mlflow_enable: false`, `when: mlflow_enable`, docker_compose_v2, `# {{ ansible_managed }}`, container_name `mlflow`, image `ghcr.io/mlflow/mlflow` or `python:3.11-slim` w/ pip mlflow pinned, volume `mlflow-data:/mlflow`, command `mlflow server --backend-store-uri sqlite:////mlflow/mlflow.db --default-artifact-root s3://mlflow/ --host 0.0.0.0 --port 5000`, env MLFLOW_S3_ENDPOINT_URL=http://garage:3900 + AWS_ACCESS_KEY_ID/SECRET from vault `vault_mlflow_*`, healthcheck curl :5000/health, no public route or optional `mlflow.zeitoven.ru`). Wire deploy.yml tags `[mlflow, ml]`, health.yml, vars.yml. Must NOT hardcode creds in vars.yml (vault only); must NOT run against live garage (not deployed yet - role files only); must NOT add a pgvector/postgres dependency anywhere.
  Parallelization: Wave 2 | Blocked by: T5 | Blocks: T13
  References: garage service name `garage` (T5); role pattern ansible/roles/minio/ + ansible/roles/services/; mlflow server env docs: https://mlflow.org/docs/latest/tracking (backend-store-uri sqlite default, default-artifact-root s3://, MLFLOW_S3_ENDPOINT_URL); ansible/playbooks/deploy.yml block layout; ansible/group_vars/all/vault.yml.sample shape (add `vault_mlflow_*` sample).
  Acceptance criteria (agent-executable): `ls ansible/roles/mlflow/` complete; `grep -c 'mlflow' ansible/playbooks/deploy.yml` >= 2; `grep -c 's3://mlflow' ansible/roles/mlflow/templates/*` >= 1; `grep -c 'sqlite:///' ansible/roles/mlflow/templates/*` >= 1; `grep -c 'MLFLOW_S3_ENDPOINT_URL' ansible/roles/mlflow/templates/*` >= 1; `grep -ri 'vault_mlflow' ansible/group_vars/all/` >= 1 sample; `make lint` exit 0.
  QA scenarios: happy - compose template renders valid YAML (python -c yaml.safe_load); failure - secret in plaintext -> move to vault. Evidence .omo/evidence/task-6-ansible-repo-analysis-fixes.txt
  Commit: Y | feat(ansible): add mlflow tracking role (sqlite backend, garage s3 artifacts)

- [x] 7. Phase B - ollama role (reconcile live compose)
  What to do / Must NOT do: Author `ansible/roles/ollama/` mirroring the LIVE compose read from /opt/services/open-webui (read-only, never edited): image `ollama/ollama:latest`, volume `ollama-models:/root/.ollama`, entrypoint `pull nomic-embed-text`, ports 127.0.0.1:11434:11434, healthcheck (curl /api/tags or `ollama list`), `# {{ ansible_managed }}`, defaults `ollama_enable: false` + `when: ollama_enable`, wired to deploy.yml tags `[ollama, ml]` + health.yml + vars.yml (`ollama_domain`). Must NOT copy live compose verbatim with absolute proxy hacks; proxy = host.docker.internal handled at deploy (reconcile note in role README: live env sets ALL_PROXY socks5://host.docker.internal:3128); must NOT pull any model at author time; must NOT touch /opt/services files.
  Parallelization: Wave 3 | Blocked by: T1 | Blocks: T8, T9
  References: /opt/services/open-webui/docker-compose.yml (ollama service: ollama/ollama:latest, volumes ollama-models:/root/.ollama, entrypoint ["ollama","pull","nomic-embed-text"]); role pattern ansible/roles/minio/ + ansible/roles/services/; ansible/playbooks/deploy.yml + health.yml layout; ollama image docs: https://hub.docker.com/r/ollama/ollama; ollama health: GET /api/tags.
  Acceptance criteria (agent-executable): `ls ansible/roles/ollama/` complete; `grep -c 'nomic-embed-text' ansible/roles/ollama/templates/*` >= 1; `grep -c 'ollama' ansible/playbooks/deploy.yml` >= 2; `grep -c '11434' ansible/roles/ollama/templates/*` >= 1; `make lint` exit 0; syntax-check exit 0.
  QA scenarios: happy - compose renders, matches live env in README reconcile note; failure - live compose has additional envs -> document drift. Evidence .omo/evidence/task-7-ansible-repo-analysis-fixes.txt
  Commit: Y | feat(ansible): add ollama role (reconciles live open-webui stack)

- [x] 8. Phase B - open-webui role (reconcile live compose)
  What to do / Must NOT do: Author `ansible/roles/open-webui/` mirroring live: image `ghcr.io/open-webui/open-webui:main`, container_name `open-webui`, volume `open-webui-data:/app/backend/data`, network traefik, depends_on ollama, env (PRESERVE ALL_PROXY socks5://host.docker.internal:3128 as deploy-time setting + extra_hosts host.docker.internal:host-gateway), router `openwebui` Host(`chat.zeitoven.ru`) on web-secure with certresolver=default, port 127.0.0.1:8080:8080, `# {{ ansible_managed }}`, defaults `openwebui_enable: false` + `when`, wired deploy.yml tags `[open-webui, ml]` + health.yml + vars.yml (`openwebui_domain`). Must NOT change the public domain (chat.zeitoven.ru); must NOT add auth/other services; must NOT edit /opt/services/open-webui/*.
  Parallelization: Wave 3 | Blocked by: T7 | Blocks: T13
  References: /opt/services/open-webui/docker-compose.yml (open-webui service: ghcr.io/open-webui/open-webui:main, ALL_PROXY: socks5://host.docker.internal:3128, extra_hosts: host.docker.internal:host-gateway, volumes open-webui-data:/app/backend/data, depends_on: [ollama], networks: [traefik]); /opt/services/traefik/dynamic/ (router openwebui Host(`chat.zeitoven.ru`), entryPoints web-secure, tls certresolver default, loadbalancer server http://127.0.0.1:8080); role pattern ansible/roles/ntfy/ (traefik template + labels) + ansible/roles/minio/; open-webui env docs: https://docs.openwebui.com (WEBUI_SECRET_KEY etc - keep minimal, only what live uses); ansible/roles/traefik/templates/ (22 .yml.j2 patterns; dir holds 23 entries incl. non-yml env.j2).
  Acceptance criteria (agent-executable): `grep -c 'chat.zeitoven.ru' ansible/roles/open-webui/templates/*` >= 1; `grep -c 'open-webui' ansible/playbooks/deploy.yml` >= 2; `grep -c 'host.docker.internal' ansible/roles/open-webui/templates/*` >= 1; `grep -c 'ALL_PROXY' ansible/roles/open-webui/templates/*` >= 1; `make lint` exit 0; syntax-check exit 0.
  QA scenarios: happy - template matches live router+compose exactly; failure - domain/entrypoint mismatch -> diff against /opt/services read. Evidence .omo/evidence/task-8-ansible-repo-analysis-fixes.txt
  Commit: Y | feat(ansible): add open-webui role preserving chat.zeitoven.ru router

- [x] 9. Phase B - litellm role
  What to do / Must NOT do: Author `ansible/roles/litellm/` (defaults `litellm_enable: false`, `when`, docker_compose_v2, `# {{ ansible_managed }}`, container_name `litellm`, image `ghcr.io/berriai/litellm:main-stable`, volume litellm-config:/app/config.yaml + litellm-data, env LITELLM_MASTER_KEY from vault `vault_litellm_master_key`, model list via ollama models (e.g. nomic-embed-text / llama3 via litellm proxy config), port 127.0.0.1:4000:4000, healthcheck curl :4000/health/live, optional route `litellm.zeitoven.ru`). Wire deploy.yml tags `[litellm, ml]`, health.yml, vars.yml. Must NOT hardcode LITELLM_MASTER_KEY in vars.yml (vault sample only); must NOT configure OpenAI/Gemini paid keys (self-hosted ollama only).
  Parallelization: Wave 3 | Blocked by: T7 | Blocks: T13
  References: ollama service name `ollama` (T7, model access via http://ollama:11434); role pattern ansible/roles/registry/ (compose + env from vault) + ansible/roles/minio/; litellm docs: https://docs.litellm.ai/docs/proxy (LITELLM_MASTER_KEY, config.yaml model_list, /health/live); ansible/group_vars/all/vault.yml.sample (add vault_litellm_master_key sample); ansible/playbooks/deploy.yml + health.yml layout.
  Acceptance criteria (agent-executable): `ls ansible/roles/litellm/` complete; `grep -c 'LITELLM_MASTER_KEY' ansible/roles/litellm/templates/*` >= 1; `grep -c 'vault_litellm' ansible/group_vars/all/*` >= 1 (sample only, no value); `grep -riE 'sk-[A-Za-z0-9]{16,}' ansible/roles/litellm/` empty; `make lint` exit 0.
  QA scenarios: happy - config renders, no secret literals; failure - key leaked in template -> move to vault. Evidence .omo/evidence/task-9-ansible-repo-analysis-fixes.txt
  Commit: Y | feat(ansible): add litellm proxy role (ollama-only models)

- [x] 10. Phase B - llama-factory role
  What to do / Must NOT do: Author `ansible/roles/llama-factory/` (defaults `llamafactory_enable: false`, `when`, docker_compose_v2, `# {{ ansible_managed }}`, container_name `llama-factory`, image `huchikuchu/llama-factory` or ghcr.io/hiyouga/llama-factory, volume llama-factory-data:/app/data + optional model dir, port 127.0.0.1:7860:7860, healthcheck curl :7860). Wire deploy.yml tags `[llama-factory, ml]`, health.yml, vars.yml. Must NOT download model weights at author time (disk 459G/39G free constraint noted in role README); must NOT expose publicly by default (no traefik route unless opted via vars flag).
  Parallelization: Wave 4 | Blocked by: T1 | Blocks: T13
  References: role pattern ansible/roles/services/ + ansible/roles/minio/; llama-factory docs: https://github.com/hiyouga/LLaMA-Factory (docker, data dirs, port 7860); ansible/playbooks/deploy.yml + health.yml layout; ansible/group_vars/all/vars.yml (add llamafactory_domain optional).
  Acceptance criteria (agent-executable): `ls ansible/roles/llama-factory/` complete; `grep -c 'llama-factory' ansible/playbooks/deploy.yml` >= 2; `grep -c '7860' ansible/roles/llama-factory/templates/*` >= 1; `grep -c 'llamafactory_enable' ansible/roles/llama-factory/defaults/main.yml` >= 1; `make lint` exit 0.
  QA scenarios: happy - compose renders; failure - no weights referenced by default (grep model names) -> remove. Evidence .omo/evidence/task-10-ansible-repo-analysis-fixes.txt
  Commit: Y | feat(ansible): add llama-factory fine-tuning role

- [x] 11. Phase B - unsloth role
  What to do / Must NOT do: Author `ansible/roles/unsloth/` (defaults `unsloth_enable: false`, `when`, docker_compose_v2, `# {{ ansible_managed }}`, container_name `unsloth`, image `unslothai/unsloth:latest` or pinned cuda tag, runtime nvidia if available (note: GPU NVML mismatch pending reload - role must degrade gracefully to cpu), volume unsloth-data:/workspace, port 127.0.0.1:7860:7860 (gradio) or 8888 jupyter, healthcheck). Wire deploy.yml tags `[unsloth, ml]`, health.yml, vars.yml. Must NOT require GPU at author time (host NVML reload pending; role documents `unsloth_gpu: false` default); must NOT download weights.
  Parallelization: Wave 4 | Blocked by: T1 | Blocks: T13
  References: role pattern ansible/roles/minio/; unsloth docs: https://github.com/unslothai/unsloth (docker images unslothai/unsloth, gradio port); host GPU truth: `nvidia-smi` (NVML Driver/library version mismatch - needs reboot, document in role README); ansible/playbooks/deploy.yml + health.yml layout; ansible/group_vars/all/vars.yml.
  Acceptance criteria (agent-executable): `ls ansible/roles/unsloth/` complete; `grep -c 'unsloth' ansible/playbooks/deploy.yml` >= 2; `grep -c 'unsloth_gpu' ansible/roles/unsloth/defaults/main.yml` >= 1 (false default); `grep -c 'NVML' ansible/roles/unsloth/README.md` >= 1 (if README present) OR in tasks comment; `make lint` exit 0.
  QA scenarios: happy - role renders with cpu default; failure - hardcoded gpu=true -> set default false. Evidence .omo/evidence/task-11-ansible-repo-analysis-fixes.txt
  Commit: Y | feat(ansible): add unsloth role (cpu-default, NVML caveat)

- [x] 12. Phase B - meilisearch service role
  What to do / Must NOT do: Author `ansible/roles/meilisearch/` (defaults `meilisearch_enable: false`, `when`, docker_compose_v2, `# {{ ansible_managed }}`, container_name `meilisearch`, image `getmeili/meilisearch:v1.12` (or latest stable), volume meilisearch-data:/meili_data, env MEILI_MASTER_KEY from vault `vault_meili_master_key` + MEILI_ENV=production, port 127.0.0.1:7700:7700, healthcheck curl :7700/health, optional route `search.zeitoven.ru` behind traefik with search API). Wire deploy.yml tags `[meilisearch, search]`, health.yml, vars.yml. Must NOT expose master key in plaintext vars (vault sample only); must NOT index anything at author time.
  Parallelization: Wave 4 | Blocked by: T1 | Blocks: T13
  References: role pattern ansible/roles/minio/ + ansible/roles/registry/; meilisearch docs: https://www.meilisearch.com/docs (docker, MEILI_MASTER_KEY, MEILI_ENV, /health); ansible/group_vars/all/vault.yml.sample (add vault_meili_master_key); ansible/playbooks/deploy.yml + health.yml layout; searxng config note: repos/infra-data/searxng/config/settings.yml:1403-1405 (meilisearch engine commented - reference only, no change).
  Acceptance criteria (agent-executable): `ls ansible/roles/meilisearch/` complete; `grep -c 'MEILI_MASTER_KEY' ansible/roles/meilisearch/templates/*` >= 1; `grep -c 'vault_meili' ansible/group_vars/all/*` >= 1 (sample only); `grep -riE 'MEILI_MASTER_KEY=[^$]' ansible/roles/meilisearch/` (no literal values) empty; `make lint` exit 0.
  QA scenarios: happy - role renders; failure - key literal in template -> vault. Evidence .omo/evidence/task-12-ansible-repo-analysis-fixes.txt
  Commit: Y | feat(ansible): add meilisearch service role

- [x] 13. Final docs wave - backup.yml/health.yml extension + REPO-MAP Phase B rows + ssh-rtg note
  What to do / Must NOT do: (a) Extend ansible/playbooks/backup.yml with backup entries for mlflow (SQLite db file copy, e.g. sqlite3 .backup or container file copy of mlflow.db - NOT pg_dump; SQLite backend per USER DECISION), meilisearch (MEILI_SNAPSHOT/env MEILI_SNAPSHOT_INTERVAL_SECS or manual), garage (bucket mirror via garage CLI or mc conditional) - mirroring existing postgres dump pattern; verify restic remote stays DISABLED (backup_remote_enable: false, dumps local to /opt/services/backups). (b) Extend ansible/playbooks/health.yml with curl checks for garage/mlflow/ollama/open-webui/litellm/llama-factory/unsloth/meilisearch (127.0.0.1:ports). (c) Update docs/REPO-MAP.md Phase B rows to "role authored" (all 9) + add ssh-rtg README note (docs-only submodule). (d) Update README.md Services table if Phase B marked planned. Must NOT enable restic remote; must NOT start containers; must NOT add secrets; must NOT modify submodule content (ssh-rtg note = README/doc mention only).
  Parallelization: Wave 5 | Blocked by: T2, T3, T4, T5..T13 | Blocks: -
  References: ansible/playbooks/backup.yml (existing postgres dump block pattern, backup_remote_enable: false vars.yml:67, backup_dir /opt/services/backups vars.yml:65); ansible/playbooks/health.yml (existing curl checks for 8+ services, T5 garage checks); docs/REPO-MAP.md (Phase B blueprint section); ansible/roles/ssh-rtg/ (docs-only) + README.md Project Structure; restic note: vault.yml.sample:68 backblaze s3 sample (disabled).
  Acceptance criteria (agent-executable): `grep -c 'mlflow' ansible/playbooks/backup.yml` >= 1; `grep -c 'meilisearch' ansible/playbooks/backup.yml` >= 1; `grep -c 'garage' ansible/playbooks/health.yml` >= 1; each new role appears in health.yml (grep -c per role >= 1); `grep -c 'backup_remote_enable: false' ansible/group_vars/all/vars.yml` >= 1 (unchanged); REPO-MAP has Phase B status rows for all 9 roles; `make lint` exit 0; syntax-check exit 0.
  QA scenarios: happy - all greps pass, no remote backup enabled; failure - a new role missing from health.yml -> add. Evidence .omo/evidence/task-13-ansible-repo-analysis-fixes.txt
  Commit: Y | docs(ansible): final docs + backup/health coverage for Phase B roles

## Final verification wave
- [x] F1. Oracle check - goal/constraint verification: compare repo state vs this plan scope (all Must-have rows done, zero Must-NOT violations incl. NO push / no /opt/services edits / no rotation executed / no .omo commits). Evidence .omo/evidence/f1-verdict-ansible-repo-analysis-fixes.md
- [x] F2. Momus check - completeness/consistency: every todo cites correct references + evidence exists for T1-T13; README/REPO-MAP consistent; no orphan role or tag. Evidence .omo/evidence/f2-verdict-ansible-repo-analysis-fixes.md
- [x] F3. Deep QA: `make lint` + `ansible-playbook --syntax-check playbooks/*.yml` green from ansible/, plus all grep assertions re-run; `git submodule update --init --recursive` succeeds. Evidence .omo/evidence/task-final-ansible-repo-analysis-fixes.txt
- [x] F4. Final scope check: no files outside ansible/, docs/, .github/, repo-root README.md, .gitmodules touched; no vendor submodule content modified; secrets only via vault patterns; exactly the expected commit set on local branch (unpushed).

## Commit strategy
> Atomic commits, one per todo, NO push. Repo: /home/izyabretatel/gits/gitlab/home-datacenter (local checkout of GitHub-only remote `git@github.com:tensorov/homelab.git` - no gitlab remote exists).
- T1: docs: add REPO-MAP ground-truth topology + findings report
- T2: fix: encrypt staging vault.yml (plaintext history exposure documented)
- T3: fix: repair devture submodule mappings for recursive CI checkout
- T4: docs: fix README drift (Matrix planned-state, traefik template count, repo URLs)
- T5: feat(ansible): garage S3 role replaces minio (full removal, zero migration)
- T6: feat(ansible): add mlflow tracking role (sqlite backend, garage s3 artifacts)
- T7: feat(ansible): add ollama role (reconciles live open-webui stack)
- T8: feat(ansible): add open-webui role preserving chat.zeitoven.ru router
- T9: feat(ansible): add litellm proxy role (ollama-only models)
- T10: feat(ansible): add llama-factory fine-tuning role
- T11: feat(ansible): add unsloth role (cpu-default, NVML caveat)
- T12: feat(ansible): add meilisearch service role
- T13: docs(ansible): final docs + backup/health coverage for Phase B roles

## Success criteria
- [x] Every todo T1-T13 has a matching evidence file `.omo/evidence/task-<N>-ansible-repo-analysis-fixes.<ext>`
- [x] All grep assertions in Acceptance criteria pass (re-run in F3)
- [x] `make lint` and `ansible-playbook --syntax-check` green
- [x] `git submodule status` + `git submodule update --init --recursive` clean (P1 fixed)
- [x] No commit pushed; git log shows exactly the 13 planned commits
- [x] F1-F4 all APPROVE
