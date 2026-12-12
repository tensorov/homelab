# Testing

This repo uses a layered test pyramid: cheap static gates on every change, and
heavier converge/integration runs locally or on a self-hosted KVM runner
(push to `main` or dispatch). No gate touches a real host unless you explicitly
run integration on a disposable VM.

## Commands

Run from the repo root.

| Command | Layer | Prerequisites |
|---------|-------|---------------|
| `make lint` | Static | pip tools from `ansible/README.md`; `sops`, `age` on PATH |
| `make check-mode` | Dry-run | ansible-core, collections, localhost stub (no SSH) |
| `make preflight` | Inventory/host contract | current inventory; read-only |
| `make swarm` | Opt-in Swarm baseline | current inventory; `swarm_enabled=true` |
| `make swarm-deploy` | Phase 3 Traefik Swarm pilot | initialized Swarm; `swarm_enabled=true` |
| `make molecule` | Scenario validity | molecule + `molecule-plugins[docker]` |
| `make molecule-test` | Converge/verify | Docker daemon, more time/CPU |
| `make molecule-test-all` | Every scenario | Docker daemon, large image pulls, nested Docker |
| `make integration` | Real end-to-end | `/dev/kvm`, tun/tap, passwordless `sudo`, `qemu-img`, `xorriso`, `ssh` |
| `make secrets-check` | Secret hygiene | `sops` |
| `make digest-check` | Supply chain | `awk`/`grep`; network not required |
| `make sbom` | Inventory | `syft` |
| `make dr-test` | Backup/restore proof | Docker daemon |
| `make backup-verify` | Backup manifest/checksum proof | Existing backup set |

## What each gate proves

- **`make lint`** — runs `pre-commit` (yamllint, ansible-lint, gitleaks,
  trailing-whitespace, private-key/sops guards), then standalone `ansible-lint`,
  `yamllint --strict`, and `shellcheck`. Proves style, best-practice, secret-leak,
  and shell hygiene across first-party code. CI also runs the digest gate here.
- **`make preflight`** — validates the platform inventory contract (manager/edge/stateful groups, odd manager count, labels, OS, systemd, CPU/RAM/root disk) and reports Docker/NTP/public-port state. Read-only; it skips itself when run against the CI localhost stub. Use it before `bootstrap.yml` and before adding a host to Swarm.
- **`make check-mode`** — executes every playbook with `--check --diff` against a
  throwaway `localhost,` inventory, injecting `group_vars/all/vars.yml` plus the
  dummy `.github/ci-check-vars.yml`. Proves playbook wiring and template
  rendering without touching a host. `deploy.yml` includes vendor roles and
  skips them through their enable flags, so the include guards are exercised;
  `matrix.yml`, `restore.yml`, `backup_verify.yml`, and `rotate-secrets.yml`
  (guard/contracts) are allowlisted, so they do **not** gate.
- **`make molecule`** — `molecule syntax` for all 15 scenarios. Proves each
  scenario config parses and resolves. Fast, runs in CI on every change.
- **`make molecule-test`** — full `molecule test` (create → converge →
  idempotence → verify → destroy) in Docker for `common`, `garage`,
  `meilisearch`, `mlflow`, `monitoring`, `swarm`, `swarm-cluster`,
  `swarm-traefik`, and `traefik`. `swarm` proves single-node init, labels, and
  the encrypted overlay; `swarm-cluster` joins three managers and one worker and
  verifies quorum; `swarm-traefik` deploys the stack definition and verifies the
  global edge service spec. The service scenarios assert rendered configs
  and (where the runtime can start) a running container. Heavy; CI runs this
  set on PRs
  touching role/molecule paths, the weekly schedule, and dispatch.
  `make molecule-test-all` adds the remaining scenarios, including the
  file-oriented GitLab/Authentik/Supabase stacks and the LiteLLM/Open WebUI
  pair. `make molecule-test-common` runs `common` across Debian 12, Ubuntu
  24.04, Rocky Linux 9, and Arch Linux with pinned image digests. The
  flag-gated UFW/firewalld hardening path is not exercised by default because
  containers lack the kernel modules UFW needs; validate that path on a real
  host before flipping `common_hardening_enable`.
- **`make integration`** — boots a disposable Debian 12 MicroVM (Firecracker
  default, `INTEGRATION_BACKEND=qemu` fallback), runs `bootstrap.yml` then
  `deploy.yml --tags <scope>` where `INTEGRATION_SCOPE` is `traefik`,
  `monitoring`, or `all`. It asserts Docker active / `traefik` network /
  selected containers and endpoints, validates Prometheus config and rules with
  `promtool`, checks synthetic probe health through Prometheus, verifies all
  three Grafana dashboards through the API, and proves Alertmanager delivers a
  synthetic alert to a local webhook. It then re-converges both runs and
  asserts `changed=0`. Proves real convergence, observability delivery, and
  **idempotency** end-to-end.
- **`make secrets-check`** — runs `sops filestatus` over every `*.sops.yml` and
  fails if any is not encrypted.
- **`make digest-check`** — scans first-party image refs and fails unless each
  uses `tag@sha256:...`. Only the two private `opencode` images are allowlisted
  because their digests cannot be resolved without registry credentials.
- **`make sbom`** — generates an SPDX JSON SBOM with Syft. CI stores the same
  artifact for 90 days.
- **Image CVE gate** — `cve-report.yml` still publishes the weekly CRITICAL/HIGH
  report, but now fails the job when any scanned image has a fixed CRITICAL CVE;
  the report is uploaded with `if: always()` for triage.
- **`make dr-test`** — seeds synthetic rows in a throwaway Postgres container,
  dumps with the same command shape as `backup.yml`, restores into a fresh
  container, and asserts the row count. This is a real dump/restore round-trip,
  not a file-existence check; it never touches production data.
- **`make backup-verify`** — re-verifies the newest `manifest-<ts>.sha256`
  (or an explicit `backup_manifest`) and asserts every artifact is non-empty and
  the JSON metadata count matches the checksum manifest. Complements the
  synthetic DR proof by validating the real artifact set before a restore.

## What green looks like

- `make lint` → all hooks and linters exit 0, no diff left behind.
- `make check-mode` → each playbook prints `PASS: <pb>` or
  `ALLOWED FAILURE: <pb> ...`, ends with no `FAIL:` lines, exit 0.
- `make molecule` → `=== molecule syntax: <scenario> ===` for all fifteen, exit 0.
- `make molecule-test` → the nine core runtime scenarios reach
  `Verifier completed successfully`.
- `make integration` → `fresh VM: bootstrap changed=>0`, `fresh VM: <scope>
  changed=>0`, scope-specific container/HTTP checks (Traefik `2xx/3xx/4xx`;
  Prometheus/Grafana/Loki/Tempo/Alloy/Alertmanager/node_exporter health),
  Grafana dashboards and `promtool` checks, synthetic probe success, Alertmanager webhook delivery, `idempotent: ...
  changed=0`, `Integration PASSED`.
- `make secrets-check` → no output, exit 0.
- `make digest-check` → `OK: all first-party image refs are digest-pinned`.
- `make dr-test` → `SEED_ROWS==RESTORED_ROWS: 3==3`.

## Coverage matrix (per role)

Molecule scenarios exist for 13 of 16 roles. Integration covers the base path,
Traefik, and monitoring.

| Role | Molecule scenario | Runtime/converge | Integration |
|------|-------------------|------------------|-------------|
| `common` | `common` | Docker CLI/daemon, package/keyring, paths | ✅ via `bootstrap.yml` |
| `swarm` | `swarm`, `swarm-cluster`, `swarm-traefik` | Single-node init; 3 managers + 1 worker join, quorum, labels, encrypted overlay; Traefik stack spec | — |
| `traefik` | `traefik` | Config/dynamic/compose/env + container | ✅ via `deploy.yml --tags traefik` |
| `monitoring` | `monitoring` | Nine containers, USE/SLO rules, Prometheus/Loki/Tempo datasources, three dashboards, inert Traefik labels | ✅ via `deploy.yml --tags monitoring`; probes + alert delivery asserted |
| `garage` | `garage` | Compose/config + running container | — |
| `meilisearch` | `meilisearch` | Compose/config + running container | — |
| `mlflow` | `mlflow` | Compose + running container | — |
| `litellm` | `litellm` | Compose/config + running container | — |
| `open-webui` | `open-webui` | Compose/config + running container | — |
| `authentik` | `authentik` | File-oriented: dirs/compose/env/nginx | — |
| `gitlab` | `gitlab` | File-oriented: dirs/runner cache/compose/env | — |
| `services` | `services` | File-oriented: searxng/mirotalk/smtp | — |
| `supabase` | `supabase` | File-oriented: dirs/compose/env/Kong | — |
| `ollama` | — | **Unsupported:** multi-GB runtime and GPU-dependent validation | — |
| `llama-factory` | — | **Unsupported:** multi-GB training UI, GPU-dependent | — |
| `unsloth` | — | **Unsupported:** GPU training workspace blocked by host NVML/driver state | — |

Behavioral verifies cover `common`, `monitoring` (containers, Prometheus config/rules, telemetry configs, dashboards), `traefik`, `garage`,
`meilisearch`, `mlflow`, `litellm`, and `open-webui` (rendered configs plus a
running container). The four heavy stacks (`authentik`, `gitlab`, `services`,
`supabase`) remain file-oriented because their full stacks need multi-GB pulls
and long startup. UFW and sysctl assertions in `common` run only when
`common_hardening_enable` is armed.

## Honest gaps

- **Three of sixteen roles have no Molecule scenario:** `ollama`,
  `llama-factory`, and `unsloth`. They are **unsupported for automated runtime
  coverage** because they require multi-GB images and/or a working GPU; they are
  still covered by lint, syntax, and render-only check-mode. Do not read that as
  runtime proof.
- **Four scenarios are file-oriented, not full runtime health checks:**
  `authentik`, `gitlab`, `services`, and `supabase`.
- **`swarm-traefik` cannot schedule overlay tasks in nested Docker.** It verifies
  the rendered stack, deployment call, and service spec with
  `traefik_stack_detach=true`; the overlay task/data plane must be validated on a
  real host. `swarm` and `swarm-cluster` still verify overlay creation/options.
- **Cutover port loss is guarded.** When `traefik_swarm_cutover=true`, the
  playbook refuses to stop Compose Traefik if it publishes ports missing from
  `traefik_swarm_published_ports` (default `80`, `443`); add the missing ports
  and matching entrypoints deliberately. If the stack deploy still fails, the
  `rescue` path restarts the Compose Traefik project before the play aborts.
- **CI converge is not every scenario:** it runs `common`, `garage`,
  `meilisearch`, `mlflow`, `monitoring`, `swarm`, `swarm-cluster`,
  `swarm-traefik`, and `traefik`. `litellm` and
  `open-webui` pass full local `molecule test` but are syntax-gated in CI;
  `authentik`, `gitlab`, `services`, and `supabase` are also syntax-gated.
  `make molecule-test-all` runs everything locally.
- **Integration scope is limited:** it covers `bootstrap` plus
  `traefik`/`monitoring`, not GitLab, Authentik, Supabase, or the ML services.
  It needs KVM/tun/sudo, so GitHub-hosted runners cannot run it.
- **Observability SLOs are synthetic:** burn-rate alerts use blackbox probe
  success, not per-request RED metrics from each application. Tempo's
  metrics-generator/service graph is not enabled; traces are stored and
  correlated with logs, but span-derived service metrics are not claimed.
- **DR proof is synthetic and Postgres-only:** `make dr-test` proves the
  dump/restore mechanics and row preservation, not each service's
  application-level restore. `restore.yml` now automates GitLab, Supabase,
  Matrix, MLflow, Meilisearch, Garage, Traefik, and Authentik DB/media; live
  Authentik application-level validation remains a `NEEDS-TASK` item in
  [runbooks/DR.md](runbooks/DR.md).
- **Digest allowlist:** the two private `opencode` images cannot be resolved
  without registry credentials; they are explicitly allowlisted rather than
  silently ignored.
- **Check-mode does not execute changes**, so it cannot catch runtime failures.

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
  `~/.cache/homelab-it/last-failure/`. Breaking the Alertmanager route, a
  synthetic probe target, or the webhook fails the corresponding assertion.
- **DR**: make the restore replay fail or change the seed count → `make dr-test`
  fails with `RESTORE ROUND-TRIP FAILED` or a row-count mismatch.
- **Digest**: replace a pinned image with `:latest` → `make digest-check` fails
  unless the ref is in the allowlist.
- **Secrets**: write plaintext into a `*.sops.yml` (or add a fake
  `AGE-SECRET-KEY-1...` value) → `make secrets-check` / pre-commit `sops-encrypted`
  and `no-age-private-key` hooks fail.
- **Lint**: add a long YAML line or a leaked-looking token → `yamllint` / `gitleaks`
  fail in `make lint`.

Never commit the browser/test fixture used to prove a gate; revert before
committing.
