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

Use GitHub's private security advisory feature on this repository:
**Security → Advisories → Report a vulnerability**. That opens a private thread
visible only to the maintainer. If GitHub advisories are unavailable to you, open
a minimal public issue asking for a private contact channel, and share details
only after one is established.

## What to include

- Affected path(s) (playbook/role/file) and branch/commit.
- A description of the issue and its impact.
- Minimal reproduction steps or proof of concept.
- Any known mitigations or workarounds.

## Disclosure expectations

- **90-day coordinated disclosure.** The maintainer aims to acknowledge reports within
  a few days and will coordinate a fix and public disclosure timeline with you.
- Please do not publish details before an agreed fix or the 90-day deadline.

## Secrets: key loss, compromise, and rotation

First-party secrets are encrypted with **SOPS + age** (see `.sops.yaml` and
`ansible/README.md`). `ansible/secrets/production.sops.yml` is created locally and
never committed; `ansible/secrets/staging.sops.yml` is committed with encrypted
placeholders.

**If an age private key is lost** (`~/.config/sops/age/keys.txt`):

- You cannot decrypt existing `*.sops.yml` files. Restore the key from your secure
  backup.
- If no backup exists, generate a new key, add its recipient to `.sops.yaml`, and
  re-create the secret files from their plaintext source of truth. Assume any secret
  that can no longer be decrypted must be reissued.

**If an age private key is compromised (or may be):**

1. Treat every secret encrypted under that key as exposed and rotate it at the
   source system (database passwords, API tokens, OAuth client secrets, restic
   password, etc.).
2. Generate a fresh age key, add the new recipient to `.sops.yaml`, and run
   `sops updatekeys ansible/secrets/*.sops.yml` with the old key still available so
   the files re-encrypt to the new recipient.
3. Remove the compromised recipient from `.sops.yaml` and re-push the re-encrypted
   files.
4. Do not reuse the compromised key; audit CI and any host that held it.

**Rotating production secrets is currently pending.** The legacy shared
`ansible/vault-password` still decrypts historical ansible-vault ciphertext, and
early staging placeholders remain in git history. Rotate production secrets before
treating the legacy password as retired. General rotation steps live in
`ansible/playbooks/rotate-secrets.yml`.

Never commit plaintext secrets, private keys, or age key material. Pre-commit and
CI enforce this via `sops-encrypted` and `no-age-private-key` checks.

## Runtime hardening defaults

- **Secret-bearing rendered files are `0600`.** Compose files, config files, and
  helper scripts that may contain vault values are rendered root-readable only.
- **Missing credentials fail closed.** Roles that need `vault_*` values assert
  they are defined and non-empty before rendering, instead of falling back to
  known default passwords.
- **GitLab Runner jobs do not receive the host Docker socket.** The runner keeps
  its own socket to create job containers, but jobs are unprivileged and
  untagged jobs are disabled. The runner registration token is rendered `0600`
  and still needs rotation if it was ever exposed.
- **JupyterHub is opt-in and spawns non-root notebooks.** When
  `jupyter_enable=true`, DockerSpawner is restricted to the configured notebook
  image; the Hub still needs Docker access, so treat Jupyter as a high-trust
  service and keep it disabled unless required.
- **Traefik's insecure API port is not published.** The Compose deployment
  publishes only `80`/`443`; the dashboard/API remains internal or disabled.

## Safe harbor

Good-faith research is welcome. We consider activity a safe harbor if you:

- Only test against infrastructure you own or have explicit permission to test,
  and never against live production services of others;
- Avoid service degradation, data destruction, or privacy violations;
- Report findings promptly and keep them confidential during coordination.

We will not pursue legal action for reports that follow these rules.
