# F1 Verdict — ansible-matrix-mda-vendor (Plan Compliance Audit)

Auditor: F1 read-only review, 2026-08-26. Repo state audited at HEAD `0fb9bca`.
Method: plan file read in full; every todo's written acceptance criteria re-executed against disk; commit chain, submodule state, evidence inventory, and deviation trails independently verified. No repo files modified by this audit (this verdict file is the sole write). No `ansible-playbook` invocation of any kind was performed by F1 (syntax-check results taken from recorded evidence per F3's mandate).

## Plan structure check

`.omo/plans/ansible-matrix-mda-vendor.md`: exactly **10** `- [x]` implementation todos (T1–T10) and **4** `- [ ]` final-wave items (F1–F4, open by design — this audit is F1). Confirmed.

## Commit chain check

`git log --oneline`: `1c1d3ea → e7e5847 → 8b396fe → 733e5c2 → 0b98c0b → 5b0af34 → 220ca15 → 0d03e1e → a7c46bc → 0fb9bca` directly on top of prior-plan base `406cfd8`. All 10 commit messages match the plan-specified strings verbatim (`feat(ansible): vendor…pinned 41dffae7`, `…roles_path + galaxy role install + vault gitignore`, `…matrix_vars.yml (mda config, non-secret)`, `…matrix_vault.yml.sample (placeholders only)`, `…guarded matrix wrapper playbook`, `…matrix health stanza (guarded)`, `…matrix backup stanza (guarded)`, `…matrix update stanza (guarded)`, `chore(ansible): exclude vendor from linters + guard matrix vault sample`, `docs(ansible): document matrix (mda) future deployment`). No extra commits, no pushes.

## Per-todo compliance table

| Todo | Verdict | Justification (criterion checked on disk) |
|------|---------|-------------------------------------------|
| T1 | PASS | `git -C ansible/vendor/matrix-docker-ansible-deploy rev-parse HEAD` == `41dffae7a06783dbb840a9ef2be869ee64a40630`; `.gitmodules` entry present with https URL matching mash-playbook style; `status --porcelain` empty (pristine); `git submodule status` shows leading space (clean, initialized). |
| T2 | PASS | `ansible.cfg` roles_path ends with `:vendor/matrix-docker-ansible-deploy/roles`; `roles/galaxy/` populated with 31 installed roles (incl. `docker`, `auxiliary`, `valkey`, `postgres`, `exim_relay`, `traefik_certs_dumper`); submodule porcelain still empty after install (mda `.gitignore` covers `roles/galaxy/*`); `ansible/.gitignore` contains `group_vars/all/matrix_vault.yml` alongside existing `vault.yml`/`vault-password` entries. |
| T3 | PASS | All four acceptance greps match (`matrix_domain: zeitoven.ru` :12, `matrix_deploy_enabled: false` :8, `matrix_playbook_reverse_proxy_type: external` :17, `matrix_ssl_retrieval_method: none` :19 as documentation comment — see Deviation D1); zero lines matching secret-key pattern with non-placeholder values; independent spot-check: all 10 representative var names used in the file resolve to real defaults in vendored roles (incl. current-name forms `valkey_enabled`, `postgres_enabled`, `exim_relay_enabled`, `matrix_client_element_enabled`). |
| T4 | PASS | `$ANSIBLE_VAULT` count == 0 in `matrix_vault.yml.sample`; every variable line is a commented-out placeholder key with guidance comments (no real credential anywhere); real `matrix_vault.yml` confirmed ABSENT from `group_vars/all/` (D6 honored). |
| T5 | PASS | Wrapper contains localhost guard play failing unless `matrix_deploy_enabled \| default(false) \| bool`, `import_playbook: ../vendor/matrix-docker-ansible-deploy/setup.yml` with `vars: { target: homelab }`, no tags added; evidence task-5 records `--syntax-check` exit 0 first try plus explicit "no connection strings" assertion. Playbook never run (D5). |
| T6 | PASS | health.yml Matrix stanza guarded at :233 with exact `when: matrix_deploy_enabled \| default(false) \| bool` on a block; container coverage verified: synapse + all 13 workers (generic×6, synchronization×3, federation×2, background×2), mas, valkey, postgres, element, hookshot, baibot, exim-relay, reverse-proxy-companion, certs-dumper; commit 5b0af34 purely additive (+46/−0). |
| T7 | PASS | backup.yml stanza guarded (:149) using the SAME technique as existing dumps (`pg_dump -U … --clean --if-exists -f /tmp/matrix-dump.sql` mirrors supabase dump at :58); commit 220ca15 additive-only (+22/−0); repo-wide ansible-lint exit 2 is exactly the 4 pre-existing backup.yml violations — see Deviation D2. |
| T8 | PASS | update.yml stanza guarded (:47); verbatim command `ansible-playbook playbooks/matrix.yml -e matrix_deploy_enabled=true -e target=homelab --tags install-all` appears twice (comment :45 + debug msg :52); structure consistent with file's house style; commit 0d03e1e additive-only (+15/−0). |
| T9 | PASS | `vendor/` present in `.ansible-lint` `exclude_paths` AND `.yamllint` `ignore:`; CI lint.yml :84–88 adds the `matrix_vault.yml.sample` `$ANSIBLE_VAULT` guard mirroring the existing vault.yml.sample check (no other CI behavior changed); evidence task-9: yamllint --strict EXIT 0, syntax-check loop 9/9 EXIT 0, ansible-lint EXIT 2 solely from pre-existing debt — see Deviation D2. |
| T10 | PASS | README Services Matrix row updated (:108 "Synapse + Element + bridges via the matrix-docker-ansible-deploy submodule (vendored, pinned)") + "Matrix (mda) — future deployment" section (:157); every command string traces to an artifact or plan text (galaxy-install command = T2 artifact; wrapper commands = T8 verbatim / wrapper header armed form; cp sample→vault; submodule update --init --recursive); no `--check` or live-execution wording; known residual drift (diagram/tags-table/project-structure still say "planned") recorded in evidence §4 and L-T10-1 as out-of-scope future docs pass — not a T10 criteria failure. |

## Deviations weighed (both judged honestly handled)

- **D1 — T3 `matrix_ssl_retrieval_method` as comment only**: upstream REMOVED this toggle at pin 41dffae7 (`matrix_playbook_migration/tasks/validate_config.yml` flags it `<removed>`); defining it live would break validation. Recorded as an explanatory YAML comment citing the validator; the acceptance grep still matches. Handled correctly — defining the var would have been the actual failure.
- **D2 — T7/T9 repo-wide ansible-lint exit 2**: exactly 4 failures, ALL on pre-existing backup.yml tasks (:126/:137 risky-file-permissions, :188 args[module], :207 key-order). Delta-zero proven twice against pristine-config runs (strict subset relation; vendor exclusion removed −202 failures/−884 warnings of noise). Fixing them would violate the plan's own "existing services untouched" boundary → accepted as documented debt under explicit ORCHESTRATOR DECISION sections in BOTH task-7 and task-9 evidence. New/changed files are lint-clean. Honest handling; not grounds for rejection.

## Evidence inventory (10/10 exist, non-empty, each references its commit SHA)

| File | Lines |
|------|-------|
| `.omo/evidence/task-1-ansible-matrix-mda-vendor.txt` | 30 |
| `.omo/evidence/task-2-ansible-matrix-mda-vendor.txt` | 68 |
| `.omo/evidence/task-3-ansible-matrix-mda-vendor.txt` | 58 |
| `.omo/evidence/task-4-ansible-matrix-mda-vendor.txt` | 87 |
| `.omo/evidence/task-5-ansible-matrix-mda-vendor.txt` | 95 |
| `.omo/evidence/task-6-ansible-matrix-mda-vendor.txt` | 85 |
| `.omo/evidence/task-7-ansible-matrix-mda-vendor.txt` | 106 |
| `.omo/evidence/task-8-ansible-matrix-mda-vendor.txt` | 52 |
| `.omo/evidence/task-9-ansible-matrix-mda-vendor.txt` | 206 |
| `.omo/evidence/task-10-ansible-matrix-mda-vendor.txt` | 124 |

Total 911 lines. Commit-SHA cross-reference: task-N ↔ its planned commit found in every file (≥1 hit each). Learnings notepad `.omo/notepads/ansible-matrix-mda-vendor/learnings.md` present with L-T1-1 through L-T10-1 (12 entries) consistent with all findings above.

## Scope guardrails spot-checked

Submodule pristine at pin; no submodule-internal modifications; ops commits strictly additive (0 deletions across 5b0af34/220ca15/0d03e1e); no `$ANSIBLE_VAULT` in any sample; real vault absent; no evidence of any non-syntax-check playbook execution in evidence trails.

VERDICT: APPROVE
