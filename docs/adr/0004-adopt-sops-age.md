# 0004. Adopt SOPS + age for first-party secrets

## Status

Accepted (2026-12-08)

Partially supersedes [0003](0003-sota-uplift-approach.md): only the rejection of
SOPS in 0003's "Rejected alternatives" is superseded. The rest of 0003 stands.

## Context

ADR 0003 explicitly rejected a SOPS migration: the existing `ansible-vault`
setup was judged sufficient for a single operator, and migrating added tooling
without closing a real gap. Two facts invalidated that judgment.

First, the staging vault had been committed in plaintext at some point in the
repository's history, and a shared vault password file had also been exposed.
The old ciphertext therefore could no longer be treated as a safe boundary:
anyone with repository history and the shared password could decrypt it. The
fix was not another vault file; it was a new encryption model whose ciphertext
could be committed safely and whose private key never entered the repo.

Second, CI needed to validate playbooks without holding a decryption key.
`ansible-vault` requires a password at run time, which made keyless check-mode
and lint runs awkward and encouraged fake vault stubs. A keyless CI path had to
be a first-class design property, not an exception.

The repo also needed an explicit answer to a subtle Ansible behavior: on
ansible-core 2.21, `host_group_vars` loads `*.sops.yml` files before the
community.sops vars plugin and exposes raw `ENC[...]` values. A vars-plugin-only
design would look correct in isolation and fail at precedence time.

## Decision

Adopt **SOPS + age** as the canonical mechanism for first-party secrets.

- **Canonical files:** `ansible/secrets/<env>.sops.yml`, selected by
  `secrets_env` (default `production`; staging sets `staging` in
  `inventories/staging/host_vars/staging.yml`).
- **Explicit loader:** `ansible/playbooks/_load-secrets.yml` is imported at the
  top of every playbook and calls `community.sops.load_vars`. The community.sops
  **vars plugin is intentionally not enabled**, avoiding the
  `host_group_vars` precedence conflict rather than relying on plugin ordering.
- **Committed ciphertext:** `ansible/secrets/staging.sops.yml` is committed with
  encrypted placeholders. `ansible/secrets/production.sops.yml` is **not**
  committed and must be created locally from
  `group_vars/all/secrets.sops.yml.example`.
- **Key handling:** age uses a classic X25519 key at
  `~/.config/sops/age/keys.txt` (or `SOPS_AGE_KEY_FILE`). `.sops.yaml` maps
  `*.sops.yml` paths to the age recipient. Age v1.4's PQ-hybrid keys are not
  used because SOPS cannot decrypt them; key generation is pinned to
  `age-keygen -pq=false`.
- **Keyless CI:** workflows set
  `SOPS_ANSIBLE_AWX_DISABLE_VARS_PLUGIN_TEMPORARILY=true` and use
  `.github/ci-check-vars.yml` dummy values for check-mode. CI validates that
  tracked `*.sops.yml` files are encrypted and that no private key material is
  committed.
- **Guards and tooling:** `scripts/secrets/{init,check-encrypted,no-private-keys,migrate-vault-to-sops}.sh`
  and the `make secrets-*` targets provide creation, verification, leak checks,
  and a round-trip migration path.
- **Legacy vault:** `ansible-vault` is retained only for vendor roles that still
  expect a `vault-password` file. It is not used for first-party secrets.

## Consequences

- **Precedence is explicit.** Every playbook pays one import, but no playbook
  depends on vars-plugin ordering that ansible-core 2.21 does not honor. Loading
  fails early and visibly when the key or file is missing.
- **Ciphertext is committable.** Staging placeholders can live in git without
  exposing credentials. Production stays out of git by policy, so a fresh clone
  cannot deploy production until the operator creates and encrypts the file.
- **CI stays keyless.** Lint, check-mode, Molecule, and security scans never
  need a decryption key. The trade-off is that CI proves rendering, not real
  secret correctness.
- **Two environments, one mechanism.** Staging and production use the same
  loader and format; only `secrets_env` and the file differ. This removes a
  class of "works in staging, different path in production" failures.
- **Rotation is operator-driven.** `rotate-secrets.yml` writes new credentials
  to a `0600` file on the target; the operator must move them into the SOPS file
  and re-encrypt. Rotation is not automatic, and the historical shared password
  means pre-existing values should be treated as compromised and rotated.
- **Key loss is a hard failure.** Losing the age private key makes committed
  ciphertext unrecoverable. The key must be backed up offline; recovery without
  it means recreating every secret and rotating dependent services.
- **Recipient changes need `sops updatekeys`.** Adding or removing an age
  recipient is a deliberate operation over the affected files, not an implicit
  side effect of editing `.sops.yaml`.
- **ADR 0003 remains mostly valid.** Its rejection of SOPS is reversed here;
  its decisions on Ansible-native orchestration, CI depth, and vendor handling
  remain in force.
