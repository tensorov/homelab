## What / why

<!-- What changed, and why. Link context if useful. -->

## Type

- [ ] `feat` — new role, service, or capability
- [ ] `fix` — bug or drift fix
- [ ] `docs` — documentation only
- [ ] `chore` — tooling, deps, maintenance
- [ ] `refactor` — no behavior change

## Verification

Commands run (see `docs/testing.md`):

- [ ] `make lint`
- [ ] `make check-mode`
- [ ] `make molecule` / `make molecule-test` (covered roles)
- [ ] `make integration` (bootstrap/traefik path)
- [ ] `make secrets-check` (secrets touched)
- [ ] Other: <!-- describe -->

## Secrets / security

- [ ] No plaintext secrets, private keys, or age key material added.
- [ ] Any secret change uses SOPS (`*.sops.yml`); `production.sops.yml` stays
      local-only.
- [ ] Vendor submodule pins changed only deliberately (with the reason in the
      commit body).

## Operational impact / rollback

<!-- Which hosts/services change? How do you roll back? Note anything that
requires a reboot, downtime, or manual step. -->

## Linked issue

<!-- Closes #... / Refs #... -->
