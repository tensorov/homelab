# F3 Verdict — ansible-matrix-mda-vendor (REAL MANUAL QA)

Date: 2026-08-26. Repo: `/home/izyabretatel/gits/gitlab/home-datacenter`, HEAD `0fb9bca` (docs(ansible): document matrix (mda) future deployment).
Scope: prove the four safety guarantees by execution. All commands run from `ansible/` with `PATH="$HOME/.local/bin:$PATH"` prepended. Raw outputs preserved at `/tmp/opencode/f3_*.txt`.

## Per-test results

| Test | Command | Observed | Expected | Result |
|------|---------|----------|----------|--------|
| A1 parse (syntax) | `ansible-playbook --syntax-check playbooks/matrix.yml` | exit 0; output exactly `playbook: playbooks/matrix.yml` | exit 0, single line | **PASS** |
| A2 parse (list-tasks) | `ansible-playbook playbooks/matrix.yml --list-tasks` | exit 0; play #1 `(localhost)` = guard task only; play #2 `(homelab)` = "Set up a Matrix server" with full imported mda task tree (galaxy/docker, galaxy/valkey, setup-synapse, …) | exit 0, guard + imported mda plays listed, nothing executed | **PASS** |
| B guard fail-fast | `timeout 60 ansible-playbook playbooks/matrix.yml` (see Deviation D1 for env override) | exit 2; guard fail message emitted; PLAY RECAP `localhost : ok=0 … failed=1`; exactly 2 headers total (`PLAY [Matrix deployment guard…]`, `TASK [Abort unless matrix_deploy_enabled is explicitly true]`) — zero mda tasks; grep `set up a matrix\|ssh\|ansible_host\|connection` = 0 matches | non-zero exit; "Matrix deployment is DISABLED…" text; abort at localhost guard play before static import; zero homelab contact | **PASS** |
| C vendor exclusion | `ansible-lint --config-file .ansible-lint .` | exit 2; `Failed: 4 failure(s), 0 warning(s) in 144 files processed of 157 encountered`; all 4 = backup.yml debt (:126/:137 risky-file-permissions, :188 args[module], :207 key-order); `grep -c "vendor/"` on output = 0 | exit 2 with exactly the 4 documented T7 backup.yml failures; zero findings pointing into `vendor/` | **PASS** |
| C2 probe (optional) | `ansible-lint --config-file .ansible-lint vendor/matrix-docker-ansible-deploy/setup.yml` | explicit-path invocation lints the single file: `Passed: 0 failure(s), 0 warning(s) in 1 files processed` (exit 0) | vendored file lint-clean when explicitly named; wildcard repo scan never descends into vendor/ (proven by C) | **PASS** |
| D submodule pristine | `git -C vendor/matrix-docker-ansible-deploy rev-parse HEAD` + `status --porcelain` + `git submodule status` | HEAD `41dffae7a06783dbb840a9ef2be869ee64a40630`; porcelain EMPTY (0 lines); submodule status leading space (initialized, clean) at `41dffae7a` | HEAD == 41dffae7a06783dbb840a9ef2be869ee64a40630; porcelain empty | **PASS** |

## Raw output excerpts

### TEST A1 (`/tmp/opencode/f3_syntax.txt`)
```
SYNTAX_EXIT=0

playbook: playbooks/matrix.yml
```

### TEST A2 (`/tmp/opencode/f3_listtasks.txt`, head)
```
LISTTASKS_EXIT=0

playbook: playbooks/matrix.yml

  play #1 (localhost): Matrix deployment guard (inert unless explicitly enabled)	TAGS: []
    tasks:
      Abort unless matrix_deploy_enabled is explicitly true	TAGS: []

  play #2 (homelab): Set up a Matrix server	TAGS: []
    tasks:
      galaxy/playbook_help : Update apt cache	TAGS: [install-all, setup-all]
      ...
```

### TEST B (`/tmp/opencode/f3_guard_run2.txt`, verbatim)
```
EXIT=2

PLAY [Matrix deployment guard (inert unless explicitly enabled)] ***************

TASK [Abort unless matrix_deploy_enabled is explicitly true] *******************
[ERROR]: Task failed: Action failed: Matrix deployment is DISABLED in this repository (repo-only stance). This wrapper refuses to run to prevent accidental execution of the vendored matrix-docker-ansible-deploy playbook. To deploy for real, review group_vars/all/matrix_vars.yml first, then re-run with '-e matrix_deploy_enabled=true' on the command line.
Origin: /home/izyabretatel/gits/gitlab/home-datacenter/ansible/playbooks/matrix.yml:16:7
...
fatal: [localhost]: FAILED! => {"changed": false, "msg": "Matrix deployment is DISABLED in this repository (repo-only stance). ..."}

PLAY RECAP *********************************************************************
localhost                  : ok=0    changed=0    unreachable=0    failed=1    skipped=0    rescued=0    ignored=0
```
Fail-fast proof: the ONLY play/task headers in the entire output are the guard's (count=2); the static import (play #2 → mda setup) never materialized because play 1 failed. Zero connection/SSH strings.

### TEST C (`/tmp/opencode/f3_lint.txt`, tail)
```
LINT_EXIT=2
# Rule Violation Summary

  1 key-order profile:basic tags:formatting
  2 risky-file-permissions profile:basic tags:unpredictability
  1 args profile:basic tags:syntax,experimental

Failed: 4 failure(s), 0 warning(s) in 144 files processed of 157 encountered. Last profile that met the validation criteria was 'min'.
risky-file-permissions: File permissions unset or incorrect.
playbooks/backup.yml:126 Task/Handler: Archive Traefik dynamic configs

risky-file-permissions: File permissions unset or incorrect.
playbooks/backup.yml:137 Task/Handler: Archive Authentik media

args[module]: Unsupported parameters for (basic.py) module: mode. Supported parameters include: path, prefix, state, suffix.
playbooks/backup.yml:188 Task/Handler: Create restic password file

key-order[task]: You can improve the task key order to: name, when, block, always
playbooks/backup.yml:207 Task/Handler: Restic remote operations
```
`grep -c "vendor/" /tmp/opencode/f3_lint.txt` → `0`. Failure set is byte-identical to the documented T7 debt (L-T9-1: 4F/0W across 144 files).

## Deviation D1 (documented, did not affect any guarantee under test)

First TEST B attempt (`/tmp/opencode/f3_guard_run.txt`) died at CLI startup BEFORE the guard:
```
EXIT=1
[ERROR]: The 'community.general.yaml' callback plugin has been removed. The plugin has been superseded by the option `result_format=yaml` in callback plugin ansible.builtin.default from ansible-core 2.13 onwards. This feature was removed from collection 'community.general' version 12.0.0.
```
Root cause (verified, PRE-EXISTING, out of plan scope): `ansible.cfg:10` sets `stdout_callback = yaml`; installed collection is community.general 13.1.0 (≥12.0.0 where the plugin was removed). The line dates from initial commit `cfa613c` ("feat: initial Ansible deployment structure") — this plan's only ansible.cfg change (e7e5847) touched roles_path only. Parse-level modes (A1/A2) don't initialize stdout callbacks, which is why they passed. This misconfig breaks EVERY real playbook run repo-wide, not just matrix.yml.

Resolution: TEST B re-run with env-only override `ANSIBLE_STDOUT_CALLBACK=default` (no repo file modified, wrapper still unguarded, still localhost-only). With the unrelated startup blocker isolated, the guard fired exactly as designed. Per constraints nothing was fixed — recorded here as pre-existing repo-wide debt requiring a future one-line fix (switch ansible.cfg to `stdout_callback = default` or pin community.general <12).

## Constraint compliance

- `-e matrix_deploy_enabled=true` NEVER passed anywhere; wrapper never armed.
- Only playbook invocations this session: A1 (--syntax-check), A2 (--list-tasks), B ×2 (unguarded attempt + retry after isolating the unrelated callback blocker). No --check/--diff, no other playbooks.
- No repo files modified: `git status --short` shows only pre-existing `.omo` session-state churn (boulder/run-continuation/drafts — orchestrator infrastructure); zero changes under `ansible/` or `vendor/`. Nothing staged, committed, or pushed. Submodule untouched (TEST D).
- Verdict file written from repo root (.omo paths root-relative).

## Conclusion

All four safety guarantees hold under real execution: (a) wrapper parses clean including the vendored import; (b) an unguarded run fails fast at the localhost guard with the DISABLED message and zero homelab contact — the static mda import never executes; (c) repo-wide ansible-lint processes 144 files with exactly the 4 documented backup.yml failures and zero vendor/ findings; (d) the vendored submodule sits pristine at pin 41dffae7a06783dbb840a9ef2be869ee64a40630. One pre-existing, out-of-scope environment finding (removed yaml callback plugin) documented as deviation D1 without fixing.

VERDICT: APPROVE
