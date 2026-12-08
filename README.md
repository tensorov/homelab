<p align="center">
  <h1 align="center">home-datacenter</h1>
  <p align="center">Infrastructure-as-Code for <strong>zeitoven.ru</strong>'s homelab datacenter.</p>
</p>

<p align="center">
  <a href="https://github.com/tensorov/homelab/actions/workflows/lint.yml"><img src="https://github.com/tensorov/homelab/actions/workflows/lint.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/Ansible-2.14+-EE060A?style=flat&logo=ansible&logoColor=white" alt="Ansible">
  <img src="https://img.shields.io/badge/Platform-Ubuntu%20%7C%20Debian-E95420?style=flat&logo=ubuntu&logoColor=white" alt="Platform">
  <img src="https://img.shields.io/badge/Docker-24+-2496ED?style=flat&logo=docker&logoColor=white" alt="Docker">
  <img src="https://img.shields.io/badge/License-MIT-blue?style=flat" alt="License">
</p>

<p align="center">
  Ansible-managed deployment for <code>/opt/services/</code> on bare-metal Ubuntu/Debian hosts.
  Docker Compose stacks orchestrated by roles, secrets encrypted with <code>SOPS</code> + <code>age</code>,
  backups via restic with remote sync.
</p>

## Architecture

```
                     +---------------------+
                     |   GitHub Actions     |
                     |  lint + syntax-check |
                     +----------+----------+
                                |
              push / PR          v
+==========================================================+
|                    /opt/services/                         |
|                                                          |
|  +----------------------------------------------------+  |
|  | LAYER 1: Ingress                                    |  |
|  |  Traefik (reverse proxy, TLS, dynamic config)      |  |
|  +----------------------------------------------------+  |
|                         |                                |
|  +----------------------------------------------------+  |
|  | LAYER 2: Identity                                   |  |
|  |  Authentik (SSO, forwardAuth middleware)           |  |
|  +----------------------------------------------------+  |
|                         |                                |
|  +----------------------------------------------------+  |
|  | LAYER 3: Applications                               |  |
|  |  GitLab (CE + Postgres + Redis + Runner)           |  |
|  |  Matrix via matrix-docker-ansible-deploy submodule |  |
|  |  Supabase (Postgres + Auth + Storage + Realtime)   |  |
|  +----------------------------------------------------+  |
|                         |                                |
|  +----------------------------------------------------+  |
|  | LAYER 4: Auxiliary Services                         |  |
|  |  SearXNG | MiroTalk | Jupyter | SMTP               |  |
|  |  opencode-webhook | opencode-web                    |  |
|  +----------------------------------------------------+  |
+==========================================================+
```

All services sit behind Traefik, protected by Authentik forwardAuth. Each layer deploys independently via tags.

## Table of Contents

- [Quick Start](#quick-start)
- [Services](#services)
- [Tags](#tags)
- [Secrets (SOPS + age)](#secrets-sops--age)
- [Backup & Retention](#backup--retention)
- [Monitoring](#monitoring)
- [CI/CD](#cicd)
- [Pre-commit Hooks](#pre-commit-hooks)
- [Makefile Targets](#makefile-targets)
- [Project Structure](#project-structure)
- [Contributing](#contributing)

## Quick Start

```bash
# Clone the repo
git clone https://github.com/tensorov/homelab.git
cd homelab/ansible

# 1. Generate an age key (classic X25519; SOPS-compatible)
age-keygen -pq=false -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt

# 2. Create and edit SOPS-encrypted secrets
cp group_vars/all/secrets.sops.yml.example secrets/production.sops.yml
sops --encrypt --in-place secrets/production.sops.yml
sops secrets/production.sops.yml

# 3. Bootstrap a fresh host
ansible-playbook playbooks/bootstrap.yml

# 4. Deploy the full stack
ansible-playbook playbooks/deploy.yml
```

Deploy specific roles by tag:

```bash
ansible-playbook playbooks/deploy.yml --tags traefik,authentik
```

## Services

| Role | Stack | Description |
|------|-------|-------------|
| **common** | Packages, Docker, UFW, sysctl | Base layer for all hosts |
| **traefik** | Reverse proxy + TLS | Routes traffic via dynamic config |
| **authentik** | SSO / IdP | Server + worker + Postgres + Redis |
| **gitlab** | Git + CI/CD | CE + Postgres + Redis + Runner |
| **matrix** | Messaging | Synapse + Element + bridges via the matrix-docker-ansible-deploy submodule (vendored, pinned) |
| **supabase** | Backend-as-a-Service | Postgres + Auth + Storage + Realtime |
| **services** | Auxiliary | SearXNG, MiroTalk, Jupyter, SMTP, opencode-webhook, opencode-web |
| **monitoring** | Observability | Prometheus + Grafana + Loki + node_exporter |

## Tags

```bash
ansible-playbook playbooks/deploy.yml --tags <tag>
```

| Tag | What it deploys |
|-----|-----------------|
| `base` | Traefik + Authentik |
| `devops` | GitLab (CE + Postgres + Redis + Runner) |
| `communication` | Matrix via guarded wrapper playbooks/matrix.yml (inert until armed) |
| `database` | Supabase (Postgres + Auth + Storage + Realtime) |
| `services` | SearXNG, MiroTalk, SMTP, Jupyter, opencode-webhook, opencode-web |

Combine tags: `--tags base,devops`

## Secrets (SOPS + age)

First-party secrets live in SOPS-encrypted files under `ansible/secrets/`:

| File | Environment |
|------|-------------|
| `secrets/production.sops.yml` | production (`secrets_env: production`, default) |
| `secrets/staging.sops.yml` | staging (`secrets_env: staging`) |

Every playbook imports `playbooks/_load-secrets.yml`, which decrypts the file for the
active `secrets_env` via `community.sops.load_vars`. The community.sops **vars plugin is
intentionally not enabled**: on ansible-core 2.21 `host_group_vars` loads `*.sops.yml`
first and wins with raw `ENC[...]` values.

Prerequisites: `sops >= 3.13`, `age >= 1.2`, and a key at
`~/.config/sops/age/keys.txt` (or `SOPS_AGE_KEY_FILE`).

```bash
# one-time key (classic X25519; SOPS does not support PQ-hybrid age keys)
age-keygen -pq=false -o ~/.config/sops/age/keys.txt && chmod 600 ~/.config/sops/age/keys.txt

# create production secrets from the template, then edit
make secrets-init
sops ansible/secrets/production.sops.yml

# edit staging / inspect / verify
sops ansible/secrets/staging.sops.yml
make secrets-view
make secrets-check
```

Encrypted `*.sops.yml` files **are** committed; the age private key and any plaintext copy
never are (enforced by `.gitignore`, pre-commit hooks, and CI). Rotate a recipient by
adding it to `.sops.yaml` and running `sops updatekeys <file>`.

**Migration from ansible-vault:** `scripts/secrets/migrate-vault-to-sops.sh <vault.yml>
<out.sops.yml>` decrypts with `ansible-vault`, encrypts with SOPS, and verifies a
round-trip. `vault-password` is retained only for vendor roles that still expect
ansible-vault.

## Backup & Retention

```bash
# Local database dumps only
ansible-playbook playbooks/backup.yml

# Local dumps + restic remote sync
ansible-playbook playbooks/backup.yml --tags remote
```

Remote sync requires `restic_repository` and `vault_restic_password` in your SOPS secrets file.

**Retention:** 30 daily snapshots, 12 monthly snapshots. Old snapshots are pruned automatically by restic.

For restore procedures and the synthetic round-trip verification playbook, see [docs/runbooks/DR.md](docs/runbooks/DR.md).

## Matrix (mda) — future deployment

Matrix is provided by the vendored `matrix-docker-ansible-deploy` submodule (pinned in `.gitmodules`). This section documents the exact sequence for a **future deploy only** — nothing executes against any host until that explicit deploy. The wrapper playbook `playbooks/matrix.yml` refuses to run unless armed with `-e matrix_deploy_enabled=true` on the command line.

```bash
# From the repo root: fetch the pinned submodule
git submodule update --init --recursive

# Install the Galaxy roles mda requires (from ansible/)
cd ansible && ansible-galaxy install -r vendor/matrix-docker-ansible-deploy/requirements.yml -p vendor/matrix-docker-ansible-deploy/roles/galaxy/ --force

# Create the vault file from the sample, then fill in fresh secrets at deploy
# time (never reuse secrets from another deployment)
cp group_vars/all/matrix_vault.yml.sample group_vars/all/matrix_vault.yml

# Deploy via the guarded wrapper (inert without -e matrix_deploy_enabled=true)
ansible-playbook playbooks/matrix.yml -e matrix_deploy_enabled=true -e target=homelab --tags setup-all

# Later image/component updates go through the same wrapper
ansible-playbook playbooks/matrix.yml -e matrix_deploy_enabled=true -e target=homelab --tags install-all
```

Once deployed, Matrix is covered by the shared ops playbooks — their Matrix stanzas activate only when `matrix_deploy_enabled=true`:

```bash
ansible-playbook playbooks/backup.yml
ansible-playbook playbooks/health.yml
```

## Monitoring

A lightweight observability stack (Prometheus + Grafana + Loki + node_exporter) is available as the `monitoring` role.

### Deployment

```bash
# Deploy the full monitoring stack
ansible-playbook playbooks/deploy.yml --tags monitoring
```

### Stack Components

| Component | Image | Role |
|-----------|-------|------|
| **Prometheus** | `prom/prometheus:v2.53.0` | Metrics collection (30d retention) |
| **Grafana** | `grafana/grafana:11.1.0` | Dashboards & visualization |
| **Loki** | `grafana/loki:3.7.11` | Log aggregation |
| **node_exporter** | `prom/node-exporter:v1.13.1` | Host metrics (CPU, memory, disk) |

### Access

| Service | URL | Notes |
|---------|-----|-------|
| Grafana | `https://grafana.{{ domain }}` | Behind Traefik + Authentik |
| Prometheus | internal only | No public route |

Grafana default credentials: `admin` / `changeme` (override in your SOPS secrets file).

### Scraping

- **node_exporter** collects host metrics (CPU, memory, disk, network)
- **Prometheus** also scrapes itself for internal health monitoring
- All scraping is localhost-only (self-monitoring)

### Health Checks

The `health.yml` playbook includes two additional checks when monitoring is deployed:

```bash
ansible-playbook playbooks/health.yml
```

Output will show Prometheus and Grafana status alongside the existing service checks.

## CI/CD

GitHub Actions runs on every push and PR that touches `ansible/`:

| Check | Tool |
|-------|------|
| YAML linting | yamllint |
| Ansible linting | ansible-lint |
| Playbook syntax | `ansible-playbook --syntax-check` |
| Check-mode (stub inventory + dummy vault) | `ansible-playbook --check` + `.github/ci-check-vars.yml` |
| Molecule scenario syntax | `molecule syntax` |
| SOPS encryption check | `sops filestatus` + age-key leak scan |
| Misconfiguration scan | trivy config |
| Secret scanning | gitleaks |

Workflow: `.github/workflows/lint.yml`

Molecule syntax is a blocking PR gate. Full `molecule test` converge (Docker, heavy) runs weekly / on manual dispatch via `.github/workflows/molecule.yml`.

Real integration (`make integration`) boots a disposable Debian 12 microVM with
Firecracker (default) or qemu/KVM (`INTEGRATION_BACKEND=qemu`), converges
`bootstrap` + `traefik`, asserts health, and requires a second converge with
`changed=0`. It needs `/dev/kvm`, a usable tun/tap device, and passwordless
`sudo` for tap/NAT setup; Firecracker is downloaded into
`~/.cache/homelab-it/bin`. GitHub-hosted runners lack `/dev/kvm`, so run it
locally or on a self-hosted KVM runner.

## Pre-commit Hooks

```bash
pip install pre-commit && pre-commit install
```

| Hook | Purpose |
|------|---------|
| ansible-lint | Ansible best practices |
| yamllint | YAML formatting |
| trailing-whitespace | Strip trailing spaces |
| check-yaml | Validate YAML syntax |
| sops-encrypted | SOPS secret files must stay encrypted |
| no-age-private-key | Block age private key material |
| gitleaks | Detect leaked secrets |

## Makefile Targets

```bash
make lint           # All linters (pre-commit + ansible-lint + yamllint + shellcheck)
make deploy         # Full stack deployment
make update         # Pull latest images + restart
make backup         # Database dumps + restic sync
make restore        # Restore from backup
make health         # Run health checks
make bootstrap      # First-run provisioning
make syntax-check   # Syntax-check all playbooks
make molecule        # molecule syntax gate (all scenarios)
make molecule-test   # full molecule converge/verify (heavy, local)
make secrets-init    # create secrets/<env>.sops.yml from the template
make secrets-edit    # edit the staging SOPS file
make secrets-view    # decrypt the staging SOPS file
make secrets-check   # verify SOPS files are encrypted
make integration     # disposable Debian 12 microVM (Firecracker): bootstrap+traefik+idempotency
make rotate-secrets # Rotate legacy vault/service secrets
```

## Project Structure

```
ansible/
  ansible.cfg, .ansible-lint, .yamllint   # Configuration
  requirements.yml                         # Galaxy dependencies
  vault-password                           # Legacy vendor vault password (gitignored)
  group_vars/all/
    vars.yml                               # Non-secret variables
    secrets.sops.yml.example               # Plaintext SOPS template (never real values)
  secrets/
    production.sops.yml                    # SOPS-encrypted production secrets
    staging.sops.yml                       # SOPS-encrypted staging secrets
  inventories/
    production/hosts.yml                   # Production inventory
    staging/                               # Staging overrides
  roles/
    common/                                # Packages, Docker, UFW, sysctl
    traefik/                               # Reverse proxy, 22 dynamic config templates
    authentik/                             # Identity provider (SSO)
    gitlab/                                # Git + CI/CD
    supabase/                              # Postgres + Auth + Storage + Realtime
    services/                              # SearXNG, MiroTalk, Jupyter, SMTP, etc.
  playbooks/
    _load-secrets.yml                      # Imported SOPS loader (community.sops.load_vars)
    bootstrap.yml                          # Initial provisioning
    deploy.yml                             # Full stack (tag-selectable)
    matrix.yml                             # Guarded mda wrapper (inert until armed)
    update.yml                             # Pull latest images + restart
    backup.yml                             # DB dumps + restic remote sync
    health.yml                             # Health checks
    restore.yml                            # Restore from backup
    rotate-secrets.yml                     # Vault key rotation
  vendor/
    matrix-docker-ansible-deploy/          # Vendored mda submodule (pinned in .gitmodules)
.github/workflows/lint.yml                 # CI pipeline
Makefile                                   # Common tasks
```

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feat/add-service`)
3. Run linters before committing: `make lint`
4. Open a pull request against `main`

All PRs must pass CI checks (yamllint, ansible-lint, syntax-check) before merge.

## License

[MIT](LICENSE)
