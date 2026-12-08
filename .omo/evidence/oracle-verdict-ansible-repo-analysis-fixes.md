# Oracle Verdict — ansible-repo-analysis-fixes.md

**Reviewer:** Oracle (adversarial, independent second pass)
**Date:** 2026-08-14
**Plan reviewed:** `.omo/plans/ansible-repo-analysis-fixes.md` (13 todos + F1-F4)
**Draft reviewed:** `.omo/drafts/ansible-repo-analysis-fixes.md` (status: awaiting-approval)
**Method:** read-only repo verification; every claim below backed by actual command output (grep/ls/git) run against the working tree.

## Verdict

**NEEDS-CHANGES** — 1 fatal, 4 major, 3 minor.

The plan's architecture (map-first, repo-only, zero-migration MinIO removal, pgvector deferral, SQLite MLflow) is sound and its recon is *mostly* accurate — but three "ground truth" claims are factually wrong (devture gitlink names, traefik template count, gitlab remote), one acceptance criterion is unsatisfiable as written (T2), and the F4 scope gate contradicts three todos. An executor following the plan verbatim would fail T2/T3 acceptance and vandalize correct README content.

## ATTACKS

### A1 — FATAL: T3 devture gitlink role names are wrong (plan lines 74, 90)
- **Plan claims** the 4 gitlinks are: `docker_sdk_for_python`, `docker_api`, `podman`, `systemd_docker_base`.
- **Repo truth** (`git ls-tree HEAD ansible/vendor/devture/`): `docker_sdk_for_python`, **`playbook_help`**, `systemd_docker_base`, **`systemd_service_manager`**.
- **Exploit scenario:** executor follows line 90 verbatim → adds `.gitmodules` entries for `docker_api` + `podman` (paths that are NOT gitlinks) and leaves `playbook_help` + `systemd_service_manager` unmapped → `git submodule status` STILL prints `fatal: no submodule mapping` → acceptance (line 91, "exit 0") fails even though the executor did exactly what the plan says. The re-vendor fallback targets the same two wrong names. T1 (line 74) also records this false vendor truth in REPO-MAP, violating T1's own "Must NOT include claims not backed by the repo" (line 72).
- **Required fix:** correct the role list in lines 74 and 90 to `docker_sdk_for_python, playbook_help, systemd_docker_base, systemd_service_manager`; re-verify SHAs via `git ls-tree` at execution time.

### A2 — MAJOR: T4(c) gitlab-remote premise is false (plan lines 96, 99, 182)
- **Plan claims** "local repo is `home-datacenter` (gitlab.zeitoven.ru)" and that the README clone URL pointing at github is a defect to fix.
- **Repo truth** (`git remote -v`): the ONLY remote is `origin git@github.com:tensorov/homelab.git`. No gitlab remote exists. README:77 `git clone https://github.com/tensorov/homelab.git` matches the actual remote.
- **Exploit scenario:** executor "fixes" the README to a gitlab URL that does not exist (breaks the docs), or leaves the correct URL and fails acceptance "clone URL uses gitlab" (line 99). Line 182's parenthetical "(gitlab.zeitoven.ru, NOT github)" is factually wrong.
- **Required fix:** drop the gitlab premise; T4(c) should only align badge URLs to the actual github origin (or state explicitly that the clone URL is already correct).

### A3 — MAJOR: T4(b) traefik template count is wrong (plan lines 27, 96)
- **Plan claims** actual count = 23 via `ls ansible/roles/traefik/templates/*.yml.j2 | wc -l`.
- **Repo truth:** count = **22**.
- **Exploit scenario:** executor writes "23" into README (and REPO-MAP), propagating a false number into the very "ground truth" the plan exists to establish. README:256 currently says "17+"; correct value is 22.
- **Required fix:** change 23 → 22 in lines 27 and 96.

### A4 — MAJOR: F4 scope gate contradicts T3/T4/T13 (plan line 179 vs 88, 96, 168)
- **F4 (line 179):** "no files outside `ansible/`, `docs/`, `.github/` touched".
- **Contradictions:** T3 modifies `.gitmodules` (repo root, line 88); T4 modifies `README.md` (repo root, line 96); T13(d) updates `README.md` (line 168).
- **Exploit scenario:** the final gate flags exactly the work it is supposed to pass; executor must either violate F4 or deviate from the plan. Gate is unenforceable as written.
- **Required fix:** add `.gitmodules` and `README.md` to F4's allowed paths.

### A5 — MAJOR: T2 acceptance unsatisfiable + two fabricated references (plan lines 80-83)
- **Reference claim 1:** "ansible/group_vars/all/vault.yml (encrypted pattern to mirror)" — **file does not exist** (`ls ansible/group_vars/all/` = mash_vars.yml, mash_vault.yml.sample, vars.yml, vault.yml.sample only).
- **Reference claim 2:** "ansible/ansible.cfg (vault_password_file)" — **ansible.cfg has no `vault_password_file` key**. `ansible-vault encrypt` without `--vault-password-file ansible/vault-password` prompts interactively → agent hangs.
- **Acceptance:** `grep -rl '^\$ANSIBLE_VAULT' ansible/group_vars/all/ ansible/inventories/ | wc -l >= 2` — after encrypting only the staging vault, count = 1 → fails. Executor must either fail acceptance or create an out-of-scope `group_vars/all/vault.yml`.
- **Required fix:** remove the two fabricated references; specify `--vault-password-file ansible/vault-password` explicitly; change the acceptance to `>= 1` (or add a sanctioned step creating the production vault sample).

### A6 — MINOR: todo-header dependency graph contradicts the matrix (lines 121, 129, 137 vs 59-61)
- T7 header "Blocks: T9, T10" (matrix: T7 → T8, T9); T8 header "Blocked by: T8" (self-reference, should be T7); T9 header "Blocked by: T8" (matrix: T9 depends on T7). Wave serialization (line 46) saves execution order, but a zero-interview executor reading headers gets a contradictory graph.
- **Fix:** align headers with the matrix.

### A7 — MINOR: T1 playbook inventory wrong (line 72)
- Plan lists "health-check" (does not exist) and omits `deploy-tunnels.yml` (real). Actual 8 playbooks: backup, bootstrap, deploy-tunnels, deploy, health, restore, rotate-secrets, update. REPO-MAP would record a phantom playbook and miss a real one.
- **Fix:** correct the playbook list in line 72 (and the 7-file list in line 74).

### A8 — MINOR: T2 "pre-encryption content hash" acceptance underspecified (line 82)
- No instruction to save a plaintext copy before encrypting; after encryption the original hash no longer exists, so the criterion is gameable (compare view output against itself). Also: staging vault will now share the main vault-password — acceptable, but should be stated.
- **Fix:** add "save plaintext copy to /tmp before encrypting; hash it; compare after decrypt".

## PASS items (verified)

- **Evidence names (check a):** task-1..task-13 each exactly once, no dupes/gaps (grep + sort + uniq -c). Draft has 0 evidence-name hits.
- **pgvector deferral (check b):** all 7 hits (lines 5, 7, 13, 19, 27, 34, 112) are deferral-context; zero stale; zero pgvector role/variable in `ansible/`.
- **Ordering (check c):** garage(T5) → mlflow(T6) serial (line 45, matrix 57-58); ollama(T7) → litellm(T9) (line 46, matrix 59-61); T8/T9 depend on T7 in matrix + waves.
- **"deferred until RAG" phrasing (check d):** present at lines 5, 13, 27, 34, 112; no pgvector role/variable exists in the repo.
- **T5 line refs all accurate:** deploy.yml:109-118, health.yml:107-115 + 170, vars.yml:43, mash_vars.yml:35-40, mash_vault.yml.sample:8-12 — verified against actual file content.
- **T5 zero-residual grep satisfiable:** `grep -rli minio` in vendor/mash-playbook = 0, vendor/ssh-rtg = 0, inventories = 0, vault.yml.sample = 0. Residual hits are exactly the 9 files T5 removes.
- **"MinIO never deployed" recon claim consistent:** `minio_enable: false` at mash_vars.yml:38.
- **P0 premise TRUE:** staging vault.yml exists, 3366B plaintext, git-tracked, first line is a plaintext comment.
- **.gitmodules baseline:** 2 entries (ssh-rtg, mash-playbook) as the plan claims.
- **Zero pgvector/postgres dependency:** postgres hits only in deferral/context (lines 112, 168-170).
- **F1-F4 gates, evidence convention, 13-commit strategy:** present and internally consistent (except F4 scope, A4).

## Bottom line

Fix A1 (fatal) before approval; A2-A5 are one-line corrections each. The plan's core design survives adversarial review — the failures are all in *stated facts*, not in the architecture.
