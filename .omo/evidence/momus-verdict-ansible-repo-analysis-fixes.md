# Momus Verdict — ansible-repo-analysis-fixes plan

**Plan**: `.omo/plans/ansible-repo-analysis-fixes.md` (203 lines)
**Reviewer**: Momus (5 standards: CLARITY, VERIFIABILITY, COMPLETENESS, CONSISTENCY, RISK)
**Date**: 2026-08-14
**Sync ref**: `.omo/drafts/ansible-repo-analysis-fixes.md` (status: awaiting-approval) — 1:1 with plan

## Verdict

**APPROVE (3 non-blocking findings).** All 13 todos are agent-executable (What-to-do / Parallelization / References / acceptance greps / QA / evidence file / commit msg per todo); every file reference was verified against the live repo and host state; F1–F4 final-wave gates verified verbatim and wired to real evidence paths. Findings are scoping/consistency drifts — each fixable in seconds by a capable worker, none blocks execution.

## Findings

### F-A (MEDIUM, VERIFIABILITY — CONFIRMED LIVE): T5 minio verify-no-data grep is not scoped to the homelab project
- **Ref**: T5 "Verify-no-data FIRST: `docker ps -a | grep -i minio` (expect empty in homelab)" + T5 acceptance "`docker ps -a | grep -i minio | wc -l` == 0" (~plan lines 105–107).
- **Live evidence**: `docker ps -a --format '{{.Names}}' | grep -c minio` returns **2** — `fintesla-business-minio-1` (Up 13 days) and `fintesla-business-minio-init-1` (Exited). Both belong to the fintesla-business compose project, NOT the homelab.
- **Risk**: literal execution fails the acceptance AND the same grep feeds the "ONLY if live data found → run `mc mirror`" conditional — could mirror the WRONG project's data, contradicting the plan's own Must-NOT (fintesla-business_miniodata).
- **Fix**: scope the check, e.g. `docker ps -a --format '{{.Names}}' | grep -i minio | grep -v fintesla | wc -l` == 0, and/or make `ls /opt/services/minio` (expect absent) decisive. Apply the same scoping to the `mc mirror` conditional.

### F-B (LOW, CONSISTENCY): per-todo dependency metadata drifts from the dependency matrix (lines 55–62)
- **Ref**: T7 "Blocks: T9, T10" (~line 121) vs matrix "T7 → T8, T9" (omits T8, adds T10); ~line 129 "Blocked by: T8" is a self-block typo (matrix: T8 ← T7); ~line 137 "Blocked by: T8" vs matrix "T9 ← T7".
- **Impact**: transitive ordering stays correct (worker following the matrix proceeds fine); only per-todo parallelization metadata drifts.
- **Fix**: align ~lines 121/129/137 to the matrix (T7→T8,T9; T8←T7; T9←T7).

### F-G (LOW, CONSISTENCY — NEW): F4 scope check enumerates `docs/` which does not exist, and plan commits touch repo-root files outside the enumerated scope
- **Ref**: F4 gate "only ansible/, docs/, .github/ touched"; T1 creates REPO-MAP.md, T4 edits README.md — both at repo ROOT, not under docs/.
- **Live evidence**: `ls -d ansible docs .github` → `ansible` + `.github` exist, `docs` does NOT.
- **Impact**: F4's scope enumeration neither matches repo reality nor covers the root files the plan itself commits. Non-blocking (F4 is a "should only touch" guard).
- **Fix**: restate F4 scope as "ansible/, .github/, repo-root README.md/REPO-MAP.md" (or relocate those deliverables under docs/).

## PASS Checklist (5 standards)

| Standard | Status | Evidence |
|---|---|---|
| CLARITY | PASS | Todos 1–13: What-to-do / Parallelization / References / agent-executable acceptance / QA / Evidence / Commit msg each. |
| VERIFIABILITY | PASS* | Concrete grep/file/exit-code acceptance + evidence `task-<N>-ansible-repo-analysis-fixes.<ext>` N=1..13, unique 1:1, no stray task-14/15. *F-A caveat above. |
| COMPLETENESS | PASS | 13/13 todos (garage, mlflow, submodules, README/REPO-MAP, minio removal, ollama, open-webui, litellm, webui, registry, traefik, vault, final waves). Zero stale Todo refs; pgvector ONLY in deferral context (lines 5,7,13,19,27,34,112). |
| CONSISTENCY | PASS* | 13 `Commit:` lines @ 77,85,93,101,109,117,125,133,141,149,157,165,173; F1–F4 gate text verbatim; T5/T8 refs vs live files verified (deploy.yml:109-118, health.yml:107-115+170, vars.yml:43, mash_vars.yml:35-40, 23 traefik .yml.j2, minio role defaults/templates, vault samples). *F-B/F-G drifts above. |
| RISK | PASS | User decisions honored: pgvector DEFERRED (no pgvector/postgres dep anywhere), MLflow default SQLite, Garage zero-migration (must-NOT list incl. 4 other-project volumes), README Matrix = "planned not deployed", staging-vault git-history limitation documented. Secret hygiene: vault_litellm_master_key sample-only + `grep -riE 'sk-[A-Za-z0-9]{16,}'` empty in T9 acceptance. Live reconciliation: T7 references match running `/opt/services/open-webui/docker-compose.yml` (ollama/ollama:latest, ollama-models:/root/.ollama, entrypoint pull nomic-embed-text); ollama + open-webui containers Up 13d; staging vault plaintext 3366B (T2 encryption target — P1 pre-state confirmed). |

## F1–F4 final-wave gates (verbatim check)
- F1 (Oracle): plan-requirement traceability — all 13 evidence files present, no Must-NOT violations.
- F2 (Momus): consistency — all acceptance criteria satisfied, todos cite correct references (F-B/F-G are metadata-only).
- F3 (Deep QA): execute acceptance on ALL todos — re-check evidence + re-run grep assertions + `git submodule update --init --recursive` succeeds (fails today: no .gitmodules — P1 confirmed) + `make lint` + syntax-check.
- F4 (scope): only ansible/, docs/, .github/ touched — verify after 13 commits; see F-G.
- Success criteria: 13 evidence files 1:1, F1–F4 all APPROVE, **no push** (repo gitlab.zeitoven.ru, NOT github).
