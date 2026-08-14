# unsloth role

Fast LLM fine-tuning (LoRA/QLoRA) in a Jupyter workspace on port 8888.
Disabled by default (`unsloth_enable: false`).

## GPU / NVML constraint (author-time, 2026-08-14)

- **CPU by default.** The host GPU currently reports an
  **NVML driver/library version mismatch** (`nvidia-smi` fails until the host
  is rebooted). The role therefore defaults to `unsloth_gpu: false` and runs
  without `runtime: nvidia`, degrading gracefully to CPU-only fine-tuning.
- After the host is rebooted and `nvidia-smi` works again, set
  `unsloth_gpu: true` to add `runtime: nvidia` + `NVIDIA_VISIBLE_DEVICES=all`.

## Constraints

- **No model weights are downloaded by this role.** Weights are pulled into
  the `unsloth-data` workspace volume at fine-tuning time by the user.
- **No public exposure by default.** The container binds
  `127.0.0.1:8888:8888` only. To expose behind Traefik, set
  `unsloth_expose: true` (adds a `unsloth.{{ domain }}` router).

## Usage

```yaml
# group_vars/all/vars.yml
unsloth_enable: true
unsloth_gpu: true   # only after host reboot fixes NVML
```

```bash
ansible-playbook -i inventories/production/hosts.yml playbooks/deploy.yml --tags unsloth
```
