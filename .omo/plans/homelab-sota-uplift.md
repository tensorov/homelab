# homelab-sota-uplift - Work Plan

## TL;DR (For humans)
<!-- Fill this LAST, after the detailed plan below is written, so it summarizes the REAL plan. -->
<!-- Plain English for a non-engineer: NO file paths, NO todo numbers, NO wave/agent/tool names. -->

**What you'll get:** The repository becomes a verifiably trustworthy infrastructure codebase: documentation stops lying (the firewall claims become real, optional code), every change gets automatically checked (lint gates, dry-run checks, per-role container tests that prove changes are safe and repeatable), dependency updates arrive automatically without ever touching the pinned vendor snapshots, secrets handling loses its leak paths, backup restores get proven to work via disposable practice runs, and the repo gains decision records, a changelog, and ownership/security pages.

**Why this approach:** The audit showed the gap to state-of-the-art is not missing features but missing PROOF: tests exist but were never wired up, security docs describe things the code never did, backups were never restore-tested. So the plan converts each existing claim into an executed, evidence-backed check — rather than adding new technology. Two hard safety rules shape everything: nothing ever executes against the live server, and no automation may move the frozen vendor snapshots.

**What it will NOT do:** Nothing will run against the live homelab — hardening stays switched off until you explicitly deploy it in the future. No migration off Ansible, no Kubernetes, no new secret-storage system, no public-showcase site: those are recorded as deliberately deferred.

**Effort:** Large
**Risk:** Low-Medium - all work is repo-only against disposable local containers; the riskiest deliverable (restore verification) is built entirely on synthetic data by construction.
**Decisions I made for you:** (1) "SOTA" = engineering excellence bar, not public fame; (2) Renovate replaces dependabot after a coverage proof gate, with submodule auto-bumping explicitly disabled; (3) the claimed-but-missing UFW/sysctl baseline gets implemented as default-off code instead of deleting the claims; (4) container-test repairs stay within the six scenarios that already exist, deepening three critical ones; (5) gitleaks stays (its successor is too immature); (6) lint debt is genuinely fixed, never skip-listed; (7) LICENSE added as MIT because the docs already claim it; (8) changelog via git-cliff over release-please; (9) rotate-secrets writes passwords to a 0600 file instead of printing them; (10) staging vault stays tracked-and-encrypted with an annotated gitignore exception; (11) the draft-era idea of a vault-password GPG-alignment doc note is dropped — `decrypt_vault_password.sh` stays as-is, revisit only on request.

Your next move: approve for execution ($start-work), or request changes. A dual independent review of this plan has already run and must approve before any worker starts. Full execution detail follows below.

---

> TL;DR (machine): Large effort, Low-Medium risk — 34 todos / 8 waves: debt-zero+docs-truth, blocking stub-inventory CI, secrets hygiene, Renovate swap (submodules hard-off), molecule wiring ×6, trivy/CVE scanning, synthetic DR restore-proof, ADRs/changelog/ownership. Repo-only, hardening default-off, evidence-per-todo.

## Scope
### Must have
- **W1 Truth & debt zero**: fix all 4 accepted ansible-lint violations in `ansible/playbooks/backup.yml`; add LICENSE (MIT); fix README Matrix staleness x3 + `ansible/README.md` drift; implement the UFW/sysctl baseline that docs already claim (lean tasks in `roles/common`, flag-gated default-false) — Metis F18 probe first; add `meta/main.yml` to 8 roles lacking it.
- **W2 CI depth**: blocking check-mode via stub inventory (`-i 'localhost,' -c local`) with empirically-built allowlist (Metis F1 BLOCKER resolution); pip cache + byte-identical ansible-core pin (<2.19) across lint.yml + pre-commit + README badge (F11); scheduled weekly lint run; verification-first ansible-lint profile raise attempt → `shared` (F5/F13).
- **W3 Secrets hygiene**: gitignore coverage for every vault path incl. staging (decision F7: staging vault STAYS tracked-and-encrypted, annotated exception comment); rotate-secrets passwords → local file mode 0600 instead of stdout debug (F9 — bare no_log FORBIDDEN).
- **W4 Dependency automation**: Renovate replaces dependabot — dry-run coverage proof FIRST (F17), `renovate.json` with managers ansible-galaxy + ansible + docker-compose + github-actions + custom regex for `*.yml.j2` templates, `gitSubmodules` DISABLED explicitly (F6 BLOCKER); delete `.github/dependabot.yml` only after coverage gate passes.
- **W5 Molecule wired**: probe-first strategy choice (F16); callback swap `stdout_callback: yaml`→`default` in ALL 6 molecule.yml (F4); pinned geerlingguy image tags (F10); repair all 6 scenarios green; deepen existing traefik/authentik/common trio — NO new scenario dirs (F15); idempotence proof for trio; Makefile targets + changed-role-scoped CI job.
- **W6 Security scanning**: trivy config-scan CI job scoped to first-party paths only (F8); scheduled image-CVE report job; devsec.hardening collection added default-off (`cis_hardening_enable: false`) with requirements.yml + lint.yml install-list synced same-wave (F3); gitleaks concrete pass: repo-wide detect run, vendor false positives → `.gitleaksignore` with rationale (F21).
- **W7 DR**: synthetic restore round-trip playbook (seed→dump→restore→row-assert in disposable containers, fully runnable locally); restic check stanza AUTHORED-ONLY behind `restic_check_enable: false` guard (F19); `docs/runbooks/DR.md`.
- **W8 Showcase**: `docs/adr/` + template + ADR-0001 (minio→garage) + ADR-0002 (matrix-mda-vendor) + ADR-0003 (this uplift, records release-please as rejected alternative — F20); git-cliff changelog config + Makefile target; CODEOWNERS + SECURITY.md; REPO-MAP stale §6/§9 lint-config refresh.

### Must NOT have (guardrails, anti-slop, scope boundaries)
- **D5/D6 inheritance**: NOTHING executes against the live homelab host. No ssh/docker/sudo against it; no production-inventory targeting from CI; no SSH credentials in CI ever (Metis F1). The ONLY permitted live-host-shaped operations are parse-only (`--syntax-check`, `--list-tasks`) and localhost/stub-inventory runs.
- No automation may open or merge PRs touching `.gitmodules` or submodule pointers (Metis F6): Renovate `gitSubmodules` manager disabled in config; submodule pins move only via manual documented runbook.
- Security scanners (trivy/gitleaks/grype CI jobs) must never target `vendor/**` or `extras/**` (Metis F8). SINGLE EXCEPTION, deliberate: the one-time local gitleaks full-repo pass (T27) scans everything and enforces vendor/extras silence via `.gitleaksignore` suppression — that is its enforcement mechanism, not a violation.
- Defaults stay FALSE permanently: `common_hardening_enable`, `cis_hardening_enable`, `restic_check_enable`. Molecule scenarios flip flags true inside converge only — never by changing repo defaults (Metis F12).
- Bare `no_log` on rotate-secrets password-display task is forbidden; passwords route to a 0600 local file (Metis F9).
- No modification of any vendored submodule file; submodules pristine at their pins.
- NEVER commit: `vault-password`, any real vault content, molecule container logs with env dumps.
- Deferred = forbidden here: mkdocs site, EDA/self-healing, Semaphore UI, SOPS migration, Terraform/OpenTofu/K8s/Flux, digest-pinning-all images, new molecule scenario directories beyond the existing 6 (Metis F22/F15), Betterleaks migration.
- The original 4 backup.yml violations must be genuinely fixed; skip_list additions are allowed ONLY for rules newly surfaced by a profile raise, each with inline rationale comment (Metis F13).

## Verification strategy
> Zero human intervention - all verification is agent-executable.
- Test decision: tests-after (config-as-code repo; no unit framework) — per-todo QA via exact commands: grep/yamllint --strict/ansible-lint --config-file .ansible-lint/`ansible-playbook --syntax-check`/molecule test/jq/actionlint/git check-ignore/gitleaks detect/trivy. Every todo's happy+failure scenarios produce evidence files.
- Baseline gates (must hold at every wave close unless that wave improves them): yamllint --strict exit 0 from `ansible/`; ansible-lint exit code ≤ current baseline and exactly-zero foreign findings; syntax-check 9/9 playbooks; `git -C <submodule> status --porcelain` empty ×7.
- Evidence: .omo/evidence/task-<N>-homelab-sota-uplift.txt

## Execution strategy
### Parallel execution waves
**Wave 1 — Truth & debt zero (T1–T8):** backup.yml fixes ×3, LICENSE, README×2 truth sweeps, hardening baseline (probe first), meta/main.yml ×8.
**Wave 2 — CI depth (T9–T13):** blocking stub-inventory check-mode + allowlist, pins/cache sync, weekly schedule, profile-raise verification-first, Makefile parity.
**Wave 3 — Secrets hygiene (T14–T15):** gitignore matrix + annotated exception, rotate-secrets file-output.
**Wave 4 — Renovate (T16–T17):** dry-run coverage probe gate, then config swap + dependabot removal.
**Wave 5 — Molecule (T18–T23):** probe, callback/image-pin sweep, repairs ×3 batches (trio deepened), Makefile + CI job + idempotence proofs. PREREQUISITE: Wave 1 complete (common verify asserts hardening behavior).
**Wave 6 — Security scanning (T24–T27):** trivy config job, scheduled CVE report, devsec default-off wiring (+deps synced), gitleaks concrete pass.
**Wave 7 — DR (T28–T30):** synthetic round-trip playbook, authored-only restic stanza, DR runbook.
**Wave 8 — Showcase (T31–T34):** ADRs, git-cliff changelog, CODEOWNERS/SECURITY.md, REPO-MAP refresh.
Final wave F1–F4 after ALL todos.

### Dependency matrix
| Todo | Depends on | Blocks | Can parallelize with |
| --- | --- | --- | --- |
| T1-T3 backup.yml fixes | — | T12 | T4,T5,T6,T7,T8 |
| T4 LICENSE | — | — | all W1 |
| T5 README Matrix | — | T34 | all W1 |
| T6 ansible/README | — | T34 | all W1 |
| T7 hardening baseline | — | T20 | all W1 |
| T8 meta/main.yml ×8 | — | T12(profile probe noise↓) | all W1 |
| T9 blocking check-mode | — | T13 | T10,T11 |
| T10 pins/cache ×3 files | — | T18(molecule needs pinned core) | T9,T11,T13 |
| T11 weekly schedule | — | — | T9,T10,T13 |
| T12 profile raise | T1-T3,T8 | — | — |
| T13 Makefile parity | T9 | T23 | T10,T11 |
| T14 gitignore matrix | — | — | T15 |
| T15 rotate-secrets file | — | — | T14 |
| T16 renovate dry-run probe | — | T17 | W3 set |
| T17 renovate.json + rm dependabot | T16 | — | — |
| T18 molecule probe | T10 | T19,T20,T21,T22 | — |
| T19 callback swap + image pins | T18 | T20,T21,T22 | — |
| T20 repair common+traefik | T7,T18,T19 | T23 | T21,T22 |
| T21 repair authentik+gitlab | T18,T19 | T23 | T20,T22 |
| T22 repair supabase+services | T18,T19 | T23 | T20,T21 |
| T23 Makefile+CI molecule+idempotence | T13,T20,T21,T22 | — | — |
| T24 trivy config job | — | — | T25,T26,T27 |
| T25 CVE report job | — | — | W6 set |
| T26 devsec default-off | — | — | W6 set |
| T27 gitleaks concrete pass | — | — | W6 set |
| T28 restore round-trip | — | T30 | T29 |
| T29 restic stanza authored-only | — | — | T28 |
| T30 DR.md | T28 | — | — |
| T31 ADRs | — | — | T32,T33,T34 |
| T32 git-cliff changelog | — | — | W8 set |
| T33 CODEOWNERS+SECURITY | — | — | W8 set |
| T34 REPO-MAP refresh | T5,T6 | — | W8 set |

**Sequencing assumption** (oracle F5): waves execute strictly in order by default; soft cross-wave data deps beyond encoded edges are safe under that assumption — T25 reads T16's probe artifact as convenience input (falls back to its own extraction if absent), and Wave 5's "Wave 1 complete" prerequisite is enforced by wave order plus the encoded T7→T20 edge.

## Todos
> Implementation + Test = ONE todo. Never separate.
<!-- APPEND TASK BATCHES BELOW THIS LINE WITH edit/apply_patch - never rewrite the headers above. -->

### Wave 1 — Truth & debt zero
- [x] 1. T1: Fix backup.yml risky-file-permissions violations (:126 archive traefik configs, :137 archive authentik media)
  What to do / Must NOT do: Add explicit `mode` parameters to the two `community.general.archive` tasks in `ansible/playbooks/backup.yml` flagged `risky-file-permissions`. Use the mode the surrounding code implies for archives (`'0644'` for readable dumps) with a comment. Must NOT change task semantics (same paths, same archive format), must NOT touch other backup.yml sections.
  Parallelization: Wave 1 | Blocked by: — | Blocks: T12
  References: ansible/playbooks/backup.yml:126 ("Archive Traefik dynamic configs"), :137 ("Archive Authentik media"); baseline debt record in .omo/drafts/homelab-sota-uplift.md Findings; ansible-lint rule docs pattern `mode: '0644'`.
  Acceptance criteria (agent-executable): `cd ansible && ansible-lint --config-file .ansible-lint playbooks/backup.yml 2>&1 | grep -c risky-file-permissions` == 0; `ansible-playbook --syntax-check playbooks/backup.yml` exit 0.
  QA scenarios: happy — lint grep returns 0 and syntax-check exits 0, evidence captures both outputs; failure — if fix introduces a NEW violation class elsewhere in the file, revert the hunk and re-approach with explicit name+mode on both src-level options. Evidence .omo/evidence/task-1-homelab-sota-uplift.txt.
  Commit: Y | `fix(ansible): set explicit modes on backup archive tasks (lint debt 2/4)`

- [x] 2. T2: Fix backup.yml args[module] violation (:188 restic password file)
  What to do / Must NOT do: The task at :188 "Create restic password file" passes an unsupported `mode: '0600'` DIRECTLY to `ansible.builtin.tempfile` (no `args:` block exists — verified; lint error lists tempfile's supported params as path/prefix/state/suffix). FIX = delete the unsupported `mode:` line from the tempfile task. On-disk result is preserved by deletion alone: the subsequent "Write restic password to file" copy task (~:196) already sets `mode: '0600'` on the final content write. Must NOT restructure further, must NOT alter what is written or where.
  Parallelization: Wave 1 | Blocked by: — | Blocks: T12
  References: ansible/playbooks/backup.yml:188 region; ansible-lint rule args[module] docs; existing copy usage patterns in ansible/playbooks/bootstrap.yml.
  Acceptance criteria: `ansible-lint --config-file .ansible-lint playbooks/backup.yml 2>&1 | grep -c 'args\[module\]'` == 0; syntax-check exit 0; `git diff` shows no path/content change for the produced file.
  QA scenarios: happy — grep 0 + diff review confirms semantic parity, logged; failure — if the producing task uses a lookup that cannot carry mode natively, wrap with a follow-up `ansible.builtin.file` state=file mode task instead of args injection. Evidence .omo/evidence/task-2-homelab-sota-uplift.txt.
  Commit: Y | `fix(ansible): drop unsupported mode param from tempfile task (lint debt 3/4)`

- [x] 3. T3: Fix backup.yml key-order[task] violation (:207 restic remote operations)
  What to do / Must NOT do: Reorder keys of the task/block at ~:207 to ansible-lint canonical order (`name, when, block, always`). Pure reorder — zero semantic lines added/removed beyond key position.
  Parallelization: Wave 1 | Blocked by: — | Blocks: T12
  References: ansible/playbooks/backup.yml:207; ansible-lint key-order[task] rule canonical order list.
  Acceptance criteria: `ansible-lint --config-file .ansible-lint playbooks/backup.yml 2>&1 | grep -c key-order` == 0 AND full-file check now clean: `ansible-lint --config-file .ansible-lint playbooks/backup.yml` exit 0; yamllint --strict on the file exit 0.
  QA scenarios: happy — file-scoped ansible-lint exits 0 (first time in repo history), evidence logs output; failure — reorder breaks YAML anchors/tags → run `yamllint --strict playbooks/backup.yml` to localize and re-apply. Evidence .omo/evidence/task-3-homelab-sota-uplift.txt.
  Commit: Y | `fix(ansible): normalize task key order in restic stanza (lint debt 4/4 — file green)`
  
- [x] 4. T4: Add MIT LICENSE file
  What to do / Must NOT do: Create root `LICENSE` containing the standard MIT license text, copyright line `Copyright (c) 2026 tensorov`. Must match the badge/links already claiming MIT in README.md. No other license files created.
  Parallelization: Wave 1 | Blocked by: — | Blocks: —
  References: README.md badges (MIT claimed), README.md License section linking `[MIT](LICENSE)`; standard MIT text https://opensource.org/license/mit.
  Acceptance criteria: `test -f LICENSE && grep -q 'MIT License' LICENSE && grep -q 'tensorov' LICENSE`; `grep -rn 'LICENSE' README.md | head -1` link target now resolves (`ls LICENSE` exit 0).
  QA scenarios: happy — file exists with both greps matching; failure — if user later vetoes MIT (D-H), replace text keeping filename. Evidence .omo/evidence/task-4-homelab-sota-uplift.txt.
  Commit: Y | `chore: add MIT LICENSE (docs already claim it)`

- [x] 5. T5: Fix 3 stale Matrix mentions in README.md
  What to do / Must NOT do: Update exactly three places to reflect shipped reality (mda vendored, pinned, future-deploy documented): (~:45) architecture diagram line "Matrix (planned, unexecuted)" → "Matrix (via matrix-docker-ansible-deploy submodule)"; (:123 area) Tags table row "Matrix (Planned — approved plan, unexecuted)" → "Matrix via guarded wrapper playbooks/matrix.yml (inert until armed)"; (:289 area) Project Structure "matrix/ # Synapse + Element + bridges (Planned — unexecuted)" → reflect vendored submodule reality. Must NOT touch the existing correct "Matrix (mda) — future deployment" section; must NOT invent commands.
  Parallelization: Wave 1 | Blocked by: — | Blocks: T34
  References: README.md:45,:123,:289 (verified stale 2026-08-26); correct-state description in README "Matrix (mda) — future deployment" section (~:159); commit chain 1c1d3ea..0fb9bca.
  Acceptance criteria: `grep -c 'planned, unexecuted' README.md` == 0; `grep -c 'Planned — unexecuted' README.md` == 0; `grep -c 'matrix-docker-ansible-deploy' README.md` >= previous count (mentions preserved/added).
  QA scenarios: happy — all three greps pass; failure — if diagram alignment breaks ASCII art, keep box width by padding dots. Evidence .omo/evidence/task-5-homelab-sota-uplift.txt.
  Commit: Y | `docs(readme): matrix mentions reflect vendored mda reality`

- [x] 6. T6: Fix ansible/README.md drift (playbook table, directory layout, core-version badge)
  What to do / Must NOT do: Three fixes: (a) Playbooks table gains `matrix.yml` row (guarded wrapper, inert default, arm command reference matches README root section verbatim); (b) Directory layout tree gains Phase B roles (garage, mlflow, ollama, open-webui, litellm, llama-factory, unsloth, meilisearch) + vendor entries mash-playbook/devture/matrix-docker-ansible-deploy; (c) align stated ansible-core version with the pin landed in T10 (placeholder: same string as lint.yml install spec post-T10). Must NOT rewrite unrelated sections.
  Parallelization: Wave 1 | Blocked by: — (version string finalized when T10 lands; if T10 not yet merged at write time, write the T10-agreed pin value) | Blocks: T34
  References: ansible/README.md playbook table (~Playbooks section), directory layout block, top badge; .github/workflows/lint.yml:36-37; plan T10 pin decision.
  Acceptance criteria: `grep -c 'matrix.yml' ansible/README.md` >= 1; `grep -cE 'garage|mlflow|ollama' ansible/README.md` >= 3; version string in badge equals string in `.github/workflows/lint.yml` pip spec (diffable grep both files).
  QA scenarios: happy — three greps + cross-file version equality hold; failure — layout tree misrenders → verify monospace alignment manually via sed -n range print. Evidence .omo/evidence/task-6-homelab-sota-uplift.txt.
  Commit: Y | `docs(ansible): readme truth sweep — matrix row, phase-b roles, core version`

- [x] 7. T7: Lean hardening baseline in roles/common (UFW+sysctl, flag-gated default-false) with container probe
  What to do / Must NOT do: PROBE FIRST (Metis F18): in a throwaway privileged container (`docker run --rm --privileged geerlingguy/docker-debian12-ansible:latest` or any debian12 image) exec `ufw status`-equivalent install path and `sysctl -w net.ipv4.ip_forward=1` to prove feasibility; capture output. THEN implement: `roles/common/tasks/hardening.yml` — install ufw; EXACT rule list (oracle F8, lives in `defaults/main.yml` as `common_hardening_ufw_rules:`): default deny incoming, default allow outgoing, `allow 22/tcp`, `allow 80/tcp`, `allow 443/tcp`, `allow from 10.0.0.0/8`, `allow from 172.16.0.0/12`, `allow from 192.168.0.0/16` (full RFC1918 trio for LAN mgmt); enable ufw. Sysctl block (net.ipv4.ip_forward=1) via `ansible.posix.sysctl`. ALL gated by `when: common_hardening_enable | default(false) | bool`; include from roles/common/tasks/main.yml under same guard; `defaults/main.yml` gains `common_hardening_enable: false` with comment "repo documents desired state; flipped at explicit deploy". Must NOT enable by default, must NOT touch bootstrap.yml, must NOT add collections (ufw = community.general [in requirements.yml + lint.yml:37], sysctl = ansible.posix [same]).
  Parallelization: Wave 1 | Blocked by: — | Blocks: T20
  References: docs claims README Services table common row + molecule/common tests/test_default.yml asserts; roles/common/tasks/main.yml current content (packages+docker only); REPO-MAP §7 service-role pattern; probe protocol above.
  Acceptance criteria: probe log shows successful sysctl write inside throwaway container; `grep -A1 'common_hardening_enable' ansible/roles/common/defaults/main.yml` shows `false`; `grep -c 'common_hardening_enable' ansible/roles/common/tasks/main.yml` >= 1; yamllint strict on touched files exit 0; `--syntax-check bootstrap.yml deploy.yml` exit 0.
  QA scenarios: happy — probe + greps + lints green; failure — probe proves NET_ADMIN unavailable even privileged → STOP, document in evidence, degrade deliverable to sysctl-only tasks (skip ufw) and note deviation in commit body. Evidence .omo/evidence/task-7-homelab-sota-uplift.txt (includes raw probe transcript).
  Commit: Y | `feat(common): flag-gated ufw+sysctl hardening baseline (default off)`

- [x] 8. T8: Add meta/main.yml to the 8 roles missing it
  What to do / Must NOT do: Create `meta/main.yml` for garage, litellm, llama-factory, meilisearch, mlflow, ollama, open-webui, unsloth mirroring the exact structure of an existing one (copy `roles/common/meta/main.yml` as template, adjust galaxy_info description per role). Must NOT add dependencies section entries, must NOT touch the 7 roles that already have meta.
  Parallelization: Wave 1 | Blocked by: — | Blocks: T12
  References: ansible/roles/common/meta/main.yml (template); missing-set verified 2026-08-26 (explore audit + Metis F14).
  Acceptance criteria: `for r in garage litellm llama-factory meilisearch mlflow ollama open-webui unsloth; do test -f ansible/roles/$r/meta/main.yml || echo MISS $r; done` prints nothing; yamllint strict over roles/ exit 0.
  QA scenarios: happy — loop silent + lint green; failure — template has role-specific fields mismatched → diff against common's meta and fix field values only. Evidence .omo/evidence/task-8-homelab-sota-uplift.txt.
  Commit: Y | `chore(roles): add meta/main.yml to phase-b roles (consistency)`

### Wave 2 — CI depth
- [x] 9. T9: Blocking check-mode via stub inventory + empirical allowlist
  What to do / Must NOT do: Replace the non-blocking step in `.github/workflows/lint.yml` (:56-58, currently `ansible-playbook --check "$pb" 2>&1 | tail -5 || true`) with a blocking job-step that runs each playbook as: `ansible-playbook --check --diff "$pb" -i 'localhost,' -c local 2>&1 | tail -20` and FAILS the job unless the playbook basename is listed in `.github/ci-check-allowlist.txt`. BUILD THE ALLOWLIST EMPIRICALLY first: locally run all 9 playbooks in stub mode from `ansible/`, record which fail due to vault-undefined vars or missing host facts, allowlist ONLY those with one-line reason comments. Create a dedicated minimal CI inventory alternative if `-i localhost,` proves insufficient for plays referencing group_vars structure — prefer CLI override; do NOT create fake production-looking inventories. HARD MUST-NOT: no step may target `inventories/production/hosts.yml`; no SSH keys/creds anywhere in workflow; `-c local` mandatory; NO extra-vars markers beyond what a playbook demonstrably consumes (no decorative vars).
  Parallelization: Wave 2 | Blocked by: — | Blocks: —
  References: .github/workflows/lint.yml:56-58 current non-blocking step; ansible.cfg:3-5 (host_key_checking False, prod inventory, remote_user root — the D-B hazard); Metis F1 BLOCKER; playbooks list (9 files).
  Acceptance criteria: `grep -n '|| true' .github/workflows/lint.yml` returns nothing in check-mode step; `test -f .github/ci-check-allowlist.txt`; every allowlist line's playbook has a recorded local stub-run transcript in evidence showing its failure reason; actionlint (.github workflow linter, install via official binary) exit 0 on lint.yml.
  QA scenarios: happy — actionlint 0 + allowlist justified + a deliberately-broken temp playbook fails the local simulation of the step; failure — a playbook fails stub-mode for a NON-vault reason (task semantics require real docker daemon etc.) → it goes to allowlist too WITH that reason, never silently dropped. Evidence .omo/evidence/task-9-homelab-sota-uplift.txt.
  Commit: Y | `ci: blocking check-mode via stub inventory + empirical allowlist`

- [x] 10. T10: Pin ansible-core identically across 3 declarations + pip cache in CI
  What to do / Must NOT do: Choose ONE pin spec `<2.19` (e.g., `ansible-core>=2.18.4,<2.19` — pick exact latest available via `pip index versions ansible-core`), apply BYTE-IDENTICAL string to: `.github/workflows/lint.yml` pip install line (~:36), `.pre-commit-config.yaml` ansible-lint hook `additional_dependencies`, `ansible/README.md` badge text. Add `actions/setup-python` `cache: pip` (or actions/cache keyed on requirements hash) to lint.yml. Must NOT jump to >=2.19 (callback_result_format ini behavior unvalidated there — repo gotcha).
  Parallelization: Wave 2 | Blocked by: — | Blocks: T18
  References: lint.yml:36; .pre-commit-config.yaml additional_dependencies block; ansible/README.md badge; Metis F11/F3-three-places; memory gotcha [callback_default] ignored on 2.21.
  Acceptance criteria: single grep extracts identical spec from all three files: `grep -rhoE 'ansible-core[=><][^ ,"]*' .github/workflows/lint.yml .pre-commit-config.yaml ansible/README.md | sort -u | wc -l` == 1; workflow YAML contains cache key; actionlint exit 0.
  QA scenarios: happy — sort -u count 1 + cache line present; failure — pre-commit hook rejects changed additional_dependencies format → run `pre-commit validate-manifest`/run hook manually and adjust syntax only. Evidence .omo/evidence/task-10-homelab-sota-uplift.txt.
  Commit: Y | `ci: pin ansible-core <2.19 uniformly + enable pip cache`

- [x] 11. T11: Scheduled weekly lint run
  What to do / Must NOT do: DECIDED (was open — oracle F9): add `schedule:` cron `'0 4 * * 1'` DIRECTLY to the existing `.github/workflows/lint.yml` triggers block (zero step duplication by construction; a workflow_call refactor is the REJECTED alternative). Concurrency guard so scheduled run cancels stale. Must NOT add any new tool beyond what W1-W2 installed. Note in comment: GitHub schedule fires on default branch only.
  Parallelization: Wave 2 | Blocked by: — | Blocks: —
  References: .github/workflows/lint.yml triggers block; GitHub Actions schedule docs; existing concurrency block style.
  Acceptance criteria: workflow file parses (actionlint 0); cron expression validated (`crontab -l`-style check or online-format grep `cron: '.* \* \* '`); schedule trigger present in lint.yml triggers block.
  QA scenarios: happy — actionlint+grep green; failure — schedule on default-branch-only limitation noted in comment (GitHub behavior). Evidence .omo/evidence/task-11-homelab-sota-uplift.txt.
  Commit: Y | `ci: weekly scheduled audit run`

- [x] 12. T12: Verification-first ansible-lint profile probe → raise toward `shared`
  What to do / Must NOT do: STEP 1 (probe): run `cd ansible && ansible-lint --profile shared . 2>&1 | tail -30` capturing total violation count by rule into evidence. STEP 2 (decision gate recorded in evidence): if new-violation count ≤ 15 after T1-T3/T8 fixes, raise `profile:` in `.ansible-lint` to `shared` and add skip_list entries ONLY for newly-surfaced rules each with inline `# rationale:` comment; if > 15, stay at current profile, record the delta as follow-up debt note in REPO-MAP §9 refresh (T34). HARD RULE: original 4 backup.yml violations must already be genuinely fixed (T1-T3), never skip-listed (Metis F13).
  Parallelization: Wave 2 | Blocked by: T1,T2,T3,T8 | Blocks: —
  References: ansible/.ansible-lint current profile/skip_list/exclude_paths; ansible-lint profiles ladder min→basic→safety→shared→production (official docs); Metis F5/F13.
  Acceptance criteria: evidence contains probe output with counts; post-decision `ansible-lint --config-file .ansible-lint .` exit code is 0 (if raised) or documented-unchanged baseline with rationale; every new skip_list entry has adjacent rationale comment (`grep -B1 '^- ' ansible/.ansible-lint` spot-check).
  QA scenarios: happy — decision + gates logged; failure — raising profile exposes vendor-path leak (findings inside vendor/) → fix exclude_paths FIRST (it must already cover vendor/ since a7c46bc — verify `grep vendor ansible/.ansible-lint`) then re-probe. Evidence .omo/evidence/task-12-homelab-sota-uplift.txt.
  Commit: Y | `chore(lint): raise ansible-lint profile to shared (skip-listed deltas rationaled)` OR `chore(lint): shared-profile probe recorded, raise deferred (delta >15)`

- [x] 13. T13: Makefile parity targets for new CI capabilities
  What to do / Must NOT do: Add Makefile targets mirroring CI so local == remote: `make check-mode` (same stub-inventory command loop + allowlist logic reading .github/ci-check-allowlist.txt), placeholder-safe `make molecule` (implemented fully in T23 — here emit clear "not wired yet" error exit 1 if hit early). Must NOT duplicate allowlist content inline in Makefile (source = the .github file).
  Parallelization: Wave 2 | Blocked by: T9 | Blocks: T23
  References: Makefile existing target style (lint/syntax-check blocks); T9 artifacts (.github/ci-check-allowlist.txt is a hard input — oracle F5).
  Acceptance criteria: `make -n check-mode` prints the stub-inventory loop; `make check-mode` locally reproduces CI verdict on clean tree; shellcheck passes on any embedded shell (`make lint` still exit-current-baseline).
  QA scenarios: happy — make -n shows correct expansion; failure — make recipe tabs vs spaces breakage → verify via `make -n`. Evidence .omo/evidence/task-13-homelab-sota-uplift.txt.
  Commit: Y | `build: make check-mode parity with CI`

### Wave 3 — Secrets hygiene
- [x] 14. T14: Complete gitignore coverage for vault paths + annotated tracked-staging exception
  What to do / Must NOT do: DECISION (Metis F7): staging vault `ansible/inventories/staging/group_vars/all/vault.yml` STAYS tracked-and-encrypted (untracking would drop it from fresh clones). Add ignore patterns covering ALL OTHER vault locations at any depth: `**/group_vars/all/vault.yml`, `**/group_vars/all/matrix_vault.yml`, `**/mash_vault.yml` analogues, `**/vault-password` — in BOTH root .gitignore and ansible/.gitignore replacing path-specific lines. Add an explicit comment block above them: tracked-encrypted exception for staging vault with rationale + pointer to rotate-secrets.yml for rotation. Verify no NEW pattern accidentally matches an intentionally-tracked file (only staging vault is).
  Parallelization: Wave 3 | Blocked by: — | Blocks: —
  References: root .gitignore:11-13; ansible/.gitignore:1-6; `git ls-files | grep -i vault` current truth (staging vault only); Metis F7.
  Acceptance criteria: `git ls-files | grep -i vault` still lists exactly the staging vault + 3 samples + `ansible/decrypt_vault_password.sh` (tracked GPG helper that legitimately matches the grep — 5 entries total, verified baseline); `git check-ignore -v ansible/group_vars/all/vault.yml ansible/inventories/staging/group_vars/all/vault.yml` shows first ignored-by-new-pattern and second NOT ignored (negated or unmatched) — if patterns can't express this cleanly, use explicit `!ansible/inventories/staging/group_vars/all/vault.yml` negation line under the pattern.
  QA scenarios: happy — check-ignore matrix matches decision table in evidence; failure — negation line conflicts with later pattern → order-sensitive placement per gitignore last-match-wins, re-test matrix. Evidence .omo/evidence/task-14-homelab-sota-uplift.txt.
  Commit: Y | `chore(secrets): depth-proof vault gitignores + annotated staging exception`

- [x] 15. T15: rotate-secrets writes credentials to local 0600 file instead of stdout
  What to do / Must NOT do: Replace the debug-display block (rotate-secrets.yml:31-43 region printing generated passwords) with: write to `./rotated-credentials-{{ lookup('pipe','date +%Y%m%dT%H%M%S') }}.txt` via `ansible.builtin.copy` `mode: '0600'`, content = formatted key:value block, plus printed PATH-ONLY notice (never values) reminding operator to move values into encrypted vault and shred the file. ALSO append `rotated-credentials-*.txt` to `ansible/.gitignore` (enforces the never-commit rule mechanically). Add `no_log: true` ONLY on tasks whose params embed secret VALUES (copy content), never as blanket silence replacing operator feedback (Metis F9 forbids bare no_log making playbook useless). Keep generation logic byte-equivalent.
  Parallelization: Wave 3 | Blocked by: - | Blocks: -
  References: ansible/playbooks/rotate-secrets.yml:31-43; Metis F9 + oracle F4; copy module mode kwarg; ansible/.gitignore post-T14 state.
  Acceptance criteria: `--syntax-check rotate-secrets.yml` exit 0; `grep -n 'debug:' ansible/playbooks/rotate-secrets.yml | wc -l` == 0 within the credential section (path-notice debug allowed elsewhere); `grep -n "mode: '0600'" ...` >= 1; `grep -n 'rotated-credentials' ansible/.gitignore` matches; yamllint strict exit 0.
  QA scenarios: happy — greps + syntax green, dry design review confirms values only in file content var; failure — iso8601 fact unavailable without gather_facts on localhost play → derive timestamp via lookup('pipe','date +%Y%m%dT%H%M%S') and note it. Evidence .omo/evidence/task-15-homelab-sota-uplift.txt.
  Commit: Y | `fix(secrets): rotate-secrets outputs to 0600 file, not stdout`

### Wave 4 — Dependency automation
- [x] 16. T16: Renovate dry-run coverage probe (GATE before any deletion)
  What to do / Must NOT do: Prove Renovate covers >= current dependabot surface on THIS repo BEFORE touching dependabot.yml (Metis F17). Attempt self-hosted CLI dry-run locally (`npx --yes renovate --platform=local` — NOTE per official docs, `--dry-run=full` is NOT supported on platform=local and silently falls back to `lookup`; derive matched-dependency counts from the extraction/lookup log sections, do not expect full-mode artifacts). If CLI unavailable offline, fall back to `renovate-config-validator` + a manual regex audit enumerating every image-tag line the ansible+regex managers WOULD match. Produce artifact `.omo/evidence/renovate-probe.txt`: per-manager matched-dependency counts vs current dependabot coverage (4 role dirs docker + gh-actions) and an explicit GO/NO-GO line. NO-GO fallback: extend existing dependabot.yml to all 15 role dirs + pip ecosystem instead; wave ends there.
  Parallelization: Wave 4 | Blocked by: - | Blocks: T17
  References: docs.renovatebot.com managers (ansible-galaxy/ansible/docker-compose/github-actions/regex); .github/dependabot.yml current state; Metis F17.
  Acceptance criteria (agent-executable): renovate-probe.txt exists containing per-manager counts and a line matching '^VERDICT: (GO|NO-GO)'.
  QA scenarios: happy — artifact shows GO with counts >= baseline; failure — npx offline -> manual-audit path still yields explicit verdict. Evidence .omo/evidence/task-16-homelab-sota-uplift.txt (+renovate-probe.txt).
  Commit: N (evidence only) | -

- [x] 17. T17: Add renovate.json (gitSubmodules DISABLED) + remove dependabot.yml
  What to do / Must NOT do: Only after T16 GO. Create root `renovate.json`: enabledManagers [ansible-galaxy, ansible, docker-compose, github-actions, regex]; custom regex manager matching image: lines inside roles/*/templates/*.yml.j2 with docker datasource; weekly schedule ("before 5am on monday"); EXPLICIT `"gitSubmodules": {"enabled": false}` block (Metis F6 BLOCKER); DECIDED (was open — oracle F9): `"rangeStrategy": "replace"` (homelab wants visible in-place tag bumps, not pin-locking). Delete .github/dependabot.yml. Must NOT enable automerge on anything; must NOT reference submodule paths anywhere.
  Parallelization: Wave 4 | Blocked by: T16 | Blocks: -
  References: Metis F6; T16 GO artifact; Renovate configuration reference.
  Acceptance criteria: jq . exit 0; jq -e '.gitSubmodules.enabled == false' exit 0; test ! -f .github/dependabot.yml; npx --yes renovate-config-validator exit 0.
  QA scenarios: happy — all four assertions green; failure — validator rejects regex-manager syntax -> fix per manager examples, revalidate. Evidence .omo/evidence/task-17-homelab-sota-uplift.txt.
  Commit: Y | `ci(deps): adopt Renovate (all surfaces, submodules pinned hard-off), drop dependabot`

### Wave 5 — Molecule wired (PREREQUISITE: Wave 1 merged — common verify asserts hardening behavior)
- [x] 18. T18: Probe raw molecule run -> per-scenario strategy table
  What to do / Must NOT do: Install toolchain in a local venv (`pip install 'molecule>=25' 'molecule-plugins[docker]' 'ansible-core<T10-pin>'`). Run ONE scenario raw without repairs (`molecule test -s authentik` from the extras/molecule dir per its molecule.yml paths). Capture the full failure transcript. Produce a strategy table IN EVIDENCE for all 6 scenarios: which converge tasks hit docker_compose_v2/systemd (Metis F16: traefik already dodges via deploy_all_services:false; authentik does not), chosen strategy per scenario: (a) flag-off render-only + static `docker compose config` validation [DEFAULT], or (b) real converge needing DinD. Choose (b) ONLY if (a) cannot assert meaningful value for that role.
  Parallelization: Wave 5 | Blocked by: T10 | Blocks: T19,T20,T21,T22
  References: ansible/extras/molecule/*/molecule.yml + converge.yml (all six read); roles/traefik/tasks/main.yml:55 gate; Metis F16.
  Acceptance criteria: evidence contains raw-run transcript AND a 6-row strategy table with one chosen letter per row.
  QA scenarios: happy — table complete with transcript; failure — docker unavailable locally at all -> STOP wave, report BLOCKED with environment proof (do not fake runs). Evidence .omo/evidence/task-18-homelab-sota-uplift.txt.
  Commit: N (evidence only) | -

- [x] 19. T19: Callback swap + image-tag pinning across all 6 molecule.yml
  What to do / Must NOT do: In EVERY ansible/extras/molecule/*/molecule.yml: replace `stdout_callback: yaml` with `stdout_callback: default` (+ add `result_format: yaml` under the defaults section key this molecule version honors - verify via one smoke run) mirroring commit 657e583 mechanics (Metis F4); pin geerlingguy image from `:latest` to a dated tag (query Docker Hub for latest debian12-ansible tag, record choice) keeping MOLECULE_DISTRO parameterization (Metis F10).
  Parallelization: Wave 5 | Blocked by: T18 | Blocks: T20,T21,T22
  References: all six molecule.yml lines with stdout_callback (authentik:21, common:19, gitlab:21, services:21, supabase:21, traefik:24); 657e583 diff as the canonical fix pattern.
  Acceptance criteria: grep -r "stdout_callback: yaml" ansible/extras/molecule/ returns EMPTY; grep -r ":latest" ansible/extras/molecule/*/molecule.yml returns EMPTY; yamllint strict on molecule dirs exit 0.
  QA scenarios: happy - both greps empty + lint green; failure - result_format key placement ignored by molecule config schema -> consult molecule docs settings reference and place under correct section, re-smoke. Evidence .omo/evidence/task-19-homelab-sota-uplift.txt.
  Commit: Y | `fix(molecule): default callback + pinned images (unblock runs)`

- [~] 20. T20: Repair + deepen common & traefik scenarios
  What to do / Must NOT do: COMMON: converge.yml sets `common_hardening_enable: true` explicitly (scenario-local flip; repo default stays false - Metis F12), verify asserts ufw active + ip_forward=1 INSIDE scenario only. TRAEFIK: keep deploy_all_services:false dodge; deepen verify to assert rendered dynamic-config count matches templates inventory (stat each expected file path) and static `docker compose config` validation of the rendered compose where feasible per T18 strategy. NO new scenario directories (Metis F15).
  Parallelization: Wave 5 | Blocked by: T7,T18,T19 | Blocks: T23
  References: extras/molecule/{common,traefik}/ full trees; T7 hardening vars names; T18 strategy rows for these two.
  Acceptance criteria: `molecule test -s common` exit 0 AND `-s traefik` exit 0 (logs captured); second-converge idempotence line changed=0 visible in common log; repo defaults STILL false (`grep -A1 common_hardening_enable ansible/roles/common/defaults/main.yml` shows false).
  QA scenarios: happy - both suites green + idempotence proof + default-false intact; failure - ufw unassertable even privileged per T7 probe fallback -> common verifies sysctl+package-presence only, deviation logged. Evidence .omo/evidence/task-20-homelab-sota-uplift.txt.
  Commit: Y | `test(molecule): repair common+traefik scenarios (hardening-aware, deepened)`

- [~] 21. T21: Repair authentik & gitlab scenarios per strategy table
  What to do / Must NOT do: Apply the T18-chosen strategy per scenario (likely render-only + compose config validation). Set any needed flags explicitly in converge.yml (never repo defaults). Keep existing vault_* test-var patterns working.
  Parallelization: Wave 5 | Blocked by: T18,T19 | Blocks: T23
  References: extras/molecule/{authentik,gitlab}/ trees; T18 table rows.
  Acceptance criteria: molecule test -s authentik AND -s gitlab exit 0 with logs; no repo defaults flipped (git diff of roles/**/defaults empty).
  QA scenarios: happy/failure per strategy row; failure - compose config validation exposes template error -> that is a REAL finding: fix template if first-party, else scope assertion and log vendored issue. Evidence .omo/evidence/task-21-homelab-sota-uplift.txt.
  Commit: Y | `test(molecule): repair authentik+gitlab scenarios`

- [~] 22. T22: Repair supabase & services scenarios per strategy table
  What to do / Must NOT do: Same discipline as T21 applied to supabase and services trees.
  Parallelization: Wave 5 | Blocked by: T18,T19 | Blocks: T23
  References: extras/molecule/{supabase,services}/ trees; T18 table rows.
  Acceptance criteria: molecule test -s supabase AND -s services exit 0 with logs; repo defaults untouched.
  QA scenarios: same pattern as T21. Evidence .omo/evidence/task-22-homelab-sota-uplift.txt.
  Commit: Y | `test(molecule): repair supabase+services scenarios`

- [~] 23. T23: Makefile targets + changed-role-scoped CI molecule job + idempotence proofs
  What to do / Must NOT do: Implement real `make molecule` (runs all six) and `make molecule-s S=NAME`; add CI job `molecule` in a workflow (new .github/workflows/molecule.yml or extend lint.yml - choose separate file for runtime isolation) triggered on PRs touching ansible/roles/**, mapping changed role -> scenario name (traefik->traefik etc.; roles WITHOUT scenarios map to none and skip); capture idempotence (second converge changed=0) for the trio into CI output. Concurrency + timeout guards. Must NOT run molecule on main-push (PR-gated only) to bound runner minutes.
  Parallelization: Wave 5 | Blocked by: T13,T20,T21,T22 | Blocks: -
  References: Makefile T13 placeholder target; T18-T22 artifacts; GitHub Actions path-filtering docs.
  Acceptance criteria: make -n molecule expands six-suite loop; workflow YAML actionlint 0; a PR-simulation locally (act not required - logic review + path-mapping unit grep) documented; trio idempotence lines present in stored logs.
  QA scenarios: happy - expansion + actionlint + logs; failure - scenario-name mapping gap for vendor-prefixed roles -> explicit skip table committed alongside workflow. Evidence .omo/evidence/task-23-homelab-sota-uplift.txt.
  Commit: Y | `ci(molecule): pr-gated scoped runs + make targets`

### Wave 6 — Security scanning
- [x] 24. T24: trivy misconfig scan job, first-party paths only
  What to do / Must NOT do: Add CI step/job running `trivy config --scanners misconfig` scoped EXPLICITLY to first-party dirs: ansible/roles/*/templates, ansible/playbooks, ansible/group_vars — NEVER vendor/** or extras/** (Metis F8). Exit policy documented in the workflow comment: fail on CRITICAL/HIGH with available fix; otherwise report-only artifact upload. Install trivy via official installer action pinned version.
  Parallelization: Wave 6 | Blocked by: - | Blocks: -
  References: trivy docs (misconfiguration scanning); Metis F8; lint.yml job structure for placement choice.
  Acceptance criteria: workflow YAML actionlint 0; scan command string contains no vendor/extras path; one LOCAL run of the exact command captured as evidence artifact with finding counts + policy verdict.
  QA scenarios: happy — local run + actionlint green; failure — trivy floods on jinja templates -> add `.trivyignore` entries ONLY for confirmed false-positive IDs each with rationale comment. Evidence .omo/evidence/task-24-homelab-sota-uplift.txt.
  Commit: Y | `ci(security): trivy misconfig scan (first-party scope, explicit policy)`

- [x] 25. T25: Scheduled image-CVE report job
  What to do / Must NOT do: Script `scripts/collect-images.sh` extracting unique `image:` refs from first-party templates+playbooks (same scope rule as T24), then `trivy image --severity CRITICAL,HIGH --ignore-unfixed` per ref in a weekly scheduled workflow producing a markdown report artifact. REPORT-ONLY (no gate) this wave. Must NOT pull images larger than a size cap guard (skip >2GB with notice line) to protect runner minutes.
  Parallelization: Wave 6 | Blocked by: - | Blocks: -
  References: T24 workflow file; image refs inventory from Renovate probe artifact (T16).
  Acceptance criteria: script passes shellcheck; workflow scheduled cron valid (actionlint); one manual trigger run evidence with report attached.
  QA scenarios: happy — report generated listing N images; failure — private/unreachable registry ref -> skip-line in report, not job failure. Evidence .omo/evidence/task-25-homelab-sota-uplift.txt.
  Commit: Y | `ci(security): weekly image cve report (report-only)`

- [x] 26. T26: devsec.hardening collection wired default-off
  What to do / Must NOT do: Add `devsec.hardening` to ansible/requirements.yml AND to the hardcoded collection install list in .github/workflows/lint.yml (~:37) IN THE SAME COMMIT (Metis F3 — CI breaks otherwise). In roles/common/tasks/main.yml add guarded include_role: os_hardening when `cis_hardening_enable | default(false) | bool`; defaults/main.yml gains that flag false with comment distinguishing it from lean baseline flag (T7). Must NOT enable, must NOT add ssh_hardening/nginx_hardening includes (deferred), must NOT pin collection version beyond requirements.yml entry format consistency.
  Parallelization: Wave 6 | Blocked by: - | Blocks: -
  References: requirements.yml current 4 collections; lint.yml:37 list; Metis F3/F12; roles/common structure post-T7.
  Acceptance criteria: grep devsec matches BOTH requirements.yml and lint.yml; jq/yamllint green on both; syntax-check deploy.yml bootstrap.yml exit 0 (collection resolves locally after `ansible-galaxy install -r requirements.yml` executed as part of QA); defaults flag false grep.
  QA scenarios: happy — dual greps + resolved include via local galaxy install + syntax green; failure — galaxy install offline in CI cache -> vendor the collection? NO — instead document retry/network requirement in workflow comment (collections install already required there). Evidence .omo/evidence/task-26-homelab-sota-uplift.txt.
  Commit: Y | `feat(common): cis hardening layer default-off (devsec.hardening)`

- [x] 27. T27: gitleaks concrete pass — detect repo-wide, tune only proven noise
  What to do / Must NOT do: Run `gitleaks detect --source . --report-path /tmp/gl.json --redact` (v8.24 pre-commit-pinned binary or standalone). NOTE: this full-repo pass deliberately scans vendor/** and extras/** — per the guardrail exception, `.gitleaksignore` suppression IS the enforcement mechanism (reconciles Metis F8 with F21). For EVERY finding inside vendor/** or extras/**: add precise path/allowlist entries to `.gitleaksignore` WITH rationale comment lines above (commit ids or rule ids). Findings in FIRST-PARTY code are NEVER ignored — each is either a true leak (STOP, report to user, fix) or a false positive requiring inline `# gitleaks:allow` with justification. Deliverable closes only with clean exit on re-run.
  Parallelization: Wave 6 | Blocked by: - | Blocks: -
  References: gitleaks docs (detect, .gitleaksignore format); pre-commit config pin; Metis F21 (concrete deliverable, no 'optional').
  Acceptance criteria: final `gitleaks detect --source . --redact` exit 0; every .gitleaksignore line preceded by rationale (`grep -cB1` spot pattern documented); zero first-party suppressions (`grep -v vendor .gitleaksignore | grep -v extras` shows none beyond comments).
  QA scenarios: happy — clean re-run exit 0; failure — true positive found in first-party code → STOP todo, escalate to user before any suppression, evidence records escalation. Evidence .omo/evidence/task-27-homelab-sota-uplift.txt.
  Commit: Y | `chore(security): gitleaks full-pass tuning (vendored noise allowlisted)`

### Wave 7 — DR
- [x] 28. T28: Synthetic restore round-trip playbook (fully runnable, disposable)
  What to do / Must NOT do: Create `ansible/playbooks/dr_restore_verify.yml`: play on localhost — start throwaway postgres container (postgres:16-alpine via community.docker), seed demo schema+rows, dump using THE SAME command shape backup.yml uses (docker_container_exec pg_dump), destroy+recreate fresh container, restore the dump, assert row-count equality via query module, teardown always. Entirely synthetic — never touches prod data, never reads real dumps (Metis F19 split part a). Idempotent-safe with explicit teardown block.
  Parallelization: Wave 7 | Blocked by: - | Blocks: T30
  References: backup.yml pg_dump task (~:148-157 matrix stanza, other stanzas same technique); community.docker container modules; Metis F19.
  Acceptance criteria: `ansible-playbook --syntax-check playbooks/dr_restore_verify.yml` exit 0; REAL local run exits 0 printing SEED_ROWS==RESTORED_ROWS assertion line; second consecutive run also exit 0 (teardown correctness).
  QA scenarios: happy — two consecutive green runs logged with assertion line; failure — docker socket absent locally -> BLOCKED evidence (env constraint), playbook still delivered syntax-green. Evidence .omo/evidence/task-28-homelab-sota-uplift.txt.
  Commit: Y | `feat(dr): synthetic restore round-trip verification playbook`

- [x] 29. T29: restic check stanza authored-only behind default-false guard
  What to do / Must NOT do: Extend backup.yml with guarded block `when: restic_check_enable | default(false) | bool`: `restic check` + `--read-data-subset 5%` against configured repo, tagged db-matrix-style for skip flexibility. AUTHORED-ONLY: never executed here, not even dry (Metis F19 — real remote repo = prod infra). defaults var documented in group_vars sample? NO — keep var un-documented-by-default like matrix_deploy_enabled pattern (comment-in-playbook suffices).
  Parallelization: Wave 7 | Blocked by: - | Blocks: -
  References: backup.yml restic section ~:207-224 (post-T1-T3 state); Metis F19; matrix wrapper guard precedent.
  Acceptance criteria: syntax-check exit 0; guard-default-false grep; PROOF OF INERTNESS: `ansible-playbook playbooks/backup.yml --list-tasks` succeeds and the check tasks show skipped-under-guard marker in a localhost-tagged dry inspection (documented method in evidence).
  QA scenarios: happy — greps + inertness proof; failure — tag collision with existing restic tags -> namespace new tag `dr-check`. Evidence .omo/evidence/task-29-homelab-sota-uplift.txt.
  Commit: Y | `feat(backup): guarded restic integrity check stanza (inert default)`

- [x] 30. T30: DR runbook docs/runbooks/DR.md
  What to do / Must NOT do: Write runbook covering: per-stack restore procedure (traefik configs archive, authentik media archive, each pg dump, garage data), how dr_restore_verify fits, restic restore flow (commands copied verbatim from backup/restore.yml where possible), RTO/RPO notes placeholder table. Every command must appear verbatim in an existing artifact or be flagged NEW-COMMAND with justification. Link from README Backup section one line.
  Parallelization: Wave 7 | Blocked by: T28 | Blocks: -
  References: backup.yml + restore.yml full read; T28 playbook; README Backup & Retention section anchor.
  Acceptance criteria: file exists >=80 lines; every fenced command grep-verifiable against named sources (script the check into evidence); README contains link.
  QA scenarios: happy — command-audit script exit 0; failure — a needed command exists nowhere -> implement as commented TODO in runbook marked NEEDS-TASK (not silently invented). Evidence .omo/evidence/task-30-homelab-sota-uplift.txt.
  Commit: Y | `docs(dr): disaster recovery runbook`

### Wave 8 — Showcase
- [x] 31. T31: ADR scaffold + ADR-0001..0003
  What to do / Must NOT do: Create docs/adr/README.md (template + index table) and three ADRs in Nygard format (Status/Context/Decision/Consequences): 0001 minio→garage replacement rationale (sources: REPO-MAP §5 + commit 06bb25a); 0002 matrix-mda-vendor decision (submodule pin over fork; sources: plan ansible-matrix-mda-vendor TL;DR + D5/D6); 0003 sota-uplift approach itself INCLUDING rejected alternatives (release-please vs git-cliff chosen here — Metis F20; SOPS/K8s deferrals D-I). Plain markdown only (no site generator — Metis F22).
  Parallelization: Wave 8 | Blocked by: - | Blocks: -
  References: REPO-MAP.md sections; .omo/plans/ansible-matrix-mda-vendor.md TL;DR; draft homelab-sota-uplift.md decisions D-A..D-I.
  Acceptance criteria: 4 files exist; each ADR has all four Nygard sections (grep); index table lists all three with links.
  QA scenarios: happy — structural greps green; failure — historical detail uncertain for 0001/0002 -> cite commit hashes as evidence anchors rather than reconstructing narrative. Evidence .omo/evidence/task-31-homelab-sota-uplift.txt.
  Commit: Y | `docs(adr): decision records 0001-0003`

- [x] 32. T32: git-cliff changelog config + make target
  What to do / Must NOT do: Add cliff.toml (conventional-commits groups feat/fix/docs/chore matching repo history style), `make changelog` target running `git cliff -o CHANGELOG.md`, generate initial CHANGELOG.md committed once. Chosen OVER release-please (rejected alternative recorded in ADR-0003 — Metis F20). No CI auto-regen loop this wave (manual target only).
  Parallelization: Wave 8 | Blocked by: - | Blocks: -
  References: git-cliff docs config format; repo conventional history (git log --pretty=%s sample); Makefile style.
  Acceptance criteria: `git cliff --config cliff.toml --output /tmp/cl-test.md` exit 0 non-empty; CHANGELOG.md committed contains >=10 entries matching known commits; make -n changelog expands correctly.
  QA scenarios: happy — generation + content spot-match; failure — git-cliff binary absent -> pip/cargo install path documented in Makefile help comment. Evidence .omo/evidence/task-32-homelab-sota-uplift.txt.
  Commit: Y | `build: changelog via git-cliff`

- [x] 33. T33: CODEOWNERS + SECURITY.md
  What to do / Must NOT do: `.github/CODEOWNERS`: `* @tensorov` (+ per-dir rows for ansible/vendor/* noting submodule ownership caveat). SECURITY.md: private-contact reporting path (user's preferred channel placeholder clearly marked TO-FILL by owner), supported scope, disclosure expectations. No fake emails/keys.
  Parallelization: Wave 8 | Blocked by: - | Blocks: -
  References: GitHub CODEOWNERS syntax; standard SECURITY.md template sections.
  Acceptance criteria: files exist; CODEOWNERS parses per github docs subset used (manual review checklist in evidence); SECURITY.md has no real secret values.
  QA scenarios: happy — presence + review checklist; failure — user contact unknown -> leave explicit TO-FILL marker (task notes follow-up with user, not blocking). Evidence .omo/evidence/task-33-homelab-sota-uplift.txt.
  Commit: Y | `chore: codeowners + security policy`

- [~] 34. T34: REPO-MAP refresh (stale lint-config sections + uplift cross-index)
  What to do / Must NOT do: Update docs/REPO-MAP.md: §6/§9 stale descriptions of lint config (vendor exclusion landed a7c46bc — Metis noted staleness; profile state post-T12); add "SOTA uplift" section indexing what landed where (W1-W8 one-liners with commit refs); refresh role inventory counts if meta files change nothing structural (they don't — note only). Keep REPO-MAP's ground-truth voice; date-stamp the revision.
  Parallelization: Wave 8 | Blocked by: T5,T6 | Blocks: -
  References: docs/REPO-MAP.md full; Metis F14-note; all wave artifacts.
  Acceptance criteria: revision date updated; stale claims corrected (grep old wrong statements return 0 — enumerate them in evidence BEFORE edit); new section present with links.
  QA scenarios: happy — before/after grep audit in evidence; failure — conflict between REPO-MAP and newer reality elsewhere -> REPO-MAP wins as canonical, fix the OTHER side instead. Evidence .omo/evidence/task-34-homelab-sota-uplift.txt.
  Commit: Y | `docs: repo-map refresh post sota-uplift`

## Final verification wave
> Runs in parallel after ALL todos. ALL must APPROVE. Surface results and wait for the user's explicit okay before declaring complete.
- [~] F1. Plan compliance audit — every todo T1-T34 checked against its acceptance criteria; evidence files exist for all 34 + probe artifacts (renovate-probe, molecule strategy table); no todo unchecked without a documented NO-GO/fallback branch actually taken.
- [~] F2. Code quality review — full gate set from clean state: `yamllint --strict .` exit 0; `ansible-lint --config-file .ansible-lint .` exit code matches post-T12 documented state; syntax-check all 10 playbooks (9 original + dr_restore_verify) exit 0 each; all 7 submodules pristine (`git -C <sm> status --porcelain` empty ×7); actionlint on every workflow file; shellcheck clean; no `$ANSIBLE_VAULT` in any .sample; gitleaks detect exit 0.
- [~] F3. Real manual QA — from repo root: `make lint`, `make check-mode`, `make changelog`, one end-to-end `molecule test -s common`, `ansible-playbook playbooks/dr_restore_verify.yml` twice consecutively green; verify CI would pass by dry-inspecting every workflow with actionlint + step-command local replay where feasible.
- [~] F4. Scope fidelity — D5/D6 audit: zero non-parse executions against homelab across ALL evidence transcripts (grep evidence dir for ssh/docker/scp patterns against prod host/IP); production inventory never referenced by CI files; defaults `common_hardening_enable`, `cis_hardening_enable`, `restic_check_enable` all still false in tree; deferred list items (mkdocs/EDA/Semaphore/SOPS/Terraform/digest-pinning-all/new-molecule-dirs) absent from diff; Renovate config contains gitSubmodules disable.

## Commit strategy
- One conventional commit per task, messages specified per-todo; direct commits to `main` (repo convention).
- Evidence files (.omo/evidence/) and plan artifacts stay UNSTAGED per repo convention — workers stage only their own product files.
- NO push until final verification wave approves AND user gives explicit okay (precedent: matrix plan push was user-commanded).
- Wave-gated merging order enforced by dependency matrix; within waves, parallelizable tasks may land in any order but each commit stays atomic and revertible.
- NEVER committed: vault-password, real vault content, rotated-credentials-*.txt outputs, molecule run artifacts outside evidence convention.

## Success criteria
- ansible-lint exits 0 (or documented post-profile-raise state) with ZERO accepted debt — the 4 backup.yml violations genuinely fixed.
- README.md and ansible/README.md contain zero false claims (Matrix staleness gone, UFW/sysctl claim now backed by real flag-gated code, LICENSE exists, version pins consistent in 3 places).
- CI blocks on check-mode via stub inventory (no `|| true`), runs weekly, includes trivy misconfig scan (first-party scope) and weekly CVE report; molecule job gates PRs touching mapped roles.
- All six molecule scenarios run green locally with pinned images and default callback; trio proves idempotence.
- Renovate live-configured covering requirements.yml + task-image-tags + compose templates (+ jinja regex surface), gitSubmodules hard-disabled, dependabot removed after coverage proof.
- Secrets hygiene: depth-proof gitignores with annotated staging exception; rotate-secrets writes 0600 file not stdout.
- DR: synthetic restore round-trip reproducibly green twice; restic stanza present-but-inert; DR.md runbook command-audited.
- Showcase: 3 ADRs + template, CHANGELOG generated via git-cliff, CODEOWNERS+SECURITY.md present, REPO-MAP refreshed and date-stamped.
- Every deliverable backed by agent-executable evidence under .omo/evidence/task-<N>-homelab-sota-uplift.txt; F1-F4 all APPROVE.
