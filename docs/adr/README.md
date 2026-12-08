# Architecture Decision Records

This directory records the significant architectural decisions of the
home-datacenter repo: what was decided, why, and what it costs. Each record is a
single plain-markdown file. No site generator, no HTML.

## Format

Every ADR follows the four-section format from Michael Nygard's
"Documenting Architecture Decisions". One decision per file, numbered
`NNNN-short-title.md`, numbers never reused.

### Template

```markdown
# NNNN. Title

## Status

Accepted | Superseded by [NNNN](NNNN-other-record.md)

## Context

What forces were in play: technical constraints, the state of the repo,
the owner's requirements. This section should let a reader in six months
understand why the question existed at all.

## Decision

What we decided, stated actively ("We will ..."). Include the concrete
artifacts (roles, files, commits) that carry the decision. Cite commit
hashes as evidence anchors where a narrative would otherwise be
reconstruction.

## Consequences

What becomes easier, what becomes harder, and what new obligations the
decision creates. Both good and bad, stated honestly.
```

## Status vocabulary

| Status      | Meaning                                                        |
|-------------|----------------------------------------------------------------|
| Accepted    | The decision is current. The repo reflects it.                 |
| Superseded  | A later ADR replaced this one; the link names its successor.   |

A record is never edited to change its decision. If a decision changes, write a
new ADR and mark the old one Superseded.

## Index

| ADR                                  | Title                                                  | Status   |
|--------------------------------------|--------------------------------------------------------|----------|
| [0001](0001-garage-replaces-minio.md) | Garage replaces MinIO as the S3 backend                | Accepted |
| [0002](0002-matrix-via-mdavendor-submodule.md) | Matrix via the vendored matrix-docker-ansible-deploy submodule | Accepted |
| [0003](0003-sota-uplift-approach.md)  | SOTA uplift approach: eight-wave engineering excellence pass | Accepted (partially superseded by [0004](0004-adopt-sops-age.md)) |
| [0004](0004-adopt-sops-age.md)        | Adopt SOPS + age for first-party secrets               | Accepted |
