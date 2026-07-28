# Plan: Three Initiatives — Matrix removal, homelab staging/vault, reverse-ssh-gateway repo

**Date**: 2026-07-11
**Status**: Approved
**Start**: `$start-work`

---

## Summary

Three parallel streams after ansible-lint cleanup:

1. **Initiative A** — Chop Matrix out of `tensorov/homelab` (repo cleanup)
2. **Initiative B** — Finish staging inventory + complete vault sample (homelab improvement)
3. **Initiative C** — Create new repo at `~/gits/rtg` for SSH NAT hosting (`reverse-ssh-gateway`)

---

## Initiative A — Remove Matrix from tensorov/homelab

Remove all Matrix/Synapse/Element/sliding-sync/mautrix references.

### Files to modify

| File | Change |
|---|---|
| `ansible/roles/matrix/` (entire dir) | `git rm -r` |
| `ansible/group_vars/all/vars.yml` | Remove 7 vars: `matrix_homeserver_name`, `matrix_enable`, `matrix_element_enable`, `matrix_register_admin`, `matrix_report_stats`, `matrix_enable_registration` (keep `smtp_username: matrix`) |
| `ansible/roles/traefik/templates/traefik.yml.j2` | Remove lines with `matrix-federation` and `matrix-internal-matrix-client-api` TCP routers |
| `ansible/roles/traefik/templates/docker-compose.yml.j2` | Remove `- ./ssl:/matrix/traefik/ssl` volume line |
| `ansible/playbooks/deploy.yml` | Remove `- import_role: name=matrix` block |
| `ansible/playbooks/health.yml` | Remove Matrix federation health check (line with `_matrix/federation/v1/version`) |
| `ansible/playbooks/update.yml` | Remove `/opt/services/matrix` path and `matrix` tag reference |
| `vault.yml.sample` | Remove/comment-out Matrix vault vars |
| Vault production (`secret.yml`) | Remove Matrix secrets (postgres, macaroon, form, registration, syncv3, OIDC) — careful, actual vault |

### Verification

```bash
git grep -n -i 'matrix\|synapse\|element\|sliding-sync\|mautrix' ansible/ | grep -v 'smtp_username:\s*matrix' | grep -v '.vault_matrix'
ansible-playbook deploy.yml --check --tags traefik,services,health
```

### Acceptance criteria
- `git grep -i matrix` returns 0 meaningful hits (SMTP default excluded)
- `deploy.yml --check` passes
- Matrix services are NOT removed from the running server until the next deploy (this is infra-as-code cleanup only)

---

## Initiative B — Complete staging inventory + vault sample

### Tasks

1. **`inventories/staging/group_vars/all/vars.yml`** — create with staging overrides:
   - `domain: "staging.example.com"` (changeable)
   - Override all `enable_*` flags to `false` (opt-in per service)
   - Data paths: `/opt/staging-services/` prefix
   - Image versions: `latest` or pinned staging-safe tags
2. **`inventories/staging/group_vars/all/vault.yml`** — create with placeholder secrets (clearly marked "CHANGE ME")
3. **Verify**: `ansible-inventory -i inventories/staging/ --list --yaml` works
4. **`vault.yml.sample`** — audit and add any missing vault variables from all role `vault_*` references

### Acceptance criteria
- `ansible-inventory -i inventories/staging/ --list` succeeds
- Every `vault_*` var referenced in templates has a documented example in `vault.yml.sample`

---

## Initiative C — Create reverse-ssh-gateway repo

**Location**: `~/gits/rtg`
**Remote**: `github.com/tensorov/reverse-ssh-gateway`

### Structure

```
reverse-ssh-gateway/
├── ansible/
│   ├── roles/
│   │   ├── ssh-tunnel-client/       # NAT-side host role
│   │   │   ├── tasks/
│   │   │   │   ├── main.yml          # install tunnel.sh, systemd unit, socat bridges
│   │   │   │   └── config.yml        # generate config from vars
│   │   │   ├── handlers/
│   │   │   │   └── main.yml          # restart-ssh-tunnel, reload-systemd
│   │   │   ├── templates/
│   │   │   │   ├── tunnel.sh.j2      # —ssh port list from vars, auto-reconnect loop
│   │   │   │   └── ssh-tunnel.service.j2
│   │   │   ├── defaults/main.yml     # port_list: [], local_host, jump_host, udp_bridges: []
│   │   │   └── meta/main.yml         # galaxy_info, dependencies
│   │   └── ssh-tunnel-server/        # VPS-side role
│   │       ├── tasks/
│   │       │   ├── main.yml          # traefik TCP routes, firewall, sysctl
│   │       │   └── firewall.yml      # ufw/nftables port open
│   │       ├── handlers/
│   │       │   └── main.yml
│   │       ├── templates/
│   │       │   ├── traefik-tcp-routes.yml.j2  # one router+service per forwarded port
│   │       │   └── firewall-rules.sh.j2
│   │       ├── defaults/main.yml     # port_list: [] (same format as client)
│   │       └── meta/main.yml
│   ├── playbooks/
│   │   ├── deploy-client.yml         # applies ssh-tunnel-client to a NAT host
│   │   └── deploy-server.yml         # applies ssh-tunnel-server to a VPS
│   └── inventories/sample/
│       ├── hosts.yml                 # two hosts, two groups
│       └── group_vars/
│           └── all.yml               # port list, hostnames
├── client-script/                    # standalone non-Ansible version
│   ├── tunnel.sh                     # simplified, reads config.env
│   ├── config.env                    # editable port list
│   └── install.sh                    # copies files, installs systemd unit
├── .ansible-lint
├── .yamllint
├── .gitignore
├── LICENSE (MIT)
└── README.md                         # full docs: usage, port format, integration with homelab
```

### Wave 1 — Scaffold + client role
- `git init` in `~/gits/rtg`
- Scaffold directory tree (all dirs above)
- `ssh-tunnel-client` role:
  - `tunnel.sh.j2` — rewrite of current `/usr/local/bin/tunnel.sh` with:
    - Port list from `{{ ssh_tunnel_ports }}` — list of `{local_port, remote_port, description}`
    - Jump host from `{{ ssh_tunnel_jump_host }}` (user@host)
    - Autossh-style reconnect loop with backoff
    - Optional UDP→TCP socat bridges from `{{ ssh_tunnel_udp_bridges }}`
  - `ssh-tunnel.service.j2` — systemd unit (WantedBy=multi-user.target, Restart=always)
  - `defaults/main.yml` — empty but documented
- `deploy-client.yml` — simple playbook, single-role
- `inventories/sample/` — example inventory
- Verify: `ansible-playbook deploy-client.yml --check --syntax-check`

### Wave 2 — VPS server role
- `ssh-tunnel-server` role:
  - `traefik-tcp-routes.yml.j2` — generates a Traefik dynamic config file with one TCP router + service per forwarded port
  - `firewall-rules.sh.j2` — `ufw allow` for each remote port
  - `defaults/main.yml` — same `port_list` format as client
  - `tasks/main.yml` — install traefik routes, open firewall, enable IP forwarding
  - Handler: restart traefik on route changes
- `deploy-server.yml` — applies to VPS host(s)
- Verify syntax: `ansible-lint`, `yamllint`

### Wave 3 — Standalone client-script/
- `client-script/config.env` — same port-list format, env-file style
- `client-script/tunnel.sh` — self-contained bash, reads config.env, no Python/Ansible dependency
- `client-script/install.sh` — systemd install with `--jump-host`, `--ports`, `--config`
- Works on any Linux box (Raspberry Pi, Ubuntu, Debian, Arch)

### Wave 4 — Polish + integration docs
- `.github/workflows/lint.yml` — `ansible-lint` + `yamllint` on PR
- `README.md`:
  - Quick start (standalone)
  - Ansible integration (how to add to `tensorov/homelab` via submodule or galaxy)
  - Port-list format reference
  - VPS prerequisites
- `.ansible-lint` + `.yamllint` configs

### Waiting integration with tensorov/homelab

After the repo is built, a future task:
```bash
# In tensorov/homelab:
git submodule add git@github.com:tensorov/reverse-ssh-gateway.git ansible/vendor/reverse-ssh-gateway
# Then create a wrapper playbook or extend deploy.yml
```

---

## TODOs

### Wave 1: Remove Matrix + staging/vault (parallel)

- [x] 1. Remove Matrix from homelab — delete role, clean vars, playbooks, traefik templates, vault
- [x] 2. Complete staging inventory (group_vars/vars.yml + vault.yml) + audit vault.yml.sample

### Wave 2: reverse-ssh-gateway repo — client + server roles

- [x] 3. git init + scaffold repo at ~/gits/rtg (full directory tree)
- [x] 4. Create ssh-tunnel-client Ansible role (tunnel.sh.j2, systemd unit, defaults, handlers, tasks)
- [x] 5. Create deploy-client.yml + sample inventory
- [x] 6. Create ssh-tunnel-server Ansible role (Traefik TCP routes, firewall, defaults, tasks, handlers)
- [x] 7. Create deploy-server.yml

### Wave 3: Standalone client-script

- [x] 8. Create client-script/ (config.env, tunnel.sh, install.sh)

### Wave 4: CI + docs

- [x] 9. CI + linter configs (.github/workflows/lint.yml, .ansible-lint, .yamllint)
- [x] 10. README.md with full docs + homelab integration guide

## Final Verification Wave

- [x] F1. git grep matrix returns 0 meaningful hits in homelab
- [x] F2. ansible-playbook deploy.yml --check passes
- [x] F3. ansible-inventory -i inventories/staging/ --list succeeds
- [x] F4. reverse-ssh-gateway repo: ansible-lint + yamllint clean, full verify

---

## Execution order

```
Wave 1: Init A + B (parallel — same repo, non-conflicting files)
    │
Wave 2: Init C Wave 1 + 2 (client + server roles)
    │
Wave 3: Init C Wave 3 (standalone script)
    │
Wave 4: Init C Wave 4 (CI + docs)
```

A and B are safe to run in any order; C is independent but best after A so homelab is clean.

---

## Decisions recorded

| Decision | Choice | Rationale |
|---|---|---|
| Matrix removal scope | Full dir + all refs | No partial cleanup |
| Homelab improvements | Only staging + vault | Keep iteration small |
| SSH tunnel repo name | `reverse-ssh-gateway` | Clear, formal |
| Repo location | `~/gits/rtg` | User preference |
| Repo scope | Client + VPS + integrable | Full solution, works with homelab |
