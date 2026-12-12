# Architecture

What runs where, how changes and secrets reach the host, trust boundaries,
test strategy, key decisions, and failure modes. Code wins over this document.

## Context and components

```mermaid
flowchart LR
  subgraph External["External"]
    U[Clients]
    O[Operator workstation]
    GH[GitHub Actions]
    DNS[Cloudflare DNS]
    UP[Upstream model APIs]
  end

  subgraph Control["Control"]
    AC[Ansible control node]
    KEY[(age private key)]
    SOPS[(SOPS secrets)]
  end

  subgraph Host["Linux host — /opt/services"]
    TR[Traefik<br/>TLS + routing]
    AU[Authentik<br/>SSO / forwardAuth]
    GL[GitLab CE]
    SB[Supabase — gated]
    SV[services · monitoring]
    AI[open-webui · litellm · ollama<br/>mlflow · fine-tuning]
    DATA[Garage S3 · Meilisearch]
    PG[(Postgres / Redis)]
  end

  U -->|HTTPS| TR
  GH -.->|validates, never deploys| O
  O -->|ansible-playbook| AC
  AC -->|reads| KEY
  AC -->|decrypts| SOPS
  AC -->|SSH or local| Host
  TR <-->|ACME DNS-01| DNS
  AI -->|model calls| UP
  TR --> AU
  TR --> GL
  TR --> SB
  TR --> SV
  TR --> AI
  TR --> DATA
  GL --> PG
  SB --> PG
  AI --> PG
  AI --> DATA
```

Each service is a Docker Compose stack rendered by its role into
`/opt/services/<service>` on Docker Engine. Services join the external
`traefik` network or bind `127.0.0.1` when no public route is intended. The
production inventory connects to `localhost`, so the control node and host may
be the same machine.

The inventory now models the future platform contract explicitly:
`swarm_managers`, `swarm_workers`, `edge`, `stateful`, and `gpu`. Phase 0 keeps
production as one host in `swarm_managers`, `edge`, and `stateful`;
`playbooks/00-preflight.yml` validates group shape, odd manager count, host
labels, OS, systemd, and CPU/RAM/disk without loading secrets or changing the
host. The opt-in Swarm baseline now lives in `playbooks/01-swarm.yml` and the `swarm`
role: it initializes the first manager, joins the remaining managers/workers,
applies inventory node labels, and creates the encrypted `traefik_swarm` overlay. It
is inert unless `swarm_enabled=true`. Most service stacks remain Compose;
Traefik has a pilot Swarm path in `02-swarm-deploy.yml`, and `deploy.yml`
refuses mixed Compose/Swarm mode. The Phase 1
host baseline supports Debian/Ubuntu, RHEL-family, and Arch Linux through
distro-specific install paths in the `common` role; Molecule exercises all four
images.

## Deployment flow

1. Operator reviews a change and runs a playbook; secret-consuming playbooks
   import `playbooks/_load-secrets.yml`.
2. That import calls `community.sops.load_vars` for
   `secrets/<secrets_env>.sops.yml`, unless CI's keyless guard is set.
3. Ansible gathers facts and includes the role selected by host and tags.
4. The role renders compose/config templates, creates directories and volumes,
   starts the stack, and registers restart handlers.
5. A second run must converge without changes.

`bootstrap.yml` is a separate first-run step: it installs Docker and creates the
shared network. `deploy.yml` assumes that baseline exists. `01-swarm.yml` is the
opt-in cluster step and replaces the bridge network with an encrypted overlay
when `swarm_enabled=true`. `02-swarm-deploy.yml` is the Phase 3 pilot: it renders
Traefik on edge nodes and deploys a global Swarm stack from the primary manager;
ACME stays Compose-only and service stacks are not migrated yet.

```bash
ansible-playbook playbooks/deploy.yml --tags base,monitoring
ansible-playbook playbooks/deploy.yml --tags ml
```

## Secrets flow

```mermaid
sequenceDiagram
  participant O as Operator
  participant S as sops
  participant F as secrets/<env>.sops.yml
  participant A as Ansible
  participant R as Role template
  O->>S: edit / encrypt
  S->>F: ciphertext (safe to commit)
  O->>A: ansible-playbook
  A->>F: _load-secrets.yml → community.sops.load_vars
  F-->>A: plaintext vars in memory
  A->>R: render compose/config
  A-->>O: deploy result
```

- The age private key never enters the repo; it lives at
  `~/.config/sops/age/keys.txt` or `SOPS_AGE_KEY_FILE`.
- The community.sops **vars plugin is intentionally disabled**: on
  ansible-core 2.21 `host_group_vars` loads `*.sops.yml` first and wins with raw
  `ENC[...]` values; the explicit loader avoids that precedence conflict.
- CI runs keyless; `staging.sops.yml` is committed with encrypted placeholders,
  `production.sops.yml` is local-only, and legacy `ansible-vault` is retained
  only for vendor roles.

## Trust boundaries

| Boundary | Trusted side | Lower-trust side | Controls |
|----------|--------------|------------------|----------|
| Internet → Traefik | Host ingress | Public clients | TLS, ACME DNS-01, security headers, per-route forwardAuth |
| Traefik → services | Traefik network | Container network | Explicit `Host()` rules; localhost binds for internal services |
| Operator → control node | Operator workstation | Ansible inputs | Review, lint, check-mode, integration |
| Control node → host | SSH / local sudo | Network or local shell | SSH key or local connection; sudo for Docker/system changes |
| CI → repository | Validation | PR content | Read-only token, keyless SOPS, gitleaks, no deploy credentials |
| Secrets at rest | age key holder | Git history, backups | SOPS ciphertext; key and plaintext excluded by hooks/gitignore |

## Test pyramid

```text
integration  Debian 12 VM: bootstrap + traefik/monitoring/all, metrics/logs/traces, probes/alerts/dashboards, first changed>0, second changed=0
supply       digest pinning + Renovate + SPDX SBOM; DR dump/restore round-trip
molecule     fifteen syntax scenarios; common/garage/meilisearch/mlflow/monitoring/swarm/swarm-cluster/swarm-traefik/traefik converge in Docker (local/CI)
check-mode   renders every playbook with dummy vars
lint         yamllint, ansible-lint, pre-commit, shellcheck
```

`deploy.yml` runs check-mode with vendor roles present but disabled through
their enable flags, exercising the include guards. The remaining allowlisted
failures are guard/data contracts: `matrix.yml` (guarded),
`rotate-secrets.yml` (confirmation guard), `restore.yml` (interactive
contract), and `backup_verify.yml` (requires a real backup artifact set).
Integration is the only test proving a fresh host reaches a working,
idempotent Traefik; it cannot run on GitHub-hosted runners.

## Key design decisions

- **Ansible + Compose over Kubernetes.** One host and one operator do not need a
  control plane (ADR 0003); Swarm is an opt-in cluster baseline, not a
  Kubernetes replacement.
- **Role-per-stack with feature flags and localhost binds.** Optional services
  are inert until enabled; removal handlers make disabling safe; internal data
  and AI services are not published unless deliberately configured.
- **Traefik is the only ingress; Authentik is the IdP.** TLS and routing live in
  one place; forwardAuth is applied per route where configured.
- **Explicit SOPS loader.** Precedence correctness beats plugin convenience
  (ADR 0004). UFW/CIS hardening is real code but default-off, so the uplift did
  not change runtime behavior.
- **Guarded vendor integrations.** Matrix and tunnels are reachable only through
  explicit commands; `deploy.yml` cannot arm them accidentally (ADR 0002).

## Failure modes

| Failure | Blast radius | Detection | Mitigation |
|---------|--------------|-----------|------------|
| Traefik down or bad cert | All public routes | `health.yml`, external probe | Restart stack; fix DNS-01; redeploy `--tags traefik` |
| Authentik down | SSO and opt-in forwardAuth routes | `health.yml` | Restore Authentik data; redeploy `--tags authentik` |
| Docker daemon down | Every container | `health.yml`, host monitoring | Restart Docker; rerun `bootstrap.yml` if baseline broke |
| Secret file missing / wrong key | Playbook fails before templates | Ansible load error | Restore the age key or correct `<env>.sops.yml` |
| Age key lost | Cannot decrypt secrets | Decryption failure | Restore offline key backup; otherwise recreate and rotate all secrets |
| Garage disk full/failure | MLflow artifacts, object data | Garage metrics, host disk alerts | Free space or restore from restic/backup mirror |
| Postgres failure | GitLab, Supabase, Authentik | Container health, `health.yml` | Restore dump per DR runbook |
| Bad deploy or leaked secret | One stack or credential scope | Lint/check-mode, gitleaks, audit | Re-run previous tag; rotate via `rotate-secrets.yml` and redeploy |

Recovery procedures, RTO placeholders, and remaining manual restore steps are in
[runbooks/DR.md](runbooks/DR.md).
