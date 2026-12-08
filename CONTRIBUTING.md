# Contributing

This is a solo-maintained homelab repo, but the workflow below keeps changes
reviewable and reproducible for future-you. Small, focused branches and green
gates beat big-bang merges.

## Branching

Branch off `main`; never commit directly to it.

```
feat/<short-slug>      new role, service, or capability
fix/<short-slug>       bug or drift fix
docs/<short-slug>      documentation only
chore/<short-slug>     tooling, deps, maintenance
refactor/<short-slug>  restructuring without behavior change
```

## Commits

Use [Conventional Commits](https://www.conventionalcommits.org/):
`type(scope): summary` in the imperative mood, e.g.
`feat(ansible): add garage S3 role` or `fix(traefik): correct router rule`.

- One logical change per commit; keep the subject under ~72 chars.
- Explain *why* in the body when it is not obvious.
- Do not mix unrelated formatting churn into a functional commit.
- The changelog is generated from commit history (`cliff.toml`), so clean
  messages matter.

## Before you push

Run the gates that match your change (see [docs/testing.md](docs/testing.md) for
what each proves):

```bash
make lint          # always: pre-commit + ansible-lint + yamllint + shellcheck
make check-mode    # always for playbook/role/var changes (dry-run, stub host)
make molecule      # always after touching a molecule-covered role
make molecule-test # converge/verify locally if you touched a covered role
make integration   # if you changed common/traefik/bootstrap or convergence
make secrets-check # if you touched anything under ansible/secrets/
```

- `make lint` and `make check-mode` are expected on every PR.
- Molecule syntax (`make molecule`) is a CI gate; full converge is heavier and
  can stay local unless your change warrants it.
- Integration is optional for most changes but required when you touch the
  bootstrap/traefik path; it needs KVM/tun/sudo (see docs/testing.md).

## Secrets rules

Non-negotiable:

- **Never commit plaintext secrets or private keys** — not in `secrets/`, not in
  `group_vars/`, not in test fixtures.
- First-party secrets live in SOPS+age files (`*.sops.yml`). Create them with
  `make secrets-init` / `sops <file>`; encrypted files are safe to commit.
- The age private key (`~/.config/sops/age/keys.txt`) never enters the repo.
- `secrets/production.sops.yml` is local-only. Only `secrets/staging.sops.yml`
  (encrypted placeholders) is committed.
- `vault-password` is legacy for vendor roles; do not extend it for new secrets.
- Rotating a recipient: add it to `.sops.yaml`, then `sops updatekeys <file>`.
- If you suspect a leak, follow [SECURITY.md](SECURITY.md).

## Submodules

Vendor code lives under `ansible/vendor/` as pinned submodules. Treat pins as
locked:

- Do not hand-edit files inside a submodule; changes belong upstream.
- To bump a pin, update it deliberately (`git -C ansible/vendor/<name> fetch`,
  check out the target commit, then `git add ansible/vendor/<name>`), and say why
  in the commit body.
- After cloning or switching branches: `git submodule update --init --recursive`.
- Do not add new submodules without an architecture note under `docs/adr/`.

## Pull requests

Open PRs against `main` and use the PR template. A PR is ready when:

- [ ] The change is scoped to one concern and the description says what/why.
- [ ] `make lint` passes.
- [ ] `make check-mode` passes (or the failure is a documented allowlist entry).
- [ ] `make molecule` / `make molecule-test` pass for any covered role touched.
- [ ] `make integration` passes if bootstrap/traefik convergence changed.
- [ ] No plaintext secrets, private keys, or large binaries added.
- [ ] Docs (`README.md`, `docs/REPO-MAP.md`, `docs/testing.md`) updated if
      topology, commands, or limitations changed.
- [ ] Operational impact and rollback are stated for anything that changes a
      live host.

Squash-merge with a Conventional Commit title.
