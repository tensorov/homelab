
## T5: Traefik dynamic configs + health checks (2026-07-29)

### What was done
- Created 5 Traefik templates in `roles/traefik/templates/`:
  - `minio.yml.j2` — route `minio.{{ domain }}` → `127.0.0.1:9001`
  - `semaphore.yml.j2` — route `semaphore.{{ domain }}` → `127.0.0.1:3000`
  - `registry.yml.j2` — route `registry.{{ domain }}` → `127.0.0.1:5000`
  - `ntfy.yml.j2` — route `ntfy.{{ domain }}` → `127.0.0.1:8080`
  - `uptime-kuma.yml.j2` — route `status.{{ domain }}` → `127.0.0.1:3001`
- Added 4 port bindings to `mash_vars.yml` (MinIO excluded — custom role already binds ports)
- Added 5 health check tasks + summary entries to `health.yml`
- Added 5 domain variables to `vars.yml`
- All syntax checks and yamllint pass

### Pattern notes
- All Traefik templates use `opencode-auth` middleware (same as existing services)
- All services use `passHostHeader: true`
- Templates use the hostname variable from mash_vars.yml with a default fallback pattern
- Health checks use `127.0.0.1:port` direct access (not via Traefik), allowing them to work even if Traefik is down
- Mash galaxy roles need `container_http_host_bind_port` to bind to 127.0.0.1 so Traefik can reach them via file-based config
