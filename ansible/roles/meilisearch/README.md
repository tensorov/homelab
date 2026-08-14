# meilisearch role

Fast, typo-tolerant search engine on port 7700. Disabled by default
(`meilisearch_enable: false`).

## Secrets

`MEILI_MASTER_KEY` is read from the vault variable `vault_meili_master_key`
(see `group_vars/all/vault.yml.sample`). The role never hardcodes or logs the
key; `MEILI_ENV=production` is set so Meilisearch refuses to start without a
valid master key.

## Constraints

- **Nothing is indexed at author time.** Indexing is a runtime operation done
  by the consuming application (e.g. SearXNG's meilisearch engine).
- **No public exposure by default.** The container binds
  `127.0.0.1:7700:7700` only. To expose the search API behind Traefik, set
  `meilisearch_expose: true` (adds a `search.{{ domain }}` router).

## Usage

```bash
ansible-playbook -i inventories/production/hosts.yml playbooks/deploy.yml --tags meilisearch
```
