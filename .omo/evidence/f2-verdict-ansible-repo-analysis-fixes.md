# F2 — Momus check: completeness/consistency — APPROVE (2026-08-14)

## Scope
Every todo cites correct references + evidence exists for T1-T13; README/REPO-MAP
consistent; no orphan role or tag.

## Checks (all PASS)

### 1. Evidence files T1-T13
- `.omo/evidence/task-{1..13}-ansible-repo-analysis-fixes.txt` — all 13 present. ✓

### 2. No orphan roles
- All 15 role dirs wired: `common` via bootstrap.yml, the other 14 via deploy.yml
  (traefik/authentik/gitlab/supabase/services/monitoring/garage/mlflow/ollama/
  open-webui/litellm/llama-factory/unsloth/meilisearch). ✓

### 3. No orphan tags
- deploy.yml tags: base, devops, database, services, storage, monitoring, ml, search,
  notifications, tunnels-client, tunnels-server all resolve to wired blocks.
- `communication` intentionally absent — Matrix is planned/unexecuted (README:123
  "Planned — approved plan, unexecuted"), no block exists. Not an orphan. ✓

### 4. README/REPO-MAP consistency (F2 follow-up fix)
- F2 found REPO-MAP §1 still listed `minio` (role removed in T5) and lacked the 8 Phase B
  roles; §7 pattern cited deleted minio files; §2 rows stale. **FIXED** and amended into the
  T13 commit (`abd828c` → `9b96432`, still 2 files, +91/-16):
  - §1 roles inventory 8→15: minio row removed, garage/mlflow/ollama/open-webui/litellm/
    llama-factory/unsloth/meilisearch added with verified file counts.
  - §2 deploy.yml row: `minio` at deploy.yml:113 → `garage`, tags + `ml`, `search`.
  - §2 health.yml row: "8 services; MinIO checks" → "22 services; Garage + Phase B checks".
  - §7 canonical reference `minio` → `garage` (garage_enable, garage/tasks/main.yml:39,
    container_name garage); docker_compose_v2 count 14→28 places across 14 roles (verified
    per-role line numbers).
  - P2/P3 findings gained RESOLVED status notes (matching P0/P1 pattern).
  - §11 "MinIO template as reference" → garage template.
- Remaining `minio` mentions are intentional history (P3 finding, §11 replacement note). ✓

### 5. Todo references
- Each todo's References section cites real paths (verified during T1-T13 execution;
  e.g. T13 cites backup.yml/health.yml/REPO-MAP/ssh-rtg — all present). ✓

## Verdict
**APPROVE** — 5/5 checks pass. One consistency gap found and fixed (REPO-MAP minio→garage),
amended into the unpushed T13 commit; commit count stays at 13 planned.