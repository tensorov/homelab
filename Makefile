ANSIBLE_DIR := ansible
PLAYBOOKS   := $(ANSIBLE_DIR)/playbooks
INTEGRATION_BACKEND ?= firecracker
INTEGRATION_SCOPE ?= traefik
VAULT_ARG   := $(shell [ -f $(ANSIBLE_DIR)/vault-password ] && echo "--vault-password-file vault-password")
ALLOWLIST   := $(CURDIR)/.github/ci-check-allowlist.txt
# Extra vars for check-mode: real non-secret config + dummy vault values.
CHECK_VARS  := -e @group_vars/all/vars.yml -e @../.github/ci-check-vars.yml
MOLECULE_DIR := $(ANSIBLE_DIR)/extras
MOLECULE_SCENARIOS := authentik common garage gitlab litellm meilisearch mlflow monitoring open-webui services supabase swarm swarm-cluster swarm-traefik traefik
# Scenarios whose full converge/verify is cheap and reliable in nested Docker.
MOLECULE_CONVERGE_SCENARIOS := common garage meilisearch mlflow monitoring swarm swarm-cluster swarm-traefik traefik
SOPS ?= sops
AGE_KEY_FILE ?= $(HOME)/.config/sops/age/keys.txt
STAGING_SECRETS := $(ANSIBLE_DIR)/secrets/staging.sops.yml

.PHONY: lint deploy swarm swarm-deploy preflight backup backup-verify update health dr-test shellcheck pre-commit all check-mode molecule molecule-syntax molecule-test molecule-test-all molecule-test-common secrets-keygen secrets-init secrets-edit secrets-view secrets-encrypt secrets-check digest-check sbom integration ci help

all: lint

# ── Help ────────────────────────────────────────────

help:
	@echo "homelab Makefile targets:"
	@echo "  make ci             Run the full local CI gate (lint check-mode molecule-syntax secrets-check digest-check)"
	@echo "  make lint           ansible-lint + yamllint + shellcheck + pre-commit"
	@echo "  make check-mode     Dry-run all playbooks against a local stub inventory"
	@echo "  make preflight      Read-only platform inventory/host checks (uses current inventory)"
	@echo "  make swarm          Opt-in Swarm init/join/labels/overlay (swarm_enabled=true)"
	@echo "  make swarm-deploy   Phase 3 Traefik Swarm pilot (swarm_enabled=true)"
	@echo "  make molecule-syntax  Validate all molecule scenarios"
	@echo "  make molecule-test  Full molecule converge/verify (heavy, Docker required)"
	@echo "  make molecule-test-common  common role on Debian, Ubuntu, Rocky, and Arch"
	@echo "  make molecule-test-all  All fifteen scenarios (very heavy, nested Docker)"
	@echo "  make secrets-check  Verify SOPS files are encrypted"
	@echo "  make digest-check   Fail if first-party images are not digest-pinned"
	@echo "  make sbom           Generate an SPDX JSON SBOM with Syft"
	@echo "  make backup-verify   Verify newest checksum manifest and all artifacts"
	@echo "  make dr-test        Synthetic backup -> restore -> verify round-trip (local Docker)"
	@echo "  make integration    Disposable MicroVM integration test (INTEGRATION_BACKEND=firecracker|qemu)"
	@echo "                      INTEGRATION_SCOPE=traefik|monitoring|all (default: traefik)"
	@echo "  make deploy         Deploy the full stack (production inventory)"

# Full local CI gate, mirrors the blocking GitHub workflows.
ci: lint check-mode molecule-syntax secrets-check digest-check

# ── Lint ────────────────────────────────────────────

lint: pre-commit ansible-lint yamllint shellcheck

pre-commit:
	pre-commit run --all-files

ansible-lint:
	cd $(ANSIBLE_DIR) && ansible-lint

yamllint:
	cd $(ANSIBLE_DIR) && yamllint --strict .

shellcheck:
	@echo "--- shellcheck ---"
	@find . -name '*.sh' -not -path '*/vendor/*' -exec shellcheck {} +

# ── Ansible ─────────────────────────────────────────

preflight:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/00-preflight.yml

swarm:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/01-swarm.yml -e swarm_enabled=true

swarm-deploy:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/02-swarm-deploy.yml -e swarm_enabled=true

deploy:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/deploy.yml $(VAULT_ARG)

update:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/update.yml $(VAULT_ARG)

backup:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/backup.yml $(VAULT_ARG)

backup-verify:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/backup_verify.yml $(VAULT_ARG)

restore:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/restore.yml $(VAULT_ARG)

rotate-secrets:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/rotate-secrets.yml $(VAULT_ARG)

health:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/health.yml

# Synthetic dump -> restore round-trip on the controller's Docker daemon.
# No production containers, dumps, or hosts are touched.
dr-test:
	cd $(ANSIBLE_DIR) && SOPS_ANSIBLE_AWX_DISABLE_VARS_PLUGIN_TEMPORARILY=true \
		ansible-playbook playbooks/dr_restore_verify.yml -i 'localhost,' -c local

bootstrap:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/bootstrap.yml $(VAULT_ARG)

# ── Syntax check all ────────────────────────────────

syntax-check:
	@cd $(ANSIBLE_DIR) && for pb in playbooks/*.yml; do \
		echo "=== $$pb ==="; \
		ansible-playbook --syntax-check $$pb; \
	done

# ── Check mode (mirrors CI 'ansible-playbook check mode' step) ──
# Same semantics as .github/workflows/lint.yml: stub localhost inventory,
# pipefail rc capture, allowlist via .github/ci-check-allowlist.txt (the
# single source of truth — never duplicated here).

check-mode:
	@if [ ! -f "$(ALLOWLIST)" ]; then \
		echo "ERROR: missing $(ALLOWLIST)"; exit 1; \
	fi; \
	cd $(ANSIBLE_DIR) && set -o pipefail; \
	failures=0; \
	for pb in playbooks/*.yml; do \
		base=$$(basename "$$pb"); \
		echo "=== $$pb ==="; \
		extra=""; \
		if [ "$$base" = "deploy.yml" ]; then \
			extra="--skip-tags semaphore,docker_registry,ntfy,uptime_kuma"; \
		fi; \
		out=$$(ansible-playbook --check --diff "$$pb" -i 'localhost,' -c local $(CHECK_VARS) $$extra 2>&1 | tail -20) && rc=0 || rc=$$?; \
		echo "$$out"; \
		if [ "$$rc" -eq 0 ]; then \
			echo "PASS: $$base"; \
		elif grep -qx "$$base" "$(ALLOWLIST)"; then \
			echo "ALLOWED FAILURE: $$base (documented in .github/ci-check-allowlist.txt)"; \
		else \
			echo "FAIL: $$base exited $$rc and is not allowlisted"; \
			failures=$$((failures + 1)); \
		fi; \
	done; \
	if [ "$$failures" -gt 0 ]; then \
		echo "ERROR: $$failures playbook(s) failed check-mode and are not in .github/ci-check-allowlist.txt"; \
		exit 1; \
	fi

# ── Molecule ────────────────────────────────────────

# Fast scenario-validity gate (runs in CI).
molecule-syntax:
	@for s in $(MOLECULE_SCENARIOS); do \
		echo "=== molecule syntax: $$s ==="; \
		( cd $(MOLECULE_DIR) && molecule syntax -s $$s ) || exit 1; \
	done

# Core converge/verify gate (run locally or via the molecule workflow).
molecule-test:
	@for s in $(MOLECULE_CONVERGE_SCENARIOS); do \
		echo "=== molecule test: $$s ==="; \
		( cd $(MOLECULE_DIR) && molecule test -s $$s ) || exit 1; \
	done

# All fifteen scenarios; several stacks pull large images and assume a
# working nested Docker daemon, so this is intentionally separate.
molecule-test-all:
	@for s in $(MOLECULE_SCENARIOS); do \
		echo "=== molecule test: $$s ==="; \
		( cd $(MOLECULE_DIR) && molecule test -s $$s ) || exit 1; \
	done

# Cross-distro common role matrix. Pinned to immutable image digests.
molecule-test-common:
	@for image in \
		"geerlingguy/docker-debian12-ansible@sha256:324494545c4da6fd1604c3fd702840a37242410254950d855199a4a540e592cf" \
		"geerlingguy/docker-ubuntu2404-ansible@sha256:8de35547f579463b406ebd4bbac9e06d30d6fe5adb44c529582a71f854d639a1" \
		"geerlingguy/docker-rockylinux9-ansible@sha256:bf9cfa0ab99bbb0897a8d281f0b4cbcc8ae2a2cb45dc0913babcbfa9ec261616" \
		"archlinux:latest@sha256:7ce4d7b3fadf988721f261c0905557907eaa30f6edc3ada279b0515cdfe567bc"; do \
		echo "=== molecule test: common ($$image) ==="; \
		( cd $(MOLECULE_DIR) && MOLECULE_IMAGE="$$image" molecule test -s common ) || exit 1; \
	done

molecule: molecule-syntax

# ── Secrets (SOPS + age) ─────────────────────────────

# Classic X25519 key (SOPS does not support PQ-hybrid age keys).
secrets-keygen:
	@command -v age-keygen >/dev/null || { echo "install age (age-keygen) first"; exit 1; }
	@test -f "$(AGE_KEY_FILE)" || { mkdir -p "$$(dirname "$(AGE_KEY_FILE)")"; chmod 700 "$$(dirname "$(AGE_KEY_FILE)")"; age-keygen -pq=false -o "$(AGE_KEY_FILE)"; chmod 600 "$(AGE_KEY_FILE)"; }
	@echo "recipient: $$(age-keygen -y "$(AGE_KEY_FILE)")"

secrets-init:
	scripts/secrets/init.sh

secrets-edit:
	$(SOPS) $(STAGING_SECRETS)

secrets-view:
	$(SOPS) --decrypt $(STAGING_SECRETS)

secrets-encrypt:
	$(SOPS) --encrypt --in-place $(STAGING_SECRETS)

secrets-check:
	@find $(ANSIBLE_DIR)/secrets -name '*.sops.y*ml' -print0 | xargs -0 -r scripts/secrets/check-encrypted.sh

digest-check:
	@scripts/security/check-digests.sh

sbom:
	@scripts/security/sbom.sh

# ── Integration (disposable MicroVM) ────────────────

integration:
	INTEGRATION_BACKEND=$(INTEGRATION_BACKEND) INTEGRATION_SCOPE=$(INTEGRATION_SCOPE) bash scripts/integration/run.sh

# Regenerate CHANGELOG.md via git-cliff.
# Binary: prebuilt release from https://github.com/orhun/git-cliff/releases (NOT cargo install).
# Example: install to /usr/local/bin or adjust PATH below.
changelog:
	@git-cliff --config cliff.toml --output CHANGELOG.md
	@echo "CHANGELOG.md regenerated"
