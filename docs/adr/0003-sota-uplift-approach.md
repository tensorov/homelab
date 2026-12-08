# 0003. SOTA uplift approach: eight-wave engineering excellence pass

## Status

Accepted (2026-08)

> **Partially superseded by [ADR 0004](0004-adopt-sops-age.md)** (2026-12-08):
> the rejection of a SOPS migration in "Rejected alternatives" is superseded.
> The rest of this decision remains in force.

## Context

After the analysis-fixes and matrix-vendor initiatives landed, the repo worked
but carried real debt. Docs claimed UFW and sysctl hardening that existed
nowhere in code. Molecule scaffolding was unwired, with asserts that would fail
if anyone ran it. Check-mode CI was non-blocking, so it could not stop anything.
rotate-secrets printed passwords to stdout. Dependabot covered almost none of
the actual dependency surface (galaxy roles, compose images, jinja templates).

"SOTA" needed a definition for a single-operator Ansible homelab repo. The
working definition: engineering excellence, not public fame. Truthful docs,
zero lint debt, real tests, honest secrets handling, automation that covers what
exists.

One boundary was non-negotiable: the whole uplift is repo-only. Nothing
executes against the homelab host.

## Decision

Run the uplift as eight ordered waves (34 todos) under the homelab-sota-uplift
plan, with these standing choices:

1. Docs tell the truth. Claimed-but-missing UFW/sysctl hardening becomes real
   code behind default-off flags (`common_hardening_enable: false`), not deleted
   claims. Lint debt is genuinely fixed, never skip-listed.
2. CI depth over CI breadth: blocking check-mode inventory stubs with an
   allowlist, weekly schedules, lint profile raises, Makefile parity.
3. Secrets hygiene: rotate-secrets writes passwords to a 0600 file instead of
   stdout; the gitignore matrix covers every vault path.
4. Renovate replaces dependabot, but only after a dry-run coverage proof passes,
   with the `gitSubmodules` manager explicitly disabled. No automation may open
   or merge PRs touching `.gitmodules` or submodule pointers; pins move only via
   a manual documented runbook.
5. Molecule wiring for the six existing scenarios, deepening three critical
   ones. No new scenario directories.
6. Security scanning scoped to first-party paths: trivy config job in CI, a
   scheduled image-CVE report, devsec.hardening added default-off
   (`cis_hardening_enable: false`), gitleaks kept since its successor is too
   immature.
7. A synthetic DR restore proof plus an authored-only restic stanza.
8. A showcase layer: this ADR set, a git-cliff changelog, CODEOWNERS,
   SECURITY.md.

### Rejected alternatives

- **release-please** for changelogs. Chose git-cliff instead: conventional-commit
  driven, no GitHub App dependency, works offline on a plain checkout.
- **SOPS migration** for secrets management. The existing ansible-vault setup is
  sufficient for a single operator; migrating adds tooling without closing a
  real gap.
- **Terraform / OpenTofu / Kubernetes+Flux rewrite**. Staying Ansible-native. A
  rewrite would discard working, understood infrastructure for fashion.
- **mkdocs documentation site**. Deferred. Plain markdown serves the audience of
  one; a site generator adds maintenance for no reader.
- **Betterleaks (gitleaks successor)**. Too immature to bet secret scanning on;
  gitleaks stays.

## Consequences

- Every wave closes only when baseline gates hold: yamllint strict exit 0 from
  `ansible/`, ansible-lint at or better than baseline with zero foreign
  findings, syntax-check 9/9 playbooks, all seven submodules porcelain-clean.
- Default-off flags mean the uplift changes zero runtime behavior until an
  operator flips them deliberately. The homelab keeps running as it does today.
- Dependency automation gains real coverage across galaxy roles, docker-compose
  images, and GitHub actions, while submodule pins stay manual by design.
- The rejected alternatives are recorded here so they do not get re-litigated
  casually. Reopening any of them means writing a new ADR that supersedes this
  one.
