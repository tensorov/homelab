# 0001. Garage replaces MinIO as the S3 backend

## Status

Accepted (2026-08-14)

## Context

The repo carried a complete MinIO role: defaults, tasks, handlers, compose
template, traefik dynamic config, a deploy tag, health checks. Ground truth said
it was dead weight. `/opt/services/minio` did not exist on the host, no `minio`
container ran, and the `storage` deploy tag selected nothing that ever shipped.
REPO-MAP finding P3 recorded the situation plainly: the storage tag was dead and
no S3 backend existed for services.

At the same time Phase B services wanted object storage. mlflow needed an S3
target for experiment artifacts.

Two options were on the table. Deploy MinIO under `/opt/services/minio`, or
replace the role with something lighter that still speaks the S3 API.

## Decision

Replace MinIO with Garage. Commit `06bb25a` ("feat(ansible): garage S3 role
replaces minio (full removal, zero migration)") deletes the entire MinIO role,
its templates, and its traefik config, then adds the `garage` role in their
place:

- `ansible/roles/garage/` follows the canonical service-role pattern: feature
  gate `garage_enable: false`, compose render gated on it, removal handler,
  ports bound to `127.0.0.1` only.
- The `storage` deploy tag now selects garage (`deploy.yml:113`,
  `tags: [garage, storage]`), and health checks cover it.
- The traefik template `minio.yml.j2` became `garage.yml.j2` in the same commit.
- Zero migration: nothing was ever deployed from the old role, so there was no
  data to move and no migration path to write.

## Consequences

- Services get an S3-compatible API without running MinIO's heavier stack.
- mlflow artifacts target garage as their S3 backend; its SQLite database stays
  local while object data goes to garage.
- Garage doubles as the canonical reference implementation of the service-role
  pattern (REPO-MAP section 7). New services copy its shape.
- No data migration path exists or is needed. If a future deployment had real
  MinIO data, this decision would need revisiting through a new ADR.
- The dead `storage` tag is live again, so deploys tagged `storage` now do
  something observable instead of silently selecting nothing.
