
# Wave F3 — Real Functionality Verification

**Date**: 2026-07-29
**Scope**: Dry-run, mash_vars.yml, vault.yml.sample, Traefik templates
**Verdict**: ✅ APPROVE

## 1. Dry-run: `ansible-playbook playbooks/deploy.yml --tags minio --check`

```
PLAY [Deploy MinIO] ............................................................
TASK [Gathering Facts] ................................................ ok: [homelab]
TASK [Include MinIO role] ........................................... included: minio
TASK [minio : Create MinIO data directory] .......................... changed: [homelab]
TASK [minio : Create MinIO config directory] ........................ changed: [homelab]
TASK [minio : Deploy MinIO docker-compose.yml] ...................... skipping: [homelab]
TASK [minio : Start MinIO stack] ..................................... skipping: [homelab]
PLAY RECAP: ok=4  changed=2  failed=0  skipped=2  unreachable=0
```

**Result**: ✅ Exit code 0 — dry-run passes cleanly.

**Note**: Required `ANSIBLE_STDOUT_CALLBACK=default ANSIBLE_CALLBACK_WHITELIST=''` override because `ansible.cfg` references the removed `community.general.yaml` callback plugin. This is a pre-existing config issue, not a regression from this work.

## 2. mash_vars.yml — All 5 services checked

**File**: `ansible/group_vars/all/mash_vars.yml`

| Service | _enabled flag | Hostname | Data path | Bind port |
|---------|--------------|----------|-----------|-----------|
| MinIO | `minio_enable: false` | `minio_hostname: "minio.{{ domain }}"` | `/opt/services/minio/data` | — (custom role) |
| Semaphore | `semaphore_enabled: false` | `semaphore_hostname: "semaphore.{{ domain }}"` | `/opt/services/semaphore/data` | `127.0.0.1:3000` |
| Docker Registry | `docker_registry_enabled: false` | `docker_registry_hostname: "registry.{{ domain }}"` | `/opt/services/docker-registry/data` | `127.0.0.1:5000` |
| Ntfy | `ntfy_enabled: false` | `ntfy_hostname: "ntfy.{{ domain }}"` | `/opt/services/ntfy/data` | `127.0.0.1:8080` |
| Uptime Kuma | `uptime_kuma_enabled: false` | `uptime_kuma_hostname: "status.{{ domain }}"` | `/opt/services/uptime-kuma/data` | `127.0.0.1:3001` |

**Result**: ✅ All 5 services have `_enabled` (or `_enable` for MinIO custom role), correct hostnames, data/config paths, and `127.0.0.1` bind ports to keep services internal behind Traefik.

**Finding**: MinIO uses `minio_enable` (without trailing 'd') because it's a custom role (`ansible/roles/minio/`), not a mash galaxy role. This is intentional and correct.

## 3. vault.yml.sample — Vault references

**File**: `ansible/group_vars/all/mash_vault.yml.sample`

| Service | Vault references | Status |
|---------|-----------------|--------|
| MinIO | `vault_mash_minio_root_user`, `vault_mash_minio_root_password` | ✅ |
| Semaphore | `vault_mash_semaphore_admin_user`, `vault_mash_semaphore_admin_password` | ✅ |
| Docker Registry | `vault_mash_docker_registry_htpasswd` | ✅ |
| Ntfy | `vault_mash_ntfy_default_user`, `vault_mash_ntfy_default_password` | ✅ |
| Uptime Kuma | (no vault secrets required by role) | ✅ (N/A) |

**Result**: ✅ All required vault references are present. Uptime Kuma does not define any `vault_*` variables in its defaults, so no additional entries are needed.

## 4. Traefik templates — Authentik middleware

All 5 templates use `- opencode-auth` middleware, which is the Authentik forwardAuth middleware defined in `config.yml.j2` (line 18). This matches the existing pattern used by all other public-facing services.

| Template | Router name | Middleware | Backend URL |
|----------|------------|-----------|-------------|
| `minio.yml.j2` | `minio` | `opencode-auth` | `http://127.0.0.1:9001` |
| `semaphore.yml.j2` | `semaphore` | `opencode-auth` | `http://127.0.0.1:3000` |
| `registry.yml.j2` | `registry` | `opencode-auth` | `http://127.0.0.1:5000` |
| `ntfy.yml.j2` | `ntfy` | `opencode-auth` | `http://127.0.0.1:8080` |
| `uptime-kuma.yml.j2` | `uptime-kuma` | `opencode-auth` | `http://127.0.0.1:3001` |

Consistency check against existing templates (guacamole, polymarket, onlybridge, etc.): All use `- opencode-auth` middleware — identical pattern. ✅

**Result**: ✅ All 5 templates have correct Authentik forwardAuth middleware references.

## Summary

| Check | Result |
|-------|--------|
| `ansible-playbook --tags minio --check` exits 0 | ✅ PASS |
| `mash_vars.yml` has all 5 services with required vars | ✅ PASS |
| `mash_vault.yml.sample` has all vault references | ✅ PASS (Uptime Kuma N/A) |
| 5 Traefik templates use Authentik middleware | ✅ PASS |

**Verdict: APPROVE** ✅
