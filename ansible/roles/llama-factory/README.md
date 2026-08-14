# llama-factory role

Unified fine-tuning interface (LoRA/QLoRA) with a Gradio web UI on port 7860.
Disabled by default (`llamafactory_enable: false`).

## Constraints (author-time, 2026-08-14)

- **No model weights are downloaded by this role.** Host disk is at
  `459G total / 39G free` — pulling a base model at author time is out of
  scope. Point `llamafactory_models_dir` at an existing weights directory
  (mounted read-only into the container) when you are ready to fine-tune.
- **No public exposure by default.** The container binds
  `127.0.0.1:7860:7860` only. To expose behind Traefik, set
  `llamafactory_expose: true` (adds a `llama-factory.{{ domain }}` router).
- **GPU note:** the host GPU currently reports an NVML driver/library
  mismatch (needs reboot). The role does not require a GPU — the image runs
  CPU-only fine-tuning fine; CUDA acceleration is available once the host is
  rebooted.

## Usage

```yaml
# group_vars/all/vars.yml
llamafactory_enable: true
llamafactory_models_dir: /opt/models
```

```bash
ansible-playbook -i inventories/production/hosts.yml playbooks/deploy.yml --tags llama-factory
```
