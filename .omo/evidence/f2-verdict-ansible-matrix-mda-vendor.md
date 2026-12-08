# F2 Verdict — ansible-matrix-mda-vendor (Code Quality Review)

- Date: 2026-08-26
- Reviewer: F2 read-only code-quality gate (fixes nothing)
- HEAD under review: `0fb9bca2609c6bf8d25d6108dbd13fe5f8f5fcf5` (commit chain 1c1d3ea → 0fb9bca, 10 commits)
- All gates run FROM `ansible/` with `PATH="$HOME/.local/bin:$PATH"` exported first. Raw outputs captured to `/tmp/opencode/f2/` — no linter was piped through tail/head; exit codes taken on the raw commands.

## Per-gate results

| Gate | Command (cwd=ansible/) | Exit code | Assessment |
|------|------------------------|-----------|------------|
| G1 YAML lint | `yamllint --strict .` | 0 | PASS — silent (0 bytes output) |
| G2 Ansible lint | `ansible-lint --config-file .ansible-lint .` | 2 | PASS under documented-debt lens — exactly the accepted 4-failure backup.yml baseline (see below); zero foreign violations |
| G3 Syntax check | `for pb in playbooks/*.yml; do ansible-playbook --syntax-check "$pb" ...` | 0 (loop) | PASS — 9/9 OK |
| S1 Submodule pin | `git -C ansible/vendor/matrix-docker-ansible-deploy rev-parse HEAD` | 0 | PASS — equals pinned `41dffae7a06783dbb840a9ef2be869ee64a40630` |
| S2 Submodule pristine | `git -C ... status --porcelain` (len) | 0 | PASS — empty output |
| X1 Vault-marker scan | `grep -c '\$ANSIBLE_VAULT' group_vars/all/matrix_vault.yml.sample` | n/a | PASS — 0 hits |
| X2 Pattern secret scan (gitleaks absent → fallback) | grep patterns over matrix_vars.yml + matrix_vault.yml.sample + playbooks/matrix.yml | n/a | PASS — 0 hits in all 3 pattern classes |
| X3 Real vault absence | `[ -e group_vars/all/matrix_vault.yml ]` | n/a | PASS — does not exist |

## Gate 2 detail — documented-debt lens (critical)

ansible-lint exit 2 = expected RED baseline. Failure inventory is EXACTLY the T7/T9 accepted debt set — every failure in `playbooks/backup.yml`, byte-for-byte matching the documented baseline:

```
Failed: 4 failure(s), 0 warning(s) in 144 files processed of 157 encountered.
risky-file-permissions: File permissions unset or incorrect.
playbooks/backup.yml:126 Task/Handler: Archive Traefik dynamic configs
risky-file-permissions: File permissions unset or incorrect.
playbooks/backup.yml:137 Task/Handler: Archive Authentik media
args[module]: Unsupported parameters for (basic.py) module: mode.
playbooks/backup.yml:188 Task/Handler: Create restic password file
key-order[task]: You can improve the task key order to: name, when, block, always
playbooks/backup.yml:207 Task/Handler: Restic remote operations
```

Rule-class summary matches T9 (`1 key-order / 2 risky-file-permissions / 1 args`, profile:basic). No failing file other than backup.yml; no rule outside {risky-file-permissions :126/:137, args[module] :188, key-order[task] :207}. The 3 WARNING lines at top of output (offline-mode collection skip + two vault-decryption notices on inventories/staging vault.yml) are informational and not counted by ansible-lint ("0 warning(s)"). Vendor exclusion confirmed effective: 144 files processed (vs 1777 pre-exclusion).

## Raw proof tails

G1 yamllint (`/tmp/opencode/f2/yamllint.out`, 0 bytes):

```
(empty)
YAMLLINT_EXIT=0
```

G2 ansible-lint tail (`/tmp/opencode/f2/ansible-lint.out`) — see block above; `ANSIBLE_LINT_EXIT=2`.

G3 syntax-check (`/tmp/opencode/f2/syntax-check.out`):

```
OK playbooks/backup.yml
OK playbooks/bootstrap.yml
OK playbooks/deploy-tunnels.yml
OK playbooks/deploy.yml
OK playbooks/health.yml
OK playbooks/matrix.yml
OK playbooks/restore.yml
OK playbooks/rotate-secrets.yml
OK playbooks/update.yml
SYNTAX_SUMMARY: 9/9 OK
```

## Submodule integrity

```
SUBMODULE_HEAD=41dffae7a06783dbb840a9ef2be869ee64a40630   == PIN_EXPECTED ✓
PORCELAIN_LEN=0                                            (status --porcelain empty) ✓
superproject: " 41dffae7a06783dbb840a9ef2be869ee64a40630 ansible/vendor/matrix-docker-ansible-deploy"
(leading space = initialized, clean, at recorded SHA)      ✓
```

## Secret-scan results

(a) Vault-ciphertext markers in samples:
- `group_vars/all/matrix_vault.yml.sample`: **0** `$ANSIBLE_VAULT` hits — PASS.
- `group_vars/all/vault.yml.sample`: raw grep count = 1, but the single hit is line 75 `#   $ANSIBLE_VAULT;1.1;AES256` — a COMMENTED documentation example inside a "# Example encrypted value (replace)" block with truncated hex. Uncommented-marker check (`^[[:space:]]*[^#]*\$ANSIBLE_VAULT`) = **0** for BOTH samples. Zero real ciphertext anywhere. This sample predates the plan under review (pre-existing file, untouched by the commit chain).

(b) gitleaks: `command -v gitleaks` → not installed. Pattern fallback over the plan's NEW files (`group_vars/all/matrix_vars.yml`, `group_vars/all/matrix_vault.yml.sample`, `playbooks/matrix.yml`):
- Private-key headers (`BEGIN.*PRIVATE KEY`): **0** hits.
- Password-style assignments ≥16 alnum/base64 chars (`password...[:=] ["']?[A-Za-z0-9+/]{16,}`): **0** hits.
- Token/secret-style assignments ≥16 chars (supplementary sweep): **0** hits.

(c) Real vault absence: `ansible/group_vars/all/matrix_vault.yml` does **not** exist. Gitignore coverage present in both layers: root `.gitignore:13` (`ansible/group_vars/all/matrix_vault.yml`) and `ansible/.gitignore:3` (`group_vars/all/matrix_vault.yml`).

## Working-tree discipline

- Baseline `git status --short` captured BEFORE any gate run: 17 entries, ALL pre-existing `.omo/**` session-state files (boulder.json, drafts, notepads, run-continuation) dirtied by the orchestrator/session infrastructure, not by this review.
- pre-commit was NEVER invoked (gitleaks/pattern fallback used instead per instructions) → no whitespace/EOL auto-modification risk materialized.
- Post-run tree identical to baseline: same 17 entries, `NO_NON_OMO_DIRT`. Zero repo files created or modified by this review except this verdict file. Nothing staged, committed, or pushed; submodule untouched.

## Conclusion

All gates match their expected outcomes exactly: yamllint strict silent-pass; ansible-lint failure set is precisely the 4 documented-debt backup.yml violations (:126/:137 risky-file-permissions, :188 args[module], :207 key-order[task]) with zero foreign findings across 144 files; 9/9 playbooks syntax-check OK; vendored mda submodule pristine at pin 41dffae7; no secrets, no ciphertext, no real vault file in tree.

VERDICT: APPROVE
