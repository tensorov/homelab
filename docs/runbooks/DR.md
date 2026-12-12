# Disaster Recovery Runbook

Operational procedures for restoring the homelab datacenter from backups.
The public hostname is configured with `domain` (placeholder `homelab.invalid`).
Every command below is either copied verbatim from a named source file in this
repo or explicitly marked `NEEDS-TASK` (not yet automated — verify manually
before relying on it).

The authoritative backup producer is `ansible/playbooks/backup.yml`; the
restore entry point is `ansible/playbooks/restore.yml`. The synthetic
round-trip proof is `ansible/playbooks/dr_restore_verify.yml`.

## Scope

| Asset | Backup artifact (backup.yml) | Restore path |
|-------|-------------------------------|--------------|
| Traefik dynamic configs + letsencrypt | `traefik-config-<ts>.tar.gz` | § Traefik |
| Authentik Postgres | `authentik-<ts>.sql` (pg_dump) | § Authentik |
| Authentik media | `authentik-media-<ts>.tar.gz` | § Authentik |
| GitLab | `gitlab-<ts>.tar` (gitlab-backup) | § GitLab |
| Supabase Postgres | `supabase-<ts>.sql` (pg_dump) | § Supabase |
| Matrix Postgres | `matrix-<ts>.sql` (pg_dump) | § Matrix |
| MLflow SQLite | `mlflow-<ts>.db` | § MLflow |
| Meilisearch | `meilisearch-snapshot-<ts>` | § Meilisearch |
| Garage buckets | `garage-<ts>/` (mc mirror) | § Garage |
| Everything above | checksummed `manifest-<ts>.sha256` + JSON metadata | § 0.5 |
| Everything above | restic remote snapshots (encrypted at rest) | § Restic |

## 0. Verify the pipeline before you need it

Run the synthetic round-trip proof (throwaway postgres containers, never
touches prod data). `make dr-test` injects the keyless CI env var for the SOPS
loader; the bare playbook command needs that env var set when no local key is
present:

```bash
make dr-test
# or: SOPS_ANSIBLE_AWX_DISABLE_VARS_PLUGIN_TEMPORARILY=true \
#     ansible-playbook playbooks/dr_restore_verify.yml -i 'localhost,' -c local
```

CI runs the same proof in `.github/workflows/dr-restore.yml` on every change to
the backup/restore contract. It proves dump → copy → restore → row-count
preservation on Postgres only, not each service's application-level restore.

Expected output line: `SEED_ROWS==RESTORED_ROWS: 3==3`. Any other result
means the dump/restore pipeline is broken — fix it before a disaster
forces your hand.

## 0.5 Verify a production backup set

Every `backup.yml` run writes `manifest-<ts>.sha256` and
`manifest-<ts>.json`, then verifies the checksum manifest before the run can
succeed. To re-verify the newest set later:

```bash
make backup-verify
# or select a specific manifest:
ansible-playbook ansible/playbooks/backup_verify.yml \
  -e backup_manifest=/opt/services/backups/manifest-<ts>.sha256
```

`backup_verify.yml` fails on a missing/empty artifact, checksum mismatch, or a
metadata/checksum count disagreement. Local backups are mode `0700`; remote
restic snapshots are encrypted by restic. Do not treat an unverified backup as
recoverable.

## 1. Traefik

backup.yml archives `/opt/services/traefik/dynamic/` and
`/opt/services/traefik/letsencrypt/` into `traefik-config-<ts>.tar.gz`.

```bash
ansible-playbook ansible/playbooks/restore.yml \
  -e service=traefik -e backup_file={{ backup_dir }}/traefik-config-<ts>.tar.gz
```

Then redeploy the reverse proxy so labels and config converge:

```bash
ansible-playbook playbooks/deploy.yml --tags traefik
```

## 2. Authentik

backup.yml produces two independent Authentik artifacts:

- `authentik-<ts>.sql` — `pg_dump --clean --if-exists` from
  `authentik-postgresql`.
- `authentik-media-<ts>.tar.gz` — `/opt/services/authentik/media/`.

Restore the database first. The playbook stops `authentik-server` and
`authentik-worker`, copies the dump into `authentik-postgresql`, replays it
with `psql -v ON_ERROR_STOP=1`, starts the services again, and runs a
`SELECT 1` smoke check:

```bash
ansible-playbook ansible/playbooks/restore.yml \
  -e service=authentik -e backup_file={{ backup_dir }}/authentik-<ts>.sql
```

Then restore media, which only extracts the archive:

```bash
ansible-playbook ansible/playbooks/restore.yml \
  -e service=authentik -e backup_file={{ backup_dir }}/authentik-media-<ts>.tar.gz
```

After both artifacts are in place, redeploy if the compose files or `.env`
changed:

```bash
ansible-playbook playbooks/deploy.yml --tags authentik
```

## 3. GitLab

backup.yml runs `gitlab-backup create` inside the `gitlab` container and
copies the newest `.tar` out. Restore uses the same tooling
(restore.yml):

```bash
# From restore.yml: restore with the timestamp stripped from the filename
ansible-playbook playbooks/restore.yml -e "service=gitlab" -e "backup_file={{ backup_dir }}/gitlab-<ts>.tar"
```

restore.yml executes, inside the container:

```bash
gitlab-backup restore BACKUP=<epoch> force=yes
```

GitLab also needs its `/etc/gitlab/gitlab-secrets.json` matched to the
backup — restore it from the same snapshot if secrets were rotated
since.

## 4. Supabase

backup.yml dumps with the exact command:

```bash
pg_dump -U postgres --clean --if-exists -d postgres -f /tmp/supabase-dump.sql
```

Restore via restore.yml (drops + recreates the DB, then replays the
dump):

```bash
ansible-playbook playbooks/restore.yml -e "service=supabase" -e "backup_file={{ backup_dir }}/supabase-<ts>.sql"
```

restore.yml executes, inside the container:

```bash
psql -U postgres -c 'DROP DATABASE IF EXISTS postgres; CREATE DATABASE postgres;'
psql -U postgres -d postgres -f /tmp/restore.sql
```

## 5. Matrix (mda)

Only when `matrix_deploy_enabled=true`. backup.yml dumps with:

```bash
pg_dump -U matrix --clean --if-exists -d matrix -f /tmp/matrix-dump.sql
```

Restore is automated:

```bash
ansible-playbook ansible/playbooks/restore.yml \
  -e service=matrix -e backup_file={{ backup_dir }}/matrix-<ts>.sql
```

backup.yml also archives `{{ matrix_media_store_path }}` (default
`/matrix/synapse/storage/media-store`) as
`matrix-media-<ts>.tar.gz`. Restore media with:

```bash
ansible-playbook ansible/playbooks/restore.yml \
  -e service=matrix -e backup_file={{ backup_dir }}/matrix-media-<ts>.tar.gz
```

## 6. MLflow

backup.yml makes a hot SQLite copy via python `sqlite3.backup()` into
`mlflow-<ts>.db`. Restore = stop container, replace file, start:

```bash
ansible-playbook ansible/playbooks/restore.yml \
  -e service=mlflow -e backup_file={{ backup_dir }}/mlflow-<ts>.db
```

## 7. Meilisearch

backup.yml triggers a snapshot via the API and copies the whole
`/meili_data/snapshots` directory out. Restore copies the snapshot directory
back and restarts; Meilisearch loads the newest snapshot at boot.

```bash
ansible-playbook ansible/playbooks/restore.yml \
  -e service=meilisearch -e backup_file={{ backup_dir }}/meilisearch-snapshot-<ts>
```

## 8. Garage

backup.yml mirrors all buckets with `mc mirror --overwrite --preserve`.
Restore is the inverse mirror:

```bash
ansible-playbook ansible/playbooks/restore.yml \
  -e service=garage -e backup_file={{ backup_dir }}/garage-<ts>
```

## 9. Restic (remote snapshots)

When `backup_remote_enable=true` and `restic_repository` +
`vault_restic_password` are set, backup.yml syncs `{{ backup_dir }}` and
prunes (30 daily / 12 monthly). The integrity stanza is INERT unless
armed:

```bash
# From backup.yml (dr-check stanza; runs only with -e restic_check_enable=true)
restic check --repo {{ restic_repository }} --password-file=<tmpfile>
restic check --read-data-subset 5% --repo {{ restic_repository }} --password-file=<tmpfile>
```

Restore a file from a restic snapshot:

```bash
# NEEDS-TASK: restic restore is not automated
restic restore latest --repo {{ restic_repository }} --password-file=<tmpfile> --target /tmp/restore
```

## 10. RTO / RPO

| Service | RPO (data loss tolerance) | RTO (restore time) | Notes |
|---------|---------------------------|--------------------|-------|
| Traefik | 24h | 15 min | configs re-extractable from repo templates |
| Authentik | 24h | 30 min | DB dump/replay + media archive automated |
| GitLab | 24h | 2 h | full gitlab-backup restore |
| Supabase | 24h | 30 min | pg_dump replay |
| Matrix | 24h | 1 h | automated restore when deployed |
| MLflow | 24h | 15 min | stop/copy/start automated |
| Meilisearch | 24h | 15 min | snapshot copy/restart automated |
| Garage | 24h | 2 h | bucket mirror size-dependent |

Placeholders — measure during the first full DR drill and replace with
observed values.

## 11. DR drill checklist

1. Run the synthetic round-trip proof (§0) — must print `SEED_ROWS==RESTORED_ROWS: 3==3`.
2. Pick the newest backup set in `{{ backup_dir }}` (or restic `latest`).
3. Restore each stack per its section above, on a scratch host first.
4. Verify the chosen set with `make backup-verify` before restoring.
5. Record actual RTO per service into the table in §10.
6. Resolve every `NEEDS-TASK` marker into an automated playbook task or
   a verified manual step.
