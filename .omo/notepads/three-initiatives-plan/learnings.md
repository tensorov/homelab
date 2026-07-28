
## 2026-07-11: Matrix removal from Ansible codebase

### What was done
- Deleted `ansible/roles/matrix/` (6 template/handler/task files) via `git rm -r`
- Edited 10 files to strip Matrix/Synapse/Element references:
  - `vars.yml`: removed `matrix_homeserver_name`, `element_domain`, 5 `matrix_*` toggles, `element_theme` (8 lines)
  - `traefik.yml.j2`: removed `matrix-federation` and `matrix-internal-matrix-client-api` entrypoints
  - `docker-compose.yml.j2`: removed ports 8448/8008 and ssl volume mount
  - `deploy.yml`: removed "Deploy Matrix" play block + updated tags comment
  - `health.yml`: removed "Check Synapse" task + Synapse line from debug summary
  - `update.yml`: removed `/opt/services/matrix` from stacks + `matrix,` from tags comment
  - `backup.yml`: removed "Dump Matrix Synapse DB" + "Copy Matrix dump" sections
  - `restore.yml`: removed Matrix restore block, updated fail msg to reference supabase|gitlab
  - `vault.yml.sample`: removed 9 commented Matrix vault vars
  - `rotate-secrets.yml`: removed 4 Matrix password generation+display lines
  - `README.md`: removed Matrix from description, structure table, and tags section

### Verified
- `git grep -n -i 'matrix\|synapse\|element\|sliding-sync\|mautrix' ansible/` returns only `smtp_username | default('matrix')` in SMTP compose template (kept intentionally)
- `ansible-playbook --syntax-check` passes on deploy/backup/restore/health/update playbooks
- `git diff --stat` shows 17 files changed, 21 insertions(+), 488 deletions(-)

### Notes
- No production `vault.yml` exists locally (only `vault.yml.sample`) — no ansible-vault decrypt needed
- `smtp_username: matrix` in vars.yml and `SMTP_USERNAME={{ smtp_username | default('matrix') }}` in SMTP template are unrelated to Matrix service — kept as-is
- Commit: `5868501`

## 2026-07-11: Staging inventory group_vars + vault.yml.sample audit

### What was done
#### Part 1: Staging inventory group_vars
- Created `inventories/staging/group_vars/all/vars.yml` with staging overrides (service toggles, domain, backup_dir)
- Created `inventories/staging/group_vars/all/vault.yml` with all 46 vault_* vars as commented "CHANGE_ME" placeholders
- Created `inventories/staging/host_vars/staging.yml` with actual override values (host_vars > playbook group_vars in Ansible precedence)
- All services opt-in, all disabled by default except `traefik_enable: true`

#### Part 2: vault.yml.sample audit
- Grepped all `vault_*` references across codebase — found 46 unique vars
- Cross-referenced against `group_vars/all/vault.yml.sample` (had 33 vars)
- **Added 13 missing vars** to `vault.yml.sample`:
  - `vault_supabase_dashboard_username`
  - `vault_authentik_bootstrap_password`, `vault_authentik_email_password`
  - `vault_gitlab_postgres_password`, `vault_gitlab_smtp_password`, `vault_gitlab_email_from`, `vault_gitlab_email_reply_to`, `vault_gitlab_oauth_client_secret`
  - `vault_smtp_user`
  - `vault_pgadmin_email`, `vault_pgadmin_password`
  - `vault_telegram_bot_token`, `vault_telegram_chat_id`

### Key discovery
- Ansible precedence: playbook-level `group_vars/all` beats inventory-level `group_vars/all` for overlapping vars. Without `host_vars/staging.yml`, the staging `domain`, `backup_dir`, and service toggles would NOT override production defaults. The `group_vars/all/vars.yml` is kept for documentation and non-conflicting vars only.

### Verified
- `ansible-inventory -i inventories/staging/ --list --yaml` succeeds (exit 0)
- All staging overrides confirmed in output:
  - `domain: staging.example.com` (not `zeitoven.ru`)
  - `backup_dir: /opt/staging-services/backups` (not `/opt/services/backups`)
  - All service toggles: `false` (except `traefik_enable: true`)

## 2026-07-12: reverse-ssh-gateway repository scaffolded

### What was done
- Created `~/gits/rtg` with `git init` (branch: main)
- Full Ansible role structure: `ssh-tunnel-client` (NAT side) and `ssh-tunnel-server` (VPS side) — 6 task/handler/template files each
- Playbooks: `deploy-client.yml`, `deploy-server.yml`
- Sample inventory at `ansible/inventories/sample/` with `hosts.yml` and `group_vars/all.yml`
- Standalone client scripts: `tunnel.sh`, `config.env`, `install.sh`
- Configs: `.ansible-lint`, `.yamllint` (copied from homelab), `.gitignore` (Python/Ansible standard, vault excluded)
- `LICENSE` (MIT 2026, tensorov), `README.md` (minimal stub)
- 26 files, 270 insertions
- Commit: `d53ee9e` — `chore: scaffold reverse-ssh-gateway repository`

## 2026-07-12: ssh-tunnel-server role — full implementation

### What was done
- **defaults/main.yml** — replaced scaffold placeholders with spec-aligned vars: `ssh_tunnel_ports` (list of `{local_port, remote_port, description}`), `ssh_tunnel_server_user`, `ssh_tunnel_traefik_routes_dir`, `ssh_tunnel_traefik_config_file`, `ssh_tunnel_firewall_type` (ufw/nftables), `ssh_tunnel_enable_ip_forwarding`, `ssh_tunnel_allowed_remote_hosts`
- **meta/main.yml** — updated `min_ansible_version` from `"2.18"` to `"2.14"`, Ubuntu versions from `"22.04"`/`"24.04"` to `jammy`/`noble`, slimmed galaxy_tags
- **tasks/main.yml** — 5 idempotent tasks: (1) create Traefik dynamic config dir, (2) template Traefik TCP route config, (3) include firewall.yml, (4) enable IP forwarding via `ansible.posix.sysctl`, (5) create tunnel system user with `/usr/sbin/nologin` shell
- **tasks/firewall.yml** — dual-backend: `community.general.ufw` module for UFW mode (with per-port allow rules + enable), `template`+`command` for nftables mode (generates + executes `firewall-rules.sh`)
- **handlers/main.yml** — 3 handlers: `restart traefik` (systemd, gated on `traefik_enable`), `reload ufw` (ufw command), `restart ssh-tunnel` (systemd)
- **templates/traefik-tcp-routes.yml.j2** — Jinja2 `for` loop over `ssh_tunnel_ports` generating TCP routers + services with `HostSNI(*)`, entryPoint requirement documented in header, empty-list → warning comment
- **templates/firewall-rules.sh.j2** — standalone bash script supporting both UFW and nftables modes, `--dry-run` flag, CIDR source restriction, logger integration, clear exit codes
- **deploy-server.yml** — playbook targeting `gateway` group with `ssh-tunnel-server` role

### Verified
- `ansible-playbook --syntax-check` passes (after installing `ansible.posix` collection)
- `ansible-lint` passes: 0 failures, 0 warnings, 8 files processed (profile: production)
- Required `ansible.posix` collection (sysctl module) and `community.general` (already available at 13.1.0)
- Variable names aligned with spec (`ssh_tunnel_*` prefix) for interoperability with client role

## 2026-07-12: ssh-tunnel-client role — full implementation

### What was done
- **defaults/main.yml** (81 lines) — replaced scaffold with spec-aligned vars: `ssh_tunnel_ports`, `ssh_tunnel_jump_host`, `ssh_tunnel_local_host`, `ssh_tunnel_udp_bridges`, `ssh_tunnel_user`, `ssh_tunnel_key_file`, `ssh_tunnel_private_key_src`, `ssh_tunnel_generate_key`, `ssh_tunnel_ssh_port`, `ssh_tunnel_server_alive_interval`, `ssh_tunnel_server_alive_count_max`, `ssh_tunnel_service_name` — all with inline documentation
- **tasks/main.yml** (68 lines) — 7 idempotent tasks: (1) create system user, (2) ensure `.ssh` dir, (3) copy SSH key from control node (with `no_log: true`), (4) optionally generate Ed25519 key via `community.crypto.openssh_keypair`, (5) template tunnel.sh, (6) template systemd unit, (7) daemon-reload + enable + start; both template tasks notify `restart-ssh-tunnel`
- **tasks/config.yml** (31 lines) — auxiliary config: creates `/etc/ssh-tunnel/` dir, writes `tunnel.conf` summary with Jinja2-rendered port/bridge lists
- **handlers/main.yml** (8 lines) — `restart-ssh-tunnel` handler using `systemd: daemon_reload=true`
- **templates/tunnel.sh.j2** (102 lines) — full bash script with: (1) Jinja2 loop for `-R` flags from `ssh_tunnel_ports`, (2) optional socat UDP→TCP bridge processes from `ssh_tunnel_udp_bridges`, (3) auto-reconnect loop with exponential backoff (1s → 60s cap), (4) SSH options: ServerAliveInterval, ServerAliveCountMax, ExitOnForwardFailure, StrictHostKeyChecking=accept-new, ControlMaster/ControlPersist, (5) syslog logging via `logger -t tunnel`, (6) SIGTERM/SIGINT cleanup handler that kills socat processes
- **templates/ssh-tunnel.service.j2** (20 lines) — systemd unit: `After=network-online.target`, `Restart=always`, `RestartSec=10`, runs as `{{ ssh_tunnel_user }}`
- **meta/main.yml** (17 lines) — `min_ansible_version: "2.14"`, Ubuntu `jammy`/`noble`, galaxy_tags
- **deploy-client.yml** — filled placeholder with valid playbook structure (hosts: all, become: true, role: ssh-tunnel-client)

### Key discovery
- `openssh_keypair` module lives in `community.crypto` collection, NOT in `ansible.builtin` — must use FQCN `community.crypto.openssh_keypair`
- `ansible-lint` from pipx venv doesn't share collections with the system pip venv — needed `ansible-galaxy collection install community.crypto` in both venvs for lint/syntax-check to pass

### Verified
- `ansible-playbook --syntax-check` passes (with `ANSIBLE_ROLES_PATH` pointing to `ansible/roles/`)
- `ansible-lint` passes: 0 failures, 0 warnings, 6 files processed (profile: production)
- `yamllint` passes (clean output, respecting `.yamllint` config)
- 7 role files + 1 playbook = 327 total lines of implementation
