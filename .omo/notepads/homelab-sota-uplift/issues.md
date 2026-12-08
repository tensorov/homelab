# issues

## 2026-08-26 W2: pre-existing deploy.yml handler bug found by T9 stub-runs
roles/traefik/tasks/main.yml notifies `restart traefik` but handlers/main.yml defines `Restart traefik` (case mismatch -> unresolved handler notify). deploy.yml therefore allowlisted in ci-check-allowlist.txt. Candidate quick-fix: rename to match; would let deploy.yml gate CI. NOT in plan todos — decide post-W3.

## 2026-09-13 — TRANSPORT BLOCKER: remaining tasks marked [~]
Six consecutive subagent spawns failed with:
  "Too Many Requests: service failure: endpoint deepseek-v4.1-flash all replicas at capacity"
Attempts: T34 ×3 (writing), T20+T21+T22+T34 parallel batch ×1, plus the earlier 4-way batch.
No worker work landed (only .omo/ harness noise: boulder.json, run-continuation, continuation JSON).

Blocked (all require subagent sessions, not orchestrator-implementable under delegation protocol):
  T20 common+traefik molecule repair   (needs molecule test runs -> worker)
  T21 authentik+gitlab molecule repair (needs molecule test runs -> worker)
  T22 supabase+services molecule repair(needs molecule test runs -> worker)
  T23 Makefile+CI molecule job         (blocked by T20-T22)
  T34 REPO-MAP §2/§3/§6/§9 refresh     (docs; orchestrator had facts gathered but direct edit = protocol violation)
  F1-F4 final verification wave        (independent reviewer subagents required)

RESUME PLAN when transport recovers:
  1. Un-block checkboxes: sed 's/^- \[~\]/- [ ]/' for T20,T21,T22,T23,T34,F1-F4.
  2. Dispatch T20 | T21 | T22 in parallel (flock /tmp/molecule-homelab.lock to serialize docker).
  3. T23 after T20-T22.  T34 anytime (docs).
  4. F1-F4 in parallel (oracle/momus/unspecified-high reviewers).
Facts already gathered for T34 (do not re-derive): 10 playbooks (matrix.yml + dr_restore_verify.yml missing from table);
7 submodules ALL mapped (P1 resolved); workflows lint+security-scan+cve-report; dependabot removed→renovate.json;
.ansible-lint profile=shared; lint.yml has ansible-core pin + weekly cron + blocking check-mode;
Makefile has check-mode+molecule+changelog; §9 lint baseline is now GREEN (not "exit 2 / 102 failures").
