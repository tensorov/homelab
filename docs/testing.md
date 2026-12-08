# Testing

This repo uses a layered test pyramid: cheap static gates on every change, and
heavier converge/integration runs locally or on a self-hosted KVM runner
(push to `main` or dispatch). No gate touches
a real host unless you explicitly run integration on a disposable VM.

## Commands

Run from the repo root.

| Command | Layer | Prerequisites |
|---------|-------|---------------|
| `make lint` | Static | pip tools from `ansible/README.md`; `sops`, `age` on PATH |
| `make check-mode` | Dry-run | ansible-core, collections, localhost stub (no SSH) |
| `make molecule` | Scenario validity | molecule + `molecule-plugins[docker]` |
| `make molecule-test` | Converge/verify | Docker daemon, more time/CPU |
| `make integration` | Real end-to-end | `/dev/kvm`, tun/tap, passwordless `sudo`, `qemu-img`, `xorriso`, `ssh` |
| `make secrets-check` | Secret hygiene | `sops` |

## What each gate proves

- **`make lint`** — runs `pre-commit` (yamllint, ansible-lint, gitleaks,
  trailing-whitespace, private-key/sops guards), then standalone `ansible-lint`,
  `yamllint --strict`, and `shellcheck`. Proves style, best-practice, secret-leak,
  and shell hygiene across first-party code.
- **`make check-mode`** — executes every playbook with `--check --diff` against a
  throwaway `localhost,` inventory, injecting `group_vars/all/vars.yml` plus the
  dummy `.github/ci-check-vars.yml`. Proves playbook wiring and template
  rendering without touching a host. `deploy.yml` runs with vendor-only tags
  skipped; `matrix.yml`, `restore.yml`, and `rotate-secrets.yml` (guard
  contracts) are allowlisted, so they do **not** gate.
- **`make molecule`** — `molecule syntax` for all 7 scenarios. Proves each
  scenario config parses and resolves. Fast, runs in CI on every change.
- **`make molecule-test`** — full `molecule test` (create → converge →
  idempotence → verify → destroy) in Docker for `common`, `monitoring`, and
  `traefik`. Proves the base role installs a working Docker daemon, the
  monitoring stack renders and starts, and the proxy role renders and starts
  its stack. Heavy; CI runs it on PRs touching role/molecule paths, the weekly
  schedule, and dispatch. `make molecule-test-all` adds the four heavier
  service scenarios.
- **`make integration`** — boots a disposable Debian 12 MicroVM (Firecracker
  default, `INTEGRATION_BACKEND=qemu` fallback), runs `bootstrap.yml` then
  `deploy.yml --tags <scope>` where `INTEGRATION_SCOPE` is `traefik`,
  `monitoring`, or `all`. It asserts Docker active / `traefik` network /
  selected containers and endpoints, then re-converges both and asserts
  `changed=0`. Proves real convergence **and idempotency** end-to-end.
- **`make secrets-check`** — runs `sops filestatus` over every `*.sops.yml` and
  fails if any is not encrypted.

## What green looks like

- `make lint` → all hooks and linters exit 0, no diff left behind.
- `make check-mode` → each playbook prints `PASS: <pb>` or
  `ALLOWED FAILURE: <pb> ...`, ends with no `FAIL:` lines, exit 0.
- `make molecule` → `=== molecule syntax: <scenario> ===` for all seven, exit 0.
- `make molecule-test` → `common`, `monitoring`, and `traefik` reach
  `Verifier completed successfully`.
- `make integration` → `fresh VM: bootstrap changed=>0`, `fresh VM: <scope>
  changed=>0`, scope-specific container/HTTP checks (Traefik `2xx/3xx/4xx`;
  Prometheus/Grafana/Loki/Alertmanager/node_exporter health), `idempotent: ...
  changed=0`, `Integration PASSED`.
- `make secrets-check` → no output, exit 0.

## Coverage matrix (per role)

Molecule scenarios exist for seven roles; integration covers the base path and
monitoring.

| Role | Molecule scenario | Integration |
|------|-------------------|-------------|
| `common` | `common` (Docker CLI/daemon, package/keyring, paths) | ✅ via `bootstrap.yml` |
| `traefik` | `traefik` (rendered config/dynamic/compose/env + container) | ✅ via `deploy.yml --tags traefik` |
| `monitoring` | `monitoring` (five containers, configs, datasources, inert Traefik labels) | ✅ via `deploy.yml --tags monitoring` |
| `authentik` | `authentik` (dir/compose/env/nginx) | — |
| `gitlab` | `gitlab` (dir/runner-cache/compose/env/rb) | — |
| `services` | `services` (searxng/mirotalk/smtp) | — |
| `supabase` | `supabase` (dir/compose/env/kong) | — |
| `garage` | — | — |
| `mlflow` | — | — |
| `ollama` | — | — |
| `open-webui` | — | — |
| `litellm` | — | — |
| `llama-factory` | — | — |
| `unsloth` | — | — |
| `meilisearch` | — | — |

Molecule `verify.yml` is behavioral for `common` (Docker CLI/daemon,
package/keyring, paths), `traefik` (rendered config, compose, running
container), and `monitoring` (rendered configs, datasources, five running
containers, inert Traefik routing), and file-oriented for the four service
scenarios. UFW and sysctl assertions in `common` run only when
`common_hardening_enable` is armed.

## Honest gaps

- Eight of fifteen roles have **no** molecule scenario and no integration
  coverage (garage, mlflow, ollama, open-webui, litellm, llama-factory, unsloth,
  meilisearch). They rely on lint + check-mode + review.
- The four service-scenario verifies remain file-oriented, not full runtime
  health checks.
- CI converge covers `common`/`monitoring`/`traefik`; the other four scenarios
  are syntax-gated. Integration covers `bootstrap` plus the selected
  `traefik`/`monitoring` scope. Deeper stacks (GitLab, Authentik, Supabase) are
  not converged in CI.
- Integration needs KVM/tun/sudo, so GitHub-hosted runners cannot run it; it runs
  on push to `main` or dispatch on a self-hosted KVM runner.
- Check-mode does not execute changes, so it cannot catch runtime failures.

## Failure-path guidance (prove a gate can fail)

Gates are only meaningful if you have seen them go red. Deliberately break a copy
and confirm the expected failure, then revert:

- **Syntax/check-mode**: reference an undefined variable or break a Jinja2
  template in a gated playbook → `ansible-playbook --syntax-check` or
  `make check-mode` prints `FAIL: <pb> ... not allowlisted` and exits non-zero.
  (Pick a playbook *not* in `.github/ci-check-allowlist.txt`.)
- **Molecule**: introduce a bad task or expected path in a covered role →
  `make molecule-test` fails at converge or verify.
- **Integration**: break a `common`/`traefik`/`monitoring` task, or make a task
  non-idempotent, → first-converge or `changed=0` assertion fails and logs land in
  `~/.cache/homelab-it/last-failure/`.
- **Secrets**: write plaintext into a `*.sops.yml` (or add a fake
  `AGE-SECRET-KEY-1...` value) → `make secrets-check` / pre-commit `sops-encrypted`
  and `no-age-private-key` hooks fail.
- **Lint**: add a long YAML line or a leaked-looking token → `yamllint` / `gitleaks`
  fail in `make lint`.

Never commit the browser/test fixture used to prove a gate; revert before
committing.
