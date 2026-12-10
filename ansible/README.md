# home-datacenter / ansible

[![CI](https://github.com/tensorov/homelab/actions/workflows/lint.yml/badge.svg)](https://github.com/tensorov/homelab/actions/workflows/lint.yml)
[![license](https://img.shields.io/github/license/tensorov/homelab)](../LICENSE)

Ansible deployment layer for the homelab datacenter. The default path manages
the full `/opt/services/` Docker Compose stack on Debian/Ubuntu, RHEL-family, or
Arch Linux; the opt-in Swarm baseline adds cluster init/join. It covers reverse
proxy,
identity provider, Git hosting, storage, observability, and ML/auxiliary
services. Secrets are encrypted with **SOPS + age**. For the high-level picture
see the [root README](../README.md); for the current topology see
[docs/REPO-MAP.md](../docs/REPO-MAP.md).

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| Python | 3.12+ | Ansible runtime |
| ansible-core | `>=2.18.20,<2.19` | Playbook engine |
| sops | `>=3.13` | Secret encryption |
| age / age-keygen | `>=1.2` | SOPS key backend |
| ansible-lint, yamllint, pre-commit, shellcheck | latest | Local gates |
| molecule + `molecule-plugins[docker]` | latest | Scenario tests (needs Docker) |

```bash
pip install 'ansible-core>=2.18.20,<2.19' ansible-lint yamllint pre-commit \
  molecule 'molecule-plugins[docker]'
ansible-galaxy collection install -r requirements.yml
```

Collections: `ansible.posix`, `community.crypto`, `community.docker`,
`community.general`, `community.sops`, `devsec.hardening`.

## SOPS quick start

First-party secrets live in SOPS-encrypted files under `secrets/`. The
encryption rule is in the repo-root `.sops.yaml`; use a **classic X25519** age
key (SOPS does not support age PQ-hybrid keys).

```bash
cd ansible

# 1. One-time age key (classic X25519)
age-keygen -pq=false -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt

# 2. Create production secrets from the plaintext example, then edit
make secrets-init                 # -> secrets/production.sops.yml (encrypted)
sops secrets/production.sops.yml

# 3. Check the inventory/host, provision a fresh host, then deploy
ansible-playbook playbooks/00-preflight.yml
ansible-playbook playbooks/bootstrap.yml
# optional multi-host cluster baseline
ansible-playbook playbooks/01-swarm.yml -e swarm_enabled=true
# optional Phase 3 pilot: Traefik as a global Swarm service
ansible-playbook playbooks/02-swarm-deploy.yml -e swarm_enabled=true
ansible-playbook playbooks/deploy.yml --tags base
ansible-playbook playbooks/health.yml
```

`secrets/staging.sops.yml` is committed and contains **encrypted placeholders**.
`secrets/production.sops.yml` is created locally and is **never committed**. Every
secret-consuming playbook imports `playbooks/_load-secrets.yml`, which decrypts
the file for the active `secrets_env` (`production` default, `staging` in the staging inventory)
via `community.sops.load_vars`. The community.sops *vars plugin* is intentionally
left disabled: on ansible-core 2.21 `host_group_vars` wins with raw `ENC[...]`.

> **Legacy vendor vault:** `vault-password` (ansible-vault) is retained only for
> vendored roles that still expect it. First-party secrets are always SOPS.
> See [SECURITY.md](../SECURITY.md) for key-loss and rotation guidance.

## Deploy tags

`deploy.yml` is tag-selectable. Deploy only what you need:

```bash
ansible-playbook playbooks/deploy.yml --tags base,devops
```

| Tag | Roles |
|-----|-------|
| `base` | traefik, authentik |
| `devops` | gitlab, semaphore, docker_registry |
| `database` | supabase (gated; `supabase_enable: false`) |
| `services` | searxng, mirotalk, smtp, jupyter, opencode-* |
| `monitoring` | observability stack (Prometheus, Grafana, Loki, Tempo, Alloy, Alertmanager, node/cAdvisor/blackbox exporters) |
| `notifications` | ntfy |
| `storage` | garage (S3) |
| `ml` | mlflow, ollama, open-webui, litellm, llama-factory, unsloth |
| `search` | meilisearch |

## External Traefik backends

Twelve file-provider routes in `traefik_service_dynamic_configs` point at
services that this repository does **not** deploy: `renderfarm`, `polymarket`,
`onlybridge`, `guacamole`, `distill`, `copytrading`, `amadeus`, and the
`opencode-webhook` route when it is served outside Compose. Their addresses are
site-specific defaults in `roles/traefik/defaults/main.yml`; override the
matching `*_backend_ip` / `*_host_ip` variables in your inventory
`group_vars` when the external topology changes. They are intentionally not
discovered through Docker DNS because the backends may live on another host or
bind the host network. Public routes stay disabled unless
`traefik_public_routes_enable=true`.

## Directory layout

```
ansible/
├── ansible.cfg              # defaults, pipelining, roles_path
├── requirements.yml        # Galaxy collections
├── group_vars/all/         # vars.yml (non-secret), secrets.sops.yml.example
├── secrets/                # staging.sops.yml (committed encrypted placeholders)
├── roles/                  # 16 first-party roles
├── playbooks/              # 14 functional playbooks + _load-secrets.yml
├── inventories/            # production/, staging/, vendor/tunnels/
├── vendor/                 # 7 pinned submodules (ssh-rtg, mash, mda, devture)
└── extras/molecule/        # 15 Docker scenarios
```

`playbooks/group_vars` is a symlink to `../group_vars`. Ansible loads
playbook-level vars from the playbook directory (or the inventory directory),
not from the `ansible/` root; the symlink keeps `group_vars/all` authoritative
without duplicating files.

`roles_path` in `ansible.cfg` includes the first-party roles plus the vendor
role trees (`vendor/mash-playbook/roles/galaxy` for Semaphore, ntfy, Uptime Kuma,
and Docker Registry). Fetch submodules after clone:
`git submodule update --init --recursive`.

## Testing

```bash
make lint            # pre-commit + ansible-lint + yamllint --strict + shellcheck
make check-mode      # dry-run every playbook against a stub localhost
make preflight       # read-only platform inventory/host checks
make swarm           # opt-in Swarm init/join/labels/overlay (swarm_enabled=true)
make swarm-deploy    # Phase 3 Traefik Swarm pilot (swarm_enabled=true)
make molecule        # molecule syntax for all 15 scenarios (fast CI gate)
make molecule-test   # full converge/verify: common + garage + meilisearch + mlflow + monitoring + swarm + swarm-cluster + swarm-traefik + traefik
make molecule-test-all  # all fifteen scenarios (very heavy, nested-Docker dependent)
make integration     # disposable Debian 12 MicroVM; INTEGRATION_SCOPE=traefik|monitoring|all
make secrets-check   # assert all *.sops.yml files are encrypted
make digest-check    # assert first-party images are digest-pinned
make sbom            # generate an SPDX JSON SBOM with Syft
make dr-test         # dump -> restore -> row-count proof on throwaway Postgres
```

`make check-mode` runs `deploy.yml` with vendor-only tags skipped and allowlists
only the guard-gated `matrix.yml`, `restore.yml`, and `rotate-secrets.yml`. See
[docs/testing.md](../docs/testing.md) for what each gate proves, prerequisites,
and honest coverage gaps.

## More

- [Root README](../README.md) — project overview and quick start
- [docs/REPO-MAP.md](../docs/REPO-MAP.md) — current topology
- [docs/testing.md](../docs/testing.md) — test pyramid and coverage
- [docs/adr/README.md](../docs/adr/README.md) — architecture decisions
- [SECURITY.md](../SECURITY.md) — vulnerability reporting and secret handling
- [CONTRIBUTING.md](../CONTRIBUTING.md) — workflow and PR checklist
