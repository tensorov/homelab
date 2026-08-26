# 0002. Matrix via the vendored matrix-docker-ansible-deploy submodule

## Status

Accepted (2026-08)

## Context

Matrix runs live on the homelab host: Synapse with a worker fleet, Element,
bridges, bots, its own Postgres and valkey. The repo said nothing about any of
it. README claimed a Matrix stack that no role or playbook provided, and
REPO-MAP finding P2 flagged exactly that drift. The live deployment was the only
source of truth, which meant it could not be reproduced from version control.

Rewriting the upstream matrix-docker-ansible-deploy playbook as first-party
roles would mean owning thousands of lines of Galaxy YAML forever. Copying
secrets off the live host into the repo was never acceptable.

The owner set two hard constraints: nothing may execute against the server
while the repo state is recorded, and the repo must become the single source of
truth for a future fresh deployment.

## Decision

Vendor the official upstream playbook as a git submodule instead of rewriting
it.

- `ansible/vendor/matrix-docker-ansible-deploy` pins upstream commit
  `41dffae7a06783dbb840a9ef2be869ee64a40630` (upstream master HEAD, verified via
  `git ls-remote` on 2026-08-16). Upstream publishes no tags, so a commit pin is
  the only drift-proof option.
- `.gitmodules` uses the https URL so CI's recursive checkout works without ssh
  keys.
- The wrapper playbook `playbooks/matrix.yml` imports the vendored `setup.yml`
  behind a hard guard: it fails unless `-e matrix_deploy_enabled=true` is passed
  on the command line. Accidental execution is structurally impossible.
- Non-secret configuration lives in `group_vars/all/matrix_vars.yml`; the vault
  sample carries placeholders only. Real secrets are generated fresh at future
  deploy time and are never copied from the live host.
- The 200+ Galaxy roles mda needs are installed locally as a build step
  (`ansible-galaxy install -r requirements.yml -p roles/galaxy/ --force`),
  mirroring mda's own justfile target. They stay git-ignored; the repo stores
  only the pinned submodule and the requirements list.

## Consequences

- The repo reproduces the Matrix deployment exactly at the pinned commit.
  Nothing drifts between what is written down and what would be deployed.
- Upstream updates are explicit: bumping the submodule pointer is a deliberate,
  reviewable change, not an automatic one.
- The live stack keeps running untouched. The guard makes accidental deploys
  impossible without an explicit command-line flag.
- Fresh clones need two steps before any Matrix work: `git submodule update
  --init --recursive`, then the galaxy role install. Both are documented in
  README under "Matrix (mda) - future deployment".
- Vendored code is lint-excluded, so our own gates stay green without taking
  ownership of upstream's lint debt.
- Shared ops playbooks (health, backup, update) gained Matrix stanzas that stay
  inert behind the same `matrix_deploy_enabled` guard until a real deploy arms
  them.
