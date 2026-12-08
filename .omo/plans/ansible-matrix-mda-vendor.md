# ansible-matrix-mda-vendor - Work Plan

## TL;DR (For humans)
<!-- Fill this LAST, after the detailed plan below is written, so it summarizes the REAL plan. -->
<!-- Plain English for a non-engineer: NO file paths, NO todo numbers, NO wave/agent/tool names. -->

**What you'll get:** The Matrix messaging stack (which currently lives only on the server) becomes part of the home-datacenter git repository: the official upstream "matrix-docker-ansible-deploy" tooling is added as a pinned snapshot, a settings file describes our Matrix server (domain, versions, components, placeholders for secrets), a safety-guarded entry point playbook is added, and the health/backup/update playbooks get Matrix sections. Everything is committed to the repo.

**Why this approach:** We adopt the official upstream playbook as a versioned submodule pinned to an exact commit (so nothing drifts), instead of re-writing it. The repo becomes the single source of truth, so a future fresh deployment can reproduce the server exactly — and the entry point has a built-in safety switch, so it can never run by accident.

**What it will NOT do:** Nothing will be run against the server — no installs, no restarts, no checks that touch it. No passwords or secrets will be copied from the server; the settings contain placeholders only, and the real secret file is not even created yet. The Matrix services on the server keep running exactly as they are.

**Effort:** Medium
**Risk:** Low - read-only change; nothing executes against the live host; the only risk is repo hygiene (submodule/lint), caught by the CI gates.
**Decisions to sanity-check:** (1) submodule pinned at upstream commit 41dffae7 (2026-08-16 upstream master; upstream publishes no tags, so a commit pin is the only option); (2) role download is a local build step (like `npm install`) — the 200+ Galaxy roles are git-ignored, the repo stores only the version pin list; (3) the Matrix stack re-deploy happens only in the FUTURE on an explicit command — this plan only records the repo state.

Your next move: approve, then run a high-accuracy review (F1-F4) and tell the worker to execute.

---

> TL;DR (machine): Medium effort, Low risk — vendor matrix-docker-ansible-deploy as pinned submodule + matrix_vars.yml/vault sample + wrapper + ops stanzas, repo-only (D5), zero execution against homelab.

## Scope
### Must have
- **T1 Vendoring**: `ansible/vendor/matrix-docker-ansible-deploy` as git submodule from `https://github.com/spantaleev/matrix-docker-ansible-deploy.git`, pinned to commit `41dffae7a06783dbb840a9ef2be869ee64a40630` (verified upstream master HEAD via `git ls-remote`, 2026-08-16; upstream has NO tags — commit pin is the only option). Submodule must appear in `.gitmodules` (https URL, matching mash-playbook entry style).
- **T2 Repo wiring**: extend `ansible/ansible.cfg` `roles_path` with `:vendor/matrix-docker-ansible-deploy/roles` (so `galaxy/*` and `custom/*` role prefixes in mda `setup.yml` resolve); document/execute the mda-idiomatic role install `ansible-galaxy install -r ansible/vendor/matrix-docker-ansible-deploy/requirements.yml -p ansible/vendor/matrix-docker-ansible-deploy/roles/galaxy/ --force` (mirrors mda `justfile` `roles:` target; `roles/galaxy/` is git-ignored by mda's own `.gitignore`, submodule stays clean); add `group_vars/all/matrix_vault.yml` to `ansible/.gitignore`.
- **T3 Vars**: `ansible/group_vars/all/matrix_vars.yml` — non-secret Matrix config, evidence-derived from live stack (see Facts below), mirroring `mash_vars.yml` style.
- **T4 Vault sample**: `ansible/group_vars/all/matrix_vault.yml.sample` — placeholders ONLY (mirror `mash_vault.yml.sample` format). NO real secrets, NO `$ANSIBLE_VAULT` ciphertext (CI step checks this pattern for vault.yml.sample).
- **T5 Wrapper**: `ansible/playbooks/matrix.yml` — import of `../vendor/matrix-docker-ansible-deploy/setup.yml` with `vars: { target: homelab }`, plus a `localhost` guard play that fails unless `-e matrix_deploy_enabled=true` is passed (encodes D5/D6 directly in the artifact: accidental execution is impossible). NEVER invoked in this plan.
- **T6-T8 Ops integration**: guarded (`when: matrix_deploy_enabled | default(false) | bool`) Matrix stanzas in `health.yml` (container checks for all 16 live mda containers), `backup.yml` (matrix-postgres `pg_dump` into the existing dump dir), `update.yml` (matrix image update via wrapper `--tags install-all`, documented).
- **T9 CI gates**: `.ansible-lint` `exclude_paths` gains `vendor/` (mda ships thousands of Galaxy YAML files); same for yamllint (`vendor/` ignored); extend the "Validate vault sample" CI step to also guard `matrix_vault.yml.sample`; verify `.github/workflows/lint.yml` + pre-commit pass green on the new files.
- **T10 README**: update the Matrix row in the Services table + add a "Matrix (mda) — future deployment" section with the exact future-run commands (`git submodule update --init`, role install, vault sample → vault, `ansible-playbook playbooks/matrix.yml -e matrix_deploy_enabled=true -e target=homelab --tags setup-all`, update/backup/health usage).

### Must NOT have (guardrails, anti-slop, scope boundaries)
- **D5 (user verbatim)**: «Ни в коем случае не запускай все эти изменения на сервере, однако внеси всё в репозиторий» — NO execution against homelab: no `ansible-playbook` run (setup-all/install-all/update/backup/health), no `--check`, no `--diff`, no ad-hoc `ansible` commands, no `docker`/`sudo`/`ssh` against the live host. The ONLY shell commands touching the repo are git, ansible-galaxy (downloads roles into the git-ignored submodule dir), yamllint, ansible-lint, and `ansible-playbook --syntax-check` (parse-only, no connection).
- **D6 (user verbatim)**: «Важно: этот репозиторий будет развёрнут на нашем сервере в БУДУЩЕМ, а не в настоящем» — repo is the self-contained source of truth for a FUTURE deployment; the live stack is reference evidence ONLY. NO secrets extracted from the live host (no reading `/matrix/` vault data, no copying passwords). `matrix_vault.yml` (real, gitignored) is NOT created in this plan — fresh secrets are generated at future deploy time.
- No modification of any file inside the submodule (must stay pristine at 41dffae7; `roles/galaxy/` installed content must remain untracked).
- No rewriting mda internals, no custom roles, no fork. No removal/touch of existing repo services (traefik, mash services, monitoring).
- No committing: `vault.yml`, `matrix_vault.yml`, `vault-password`, `roles/galaxy/**`.
- No changes to `.github/workflows/lint.yml` behavior beyond the vault-sample guard addition; existing checks must stay green.

## Verification strategy
> Zero human intervention - all verification is agent-executed.
- Test decision: tests-after (config-as-code; no unit framework) — verification = lint gates + parse checks + content assertions, all local.
- Local gates (must pass, run from `ansible/`): `yamllint --strict .` (with vendor/ excluded), `ansible-lint --config-file .ansible-lint .` (vendor/ excluded), `ansible-playbook --syntax-check playbooks/matrix.yml` (parse-only; MUST NOT connect to homelab).
- Content assertions (grep/bash, per task): required keys present in `matrix_vars.yml`; `matrix_vault.yml.sample` contains placeholders and NO `$ANSIBLE_VAULT`; `.gitmodules` pins 41dffae7; `git status` of submodule clean; `matrix_deploy_enabled` guard exists in wrapper; ops stanzas carry the `when` guard.
- Hard negative assertions: no `ansible-playbook` invocation (other than `--syntax-check`) appears in the session command history / evidence; no file under `group_vars/all/` contains a real secret pattern.
- Evidence: `.omo/evidence/task-<N>-ansible-matrix-mda-vendor.txt` per task (lint output, assertion output, git submodule status).

## Execution strategy
### Parallel execution waves
> Target 5-8 todos per wave. Fewer than 3 (except the final) means you under-split.

**Wave 1 — Vendoring (T1, T2):** submodule add + pin; ansible.cfg roles_path; galaxy role install; .gitignore entry.
**Wave 2 — Vars (T3, T4):** `matrix_vars.yml` + `matrix_vault.yml.sample` (parallelizable within the wave).
**Wave 3 — Playbook (T5):** wrapper `playbooks/matrix.yml` with guard (depends T1, T2).
**Wave 4 — Ops (T6, T7, T8):** health/backup/update stanzas (depends T3 var names; parallelizable within the wave).
**Wave 5 — CI + Docs (T9, T10):** lint excludes + CI vault-sample guard; README. (depends all prior).

### Dependency matrix
| Todo | Depends on | Blocks | Can parallelize with |
| --- | --- | --- | --- |
| T1 submodule+pin | — | T2, T3, T5, T6, T7, T8, T9 | — |
| T2 roles_path+install+gitignore | T1 | T5, T9 | — |
| T3 matrix_vars.yml | T1 | T6, T7, T8, T9, T10 | T4 |
| T4 vault sample | T1 | T9, T10 | T3 |
| T5 wrapper playbook | T1, T2 | T8, T9 | T6, T7 |
| T6 health stanza | T3 | T9 | T5, T7, T8 |
| T7 backup stanza | T3 | T9 | T5, T6, T8 |
| T8 update stanza | T3, T5 | T9 | T5, T6, T7 |
| T9 CI gates | T1, T2, T3, T4, T5, T6, T7, T8 | T10 | — |
| T10 README | T9 | — | — |

## Todos
> Implementation + Test = ONE todo. Never separate.
<!-- APPEND TASK BATCHES BELOW THIS LINE WITH edit/apply_patch - never rewrite the headers above. -->
- [x] 1. T1: Add `ansible/vendor/matrix-docker-ansible-deploy` as git submodule pinned to 41dffae7
  What to do / Must NOT do: Run `git submodule add https://github.com/spantaleev/matrix-docker-ansible-deploy.git ansible/vendor/matrix-docker-ansible-deploy` from repo root, then `git -C ansible/vendor/matrix-docker-ansible-deploy checkout 41dffae7a06783dbb840a9ef2be869ee64a40630`. Confirm `.gitmodules` gains the entry with `url = https://github.com/spantaleev/matrix-docker-ansible-deploy.git` (https, NOT ssh — CI uses `submodules: 'recursive'`). Must NOT modify any file inside the submodule. Must NOT use the local tarball `/home/izyabretatel/gits/schweigstruktur/matrix-docker-ansible-deploy-master/` as the source (it is NOT a git repo — `git -C` fails; it exists only as a read-only content reference). Do NOT commit yet (commit per wave at the end).
  Parallelization: Wave 1 | Blocked by: — | Blocks: T2, T3, T5, T6, T7, T8, T9
  References (executor has NO interview context - be exhaustive):
  - Upstream: `https://github.com/spantaleev/matrix-docker-ansible-deploy.git` — verified `git ls-remote` HEAD = `41dffae7a06783dbb840a9ef2be869ee64a40630`, `--tags` EMPTY (no tags upstream; commit pin is the only option).
  - Existing submodule style: repo `.gitmodules` (mash-playbook entry).
  - Local reference tarball: `/home/izyabretatel/gits/schweigstruktur/matrix-docker-ansible-deploy-master/` (setup.yml, justfile, requirements.yml, ansible.cfg, .gitignore — content reference only).
  Acceptance criteria (agent-executable): `git -C ansible/vendor/matrix-docker-ansible-deploy rev-parse HEAD` == `41dffae7a06783dbb840a9ef2be869ee64a40630`; `.gitmodules` contains the entry; `git -C ansible/vendor/matrix-docker-ansible-deploy status --porcelain` is empty (pristine).
  QA scenarios (name the exact tool + invocation): happy — commands above succeed; failure — `git submodule add` must not be pointed at the tarball path; Evidence .omo/evidence/task-1-ansible-matrix-mda-vendor.txt (rev-parse + gitmodules grep + status).
  Commit: Y | `feat(ansible): vendor matrix-docker-ansible-deploy submodule (pinned 41dffae7)`

- [x] 2. T2: Extend ansible.cfg roles_path + install Galaxy roles + gitignore matrix_vault.yml
  What to do / Must NOT do: (a) Edit `ansible/ansible.cfg` line 16 `roles_path` to append `:vendor/matrix-docker-ansible-deploy/roles` (existing value: `roles:vendor/ssh-rtg/ansible/roles:vendor/mash-playbook/roles:vendor/devture`). (b) Run the mda-idiomatic role install from `ansible/` dir: `ansible-galaxy install -r vendor/matrix-docker-ansible-deploy/requirements.yml -p vendor/matrix-docker-ansible-deploy/roles/galaxy/ --force` (this is exactly mda's own `justfile` `roles:` target minus agru: `rm -rf roles/galaxy && ansible-galaxy install -r requirements.yml -p roles/galaxy/ --force`; roles land in `roles/galaxy/` which mda's own `.gitignore` excludes — submodule stays clean; role prefixes in setup.yml are `galaxy/<name>` and `custom/<name>`, resolving via the roles_path entry). (c) Append `group_vars/all/matrix_vault.yml` to `ansible/.gitignore` (already contains `group_vars/all/vault.yml` and `vault-password`). Must NOT run any other ansible command. Must NOT install roles anywhere else. Collections: NO change — mda `collections/requirements.yml` requires only community.general + community.docker, both already in `ansible/requirements.yml`.
  Parallelization: Wave 1 | Blocked by: T1 | Blocks: T5, T9
  References (executor has NO interview context - be exhaustive):
  - `ansible/ansible.cfg:16` — roles_path line to extend.
  - mda `justfile` lines 10-21 — `roles:` target (the exact `ansible-galaxy install -r requirements.yml -p roles/galaxy/ --force` command).
  - mda `.gitignore` — `/roles/galaxy/*` (role content stays untracked).
  - mda `setup.yml` lines 1-6 — `hosts: "{{ target if target is defined else 'matrix_servers' }}"`; role prefixes `galaxy/` and `custom/`.
  - `ansible/requirements.yml` — collections already superset of mda needs.
  - `ansible/.gitignore` — existing vault ignores to mirror.
  Acceptance criteria (agent-executable): `grep roles_path ansible/ansible.cfg` includes `vendor/matrix-docker-ansible-deploy/roles`; `ls ansible/vendor/matrix-docker-ansible-deploy/roles/galaxy/` shows installed roles (e.g. `playbook_help`, `docker`, `auxiliary`); `git -C ansible/vendor/matrix-docker-ansible-deploy status --porcelain` is STILL empty (galaxy ignored); `grep matrix_vault ansible/.gitignore` matches.
  QA scenarios: happy — role install exits 0 and dir populated; failure — if `ansible-galaxy` errors (offline/network), the task FAILS the wave gate: do not fake the dir; evidence log captures output. Evidence .omo/evidence/task-2-ansible-matrix-mda-vendor.txt.
  Commit: Y | `feat(ansible): add mda roles_path + galaxy role install + vault gitignore`

- [x] 3. T3: Write `ansible/group_vars/all/matrix_vars.yml` (non-secret Matrix config)
  What to do / Must NOT do: Create `ansible/group_vars/all/matrix_vars.yml` mirroring the style of `mash_vars.yml` (flat vars, no secrets, YAML comments explaining each block). Content is evidence-derived from the LIVE stack (reference only — do NOT connect to the host; use the evidence captured in the planning phase, see References): domain `zeitoven.ru`; components enabled: synapse v1.144.0 (image `ghcr.io/element-hq/synapse:v1.144.0`), Matrix Authentication Service 1.8.0, valkey 9.0.1-alpine (redis implementation), postgres 18.1-alpine, element-web v1.12.7, hookshot 7.2.0, baibot v1.12.0, exim-relay 4.98.1, appservice-double-puppet (registration.yml mounted), reverse-proxy-companion nginx (mounts `/matrix/synapse/reverse-proxy-companion/{nginx.conf,conf.d}`), traefik-certs-dumper v2.10.0; worker topology: 13 synapse worker containers + main synapse (worker types from live evidence — generic_worker/synchronization/federation/background etc. as captured); networks: matrix-homeserver, matrix-postgres, matrix-valkey, matrix-exim-relay, plus join to the shared `traefik` network; paths under `/matrix/` (root-owned — noted in comments that repo-only means no access needed now); external reverse proxy mode: `matrix_playbook_reverse_proxy_type: external`, `matrix_ssl_retrieval_method: none` (certs handled by traefik + certs-dumper), companion nginx enabled. Map every live component to its mda variable name by consulting the mda role defaults in the vendored submodule (`ansible/vendor/matrix-docker-ansible-deploy/roles/custom/matrix-*/defaults/main.yml` and `roles/galaxy/*/defaults`) — this is the authoritative naming source; if a live component has no mda toggle, note it in a comment. Add `matrix_deploy_enabled: false` (the global inertness guard used by wrapper + ops stanzas). Must NOT include any secret (no passwords, tokens, shared secrets, registration shared_secret). Must NOT include the `target` var (passed via -e / wrapper vars).
  Parallelization: Wave 2 | Blocked by: T1 | Blocks: T6, T7, T8, T9, T10
  References (executor has NO interview context - be exhaustive):
  - Evidence ledger (planning phase): `.omo/drafts/ansible-matrix-mda-vendor.md` — sections "Topology ledger" C1-C6 (containers/images/bind-mounts/systemd units/networks).
  - `ansible/group_vars/all/mash_vars.yml` — style template (non-secret group vars).
  - mda defaults for var names: `ansible/vendor/matrix-docker-ansible-deploy/roles/custom/matrix-base/defaults/main.yml`, `roles/custom/matrix-synapse/defaults/main.yml`, `roles/custom/matrix-authentication-service/`, `roles/custom/matrix-element/` (or element-web), `roles/custom/matrix-bridge-hookshot/`, `roles/custom/matrix-bot-baibot/`, `roles/custom/matrix-exim-relay/` etc. (post-install, in `roles/galaxy/` too).
  - README services table (Matrix row: "Synapse + Element + Sliding Sync + bridges").
  Acceptance criteria (agent-executable): yamllint-clean; `grep -E "matrix_domain: zeitoven.ru|matrix_deploy_enabled: false|matrix_playbook_reverse_proxy_type: external|matrix_ssl_retrieval_method: none" ansible/group_vars/all/matrix_vars.yml` all match; file contains NO line matching `(password|secret|token|shared_secret)\s*:` with a non-placeholder value; every var name exists in mda role defaults (spot-check 10 names via grep against vendor defaults).
  QA scenarios: happy — yamllint passes; failure — a secret-looking key present → task fails. Evidence .omo/evidence/task-3-ansible-matrix-mda-vendor.txt.
  Commit: Y | `feat(ansible): add matrix_vars.yml (mda config, non-secret)`

- [x] 4. T4: Write `ansible/group_vars/all/matrix_vault.yml.sample` with placeholders only
  What to do / Must NOT do: Create `ansible/group_vars/all/matrix_vault.yml.sample` mirroring the structure/format of `mash_vault.yml.sample` (which is the repo's existing non-secret vault template). All values are PLACEHOLDERS (`CHANGE_ME`, empty strings with explanatory comments) — e.g. `matrix_synapse_registration_shared_secret: "CHANGE_ME"`, `matrix_authentication_service_...`, `matrix_postgres_connection_password`, `matrix_hookshot_...`, `matrix_bot_baibot_...`, `matrix_exim_relay_...`, `matrix_appservice_double_puppet_...`, any admin/registration tokens. Must NOT contain real secrets, must NOT contain `$ANSIBLE_VAULT` ciphertext (CI "Validate vault sample" step fails on that pattern). Do NOT create the real `matrix_vault.yml` (D6: fresh secrets at future deploy). Must NOT read `/matrix/` on the live host for secret values.
  Parallelization: Wave 2 | Blocked by: T1 | Blocks: T9, T10
  References (executor has NO interview context - be exhaustive):
  - `ansible/group_vars/all/mash_vault.yml.sample` — format template.
  - `ansible/group_vars/all/mash_vars.yml` + mda role defaults (same sources as T3) — to enumerate which secrets exist per component.
  - `.github/workflows/lint.yml` — existing "Validate vault sample" step (pattern: `grep -q '^\$ANSIBLE_VAULT' ... && exit 1`).
  Acceptance criteria (agent-executable): file exists; `grep -c '\$ANSIBLE_VAULT' ansible/group_vars/all/matrix_vault.yml.sample` == 0; every non-comment line's value contains CHANGE_ME or is empty; yamllint-clean.
  QA scenarios: happy — CI-style grep passes; failure — any line that looks like a real secret → fail. Evidence .omo/evidence/task-4-ansible-matrix-mda-vendor.txt.
  Commit: Y | `feat(ansible): add matrix_vault.yml.sample (placeholders only)`

- [x] 5. T5: Write wrapper playbook `ansible/playbooks/matrix.yml` with inertness guard
  What to do / Must NOT do: Create `ansible/playbooks/matrix.yml` with TWO plays: (1) guard play — `hosts: localhost`, `gather_facts: false`, task `fail` with clear message when `matrix_deploy_enabled | default(false) | bool` is falsy; (2) `import_playbook: ../vendor/matrix-docker-ansible-deploy/setup.yml` with `vars: { target: homelab }` (satisfies setup.yml `hosts: "{{ target if target is defined else 'matrix_servers' }}"` against the repo inventory host `homelab`). Must NOT run this playbook. Verify parse-only: `ansible-playbook --syntax-check playbooks/matrix.yml` from `ansible/` (this must NOT connect to any host — syntax-check is parse-only; if it errors on missing roles, that is a T2 regression, not an execution). Must NOT add tags directly to the import (mda setup.yml owns its tags: setup-all, install-all, start, stop, etc. — pass-through via CLI works through import_playbook). Must NOT modify setup.yml.
  Parallelization: Wave 3 | Blocked by: T1, T2 | Blocks: T8, T9
  References (executor has NO interview context - be exhaustive):
  - `ansible/vendor/matrix-docker-ansible-deploy/setup.yml` lines 1-6 (hosts template), and its tag structure.
  - `ansible/inventories/production/hosts.yml` (host `homelab`, `ansible_connection: local`).
  - `ansible/playbooks/deploy.yml` — repo playbook style reference.
  Acceptance criteria (agent-executable): file exists; contains `import_playbook: ../vendor/matrix-docker-ansible-deploy/setup.yml` and `target: homelab` and `matrix_deploy_enabled` guard; `ansible-playbook --syntax-check playbooks/matrix.yml` exits 0 WITHOUT connecting (verify no "connecting to host" line in output).
  QA scenarios: happy — syntax-check 0; failure — syntax-check errors → check T2 roles_path/galaxy install first. Evidence .omo/evidence/task-5-ansible-matrix-mda-vendor.txt.
  Commit: Y | `feat(ansible): add guarded matrix wrapper playbook`

- [x] 6. T6: Add guarded Matrix health stanza to `ansible/playbooks/health.yml`
  What to do / Must NOT do: Extend `ansible/playbooks/health.yml` with a Matrix section: a task block gated by `when: matrix_deploy_enabled | default(false) | bool` that checks the 16 mda containers (from T3 evidence: synapse + 13 workers, mas, valkey, postgres, element, hookshot, baibot, exim-relay, reverse-proxy-companion, certs-dumper) via the existing repo health-check pattern (look at how other services are checked in health.yml and reuse the same module/style — likely community.docker `docker_container_info` or `docker_compose` status). Must NOT run the playbook. Must NOT change existing (non-matrix) health checks.
  Parallelization: Wave 4 | Blocked by: T3 | Blocks: T9
  References (executor has NO interview context - be exhaustive):
  - `ansible/playbooks/health.yml` — existing checks (8 services per prior refactor; reuse its exact check pattern).
  - `ansible/group_vars/all/matrix_vars.yml` (T3) — container/component list.
  - Live container names from draft ledger C1 (matrix-synapse-*, matrix-* container names as observed).
  Acceptance criteria (agent-executable): yamllint + ansible-lint clean; stanza contains `when: matrix_deploy_enabled | default(false) | bool`; every container name from the T3 component list appears in the stanza.
  QA scenarios: happy — lint passes; failure — lint errors on the new block → fix before wave close. Evidence .omo/evidence/task-6-ansible-matrix-mda-vendor.txt.
  Commit: Y | `feat(ansible): add matrix health stanza (guarded)`

- [x] 7. T7: Add guarded Matrix backup stanza to `ansible/playbooks/backup.yml`
  What to do / Must NOT do: Extend `ansible/playbooks/backup.yml` with a Matrix section gated by `when: matrix_deploy_enabled | default(false) | bool`: dump `matrix-postgres` via the existing backup pattern (docker exec pg_dump into the repo's dump dir — match how the existing `backup.yml` dumps other postgres DBs; follow the prior refactor's "no shell when a module exists" rule, use the same technique the existing dumps use). Do NOT invoke restic/remote for matrix in this plan; local dump only. Must NOT run the playbook.
  Parallelization: Wave 4 | Blocked by: T3 | Blocks: T9
  References (executor has NO interview context - be exhaustive):
  - `ansible/playbooks/backup.yml` — existing dump pattern to mirror (postgres dumps + restic `--tags remote`).
  - `ansible/group_vars/all/matrix_vars.yml` (T3) — matrix-postgres container/db names.
  Acceptance criteria (agent-executable): lint clean; stanza guarded by the `when`; pattern matches the existing dump technique (no new ad-hoc technique invented).
  QA scenarios: happy — lint + assertions pass; failure — if the existing backup.yml uses command/shell, reuse exactly; do not introduce a new module class without matching existing style. Evidence .omo/evidence/task-7-ansible-matrix-mda-vendor.txt.
  Commit: Y | `feat(ansible): add matrix backup stanza (guarded)`

- [x] 8. T8: Add guarded Matrix update stanza to `ansible/playbooks/update.yml`
  What to do / Must NOT do: Extend `ansible/playbooks/update.yml` with a Matrix section gated by `when: matrix_deploy_enabled | default(false) | bool`: update matrix images via the wrapper (`include_playbook: ../playbooks/matrix.yml` is NOT valid for runtime — instead use an `ansible.builtin.import_playbook`-style approach consistent with update.yml's existing structure, OR document the one-liner command in a comment: `ansible-playbook playbooks/matrix.yml -e matrix_deploy_enabled=true -e target=homelab --tags install-all`). Match how update.yml currently updates other stacks (image pull + restart pattern). Must NOT run the playbook.
  Parallelization: Wave 4 | Blocked by: T3, T5 | Blocks: T9
  References (executor has NO interview context - be exhaustive):
  - `ansible/playbooks/update.yml` — existing per-stack update pattern (10 stacks).
  - `ansible/playbooks/matrix.yml` (T5) — wrapper with guard + target var.
  Acceptance criteria (agent-executable): lint clean; stanza guarded; the documented update command appears verbatim in a comment; structure consistent with existing update.yml sections.
  QA scenarios: happy — lint + parse pass; failure — if including a playbook at runtime breaks update.yml's structure, fall back to the documented command comment only. Evidence .omo/evidence/task-8-ansible-matrix-mda-vendor.txt.
  Commit: Y | `feat(ansible): add matrix update stanza (guarded)`

- [x] 9. T9: CI gates — lint excludes for vendor/, vault-sample guard for matrix_vault.yml.sample, full gate run
  What to do / Must NOT do: (a) `ansible/.ansible-lint` `exclude_paths:` — add `vendor/` (currently only `.git/`, `.github/`, `extras/`; mda ships ~200 Galaxy roles whose YAML would fail ansible-lint en masse). (b) yamllint — add `vendor/` to the `ignore:` list in `ansible/.yamllint` (yamllint `--strict .` in CI walks all subdirs). (c) `.github/workflows/lint.yml` — extend the "Validate vault sample" step to also `grep -q '^\$ANSIBLE_VAULT' group_vars/all/matrix_vault.yml.sample && exit 1` (mirror existing vault.yml.sample check). Must NOT change any other CI behavior. Then run the full local gate set from `ansible/`: `yamllint --strict .`, `ansible-lint --config-file .ansible-lint .`, `ansible-playbook --syntax-check playbooks/*.yml` (all parse-only). Record outputs as evidence. Must NOT execute any playbook for real.
  Parallelization: Wave 5 | Blocked by: T1, T2, T3, T4, T5, T6, T7, T8 | Blocks: T10
  References (executor has NO interview context - be exhaustive):
  - `ansible/.ansible-lint` — exclude_paths block.
  - `ansible/.yamllint` — rules; add ignore list.
  - `.github/workflows/lint.yml` — "Validate vault sample" step (grep pattern to mirror).
  - `Makefile` `lint` target (pre-commit + ansible-lint + yamllint + shellcheck) — final local gate.
  Acceptance criteria (agent-executable): `grep vendor/ ansible/.ansible-lint` and `grep vendor/ ansible/.yamllint` match; CI yaml has the matrix_vault.yml.sample guard; `yamllint --strict .` exits 0; `ansible-lint --config-file .ansible-lint .` exits 0; `for pb in playbooks/*.yml; do ansible-playbook --syntax-check $pb; done` all exit 0.
  QA scenarios: happy — all gates green; failure — if ansible-lint still walks vendor despite excludes (config-key mismatch), fix the exclude syntax (verify `exclude_paths` key name vs `skip_list`), never by deleting gates. Evidence .omo/evidence/task-9-ansible-matrix-mda-vendor.txt (all three gate outputs).
  Commit: Y | `chore(ansible): exclude vendor from linters + guard matrix vault sample`

- [x] 10. T10: README — Matrix row update + future-deployment section
  What to do / Must NOT do: In `README.md`: (a) update the Services table Matrix row to reflect mda-based deployment ("Matrix (Synapse + Element + bridges) via matrix-docker-ansible-deploy submodule"); (b) add a "Matrix (mda) — future deployment" section documenting the exact future-run sequence: `git submodule update --init --recursive`; role install command from T2; `cp group_vars/all/matrix_vault.yml.sample group_vars/all/matrix_vault.yml` + fill secrets at deploy time; deploy: `ansible-playbook playbooks/matrix.yml -e matrix_deploy_enabled=true -e target=homelab --tags setup-all` (and `install-all`); update/backup/health usage from T6-T8; note the repo-only stance (nothing runs until an explicit future deploy). Must NOT invent commands; every command must match T1-T8 artifacts. Must NOT touch other README sections.
  Parallelization: Wave 5 | Blocked by: T9 | Blocks: —
  References (executor has NO interview context - be exhaustive):
  - `README.md` — Services table (Matrix row), Tags table (`communication` tag row), Quick Start, Project Structure.
  - Artifacts from T2, T5, T6, T7, T8 (exact commands).
  Acceptance criteria (agent-executable): README contains the section; every command string in it appears verbatim in the referenced artifact or its evidence; no command contains `--check` or any live execution wording; `make lint` still green.
  QA scenarios: happy — README renders + gates green; failure — a command in README that doesn't match artifacts → fix README, not artifacts. Evidence .omo/evidence/task-10-ansible-matrix-mda-vendor.txt.
  Commit: Y | `docs(ansible): document matrix (mda) future deployment`

## Final verification wave
> Runs in parallel after ALL todos. ALL must APPROVE. Surface results and wait for the user's explicit okay before declaring complete.
- [x] F1. Plan compliance audit — every todo checked against its acceptance criteria; evidence files exist for all 10; no todo left unchecked.
- [x] F2. Code quality review — full gate set re-run from clean state (`make lint` + syntax-check loop); submodule still pristine at 41dffae7; no secrets in tree (`gitleaks`/detect-private-key via pre-commit); no `$ANSIBLE_VAULT` in any .sample.
- [x] F3. Real manual QA — verify guard: `ansible-playbook playbooks/matrix.yml --syntax-check` OK but a REAL run attempt (in a safe, non-homelab context or `--list-tasks` only) fails fast at the guard when `matrix_deploy_enabled` is unset; verify `ansible-lint` does not descend into vendor/; verify `git -C vendor/matrix-docker-ansible-deploy status` clean.
- [x] F4. Scope fidelity — D5/D6 honored: no evidence of any command executed against homelab (audit command history / evidence logs for any non-`--syntax-check` ansible-playbook invocation); no real secrets created; no submodule files modified; existing repo services untouched.

## Commit strategy
- One conventional commit per task (messages specified in each todo), applied to the current branch (repo convention: direct commits to default branch `main` with `feat(ansible):`/`chore(ansible):`/`docs(ansible):` prefixes — see history: `4d86620`, `e1d5b55`, `b2e1400`).
- The submodule pointer commit (T1) must reference 41dffae7 in `.gitmodules`/gitlink; the galaxy role install (T2) must NOT produce any committed content (git-ignored).
- NEVER commit: `vault-password`, `group_vars/all/vault.yml`, `group_vars/all/matrix_vault.yml`, `roles/galaxy/**`, submodule-internal changes.
- Do NOT push until the final verification wave approves; then push with the user's explicit okay.

## Success criteria
- Submodule `ansible/vendor/matrix-docker-ansible-deploy` present, pristine, pinned at `41dffae7a06783dbb840a9ef2be869ee64a40630`; `.gitmodules` entry with https URL.
- `ansible/group_vars/all/matrix_vars.yml` describes the full live topology (domain, 16 components + 13 workers, networks, external traefik, certs-dumper/companion) with zero secrets; `matrix_vault.yml.sample` placeholders-only; real vault NOT created.
- `ansible/playbooks/matrix.yml` wrapper imports mda setup.yml with `target=homelab` and fails fast unless `matrix_deploy_enabled=true`; never invoked.
- health/backup/update carry guarded matrix stanzas; CI excludes `vendor/` and guards the matrix vault sample; README documents the future-deploy runbook.
- All gates green: yamllint --strict, ansible-lint (vendor-excluded), per-playbook syntax-check, make lint.
- D5/D6 honored: zero execution against homelab in this plan; repo is a self-contained, decision-complete source of truth for a future deployment.
