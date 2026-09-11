ANSIBLE_DIR := ansible
PLAYBOOKS   := $(ANSIBLE_DIR)/playbooks
VAULT_ARG   := $(shell [ -f $(ANSIBLE_DIR)/vault-password ] && echo "--vault-password-file $(ANSIBLE_DIR)/vault-password")
ALLOWLIST   := $(CURDIR)/.github/ci-check-allowlist.txt

.PHONY: lint deploy backup update health shellcheck pre-commit all check-mode molecule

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
	@find $(ANSIBLE_DIR) -name '*.sh' -not -path '*/vendor/*' -exec shellcheck {} + || true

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
		echo "=== $$pb ==="; \
		out=$$(ansible-playbook --check --diff "$$pb" -i 'localhost,' -c local 2>&1 | tail -20) && rc=0 || rc=$$?; \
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

# ── Molecule (placeholder — real wiring lands in plan task T23) ──

molecule:
	@echo "molecule not wired yet (plan task T23)"; exit 1

# Regenerate CHANGELOG.md via git-cliff.
# Binary: prebuilt release from https://github.com/orhun/git-cliff/releases (NOT cargo install).
# Example: install to /usr/local/bin or adjust PATH below.
changelog:
	@git-cliff --config cliff.toml --output CHANGELOG.md
	@echo "CHANGELOG.md regenerated"
