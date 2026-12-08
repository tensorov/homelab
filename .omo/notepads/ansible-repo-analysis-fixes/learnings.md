# ansible-repo-analysis-fixes — learnings

## 2026-08-14 Session start
- Plan: .omo/plans/ansible-repo-analysis-fixes.md — 13 todos + F1-F4, repo-only (NO push, NO prod, NO rotation).
- Boulder: ansible-repo-analysis-fixes-2f6c9a1d active. Session opencode:ses_001c2bdeaffevdrI52olr7Zm7m.
- Verified premises: `git submodule status` fatal (devture gitlinks broken, P1 confirmed); remote = git@github.com:tensorov/homelab.git (GitHub only).
- Waves: W0=T1; W1=T2||T3||T4; W2=T5->T6; W3=T7->T8->T9; W4=T10->T11->T12; W5=T13.
- Evidence: .omo/evidence/task-<N>-ansible-repo-analysis-fixes.<ext> (gitignored, on-disk only).

## T1 REPO-MAP (2026-08-14)
- L-T1-1: `make lint` baseline is RED at HEAD 702da5e, independent of T1: pre-commit trailing-whitespace/end-of-file-fixer auto-fix tracked `.omo/` notepad+json files (report failure because they modified files); ansible-lint 102 failures/34 warnings across 692 files (top: name[missing] 31, yaml[line-length] 25, key-order[task] 11, jinja[spacing] 7); yamllint fails on vendor/devture line-length. Fixing requires editing files beyond T1 scope (docs/REPO-MAP.md only) → recorded in REPO-MAP §9, left for T2+.
- L-T1-2: devture vendor dirs are gitlinks (mode 160000) NOT submodules — only ssh-rtg + mash-playbook in .gitmodules. `git submodule status` FATAL → CI checkout@v4 submodules:'recursive' cannot complete on fresh clone. P1.
- L-T1-3: staging vault.yml (3366B) is PLAINTEXT + git-tracked (commit 8a6d9bb); .gitignore covers only production vault path. P0. Rotation flagged, NOT executed.
- L-T1-4: README claims Matrix/Synapse (lines 45,108,122,259) + "17+ dynamic templates" — no matrix role exists; actual traefik templates = 22 .yml.j2 (23 files incl env.j2). P2.
- L-T1-5: minio role complete but never deployed (/opt/services/minio absent); supabase_enable=false → NO vector DB available for Phase B. P3.
- L-T1-6: docker_compose_v2 appears in 14 places across 7 roles (tasks+handlers); minio is canonical service-role pattern.
- L-T1-7: host truth for Phase B: disk 37G avail/459G (92%), NVML 610.57 mismatch → GPU unusable until reboot; open-webui+ollama live at /opt/services/open-webui (chat.zeitoven.ru, ALL_PROXY socks5://host.docker.internal:3128).

## T2 P0 encrypt (2026-08-14)
- L-T2-1: staging vault.yml encrypted in place with shared ansible/vault-password (AES256 $ANSIBLE_VAULT;1.1), values byte-identical (decrypt-compare SHA256 4f72d95f...). vault_password_file = vault-password added to ansible.cfg [defaults].
- L-T2-2: plaintext remains in git history (commit 8a6d9bb) — contents were staging-only CHANGE_ME placeholders, so rotation = flagged follow-up, NOT emergency. Documented in REPO-MAP §8 P0 + §12.
- L-T2-3: .gitignore still does NOT cover staging vault path (only ansible/group_vars/all/vault.yml) — future staging vaults could be re-committed plaintext; consider adding inventories/**/vault.yml to .gitignore in a later todo.

## T3 P1 devture gitlinks (2026-08-14)
- L-T3-1: 4 devture gitlinks (mode 160000, unmapped) fixed by adding 4 .gitmodules entries → https://github.com/devture/com.devture.ansible.role.<name>.git (NOT spantaleev/matrix-docker-ansible-deploy — that repo 422s on all 4 SHAs; the devture org repos are the real upstream, verified HTTP 200 + on-disk origin URLs match).
- L-T3-2: SHAs pinned to existing index entries (542a2d68, ea8c5cc7, 9e72ba42, 171edd6e) — all resolvable upstream. git submodule init + update --init --recursive exit 0; git submodule status lists all 6 submodules cleanly.
- L-T3-3: make lint still baseline-red (pre-commit whitespace hooks touch tracked .omo files) — unchanged by T3, documented REPO-MAP §9.

## L-T4-1 (2026-08-14) README drift fix
- Matrix claims were in 4 places (Architecture ASCII L45, Services table L108, Tags table L123, Project Structure L260) — all marked "Planned (approved plan ansible-matrix-mda-vendor.md, unexecuted)". Verified: `ls ansible/roles/` = 8 dirs, NO matrix role.
- Traefik template count: README claimed "17+", actual = 22 `.yml.j2` (dir total 23 incl. non-yml `env.j2`). Fixed both README.md + ansible/README.md.
- Repo identity: clone URL + CI badge reference `github.com/tensorov/homelab` — verified CORRECT (remote = git@github.com:tensorov/homelab.git, GitHub only). Local dir name `home-datacenter` is NOT a remote — do NOT rewrite to gitlab.
- Services table had NO monitoring row despite Monitoring section existing — added (Prometheus + Grafana + Loki + node_exporter).
- Acceptance: 4/4 Matrix mentions adjacent to planned, `grep '17+'` empty, `gitlab.zeitoven.ru` count 0, `communication` marked Planned, monitoring row present.

## L-T5-1 (2026-08-14): garage image has NO curl/wget/shell
dxflrs/garage:v2.3.0 single layer = ONLY /garage binary. Container healthcheck MUST be
["CMD","/garage","status"] (RPC GetKnownNodes). Host health.yml check = GET /health on :3903.

## L-T5-2 (2026-08-14): garage source is git.deuxfleurs.fr, NOT GitHub
api.github.com/repos/deuxfleurs/garage -> 404. Repo lives at git.deuxfleurs.fr/Deuxfleurs/garage.
Docs: garagehq.deuxfleurs.fr/documentation/reference-manual/admin-api/ (GET /health, /metrics).

## L-T5-3 (2026-08-14): minio.yml.j2 was DEAD CODE
traefik dynamic configs loop (tasks/main.yml L41-53) never included minio.yml.j2 -> minio traefik
config never deployed. garage.yml.j2 MUST be added to the loop (done). Loop is the source of truth.

## L-T5-4 (2026-08-14): .ansible-lint skip_list covers fqcn + name[casing]
Bare file:/template: and lowercase handler names are acceptable (skip_list). Only real new lint
risk is yaml[new-line-at-end-of-file] - ensure trailing newline on every new role file.

## L-T5-5 (2026-08-14): deploy-tunnels.yml syntax-check fails at HEAD (pre-existing)
Vendor ssh-rtg submodule role 'ssh-tunnel-client' not found - identical via git stash. Not T5's fault.

## L-T6-1 (2026-08-14): official mlflow image has NO curl
ghcr.io/mlflow/mlflow = python:3.11-slim-trixie + pip install mlflow==$VERSION (verified Dockerfile).
Container healthcheck MUST use python urllib (GET /health), not curl. Same as garage L-T5-1.

## L-T6-2 (2026-08-14): ansible-lint version skews failure count
REPO-MAP baseline 102/34 was measured with ansible-lint v25.1.0 (pinned in .pre-commit-config.yaml);
installed 26.6.0 reports 47/34. ALWAYS A/B test (git stash) to prove zero new failures, never
compare raw counts across versions.

## L-T6-3 (2026-08-14): plan acceptance greps target TEMPLATE literals
T6 acceptance requires 's3://mlflow', 'sqlite:///', 'MLFLOW_S3_ENDPOINT_URL' as LITERALS in
templates/* (grep -c). Abstracting them into defaults vars fails the gate - keep the command
and endpoint literal in the template, var only what varies (image, port, paths).

## L-T7-1 (2026-08-14): ollama runtime image has NO curl/python
ollama/ollama runtime = ubuntu:24.04 + ca-certificates libvulkan1 libopenblas0 + /bin/ollama
(verified Dockerfile). Container healthcheck MUST be ["CMD","/bin/ollama","list"].
Host health.yml probe = GET /api/tags on 11434. Third image in a row with no curl (garage, mlflow).

## L-T7-2 (2026-08-14): live compose proxy hack is host-env, not role concern
/opt/services/open-webui sets ALL_PROXY socks5://host.docker.internal:3128 + extra_hosts
host-gateway. Role omits it (plan constraint); README reconcile note documents the drift.
Live compose exposes NO host port; role binds 127.0.0.1:11434 for health.yml probing.

## L-T7-3 (2026-08-14): new role files need trailing newline or lint +3
yaml[new-line-at-end-of-file] fires on defaults/handlers/tasks if the last line lacks \n.
A/B lint test caught it (47->50). Always printf '\n' >> on every new role file before lint.

## L-T8-1 (2026-08-14) — traefik router CAN live in container labels; plan pattern refs can be stale
- Live open-webui router arrives via traefik LABELS on the container (verified /opt/services/traefik/dynamic/ has NO openwebui.yml). Plan referenced "ntfy role pattern" but NO ansible/roles/ntfy/ exists. T8 chose labels-in-compose = exact live mirror, satisfies `grep chat.zeitoven.ru templates` gate, zero traefik loop edits.
- Rule: when plan cites a "pattern role", verify the role exists before copying its shape.

## L-T8-2 (2026-08-14) — "must NOT change public domain" => hardcode literal in template
- openwebui_domain var lives in vars.yml, but the traefik label rule uses the LITERAL chat.zeitoven.ru in docker-compose.yml.j2 (not {{ openwebui_domain }}). Matches live compose exactly + keeps the acceptance grep + honors the "don't change public domain" constraint. Public domain is a deliberate constant, not a var.

## L-T9-1 (2026-08-14) — verify EVERY image before writing healthcheck (litellm case)
- Plan said "healthcheck curl :4000/health/live" but the litellm runtime image (cgr.dev/chainguard/wolfi-base) installs bash/openssl/tzdata/nodejs/python3/libsndfile — NO curl. Switched to python urllib GET /health/live (same pattern as mlflow). Third image in a row with non-obvious tooling (garage=/garage only, mlflow=python3.11-slim+pip, litellm=wolfi+python3). ALWAYS curl the upstream Dockerfile before writing a healthcheck, even when the plan explicitly says "curl".
- Also: litellm Dockerfile lives at raw.githubusercontent.com/BerriAI/litellm/main/Dockerfile (runs fast, no auth).

## L-T12-1 (2026-08-14, T12 meilisearch)
Write tool strips trailing newline → yaml[new-line-at-end-of-file] on defaults/tasks/handlers/templates/README; fix per-file `printf '\n' >>` (multi-file printf only redirects to first file).

## L-T12-2 (2026-08-14, T12 meilisearch)
ansible-lint binary at /home/izyabretatel/.local/bin/ansible-lint (NOT .venv/bin). yamllint same path.

## L-T13-1 (2026-08-14, T13 final docs)
YAML plain scalar with `Authorization: Bearer` breaks parsing ("mapping values are not allowed") — single-quote the whole command string.

## L-T13-2 (2026-08-14, T13 final docs)
Pre-existing lint failures must be verified against HEAD (`git show HEAD:...`) before attributing — restic block failures are baseline, not mine.

## L-F3-1 (2026-08-14, F3 deep QA)
`make lint` target lives in the REPO-ROOT Makefile (cd's into ansible/), NOT ansible/Makefile — running from ansible/ gives "No rule to make target 'lint'". Pre-commit auto-fixes tracked `.omo/` session-state files on every run (baseline RED, REPO-MAP §9); restore with `git checkout -- .omo/` after.

## L-F3-2 (2026-08-14, F3 deep QA)
Pre-commit end-of-file-fixer caught 3 role READMEs (ollama/llama-factory/unsloth) missing trailing newline — my write-tool quirk. Fix: `git add <files> && git commit --amend --no-edit` into the unpushed T13 commit keeps the "exactly 13 commits" criterion intact (no 14th commit).

## L-F4-1 (2026-08-14, F4 scope check)
F4 scope verification: `git diff --name-only 47f5b1e~1..HEAD | sort -u` lists every touched file; grep for `vendor/` = 0; secret scan `git diff | grep -iE '^\+.*(password|token|secret|api_key|private_key)'` filtered to vault/sample/placeholder patterns. Commit set = `git log --oneline 47f5b1e~1..HEAD` = exactly 13.
