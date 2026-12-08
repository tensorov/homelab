ANSIBLE_DIR := ansible
PLAYBOOKS   := $(ANSIBLE_DIR)/playbooks
INTEGRATION_BACKEND ?= firecracker
VAULT_ARG   := $(shell [ -f $(ANSIBLE_DIR)/vault-password ] && echo "--vault-password-file $(ANSIBLE_DIR)/vault-password")
ALLOWLIST   := $(CURDIR)/.github/ci-check-allowlist.txt
# Extra vars for check-mode: real non-secret config + dummy vault values.
CHECK_VARS  := -e @group_vars/all/vars.yml -e @../.github/ci-check-vars.yml
MOLECULE_DIR := $(ANSIBLE_DIR)/extras
MOLECULE_SCENARIOS := authentik common gitlab services supabase traefik
SOPS ?= sops
AGE_KEY_FILE ?= $(HOME)/.config/sops/age/keys.txt
STAGING_SECRETS := $(ANSIBLE_DIR)/secrets/staging.sops.yml

.PHONY: lint deploy backup update health shellcheck pre-commit all check-mode molecule molecule-syntax molecule-test secrets-keygen secrets-init secrets-edit secrets-view secrets-encrypt secrets-check integration

all: lint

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
	@find . -name '*.sh' -not -path '*/vendor/*' -exec shellcheck {} + || true

# ── Ansible ─────────────────────────────────────────

deploy:
	ansible-playbook $(PLAYBOOKS)/deploy.yml $(VAULT_ARG)

update:
	ansible-playbook $(PLAYBOOKS)/update.yml $(VAULT_ARG)

backup:
	ansible-playbook $(PLAYBOOKS)/backup.yml $(VAULT_ARG)

restore:
	ansible-playbook $(PLAYBOOKS)/restore.yml $(VAULT_ARG)

rotate-secrets:
	ansible-playbook $(PLAYBOOKS)/rotate-secrets.yml $(VAULT_ARG)

health:
	ansible-playbook $(PLAYBOOKS)/health.yml

bootstrap:
	ansible-playbook $(PLAYBOOKS)/bootstrap.yml $(VAULT_ARG)

# ── Syntax check all ────────────────────────────────

syntax-check:
	@for pb in $(PLAYBOOKS)/*.yml; do \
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
		if [ "$$base" = "bootstrap.yml" ] && ! grep -qE '^(ID|ID_LIKE)=.*(debian|ubuntu)' /etc/os-release 2>/dev/null; then \
			echo "SKIP: $$base (Debian/Ubuntu-only playbook; control host is not Debian)"; \
			continue; \
		fi; \
		echo "=== $$pb ==="; \
		out=$$(ansible-playbook --check --diff "$$pb" -i 'localhost,' -c local $(CHECK_VARS) 2>&1 | tail -20) && rc=0 || rc=$$?; \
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

# Full converge/verify (heavy; run locally or via the molecule workflow).
molecule-test:
	@for s in $(MOLECULE_SCENARIOS); do \
		echo "=== molecule test: $$s ==="; \
		( cd $(MOLECULE_DIR) && molecule test -s $$s ) || exit 1; \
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

# ── Integration (disposable MicroVM) ────────────────

integration:
	INTEGRATION_BACKEND=$(INTEGRATION_BACKEND) bash scripts/integration/run.sh

# Regenerate CHANGELOG.md via git-cliff.
# Binary: prebuilt release from https://github.com/orhun/git-cliff/releases (NOT cargo install).
# Example: install to /usr/local/bin or adjust PATH below.
changelog:
	@git-cliff --config cliff.toml --output CHANGELOG.md
	@echo "CHANGELOG.md regenerated"
