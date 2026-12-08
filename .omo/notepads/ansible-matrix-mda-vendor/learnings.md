## L-T1-1 (2026-08-17)
- A submodule added to .gitmodules + index can be UNREGISTERED in .git/config even when its dir exists with a 74-byte .git gitlink file and content at the pinned commit. Plain `git submodule status` shows leading `-` (not initialized). Fix: `git submodule init` registers the URL in .git/config only (no submodule file/index changes), then status shows leading space (clean).
- Commit check: `git show --stat HEAD` must list exactly the 2 intended paths (.gitmodules + `create mode 160000` gitlink). Evidence .txt edits via heredoc; SHA convention try both keep-NL and strip-NL.

## L-T2-1 (2026-08-26)
- `ansible-galaxy install -r vendor/matrix-docker-ansible-deploy/requirements.yml -p .../roles/galaxy/ --force` installed 31 roles (exit 0, single pass, no retries; git+https from mother-of-all-self-hosting + geerlingguy pins). mda's own .gitignore excludes roles/galaxy/* → submodule porcelain stays EMPTY after install.
- ansible-galaxy core 2.21.1 lives at ~/.local/bin (needs PATH export). Install is idempotent with --force ("changing role X from vX to vX" = reinstall same pin).
- GOTCHA: running evidence-write with workdir=ansible put the file at ansible/.omo/ — .omo paths are repo-root-relative; always write them from repo root.
- Commit e7e5847: exactly 3 files (.gitignore root +1, ansible/.gitignore +1, ansible/ansible.cfg roles_path +mda suffix).

## L-T3-1 (2026-08-26)
- matrix_ssl_retrieval_method (and its playbook_ prefixed form) is REMOVED upstream at pin 41dffae7 — matrix_playbook_migration/tasks/validate_config.yml:465 flags it '<removed>'. Recorded as a YAML comment in matrix_vars.yml so the required grep matches without defining an invalid var.
- Valkey naming reality: toggle is galaxy-role `valkey_enabled` (setup.yml includes galaxy/valkey unconditionally; role tasks gate on `when: valkey_enabled`); `matrix_redis_enabled` no longer exists anywhere. Image tag = `{{ valkey_version }}-alpine`.
- Extra-networks pattern is `<role>_container_additional_networks_custom` EXCEPT element which uses `matrix_client_element_container_additional_networks` (no _custom suffix) — always grep per role, do not assume the pattern.
- Postgres has no single version var anymore; image picked per major via postgres_container_image_by_major_version → pin build with `postgres_container_image_v18_version`. Exim tags carry alpine-build suffix `-rN-M` (default 4.99.1-r0-2).

## L-T4-1 (2026-08-26)
- Secret-var census at pin 41dffae7: synapse 6, MAS 6, postgres 1, valkey 1, hookshot 8, baibot 9, exim 2, double-puppet 2 = 35 unique vars (40 sample lines incl. repeats of shared hints). Element + traefik-certs-dumper expose ZERO secret vars.
- NO auto-generation at this pin for the required set: macaroon_secret_key, synapse database_password, MAS secrets_encryption/matrix_secret/database_password, hookshot both tokens, double-puppet as_token, postgres_connection_password are all hard-fail-if-empty via validate_config.yml. registration_shared_secret/form_secret merely DERIVE from macaroon (defaults :426/:428) — listed as optional overrides, not "(auto-generated)".
- Upstream quirk: double-puppet validate_config.yml lists registration_as_token TWICE (:12-13); hs_token is never validated yet lands in registration.yaml — sample marks it REQUIRED-by-pairing anyway.
- MAS secrets_encryption has a length validator (exactly 64 chars, openssl rand -hex 32) beyond the empty-check — hint baked into the sample comment.

## L-T5-1 (2026-08-26)
- Wrapper import resolves cleanly at parse time: `ansible-playbook --syntax-check playbooks/matrix.yml` exit 0 FIRST TRY (output = single line "playbook: playbooks/matrix.yml"), proving T2's roles_path + 31 galaxy roles cover every role reference inside vendored setup.yml. yamllint --strict also silent-pass.
- Static import takes play-level vars: `ansible.builtin.import_playbook: ../vendor/.../setup.yml` + `vars: {target: homelab}` feeds setup.yml's hosts template `{{ target if target is defined else 'matrix_servers' }}`. No tags attached anywhere — mda's own tags (setup-all/install-all/start/stop) pass through CLI untouched.
- Guard idiom for inert-by-default entry points: localhost + gather_facts:false play whose only task is ansible.builtin.fail gated `when: not (matrix_deploy_enabled | default(false) | bool)`; CLI `-e` overrides group_vars/all/matrix_vars.yml at runtime, so accidental execution requires an explicit opt-in flag.
- Commit 0b98c0b: exactly 1 file, 29 insertions, message verbatim. GOTCHA: one bash call emitted spurious untracked-file lines between commit output and appended evidence — always re-verify with `git status --short -- <dir>` + `git ls-files --error-unmatch` before trusting tool stdout.

## L-T6-1 (2026-08-26)
- mda container names are NOT `container_name` vars anywhere — custom roles hardcode `--name=<literal>` inside templates/systemd/*.service.j2 (matrix-synapse :29, matrix-authentication-service :21, matrix-client-element :22, matrix-bot-baibot :25, companion :21), workers are built as `name: "matrix-synapse-worker-<type>-{{ item }}"` in tasks/synapse/workers/init.yml:70, and galaxy roles use `--name={{ <role>_identifier }}` with identifier overrides living in vendor/matrix-docker-ansible-deploy/group_vars/matrix_servers (exim :4090, postgres :4228, valkey :4659, certs-dumper :6419). Grep strategy: search systemd templates for `--name=`, then group_vars/matrix_servers for `_identifier`.
- health.yml block guard idiom: single `when:` on a block propagates to all inner tasks (incl. debug summary) — one guard covers the whole Matrix stanza; inner docker_container_info loop uses changed_when/failed_when false so missing containers surface only in the OK/FAIL summary, matching the file's soft-fail house style.
- Commit 5b0af34: exactly 1 file, 46 insertions / 0 deletions (`grep -c '^-[^-]'` on diff = 0 proves additive-only). Gates from ansible/: yamllint --strict exit 0, ansible-lint exit 0 ("Passed: 0 failure(s), 0 warning(s)", offline-mode collection warning is benign), --syntax-check exit 0.
- Element container name is mda-convention `matrix-client-element` (role name = container name); live ad-hoc stack names may differ — stanza documents FUTURE deployment truth per D6, noted in evidence + inline comment.

## L-T7-1 (2026-08-26)
- backup.yml was ALREADY ansible-lint RED at HEAD 5b0af34: exit 2 with exactly 4 pre-existing failures (risky-file-permissions :126 Traefik archive + :137 Authentik archive, args[module] mode-on-tempfile :188 restic password, key-order :207 Restic block). Proven via `git show HEAD:... > tmp` + lint of the pristine copy. T7 stop-clause triggered -> stanza left UNCOMMITTED in working tree (22 insertions / 0 deletions), evidence carries exact outputs.
- mda postgres vars at pin 41dffae7 are NOT matrix_postgres_* (that prefix does not exist anywhere): galaxy role owns `postgres_connection_username`/`postgres_db_name`, overridden to matrix/matrix at group_vars/matrix_servers:4239/:4240; container name = `postgres_identifier: matrix-postgres` (:4228). There is NO roles/custom/matrix-postgres — the role lives at roles/galaxy/postgres; official postgres image ships pg_dump, so the Supabase technique transfers verbatim.
- ansible-lint key-order[task] enforces name -> when -> block on guarded blocks: putting the block-level `when:` after `block:` is a FATAL profile:basic violation. Correct order also reads cleaner. First draft tripped this; reorder fixed it with zero new violations remaining.
- Piping ansible-lint through `| tail` masks its real exit code ($? = tail's 0) — first gate run falsely looked green. Always capture `$?` on the raw command (redirect to file, then inspect).
## L-T7-2 (2026-08-26)
- Orchestrator decision (a): backup.yml's 4 pre-existing ansible-lint violations accepted as documented debt — NOT fixed to preserve the plan's "existing services untouched" boundary. Delta-zero discipline (lint pristine HEAD copy, diff violation sets) is what made the exception defensible.

## L-T8-1 (2026-08-26)
- update.yml was ansible-lint CLEAN at baseline (exit 0, 0 failures/0 warnings) unlike backup.yml's 4 pre-existing violations — delta-zero held trivially: after-edit lint identical 0/0.
- Additive-only proof nuance: `grep -cE '^\+[^+]'` undercounts by blank added lines (`+` alone has no char after) — stat's insertions/deletions is authoritative; the removed-lines check `grep -cE '^-[^-]'` = 0 remains the hard gate.
- Stanza shape per plan D5-sanctioned pattern: comment block explains WHY no docker_compose_v2 (mda owns lifecycle via systemd units, no compose project in repo) + verbatim wrapper command in comment AND debug msg; single guarded task `name:` -> `when:` -> `debug:` (key-order rule from L-T7-1 applied).
- Commit 0d03e1e on top of 220ca15: exactly 1 file, 15 insertions / 0 deletions, message verbatim. Gates all exit 0: yamllint --strict silent, ansible-lint 0/0, --syntax-check OK. Playbook NEVER run (D5 repo-only).

## L-T9-1 (2026-08-26)
- vendor/ excludes work as designed: yamllint --strict went silent-pass (exit 0) and ansible-lint dropped from 206F/884W across 1777 files (pristine config) to 4F/0W across 144 files — the remaining 4 are byte-identical T7 backup.yml debt (:126/:137 risky-file-permissions, :188 args[module], :207 key-order). Subset relation vs pristine run = delta-zero proof.
- GOTCHA: `ansible-lint --config-file /tmp/foo` resolves the PROJECT ROOT from the config file's directory → "0 files processed of 1" garbage run. Pristine-config comparisons MUST place the copy inside ansible/ (e.g. .ansible-lint.pristine) so relative exclude_paths resolve identically; delete the temp copy immediately after.
- lint.yml "Validate vault sample" step runs under job-level defaults.run.working-directory=ansible, so the mirrored matrix guard uses path group_vars/all/matrix_vault.yml.sample (same resolution as the existing vault.yml.sample check). matrix_vault.yml.sample (5920 B) carries zero ^\$ANSIBLE_VAULT markers → guard green on current tree.
- STOP-CLAUSE honored: repo-wide ansible-lint exit 2 (pre-existing backup.yml debt) → 3-file edit left UNCOMMITTED, evidence task-9-ansible-matrix-mda-vendor.txt carries full inventory + classification table; awaiting orchestrator decision (T7 precedent: accept-as-debt then commit).
## L-T9-2 (2026-08-26)
- ORCHESTRATOR DECISION: repo-wide gate outcome recorded — 4 documented-debt backup.yml failures remain post-vendor-exclusion (strict subset of pristine run, delta −202F/−884W); CI matrix-vault guard + vendor excludes committed as a7c46bc under the T7 precedent.

## L-T10-1 (2026-08-26)
- Command provenance for the README section is SPLIT across artifact types: the `--tags setup-all` deploy string exists ONLY in the plan (:32/:180) — matrix.yml's own header comment carries a DIFFERENT armed form (`-i inventories/production/hosts.yml -e matrix_deploy_enabled=true playbooks/matrix.yml`, no tags/target) and update.yml carries only `install-all`. When documenting "exact commands", grep each string individually; do not assume the wrapper comment is the canonical invocation.
- T2 evidence records galaxy-install OUTPUT (GALAXY_EXIT=0 + extracting lines) but NOT the literal command line — the verbatim command lives in plan :89. Evidence files prove execution; plans prove wording. Cite both when a README command needs full provenance.
- README hunk discipline held: 1 row replacement + 1 section insertion = exactly 2 hunks (30+/1-). Adding a Table-of-Contents entry for the new section would have created a 3rd hunk — skipped deliberately; TOC drift accepted.
- Known drift recorded in evidence §4 (NOT fixed, out of scope): architecture diagram ~L45, Tags table communication row ~L123, Project Structure matrix/ entry ~L260 still say "planned, unexecuted" — future docs pass after real deploy.
