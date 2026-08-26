# Security Policy

## Supported scope

- **Branch:** `main` (the only supported branch).
- **Content:** the Infrastructure-as-Code in `ansible/` — playbooks, roles, inventory
  templates, and deployment configuration for a self-hosted home datacenter.
- **Out of scope:** code under `ansible/vendor/**` (git submodules / vendored upstream
  projects). Vulnerabilities there must be reported to the respective upstream projects;
  this repo only tracks pinned commits.

## How to report

Please report vulnerabilities through a **private channel** — do NOT open a public
GitHub issue with exploit details.

`TO-FILL BY OWNER: preferred contact (e.g., GitHub Security Advisory "Report a
vulnerability" on this repository, or a private email address)`

Until this placeholder is filled, use GitHub's private security advisory feature:
**Security → Advisories → Report a vulnerability**.

## What to include

- Affected path(s) (playbook/role/file) and branch/commit.
- A description of the issue and its impact.
- Minimal reproduction steps or proof of concept.
- Any known mitigations or workarounds.

## Disclosure expectations

- **90-day coordinated disclosure.** The maintainer aims to acknowledge reports within
  a few days and will coordinate a fix and public disclosure timeline with you.
- Please do not publish details before an agreed fix or the 90-day deadline.

## Safe harbor

Good-faith research is welcome. We consider activity a safe harbor if you:

- Only test against infrastructure you own or have explicit permission to test,
  and never against live production services of others;
- Avoid service degradation, data destruction, or privacy violations;
- Report findings promptly and keep them confidential during coordination.

We will not pursue legal action for reports that follow these rules.
