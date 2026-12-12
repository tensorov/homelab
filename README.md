<div align="center">

# home-datacenter

**Ansible + Docker Compose/Swarm infrastructure-as-code for a reproducible homelab datacenter.**

[![CI](https://github.com/tensorov/homelab/actions/workflows/lint.yml/badge.svg)](https://github.com/tensorov/homelab/actions/workflows/lint.yml)
![Ansible](https://img.shields.io/badge/Ansible-2.18-EE060A?logo=ansible&logoColor=white)
![Linux](https://img.shields.io/badge/Debian%20%7C%20Ubuntu%20%7C%20RHEL%20%7C%20Arch-A81D33?logo=linux&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)
![SOPS](https://img.shields.io/badge/secrets-SOPS%20%2B%20age-4B8BBE)
![License](https://img.shields.io/badge/License-MIT-blue)

</div>

A small set of Linux hosts — Debian/Ubuntu, RHEL-family, or Arch Linux — one
operator, no Kubernetes. The default deployment path is a single-host Docker
Compose stack; the opt-in Swarm baseline adds cluster init/join, node labels,
and an encrypted overlay for the multi-host target. Everything a service needs
to exist — package baseline, compose/stack definition, reverse-proxy route,
backup hook — is described in an Ansible role and deployable by tag.
First-party secrets are encrypted with SOPS + age;
the repo never contains a plaintext secret and never deploys itself from CI.

## What this is

This repository is the source of truth for a self-hosted platform that defaults
to a single host and can grow into a Swarm cluster.
The public domain is configured with `domain`; it currently defaults to the
placeholder `homelab.invalid`, and public Traefik routes/ACME stay disabled
until a real hostname and DNS credentials are supplied. It provisions a Docker
host and implements 16 first-party roles: ingress and identity, Git and CI, a
gated Supabase stack, object storage, observability, search, and a local AI
stack.

It is deliberately **not** a general-purpose distribution:

- Single-operator. Production currently runs on one host; the Swarm cluster
  baseline is opt-in; most service stacks remain Compose, with a Traefik
  Swarm pilot in `02-swarm-deploy.yml`. HA is not claimed yet, and there is no
  multi-tenant control plane.
- Ansible is the orchestrator. There is no Terraform, Kubernetes, or GitOps
  controller.
- Heavy or immature services are feature-flagged and default to off.
- CI validates changes. It does not deploy production.

## Design principles

1. **Roles own a stack.** A role renders its compose file, config templates,
   volumes, health checks, and removal path under `/opt/services/<service>`.
2. **Tags are the deployment API.** `deploy.yml --tags traefik,authentik` is a
   supported, idempotent operation; every role has a stable tag.
3. **Safe defaults, explicit enablement.** Risky services (Supabase, Matrix,
   GPU workloads) are gated behind a flag or a command-line guard.
4. **Secrets are encrypted at rest and loaded once.** `playbooks/_load-secrets.yml`
   decrypts the file for the active environment at playbook start. The
   community.sops vars plugin is intentionally not enabled (see ADR 0004).
5. **Docs state what the code does.** Anything planned or incomplete is marked
   as such, including the Matrix and GPU limitations below.
6. **Test with disposable infrastructure.** The strongest test boots a fresh
   Debian 12 microVM, converges it twice, and requires `changed=0` the second
   time.

## Architecture

```mermaid
flowchart LR
  subgraph CI["GitHub Actions — validation, never deployment"]
    direction TB
    L[lint]
    SEC[security-scan]
    CV[cve-report]
    MOL[molecule]
    INT[integration<br/>push main / dispatch + self-hosted KVM]
  end

  Dev[Operator] -->|push / PR| CI
  CI -.->|reviewed change| Dev
  Dev -->|ansible-playbook| AC[Ansible control node<br/>SOPS + age key]
  AC -->|SSH or local connection| HOST

  subgraph HOST["Linux host — /opt/services"]
    direction TB
    TR[Traefik<br/>TLS termination + routing]
    AU[Authentik<br/>SSO / Identity Provider]
    TR --> AU
    TR --> APPS[Applications<br/>GitLab · Supabase · services]
    TR --> AIS[AI services<br/>open-webui · litellm · ollama<br/>mlflow · fine-tuning]
    TR --> DATA[Data services<br/>Garage S3 · Meilisearch]
    APPS --> PG[(Postgres / Redis)]
    AIS --> PG
    AIS --> S3[(Garage S3)]
    DATA --> S3
  end

  Users[Clients] -->|HTTPS| TR
```

Traefik terminates TLS with ACME DNS-01 and routes by `Host()` rules. Authentik
is the identity provider; a `forwardAuth` middleware is defined and applied to
selected routes, not as a blanket gateway over every service. See
[docs/architecture.md](docs/architecture.md) for trust boundaries, deployment
and secrets flow, and failure modes.

## Services — 16 first-party roles

GitLab Runner is opt-in (`gitlab_runner_enable: false`) because its Docker
executor mounts the host Docker socket. Enable it only for trusted CI jobs.
`authentik_enable` and `gitlab_enable` default to `true`; setting either to
`false` stops its Compose stack and removes it from fail-closed health checks.
`gitlab_runner_enable=true` requires `gitlab_enable=true`.
JupyterHub is disabled by default because its DockerSpawner mounts the host
Docker socket; enabling it grants root-equivalent control of the host.

| Role | Stack | Purpose |
|------|-------|---------|
| **common** | Docker Engine + Compose plugin, apt baseline, logrotate, optional UFW/CIS hardening | Base layer applied by `bootstrap.yml` to every host |
| **swarm** | Swarm init/join, inventory node labels, encrypted overlay network | Opt-in cluster baseline; `swarm_enabled: false` |
| **traefik** | Traefik `v3.8.1`, ACME DNS-01, dynamic file provider, security headers | TLS termination, HTTP→HTTPS, host/path routing |
| **authentik** | Authentik `2026.11.0` server + worker, Postgres 15, Redis 7, nginx static | SSO / OIDC identity provider and forwardAuth outpost |
| **gitlab** | GitLab CE `18.8.4`, Postgres 16, Redis 7, opt-in GitLab Runner | Git hosting, container registry, optional CI/CD executor |
| **supabase** | Supabase Postgres, GoTrue, PostgREST, Realtime, Storage, Studio, Kong, pg-meta; pgAdmin | Self-hosted backend-as-a-service (gated, default off) |
| **services** | SearXNG, MiroTalk, JupyterHub, SMTP relay, opencode-webhook, opencode-web | Auxiliary web, meeting, notebook, mail, and webhook services |
| **monitoring** | Prometheus `v3.16.0`, Grafana `13.3.3`, Loki `3.7.11`, Tempo `2.10.5`, Alloy `v1.22.0`, Alertmanager `v0.28.1`, node_exporter `v1.13.1`, cAdvisor `v0.52.1`, blackbox_exporter `v0.30.0` | Metrics, logs, traces, dashboards, SLO alerts, synthetic probes, host/container telemetry |
| **garage** | Garage `v2.6.0` S3-compatible object store (API/RPC/admin bound to localhost) | Object storage for MLflow artifacts and service buckets |
| **mlflow** | MLflow `3.18.0`, SQLite metadata, Garage S3 artifact backend | Experiment tracking and model-artifact registry (default off) |
| **ollama** | Ollama `v0.40.21` model runtime | Local LLM inference behind the LiteLLM gateway (default off) |
| **open-webui** | Open WebUI `v0.14.0` | Chat frontend wired to `http://litellm:4000/v1` |
| **litellm** | LiteLLM `v1.112.3` OpenAI-compatible proxy | Central model gateway, routing, and API-key boundary |
| **llama-factory** | LLaMA-Factory web UI | Fine-tuning workspace for supervised fine-tunes (default off) |
| **unsloth** | Unsloth Jupyter workspace `v0.1.930-beta` | LoRA/QLoRA fine-tuning; CPU by default, GPU opt-in |
| **meilisearch** | Meilisearch `v1.12` | Typo-tolerant search backend, localhost-bound by default |

Roles are enabled per service with `<role>_enable` flags where the stack is
optional. Vendor roles pulled by the `mash-playbook` submodule add Semaphore,
Docker Registry, ntfy, and Uptime Kuma; they are not part of the 16 first-party
roles above.

## Playbooks and tags

There are 14 functional playbooks. `playbooks/_load-secrets.yml` is imported by
the playbooks that need secrets and is not run directly. `00-preflight.yml` is
intentionally secret-free and read-only.

| Playbook | What it does |
|----------|--------------|
| `00-preflight.yml` | Read-only inventory/host contract checks before bootstrap or Swarm work |
| `bootstrap.yml` | Provision a fresh host: packages, Docker, network, directories |
| `01-swarm.yml` | Opt-in Swarm init/join, node labels, encrypted overlay (`swarm_enabled=true`) |
| `02-swarm-deploy.yml` | Phase 3 pilot: deploy Traefik as a global Swarm service (`swarm_enabled=true`) |
| `deploy.yml` | Converge the full stack or a tag-selected subset |
| `deploy-tunnels.yml` | Vendor reverse-SSH tunnel add-on (`ssh-rtg`) |
| `update.yml` | Pull latest images and recreate changed Compose stacks; refuses while Swarm is enabled |
| `backup.yml` | Database dumps, config archives, snapshots, checksum manifest, optional restic sync |
| `backup_verify.yml` | Verify the newest (or selected) manifest and every artifact checksum |
| `restore.yml` | Restore one service from an explicit backup artifact |
| `rotate-secrets.yml` | Regenerate service credentials to a `0600` file and restart |
| `health.yml` | Probe service endpoints and report status |
| `matrix.yml` | Guarded Matrix wrapper; inert unless explicitly armed |
| `dr_restore_verify.yml` | Synthetic dump→restore round-trip proof on throwaway containers |

| Tag | Selects |
|-----|---------|
| `base` | `traefik`, `authentik` |
| `devops` | `gitlab` (plus vendor Semaphore and Docker Registry) |
| `database` | `supabase` (gated; no containers until `supabase_enable: true`) |
| `services` | `searxng`, `mirotalk`, `jupyter`, `smtp`, `opencode-webhook`, `opencode-web` |
| `storage` | `garage` |
| `monitoring` | `monitoring` (Prometheus, Grafana, Loki, Tempo, Alloy, Alertmanager, node/cAdvisor/blackbox exporters) |
| `ml` | `mlflow`, `ollama`, `open-webui`, `litellm`, `llama-factory`, `unsloth` |
| `search` | `meilisearch` |
| `notifications` | vendor `ntfy` |
| `communication` | **Planned.** Matrix runs through `matrix.yml`, not a `deploy.yml` tag, and requires `-e matrix_deploy_enabled=true` |
| `tunnels` | Vendor reverse-SSH add-on via `deploy-tunnels.yml` |

The vendored Uptime Kuma play is gated by `uptime_kuma_enabled: false` and is
not part of the 16 first-party roles; it is skipped in default deploys.

Combine tags: `ansible-playbook playbooks/deploy.yml --tags base,monitoring`.

## Quick Start

Prerequisites: Debian 12+, Ubuntu 24.04+, RHEL 9-family (RHEL/Alma/Rocky), or
Arch Linux target, `ansible-core` 2.18,
`sops` ≥ 3.13, `age` ≥ 1.2, and SSH (or local) access with sudo.

```bash
git clone git@github.com:tensorov/homelab.git
cd homelab

# 1. Create a classic X25519 age key (SOPS cannot use age PQ-hybrid keys).
age-keygen -pq=false -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt
# Print your public recipient and put it in .sops.yaml before encrypting.
age-keygen -y ~/.config/sops/age/keys.txt

# 2. Create production secrets from the committed plaintext example.
cp ansible/group_vars/all/secrets.sops.yml.example ansible/secrets/production.sops.yml
sops --encrypt --in-place ansible/secrets/production.sops.yml
sops ansible/secrets/production.sops.yml   # fill in real values; saves encrypted

# 3. Confirm the file is encrypted (the production file is local-only, never committed).
scripts/secrets/check-encrypted.sh ansible/secrets/production.sops.yml

# 4. Check the host, bootstrap it, then converge the stack.
cd ansible
ansible-playbook playbooks/00-preflight.yml
ansible-playbook playbooks/bootstrap.yml
ansible-playbook playbooks/deploy.yml
```

`make secrets-keygen`, `make secrets-init`, `make secrets-edit`, and
`make secrets-check` wrap the same flow. `ansible/secrets/staging.sops.yml` is
committed with encrypted placeholders; `ansible/secrets/production.sops.yml` is
**not** committed and must be created locally. Real production values and
credential rotation are operator responsibilities.

## Secrets

SOPS + age is the canonical first-party secret mechanism.

- **Where they live:** `ansible/secrets/<env>.sops.yml`, selected by
  `secrets_env` (default `production`; staging sets `staging` in its host vars).
- **How they load:** secret-consuming playbooks import `playbooks/_load-secrets.yml`, which
  calls `community.sops.load_vars` for the active file.
- **Why an explicit loader:** on ansible-core 2.21 `host_group_vars` wins over
  the community.sops vars plugin and exposes raw `ENC[...]` values. The plugin is
  intentionally not enabled; the explicit import avoids the precedence trap.
- **Committed vs local:** encrypted files are safe to commit. The age private
  key and plaintext copies never are. CI runs keyless and never decrypts.
- **Legacy vault:** `ansible-vault` remains only for vendor roles that still
  expect a `vault-password` file. It is not used for first-party secrets.

Read [ADR 0004](docs/adr/0004-adopt-sops-age.md) for context and consequences,
including key-loss and rotation.

## Supply chain

- **Digest pinning:** first-party image refs in `group_vars` and role defaults
  use `tag@sha256:...` so a mutable tag cannot silently change the runtime.
  `make digest-check` fails on unpinned refs; `scripts/security/digest-allowlist.txt`
  contains only the two private `opencode` images that cannot be resolved
  without registry credentials.
- **Renovate:** `renovate.json` tracks Docker digest updates and Ansible
  collection/version updates. Digest updates remain reviewable PRs; the gate
  prevents a manual unpinned ref from landing.
- **SBOM:** `make sbom` and the `sbom` workflow generate an SPDX JSON inventory
  with Syft. CVE reporting stays separate and report-only in `cve-report.yml`.

## Testing

| Command | What it proves | Green looks like |
|---------|----------------|------------------|
| `make lint` | YAML strictness, Ansible best practices, pre-commit hooks, shell scripts | All linters exit `0`; no skip-listed debt |
| `make check-mode` | Every playbook renders and runs in `--check` against a localhost stub with dummy `vault_*` values | `rc=0`; `deploy.yml` skips unavailable vendor tags, and only guard-contract/idempotency playbooks are allowlisted |
| `make molecule` | All fifteen Molecule scenarios are structurally valid | `molecule syntax` passes for `authentik`, `common`, `garage`, `gitlab`, `litellm`, `meilisearch`, `mlflow`, `monitoring`, `open-webui`, `services`, `supabase`, `swarm`, `swarm-cluster`, `swarm-traefik`, `traefik` |
| `make molecule-test` | Full converge + verify for the core runtime scenarios in Docker | `common`, `garage`, `meilisearch`, `mlflow`, `monitoring`, `swarm`, `swarm-cluster`, `swarm-traefik`, `traefik` reach `Verifier completed successfully`; `make molecule-test-all` runs all fifteen (heavy, nested-Docker dependent) |
| `make dr-test` | Synthetic backup → dump → restore → row-count round-trip on throwaway Postgres containers | Prints `SEED_ROWS==RESTORED_ROWS: 3==3`; never touches production data |
| `make backup-verify` | Real backup artifact integrity: checksum manifest, non-empty files, metadata count | Reports the verified timestamp/artifact count; fails on any mismatch |
| `make digest-check` | Every first-party image reference is pinned by digest | Exits 0 with only the documented `opencode` allowlist exceptions |
| `make sbom` | SPDX JSON software bill of materials for the repository | Writes an SBOM via Syft; CI also uploads it as a build artifact |
| `make integration` | A disposable Debian 12 microVM bootstraps and runs the selected scope, and the stack is idempotent | First converge reports `changed>0`; second reports `changed=0`; Docker, network, container, HTTP, Prometheus config/rules, synthetic probe, Grafana dashboard, and Alertmanager delivery checks pass |

Integration details: Firecracker is the default backend; set
`INTEGRATION_BACKEND=qemu` for the QEMU/KVM fallback. Set
`INTEGRATION_SCOPE=traefik|monitoring|all` (default `traefik`) or pass the
`scope` input to the manual workflow. The runner needs
`/dev/kvm`, a usable tun/tap device, passwordless sudo for tap/NAT, `qemu-img`,
`xorriso`, `sfdisk`, `debugfs`, and SSH tooling. Firecracker is cached under
`~/.cache/homelab-it`. It cannot run on GitHub-hosted runners because they lack
nested KVM.

## CI — seven workflows

| Workflow | Trigger | Gating behavior |
|----------|---------|-----------------|
| [`lint`](.github/workflows/lint.yml) | Push or PR to `main` touching `ansible/**`, `.github/**`, `scripts/**`, `Makefile`, `.pre-commit-config.yaml`, or `.sops.yaml`; weekly Monday 04:00 UTC | **Blocking:** `yamllint --strict`, `ansible-lint`, syntax check, check-mode, Molecule syntax, digest pinning, pre-commit, shellcheck, SOPS encryption status, and age-key leak scan |
| [`security-scan`](.github/workflows/security-scan.yml) | Push or PR to `main` touching `ansible/**` | **Blocking:** Trivy config scan of first-party roles, playbooks, and group_vars at CRITICAL/HIGH with a fix available |
| [`cve-report`](.github/workflows/cve-report.yml) | Weekly Monday 05:00 UTC; manual dispatch | **Report-only:** collects first-party image refs, scans with Trivy, uploads a Markdown artifact; never fails on findings |
| [`molecule`](.github/workflows/molecule.yml) | PR touching role/molecule paths; weekly Monday 06:00 UTC; manual dispatch | **Syntax blocking** always. Full converge (`common`, `garage`, `meilisearch`, `mlflow`, `monitoring`, `swarm`, `swarm-cluster`, `swarm-traefik`, `traefik`) runs on every trigger, including PRs |
| [`integration`](.github/workflows/integration.yml) | Push to `main` touching `ansible/**`, `scripts/integration/**`, `Makefile`, or the workflow; manual dispatch with backend and scope choice | **Self-hosted only** (`[self-hosted, linux, kvm]`). Runs the Firecracker/QEMU microVM test for `traefik`, `monitoring`, or `all`, including Grafana dashboard and Alertmanager webhook delivery, and uploads failure logs. Not a PR gate and not runnable on GitHub-hosted runners |
| [`dr-restore`](.github/workflows/dr-restore.yml) | Push/PR touching backup, restore, DR, role, or Makefile paths; manual dispatch | **Blocking:** runs `make dr-test` — a real Postgres dump → restore → row-count proof on throwaway containers |
| [`sbom`](.github/workflows/sbom.yml) | Push to `main` touching `ansible/**`, `scripts/**`, or `renovate.json`; weekly Monday 07:00 UTC; manual dispatch | Generates and retains an SPDX JSON SBOM artifact; not a vulnerability gate |

CI does not deploy to production. A green pipeline means the change is
lint-clean, renders, and — for the integration job — converges idempotently on
a throwaway VM. The operator still applies it to the real host.

## Operations

- **Backups:** `ansible-playbook playbooks/backup.yml`. Dumps GitLab, Supabase,
  Matrix (when armed), MLflow, Meilisearch, Garage, and Traefik/Authentik
  configuration. Every run writes and self-verifies a checksummed manifest;
  `make backup-verify` re-checks it later. Remote restic sync is opt-in
  (`backup_remote_enable: false`) and prunes 30 daily / 12 monthly snapshots.
- **Restore:** `ansible-playbook playbooks/restore.yml -e service=... -e backup_file=...`
  for GitLab, Supabase, Matrix DB/media, MLflow, Meilisearch, Garage, Traefik,
  and Authentik DB/media. Live application-level validation remains a documented
  `NEEDS-TASK` item.
- **DR verification:** `make dr-test` (or `ansible-playbook playbooks/dr_restore_verify.yml -i 'localhost,' -c local` with the CI keyless env var set)
  proves the dump→restore pipeline with synthetic rows. Full procedures and RTO
  placeholders are in [docs/runbooks/DR.md](docs/runbooks/DR.md).
- **Health:** `ansible-playbook playbooks/health.yml` checks expected containers
  and the Authentik, GitLab, and Supabase Postgres/Redis backends. It fails when
  an expected container is not running or a backend probe fails. HTTP endpoint
  probes run for enabled services only when `traefik_public_routes_enable=true`;
  otherwise they are reported as `SKIP`. TLS is validated by default; use
  `-e health_validate_certs=false` only for a deliberate self-signed pilot.
  Use `-e health_expected_containers=[...]` and
  `-e health_service_probes=[...]` for a partial host, or
  `-e health_report_only=true` to downgrade to a report.
- **Security policy:** [SECURITY.md](SECURITY.md). Report vulnerabilities
  privately, not in public issues.
- **Decisions:** [docs/adr/](docs/adr/README.md) records architecture decisions;
  [docs/architecture.md](docs/architecture.md) explains the current design.

## Repository layout

```text
.
├── ansible/
│   ├── roles/                  # 16 first-party roles
│   ├── playbooks/              # 14 functional playbooks + _load-secrets.yml
│   ├── group_vars/all/         # non-secret vars + SOPS plaintext example
│   ├── secrets/                # encrypted staging placeholders; production local-only
│   ├── inventories/            # production, staging, vendor tunnel inventory
│   └── vendor/                 # pinned submodules: matrix, mash, ssh-rtg, devture
├── docs/
│   ├── architecture.md         # components, flows, trust boundaries
│   ├── adr/                    # architecture decision records
│   └── runbooks/DR.md          # disaster-recovery runbook
├── scripts/                    # secrets + integration tooling
├── .github/workflows/          # five CI workflows
├── Makefile                    # lint, deploy, test, secrets entry points
└── LICENSE                     # MIT
```

## Status and limitations

Honest boundaries of this repository:

- **Matrix is planned, not deployed by this repo.** `matrix.yml` is a guarded
  wrapper around the vendored `matrix-docker-ansible-deploy` submodule and exits
  unless `-e matrix_deploy_enabled=true` is passed. It is not reachable from
  `deploy.yml` tags.
- **Supabase is gated.** `supabase_enable: false` ships no containers. Enabling
  it requires real secrets and a deliberate config review.
- **GPU and NVML are constrained.** Some AI roles are default-off, and Unsloth
  defaults to CPU because the host GPU has reported an NVML driver/library
  mismatch. GPU paths are opt-in after the host is healthy.
- **Staging secrets are placeholders.** The committed `staging.sops.yml` is
  encrypted but not usable as real credentials.
- **Production secrets and rotation are operator-owned.** No production SOPS
  file is committed. The historical shared vault password means pre-existing
  values should be treated as compromised and rotated.
- **Authentik is not a blanket proxy.** Traefik has a forwardAuth middleware
  available, but routes opt in individually.
- **Single node, no HA.** Backup coverage is broad but not universal; some
  restore paths remain manual (`NEEDS-TASK` in the DR runbook).
- **CI never deploys.** Integration runs on a KVM-capable self-hosted runner and
  is manual-dispatch only.

## Contributing

1. Create a branch from `main`.
2. Keep role changes inside the owning role; use the canonical service-role
   pattern (default-off flag, compose template, removal handler, localhost binds).
3. Run `make lint`, `make check-mode`, and `make molecule` before opening a PR.
   Run `make integration` when touching `common`, `traefik`, `monitoring`, or
   bootstrap logic.
4. Do not commit plaintext secrets, age private keys, or decrypted SOPS output.
5. Open a pull request against `main`. Blocking CI must be green.

## License

[MIT](LICENSE) © 2026 tensorov.
