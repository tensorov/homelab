---
slug: homelab-sota-uplift
status: drafting
intent: unclear
pending-action: write .omo/plans/homelab-sota-uplift.md
approach: <fill: the approach you intend to plan>
---

# Draft: homelab-sota-uplift

## Components (topology ledger)
<!-- Lock the SHAPE before depth. One row per top-level component that can succeed or fail independently. -->
<!-- id | outcome (one line) | status: active|deferred | evidence path -->

| id | component (outcome) | status | evidence |
|----|---------------------|--------|----------|
| C1 | Testing pyramid: lint → syntax → check-mode → molecule role tests run in CI | hypothesis→verify | explore bg_5b434b7a |
| C2 | Security-as-code: secret scanning, IaC misconfig scanning, image CVE scanning, hardening baseline | hypothesis→verify | explore + librarian bg_4398f019 |
| C3 | Dependency automation: version bumps for collections/roles/images via Renovate or dependabot | hypothesis→verify | librarian |
| C4 | Ops reliability: backup RESTORE verification, scheduled health runs, DR runbook as code | hypothesis→verify | librarian |
| C5 | Docs/DX showcase: mkdocs-material site, ADRs, architecture diagrams, changelog/release automation | hypothesis→verify | explore + librarian |
| C6 | Debt zero: 4 backup.yml lint violations fixed, 3 stale README Matrix mentions corrected | known fact | repo state 2026-08-26 |

## Open assumptions (announced defaults)
<!-- assumption | adopted default | rationale | reversible? -->

- "SOTA" definition | engineering-excellence bar (testing+security+automation+docs), NOT public-fame showcase first | repo is private homelab infra; value = correctness & maintainability | yes
- Execution risk boundary | D5-style rule carries over: nothing runs against live homelab without explicit arming; molecule tests run against disposable containers only | precedent from ansible-matrix-mda-vendor plan | no (safety)
- Wave granularity | uplift split into independent waves so user can approve subsets | large scope | yes

## Findings (cited - path:lines)

### Verified internally (explore bg_5b434b7a + orchestrator re-verification 2026-08-26)

TESTING:
- molecule scaffolding EXISTS: `ansible/extras/molecule/{common,traefik,authentik,gitlab,supabase,services}` (6 of 15 roles) — ZERO wiring: no `molecule` target in Makefile (grep=0), no molecule step in `.github/workflows/lint.yml` (grep=0). Docker driver, geerlingguy images, stat-based verify.
- `molecule/common` verify asserts "Check UFW is active" + sysctl ip_forward — would FAIL: feature absent from code.
- check-mode CI step NON-BLOCKING: `.github/workflows/lint.yml:56-57` `ansible-playbook --check "$pb" ... || true`.
- 9/15 roles have zero molecule coverage. health.yml (21 uri checks) is runtime-manual only.

CI/CD (lint.yml fully read):
- Single job: yamllint --strict / ansible-lint / syntax-check loop / check-mode (`|| true`) / pre-commit / shellcheck / 2× vault-sample guards / repos-consistency (exit 0 always).
- MISSING: no schedule/cron, no security-scan jobs, no pip cache, no version-matrix, no release automation (1 tag v0.1.0, no CHANGELOG), ansible-core installed as range `>=2.13,<2.19` (non-reproducible).

SECURITY:
- Staging vault `ansible/inventories/staging/group_vars/all/vault.yml` GIT-TRACKED, encrypted ($ANSIBLE_VAULT;1.1;AES256 verified) — plaintext remains in history (REPO-MAP P0, values were placeholders).
- GITIGNORE GAP: root `.gitignore:11-13` + `ansible/.gitignore:1-6` cover ONLY `group_vars/all/vault*.yml` production paths — staging vault path NOT ignored → decrypted-in-place would silently stage.
- rotate-secrets.yml:32,43 prints generated passwords via debug → stdout/log leakage.
- gitleaks v8.24.0 pre-commit (default rules, no .gitleaks.toml); detect-private-key hook present.
- NO trivy/checkov/kics anywhere (find empty).
- HARDENING ABSENT: grep ufw|sysctl over roles/common + bootstrap.yml = EMPTY, while README Services table ("common | Packages, Docker, UFW, sysctl"), ansible/README bootstrap row, AND molecule/common test ALL claim it. Docs lie.
- ansible.cfg:3 `host_key_checking=False`, :5 `remote_user=root`; ports bound 127.0.0.1 per service-role pattern (REPO-MAP §7).

DOCS/DX:
- LICENSE FILE ABSENT; README links [MIT](LICENSE) + MIT badge.
- 3 stale Matrix mentions confirmed: README.md:45 (diagram), :123 (Tags row), :289 (Project Structure) — contradicts the mda runbook section in same file.
- ansible/README.md drift: lists 8 playbooks (matrix.yml missing), directory layout omits Phase B roles (garage/mlflow/etc), badge says core>=2.18 vs CI installs >=2.13.
- ADRs absent; CODEOWNERS/SECURITY.md/CONTRIBUTING.md absent; ASCII diagram only.
- docs/REPO-MAP.md excellent ground-truth (18.5KB).

HYGIENE:
- meta/main.yml: 7 roles have it, 8 lack it (garage, litellm, llama-factory, meilisearch, mlflow, ollama, open-webui, unsloth).
- Image tags mixed: several floating (`nginx:alpine`, `gitlab/gitlab-runner:alpine`, `traefik:v3.0`, `kong:2.8.1`, `dpage/pgadmin4:latest`, supabase studio latest); NO digest pinning (@sha256:) anywhere.
- Zero TODO/FIXME/HACK in first-party code (vendor only).
- dependabot.yml: docker ecosystem for 4 role dirs only + gh-actions monthly; misses 11 role dirs; no pip ecosystem.
- Repo born 2026-07-11 (~6 weeks).

### External SOTA benchmark (librarian bg_4398f019 — key items)
- Toolchain: ansible-navigator/EE active; molecule active, drivers moved to community `molecule-plugins[docker]`; ansible-lint profiles ladder min→basic→safety→shared→production (`shared` = recommended floor for homelab repos).
- Renovate covers ALL THREE surfaces: `ansible-galaxy` manager (requirements.yml), `ansible` manager (image tags inside tasks/*.yml), `docker-compose` manager (templates too). Its pre-commit manager is deliberately disabled-by-default (prefer `pre-commit autoupdate` in CI).
- Security-as-code: gitleaks FEATURE-FROZEN (security-patches-only; successor Betterleaks immature); trivy misconfig scan (no native Ansible); checkov does NOT list Ansible support; devsec.hardening collection ACTIVE tracking 2026 distros (os_hardening, ssh_hardening).
- DR: restic `check` + scheduled `--read-data-subset` + test restores = gold standard; Grafana provisioning-as-code standard.
- Showcase: mkdocs-material, semantic-release/conventional commits, ADR convention ubiquitous.
- Benchmarks: khuedoan/homelab (~9.5k★, testing+backup-restore features), bjw-s-labs/home-ops (Flux+Renovate monorepo).

## Decisions (with rationale)

- D-A: "SOTA" = engineering-excellence bar (correctness/testing/security/automation/docs-truth), not public fame. Private homelab repo; value = trustworthiness of the deploy path. Reversible.
- D-B: Execution boundary inherited from D5/D6 precedent: NOTHING runs against homelab. Molecule = disposable local containers; hardening = code committed with default-off flags; restore-tests = throwaway local containers. Safety.
- D-C: Renovate REPLACES dependabot (single engine, 3 manager surfaces, full role-dir coverage). Reversible.
- D-D: Hardening truth-fix goes IMPLEMENTATION-first (devsec os_hardening + ufw/sysctl as code, default-off) rather than deleting the claims — the claims describe desired state. Reversible (flags false).
- D-E: molecule scope = repair + wire existing 6 scenarios; NEW scenarios only for critical trio (traefik, authentik, common); other 9 deferred. Keeps wave bounded. Reversible.
- F-F: gitleaks retained (frozen-but-functional); Betterleaks = watch item. Reversible.
- D-G: ansible-lint target = exit 0 (fix the 4 backup.yml violations properly, not skip-listed). Irreversible-ish direction but strictly better.
- D-H: LICENSE = MIT (README already claims it; adding file makes reality match docs). Veto-able.
- D-I: Stay Ansible-native: NO SOPS migration, NO Terraform/OpenTofu, NO K8s/Flux, no mkdocs site, no EDA/Semaphore in THIS plan (deferred list).

## Scope IN (waves sketch)

W1 Truth & debt zero: fix 4 backup.yml violations; LICENSE(MIT); README Matrix mentions x3; ansible/README playbook table + layout; UFW/sysctl claims corrected-or-implemented (D-D wiring here).
W2 CI depth: blocking check-mode (vault-aware allowlist), pip cache, pinned ansible-core, scheduled weekly lint, ansible-lint profile raise attempt→shared with documented skips.
W3 Secrets hygiene: gitignore patterns for ALL vault paths (incl. staging), rotate-secrets no_log:true, vault-password GPG script alignment note.
W4 Dependency automation: renovate.json replacing dependabot.yml — ansible-galaxy + ansible + docker-compose managers, full role-dir regex coverage, lockfile-free pinning policy.
W5 Molecule: repair 6 existing scenarios to green (incl. common once hardening code exists), Makefile targets, CI job (changed-role-scoped), new scenarios traefik/authentik depth (idempotence + meaningful verify).
W6 Security scanning: trivy config-scan job (compose templates), scheduled image-CVE scan (grype/trivy on pinned tags), optional .gitleaks.toml tuning.
W7 DR: restore-verification playbook (pg dump → throwaway postgres container → assert row counts), restic check stanza (--read-data-subset), docs/runbooks/DR.md.
W8 Showcase: ADRs/ scaffold (3 seed ADRs: minio→garage, matrix-mdavendor, sota-uplift itself), CHANGELOG via conventional commits (release-please or git-cliff), CODEOWNERS+SECURITY.md.

Deferred (NOT this plan): mkdocs-material site, EDA/self-healing, Semaphore UI, SOPS, digest-pinning-all, molecule for remaining 9 roles, Betterleaks migration.

## Open questions

- None blocking. All resolved to defaults above (veto at gate).

## Approval gate
status: approved (2026-08-26, user: "Approve") — defaults D-A..D-I accepted as presented
pending-action: write .omo/plans/homelab-sota-uplift.md (8 waves, Metis + dual-Momus auto-review per UNCLEAR path)
approach: SOTA-as-engineering-excellence uplift in 8 waves (W1 truth&debt → W2 CI depth → W3 secrets hygiene → W4 Renovate → W5 molecule wiring → W6 security scanning → W7 DR restore-verification → W8 showcase), all repo-only, hardening default-off, Renovate replaces dependabot.
review-state: COMPLETE — dual review PASSED. Round 1: Momus APPROVE, Oracle NEEDS-CHANGES (3 must-fix + minors) → all fixes applied. Round 2 delta: Momus APPROVE (10/10 fixes verified + on-disk accuracy), Oracle APPROVE (F1-F11 all RESOLVED vs ground truth; 4 cosmetic nits). Nits polished post-approval: T2 commit msg reworded to drop-param phrasing, matrix T9 Blocks cell +T13, T11 vestigial workflow_call criterion removed, F2 gate "9/10"→"all 10". Plan execution-ready at .omo/plans/homelab-sota-uplift.md. Awaiting user $start-work.
