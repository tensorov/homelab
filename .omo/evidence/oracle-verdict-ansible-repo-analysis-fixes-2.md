# Oracle Verdict — ansible-repo-analysis-fixes (RE-REVIEW)

Verdict: **APPROVE** (10/10 findings PASS)

## Per-finding verdicts (PASS/FAIL + evidence)

- **A1 (devture names, previously FATAL): PASS** — Plan T3 References (~L90) now lists the 4 REAL gitlink names verified on disk via `git ls-tree HEAD ansible/vendor/devture/`: `com.devture.ansible.role.docker_sdk_for_python @ 542a2d68...`, `com.devture.ansible.role.playbook_help @ ea8c5cc7...`, `com.devture.ansible.role.systemd_docker_base @ 9e72ba42...`, `com.devture.ansible.role.systemd_service_manager @ 171edd6e...` — exact SHAs match index entries; `docker_api`/`podman` appear NOWHERE in plan/draft (grep across .omo: only the prior verdict file quotes them as the old bug); T1 References (~L74) also carries the 4 correct names; re-vendor fallback + upstream `spantaleev/matrix-docker-ansible-deploy roles/custom/` path correct; .gitmodules current state (2 entries ssh-rtg@03e135c9, mash-playbook@7b06f141) matches `git submodule status` fatal output.
- **A2 (commit-strategy GitHub-only): PASS** — Commit strategy (~L182) states "GitHub-only remote `git@github.com:tensorov/homelab.git` — no gitlab remote exists" — matches `git remote -v` (only origin, fetch+push). Acceptance: `grep -c 'gitlab.zeitoven.ru' README.md == 0` after fix; T4 explicitly forbids rewriting URLs to gitlab.
- **A3 (traefik 22 yml.j2 + env.j2): PASS** — T4 References: "22 .yml.j2; dir total 23 incl. env.j2"; T8 References: same. Verified on disk: `ls ansible/roles/traefik/templates/` = 22 `*.yml.j2` + `env.j2` (23 entries). Draft L13/L35/L61 also say 22. Acceptance: `grep -n '17+' README.md` empty.
- **A4 (F4 scope gate files): PASS** — F4 gate: "no files outside ansible/, docs/, .github/, repo-root README.md, .gitmodules touched" — both repo-root README.md and .gitmodules explicitly in gate; T4 fixes root README, T3 adds .gitmodules entries.
- **A5 (T2 explicit vault-password-file): PASS** — T2: `ansible-vault encrypt --vault-password-file ansible/vault-password` on `inventories/staging/group_vars/all/vault.yml` (3366B plaintext, git-tracked, NOT ignored — verified); + adds `vault_password_file = vault-password` to tracked ansible.cfg (27L, no key today — verified); no key rotation; history exposure documented in commit + REPO-MAP.
- **A6 (T7/T8/T9 dependency chain): PASS** — Matrix L55-65: T7 Blocks T8, T9; T8 Blocked by T7; T9 Blocked by T7; no self-blocks anywhere (checked all 13 rows).
- **A7 (T1 exactly 8 playbooks): PASS** — T1 References enumerate playbooks/{backup,bootstrap,deploy-tunnels,deploy,health,restore,rotate-secrets,update}.yml = 8, matching `ls ansible/playbooks/*.yml`; no logrotate.yml/notify.yml anywhere in plan/draft (grep across .omo: 0 matches).
- **A8 (T2 /tmp staging copy + sha256 before encrypt): PASS** — T2 step (2): `cp ... /tmp/staging-vault.yml.plain && sha256sum /tmp/staging-vault.yml.plain` with NEVER-commit guard + decrypt-compare in Acceptance.
- **F-A (T5 minio grep scoped): PASS** — T5 verify-no-data: `docker ps -a --format '{{.Names}}' | grep -i minio | grep -v fintesla | wc -l` (expect 0) + `ls /opt/services/minio` (absent — "decisive homelab-MinIO check"); explicitly protects other projects' volumes (bot_miniodata, fintesla-business_miniodata, motiv-bot_minio_data, n8n_minio-data); conditional mc mirror only.
- **F-G (F4 gate completeness): PASS** — F4 covers: file-scope whitelist, vendor submodule content unmodified, secrets via vault patterns only, expected unpushed commit set.

## Cross-cutting checks (all pass)
- T1 Must-NOT "claims not backed by repo" now satisfiable: T1's own inventory (8 roles, 8 playbooks, 3 vendor dirs, group_vars set w/o vault.yml in staging, repos/ 4 mirrors, lint.yml) matches verified disk state.
- T5 full-removal refs (deploy.yml:109-118, health.yml:107-115/170, vars.yml:43, mash_vars.yml:35-40, mash_vault.yml.sample:8-12) cite exact line numbers; acceptance `grep -ri minio` empty except REPO-MAP note.
- T8 open-webui reconciles live /opt/services state (image, ALL_PROXY, extra_hosts, chat.zeitoven.ru router) read-only; commit strategy forbids push.
- Dependency matrix consistent with todo Parallelization fields (T1 Wave0 → T2/T3/T4 Wave1 → T5 Wave2 → T7 Wave3 → T8/T9).
