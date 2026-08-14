# ollama role

Reconciles the LIVE open-webui stack at `/opt/services/open-webui/docker-compose.yml`
(read-only reference, never edited by this role).

## Reconcile note (live vs role)

- Live `ollama` service sets `ALL_PROXY: socks5://host.docker.internal:3128` +
  `extra_hosts: host.docker.internal:host-gateway` so model pulls go through the
  host proxy. This role deliberately does NOT copy that hack — the proxy is a
  host-environment concern handled at deploy time. If the host proxy is required,
  add the same `environment`/`extra_hosts` block to the deployed compose.
- Live image `ollama/ollama:latest` matches `ollama_container_image` default.
- Live volume `ollama-models:/root/.ollama` matches the role template.
- Live entrypoint pulls `nomic-embed-text`; role template uses the same literal.
- Live compose exposes NO host ports (traefik network only); role binds
  `127.0.0.1:11434:11434` so `health.yml` can probe `/api/tags` from the host.
