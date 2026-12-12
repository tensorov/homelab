# REPO-MAP — current topology

Ground-truth map of the repository as it exists today. **Verified 2026-12-08**
(no commit hash pinned — this doc tracks `main`). For operational history and
before/after findings see `docs/adr/`; this file describes what is current.

## 1. First-party roles (16)

All live in `ansible/roles/`. Deployable services follow the *service-role
pattern*: `defaults/main.yml` (feature gate), `tasks/main.yml` (render Compose +
`community.docker.docker_compose_v2`), `handlers/main.yml` (`state: absent`),
plus `templates/`.

| Role | Stack | Gate / state |
|------|-------|--------------|
| `common` | Packages, Docker, UFW, sysctl | Base; hardening behind `common_hardening_enable` / `cis_hardening_enable` (default false) |
| `swarm` | Swarm init/join, labels, encrypted overlay | Opt-in; `swarm_enabled: false` |
| `traefik` | Reverse proxy + TLS + dynamic config | Deployed via `base` |
| `authentik` | IdP: server + worker + Postgres + Redis | Deployed via `base` |
| `gitlab` | CE + opt-in Runner + Postgres + Redis | Deployed via `devops` |
| `supabase` | Postgres + Auth + Storage + Realtime + Kong | `supabase_enable: false` (gated, not deployed) |
| `services` | searxng, mirotalk, smtp, jupyter, opencode-* | searxng/mirotalk/smtp on; jupyter/opencode off |
| `monitoring` | Prometheus + Grafana + Loki + Alertmanager + node_exporter | `monitoring_enable: false`, `grafana_enable: false` (opt-in) |
| `garage` | S3-compatible object storage | `garage_enable: false` |
| `mlflow` | Experiment tracking (SQLite + Garage artifacts) | `mlflow_enable: false` |
| `ollama` | LLM runtime | `ollama_enable: false` |
| `open-webui` | Chat UI (`chat.{{ domain }}`) | `openwebui_enable: false` (opt-in) |
| `litellm` | LLM gateway (upstream: ollama) | `litellm_enable: false` (opt-in) |
| `llama-factory` | Fine-tuning web UI | `llamafactory_enable: false` |
| `unsloth` | Fast fine-tuning workspace | `unsloth_enable: false` (GPU blocked) |
| `meilisearch` | Typo-tolerant search (`search.{{ domain }}`) | `meilisearch_enable: false` |

## 2. Playbooks (14 functional + loader)

`ansible/playbooks/`:

| Playbook | Purpose |
|----------|---------|
| `00-preflight.yml` | Read-only platform inventory/host contract checks |
| `bootstrap.yml` | First-run host provisioning (common: Docker, dirs, logrotate) |
| `01-swarm.yml` | Opt-in Swarm init/join, node labels, encrypted Traefik overlay (`traefik_swarm`) |
| `02-swarm-deploy.yml` | Phase 3 pilot: render Traefik on edge nodes and deploy a global Swarm stack from the primary manager |
| `deploy.yml` | Full stack, tag-selectable (`base`, `devops`, `database`, `services`, `monitoring`, `notifications`, `storage`, `ml`, `search`, per-service) |
| `update.yml` | Pull latest images and recreate changed Compose stacks; refuses while Swarm is enabled |
| `backup.yml` | DB dumps + restic remote sync (`--tags remote`) |
| `restore.yml` | Restore from backup (interactive guard) |
| `dr_restore_verify.yml` | Synthetic backup → restore round-trip check |
| `rotate-secrets.yml` | Service secret rotation (confirmation guard) |
| `health.yml` | Container/probe health; public HTTP checks only when `traefik_public_routes_enable=true` |
| `deploy-tunnels.yml` | Reverse SSH tunnels (vendor addon) |
| `matrix.yml` | Guarded wrapper around vendored mda; inert unless `-e matrix_deploy_enabled=true` |
| `_load-secrets.yml` | SOPS loader imported by secret-consuming playbooks (not a standalone deploy) |

Support files: `notify/`, `logrotate.conf.j2`.

## 3. Vendor submodules (7, all mapped)

`ansible/vendor/`, pinned by commit in `.gitmodules`; fetch with
`git submodule update --init --recursive`.

| Path | Provides |
|------|----------|
| `ssh-rtg/` | `ssh-tunnel-client` / `ssh-tunnel-server` roles |
| `mash-playbook/` | Galaxy roles `semaphore`, `ntfy`, `uptime_kuma`, `docker_registry` |
| `matrix-docker-ansible-deploy/` | Vendored Matrix (mda) playbook; guarded/not deployed |
| `devture/com.devture.ansible.role.*` (4) | Support roles for mda (docker_sdk, playbook_help, systemd_docker_base, systemd_service_manager) |

Vendor code is third-party and out of scope for first-party lint, security
scans, and secret handling.

## 4. Secrets model

- **SOPS + age is canonical.** Rule in root `.sops.yaml`: `ansible/.*\.sops\.ya?ml`.
  Use a classic X25519 age key (`age-keygen -pq=false`); SOPS cannot read
  PQ-hybrid age keys.
- `secrets/staging.sops.yml` — committed, **encrypted placeholders**.
- `secrets/production.sops.yml` — created locally (`make secrets-init`), **not
  committed**. Plaintext template: `group_vars/all/secrets.sops.yml.example`.
- Loading is explicit via `playbooks/_load-secrets.yml`
  (`community.sops.load_vars`) for `secrets_env` (`production` default,
  `staging` via inventory). The community.sops *vars plugin* is intentionally
  disabled — on ansible-core 2.21 `host_group_vars` loads `*.sops.yml` first and
  wins with raw `ENC[...]`.
- CI is keyless: `SOPS_ANSIBLE_AWX_DISABLE_VARS_PLUGIN_TEMPORARILY=true` plus
  `.github/ci-check-vars.yml` dummy values.
- `vault-password` (ansible-vault) is legacy, kept only for vendor roles that
  expect it.

## 5. CI / test surfaces (7 workflows)

| Workflow | Trigger | What it gates |
|----------|---------|---------------|
| `lint.yml` | push/PR on `ansible/**`, `.github/**`, `scripts/**`, `Makefile`, `.pre-commit-config.yaml`, `.sops.yaml` + weekly | yamllint, ansible-lint, syntax-check, check-mode (four guard/data playbooks), molecule syntax, pre-commit, shellcheck, SOPS-encrypted + no-age-key |
| `security-scan.yml` | push/PR | trivy config, first-party paths only, CRITICAL/HIGH |
| `molecule.yml` | PR on role/molecule paths + weekly + dispatch | syntax for all 15 scenarios; full converge for `common`/`garage`/`meilisearch`/`mlflow`/`monitoring`/`swarm`/`swarm-cluster`/`swarm-traefik`/`traefik` |
| `integration.yml` | push to `main` + dispatch (self-hosted KVM) | MicroVM bootstrap + `traefik`/`monitoring`/`all` idempotency; backend/scope choice; failure artifacts |
| `cve-report.yml` | weekly | report-only image CVE scan of first-party refs |
| `dr-restore.yml` | push/PR on backup/restore/DR paths + dispatch | real Postgres dump → restore → row-count round-trip (`make dr-test`) |
| `sbom.yml` | push to `main` + weekly + dispatch | SPDX JSON SBOM artifact (Syft); not a vulnerability gate |

Local equivalents and the full pyramid: `make lint`, `make check-mode`,
`make molecule`, `make molecule-test` (core `common`/`garage`/`meilisearch`/
`mlflow`/`monitoring`/`swarm`/`swarm-cluster`/`swarm-traefik`/`traefik`), `make molecule-test-all` (all fifteen, heavy),
`make integration` (`INTEGRATION_SCOPE=traefik|monitoring|all`),
`make secrets-check`, `make digest-check`, and `make dr-test`. See
[docs/testing.md](testing.md).

## 6. Known limitations

- **Matrix** — vendored and guarded, not deployed. `matrix.yml` refuses to run
  without an explicit `matrix_deploy_enabled=true`.
- **Supabase** — gated off (`supabase_enable: false`); authored but not live.
- **GPU / NVML** — `nvidia-smi` fails with a driver/library version mismatch;
  GPU-dependent roles (`unsloth`, GPU ollama) are blocked pending host reboot.
- **Production secret rotation pending** — the old shared `vault-password` still
  decrypts historical ciphertext, and plaintext staging placeholders exist in
  git history. Rotate production secrets before treating the legacy password as
  retired.
- **Check-mode coverage is partial** — `deploy.yml` includes vendor roles but
  skips them through their enable flags, exercising the include guards;
  `matrix.yml`, `restore.yml`, `rotate-secrets.yml`, and `backup_verify.yml`
  are allowlisted by their guard/data contracts. All first-party roles are
  covered by molecule + lint.
- **Molecule converge is not full** — CI converge covers
  `common`/`garage`/`meilisearch`/`mlflow`/`monitoring`/`swarm`/`swarm-cluster`/`swarm-traefik`/`traefik` on PR,
  schedule, and dispatch; the other six scenarios are syntax-gated only.
  `ollama`, `llama-factory`, and `unsloth` have no scenario and are explicitly
  unsupported for automated runtime coverage (multi-GB/GPU). Integration covers
  `bootstrap` plus the selected `traefik`/`monitoring` scope.
- **Swarm is opt-in and not yet a broad service migration.** `01-swarm.yml` initializes/joins
  nodes and creates the encrypted overlay, but `deploy.yml` deliberately refuses
  to run while `swarm_enabled=true`; `02-swarm-deploy.yml` is the pilot path
  for Traefik only, and the remaining service stacks stay Compose. Molecule
  covers single-node init and a 3-manager + 1-worker join; `swarm-traefik`
  verifies stack rendering/deployment and the service spec. Nested Docker
  cannot create VXLAN interfaces, so the stack scenario sets
  `traefik_stack_detach=true` and does not prove task scheduling or data-plane
  traffic; validate that on a real host.
- **No public domain yet** — `domain` defaults to `homelab.invalid`;
  `traefik_public_routes_enable` and `traefik_acme_enable` default to false, so
  no certificate is requested and service routes stay inert.
- **Matrix bridges are partial** — Telegram/Discord/Slack/IRC are feasible;
  SMS needs an Android gateway, Email/Postmoogle needs a public MX, Avito has no
  maintained bridge, and MAX is unofficial only.
