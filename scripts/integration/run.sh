#!/usr/bin/env bash
# Real integration test on a disposable Debian 12 MicroVM.
#
# Default backend is Firecracker (SSH directly to the guest over a host tap/NAT,
# no port forward). The qemu/KVM path is kept working for comparison.
#
# Boots a cloud image with cloud-init, then converges:
#   1. playbooks/bootstrap.yml   (common role: Docker, dirs, logrotate)
#   2. playbooks/deploy.yml --tags <scope tags>
# and asserts the scope's containers/endpoints, then a second converge
# reports changed=0.
#
# Requires (both): qemu-img, xorriso, ssh, ssh-keygen, curl, /dev/kvm.
# Requires (qemu): qemu-system-x86_64.
# Requires (firecracker): firecracker (or curl to fetch it), sfdisk, debugfs,
#   dumpe2fs, e2fsck, resize2fs, dd, truncate, python3, tar, sha256sum, find,
#   flock, ip, iptables, sysctl, and passwordless sudo.
#
# Env knobs:
#   INTEGRATION_BACKEND=firecracker|qemu   (default: firecracker)
#   INTEGRATION_SCOPE=traefik|monitoring|all  (default: traefik)
#   VM_MEM (2048), VM_CPUS (2), SSH_PORT (qemu only, auto), KEEP_VM=1
#   HOMELAB_IT_CACHE (~/.cache/homelab-it), HOMELAB_IT_REBUILD=1
#   IMAGE_URL, FIRECRACKER_BIN, FIRECRACKER_VERSION (default: v1.18.0)
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
ANSIBLE_DIR="$REPO_ROOT/ansible"
CACHE_DIR=${HOMELAB_IT_CACHE:-"$HOME/.cache/homelab-it"}
IMAGE_URL=${IMAGE_URL:-https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-genericcloud-amd64.qcow2}
IMAGE="$CACHE_DIR/debian-12-genericcloud-amd64.qcow2"
VM_MEM=${VM_MEM:-2048}
VM_CPUS=${VM_CPUS:-2}
VM_USER=ansible
VM_HOST=""
VM_PORT=""
BACKEND=${INTEGRATION_BACKEND:-firecracker}
SCOPE=${INTEGRATION_SCOPE:-traefik}
FIRECRACKER_VERSION=${FIRECRACKER_VERSION:-v1.18.0}
FIRECRACKER_BIN=${FIRECRACKER_BIN:-}
FC_CACHE="$CACHE_DIR/firecracker"

log() { printf '\n=== %s ===\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

case "$BACKEND" in
  firecracker|qemu) ;;
  *) die "INTEGRATION_BACKEND must be 'firecracker' or 'qemu' (got '$BACKEND')" ;;
esac

case "$SCOPE" in
  traefik) DEPLOY_TAGS=traefik ;;
  monitoring) DEPLOY_TAGS=monitoring ;;
  all) DEPLOY_TAGS=traefik,monitoring ;;
  *) die "INTEGRATION_SCOPE must be 'traefik', 'monitoring' or 'all' (got '$SCOPE')" ;;
esac

scope_has_traefik() { [ "$SCOPE" = "traefik" ] || [ "$SCOPE" = "all" ]; }
scope_has_monitoring() { [ "$SCOPE" = "monitoring" ] || [ "$SCOPE" = "all" ]; }

need_bin() { command -v "$1" >/dev/null 2>&1 || die "missing dependency: $1"; }

for bin in qemu-img xorriso ssh ssh-keygen curl; do
  need_bin "$bin"
done
[ -r /dev/kvm ] || die "/dev/kvm not available (KVM required for the MicroVM)"

if [ "$BACKEND" = "qemu" ]; then
  need_bin qemu-system-x86_64
else
  for bin in sfdisk debugfs dumpe2fs e2fsck resize2fs dd truncate python3 tar sha256sum find ip iptables sysctl; do
    need_bin "$bin"
  done
  sudo -n true 2>/dev/null || die "passwordless sudo is required for the Firecracker backend"
fi

mkdir -p "$CACHE_DIR"
if [ "$BACKEND" = "firecracker" ]; then
  need_bin flock
  exec 9>"$CACHE_DIR/firecracker.lock"
  flock -n 9 || die "another Firecracker integration run is already active"
fi
WORK=$(mktemp -d "$CACHE_DIR/run.XXXXXX")
FAILED=0
ALERT_RECEIVER_PID=""
FC_PID=""
FC_BUILD_DIR=""
TAP=""
UPLINK=""
IP_FORWARD_SAVED=""
IP_FORWARD_CHANGED=0

pick_port() {
  if [ -n "${SSH_PORT:-}" ]; then echo "$SSH_PORT"; return; fi
  local p
  for p in $(seq 2222 2299); do
    if ! (echo >"/dev/tcp/127.0.0.1/$p") 2>/dev/null; then echo "$p"; return; fi
  done
  die "no free SSH port in 2222-2299"
}

iptables_ensure() {
  local table=$1 chain=$2
  shift 2
  local spec=("$@")
  if ! sudo -n iptables -t "$table" -C "$chain" "${spec[@]}" 2>/dev/null; then
    sudo -n iptables -t "$table" -A "$chain" "${spec[@]}" \
      || die "failed to add iptables rule: $table $chain ${spec[*]}"
  fi
}

iptables_remove() {
  local table=$1 chain=$2
  shift 2
  local spec=("$@")
  if sudo -n iptables -t "$table" -C "$chain" "${spec[@]}" 2>/dev/null; then
    sudo -n iptables -t "$table" -D "$chain" "${spec[@]}" 2>/dev/null || true
  fi
}

setup_fc_network() {
  TAP="fctap$$"
  if [ "${#TAP}" -gt 15 ]; then
    die "tap name too long: $TAP (max 15 chars)"
  fi

  sudo -n ip tuntap add dev "$TAP" mode tap user "$(id -u)" \
    || die "ip tuntap add failed for $TAP (is the tun driver available?)"
  sudo -n ip addr add 172.16.0.1/30 dev "$TAP" \
    || die "failed to assign 172.16.0.1/30 to $TAP"
  sudo -n ip link set "$TAP" up \
    || die "failed to bring up $TAP"

  UPLINK=$(ip route show default | awk 'NR==1{print $5}')
  [ -n "$UPLINK" ] || die "cannot determine the default uplink interface"

  IP_FORWARD_SAVED=$(sysctl -n net.ipv4.ip_forward)
  if [ "$IP_FORWARD_SAVED" != "1" ]; then
    sudo -n sysctl -w net.ipv4.ip_forward=1 >/dev/null
    IP_FORWARD_CHANGED=1
  fi

  iptables_ensure nat POSTROUTING -s 172.16.0.0/30 -o "$UPLINK" -j MASQUERADE
  iptables_ensure filter FORWARD -i "$TAP" -o "$UPLINK" -j ACCEPT
  iptables_ensure filter FORWARD -i "$UPLINK" -o "$TAP" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
}

ensure_firecracker_bin() {
  if [ -n "${FIRECRACKER_BIN:-}" ]; then
    [ -x "$FIRECRACKER_BIN" ] || die "FIRECRACKER_BIN is not executable: $FIRECRACKER_BIN"
    return 0
  fi
  if command -v firecracker >/dev/null 2>&1; then
    FIRECRACKER_BIN=$(command -v firecracker)
    return 0
  fi

  local bin_dir="$CACHE_DIR/bin"
  local target="$bin_dir/firecracker"
  local version_file="$bin_dir/firecracker.version"
  mkdir -p "$bin_dir"

  if [ -x "$target" ] && [ "${HOMELAB_IT_REBUILD:-0}" != "1" ] \
    && [ "$(cat "$version_file" 2>/dev/null || true)" = "$FIRECRACKER_VERSION" ]; then
    FIRECRACKER_BIN=$target
    return 0
  fi

  log "Downloading Firecracker $FIRECRACKER_VERSION"
  local tmp tarball base released
  tmp=$(mktemp -d "$bin_dir/download.XXXXXX")
  tarball="firecracker-${FIRECRACKER_VERSION}-x86_64.tgz"
  base="https://github.com/firecracker-microvm/firecracker/releases/download/${FIRECRACKER_VERSION}"

  curl -fL --retry 3 --connect-timeout 15 -o "$tmp/$tarball" "$base/$tarball" \
    || die "failed to download $base/$tarball"
  curl -fL --retry 3 --connect-timeout 15 -o "$tmp/$tarball.sha256.txt" "$base/$tarball.sha256.txt" \
    || die "failed to download $base/$tarball.sha256.txt"
  ( cd "$tmp" && sha256sum -c "$tarball.sha256.txt" ) \
    || die "Firecracker checksum verification failed"

  tar -xzf "$tmp/$tarball" -C "$tmp" || die "failed to extract $tarball"
  released=$(find "$tmp" -type f -name "firecracker-${FIRECRACKER_VERSION}-x86_64" | head -n1)
  [ -n "$released" ] || die "firecracker binary not found inside $tarball"

  cp -f "$released" "$target.tmp"
  chmod 0755 "$target.tmp"
  mv -f "$target.tmp" "$target"
  printf '%s\n' "$FIRECRACKER_VERSION" > "$version_file.tmp"
  mv -f "$version_file.tmp" "$version_file"
  rm -rf "$tmp"
  FIRECRACKER_BIN=$target
}

ensure_firecracker_cache() {
  if [ "${HOMELAB_IT_REBUILD:-0}" != "1" ] \
    && [ -s "$FC_CACHE/vmlinux" ] \
    && [ -s "$FC_CACHE/initrd.img" ] \
    && [ -s "$FC_CACHE/rootfs.ext4" ]; then
    # Keep the shared cache immutable; each run boots a private clone.
    chmod 0444 "$FC_CACHE/rootfs.ext4" 2>/dev/null || true
    return 0
  fi

  log "Building Firecracker cache (kernel, initrd, rootfs)"
  mkdir -p "$FC_CACHE"
  FC_BUILD_DIR=$(mktemp -d "$FC_CACHE/build.XXXXXX")
  local b=$FC_BUILD_DIR

  qemu-img convert -O raw "$IMAGE" "$b/base.raw"
  sfdisk -J "$b/base.raw" > "$b/partitions.json"

  local start count
  read -r start count < <(python3 - "$b/partitions.json" <<'PY'
import json
import sys

table = json.load(open(sys.argv[1]))["partitiontable"]
parts = table["partitions"]
root = [p for p in parts if p.get("type", "").upper() == "4F68BCE3-E8CD-4DB1-96E7-FBCAF984B709"]
if not root:
    root = [max(parts, key=lambda p: p["size"])]
print(root[0]["start"], root[0]["size"])
PY
)
  if [ -z "${start:-}" ] || [ -z "${count:-}" ]; then
    die "could not locate the root partition"
  fi

  dd if="$b/base.raw" of="$b/rootfs.ext4" bs=512 skip="$start" count="$count" status=none
  rm -f "$b/base.raw"
  truncate -s 8G "$b/rootfs.ext4"
  e2fsck -fy "$b/rootfs.ext4" || true
  resize2fs "$b/rootfs.ext4"

  debugfs -R 'ls -l /boot' "$b/rootfs.ext4" > "$b/boot.ls" 2>/dev/null
  local vmlinuz initrd
  vmlinuz=$(awk '/vmlinuz-/{print $NF}' "$b/boot.ls" | head -n1)
  initrd=$(awk '/initrd.img-/{print $NF}' "$b/boot.ls" | head -n1)
  [ -n "$vmlinuz" ] || die "no vmlinuz-* found in /boot of the base image"
  [ -n "$initrd" ] || die "no initrd.img-* found in /boot of the base image"
  debugfs -R "dump /boot/$vmlinuz $b/vmlinuz" "$b/rootfs.ext4" >/dev/null 2>&1
  debugfs -R "dump /boot/$initrd $b/initrd.img" "$b/rootfs.ext4" >/dev/null 2>&1
  [ -s "$b/initrd.img" ] || die "failed to extract initrd from the base image"

  local extractor
  if [ -x "$FC_CACHE/extract-vmlinux" ]; then
    extractor="$FC_CACHE/extract-vmlinux"
  else
    extractor="$b/extract-vmlinux"
    curl -fL --retry 3 --connect-timeout 15 \
      -o "$extractor" \
      https://raw.githubusercontent.com/torvalds/linux/master/scripts/extract-vmlinux \
      || die "failed to download extract-vmlinux"
    chmod +x "$extractor"
  fi
  "$extractor" "$b/vmlinuz" > "$b/vmlinux" || die "failed to extract vmlinux"
  [ -s "$b/vmlinux" ] || die "extract-vmlinux produced an empty vmlinux"

  # The genericcloud fstab references the GPT EFI partition. A bare ext4
  # partition therefore drops into emergency mode unless fstab is patched.
  local fs_uuid
  fs_uuid=$(dumpe2fs -h "$b/rootfs.ext4" 2>/dev/null | awk '/Filesystem UUID:/{print $3; exit}')
  [ -n "$fs_uuid" ] || die "could not read the root filesystem UUID"
  debugfs -R "dump /etc/fstab $b/fstab.orig" "$b/rootfs.ext4" >/dev/null 2>&1
  [ -s "$b/fstab.orig" ] || die "failed to dump /etc/fstab from the base image"
  awk -v uuid="$fs_uuid" '
    $2 == "/boot/efi" { next }
    $2 == "/" {
      printf "UUID=%s / ext4 rw,discard,errors=remount-ro 0 1\n", uuid
      next
    }
    { print }
  ' "$b/fstab.orig" > "$b/fstab"
  debugfs -w -R 'rm /etc/fstab' "$b/rootfs.ext4" >/dev/null
  debugfs -w -R "write $b/fstab /etc/fstab" "$b/rootfs.ext4" >/dev/null

  local f
  for f in rootfs.ext4 vmlinux initrd.img; do
    mv -f "$b/$f" "$FC_CACHE/$f.tmp"
    mv -f "$FC_CACHE/$f.tmp" "$FC_CACHE/$f"
  done
  # The cached rootfs is a pristine template; never boot it directly.
  chmod 0444 "$FC_CACHE/rootfs.ext4"
  if [ -x "$b/extract-vmlinux" ]; then
    cp -f "$b/extract-vmlinux" "$FC_CACHE/extract-vmlinux.tmp"
    chmod +x "$FC_CACHE/extract-vmlinux.tmp"
    mv -f "$FC_CACHE/extract-vmlinux.tmp" "$FC_CACHE/extract-vmlinux"
  fi
  rm -rf "$b"
  FC_BUILD_DIR=""
}

cleanup() {
  local rc=$?
  local pid=""

  # Stop the in-VM webhook receiver before tearing the VM down.
  if [ -n "${ALERT_RECEIVER_PID:-}" ]; then
    ssh_vm "kill '$ALERT_RECEIVER_PID'" 2>/dev/null || true
    ALERT_RECEIVER_PID=""
  fi

  if [ "$BACKEND" = "qemu" ]; then
    if [ -f "$WORK/qemu.pid" ]; then
      pid=$(cat "$WORK/qemu.pid" 2>/dev/null || true)
    fi
    if [ -z "$pid" ]; then
      pid=$(pgrep -f "$WORK/disk.qcow2" 2>/dev/null | head -1 || true)
    fi
    if [ -n "$pid" ]; then
      kill "$pid" 2>/dev/null || true
      sleep 1
      kill -9 "$pid" 2>/dev/null || true
    fi
  else
    if [ -f "$WORK/firecracker.pid" ]; then
      pid=$(cat "$WORK/firecracker.pid" 2>/dev/null || true)
    fi
    if [ -z "$pid" ]; then pid=${FC_PID:-}; fi
    if [ -n "$pid" ]; then
      kill "$pid" 2>/dev/null || true
      sleep 1
      kill -9 "$pid" 2>/dev/null || true
    fi

    if [ -n "${TAP:-}" ] && [ -n "${UPLINK:-}" ]; then
      iptables_remove nat POSTROUTING -s 172.16.0.0/30 -o "$UPLINK" -j MASQUERADE
      iptables_remove filter FORWARD -i "$TAP" -o "$UPLINK" -j ACCEPT
      iptables_remove filter FORWARD -i "$UPLINK" -o "$TAP" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
    fi
    if [ -n "${TAP:-}" ]; then
      sudo -n ip link del "$TAP" 2>/dev/null || true
    fi
    if [ "${IP_FORWARD_CHANGED:-0}" = "1" ] && [ -n "${IP_FORWARD_SAVED:-}" ]; then
      sudo -n sysctl -w net.ipv4.ip_forward="$IP_FORWARD_SAVED" >/dev/null 2>&1 || true
    fi
  fi

  if [ -n "${FC_BUILD_DIR:-}" ]; then
    rm -rf "$FC_BUILD_DIR" 2>/dev/null || true
  fi

  if [ "$rc" -ne 0 ] || [ "${FAILED:-0}" -eq 1 ]; then
    mkdir -p "$CACHE_DIR/last-failure"
    cp -f "$WORK"/*.log "$CACHE_DIR/last-failure/" 2>/dev/null || true
    echo "logs copied to $CACHE_DIR/last-failure"
  fi
  if [ "${KEEP_VM:-0}" = "1" ]; then
    echo "KEEP_VM=1: leaving $WORK in place"
  else
    rm -rf "$WORK"
  fi
}
trap cleanup EXIT

log "Preparing base image"
if [ ! -f "$IMAGE" ]; then
  echo "downloading $IMAGE_URL"
  curl -fL --retry 3 --connect-timeout 15 -o "$IMAGE.part" "$IMAGE_URL"
  mv "$IMAGE.part" "$IMAGE"
fi

log "Creating SSH key and cloud-init metadata"
ssh-keygen -q -t ed25519 -N '' -f "$WORK/id_ed25519"

cat > "$WORK/user-data" <<EOF
#cloud-config
users:
  - name: ansible
    groups: sudo
    shell: /bin/bash
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys:
      - $(cat "$WORK/id_ed25519.pub")
ssh_pwauth: false
disable_root: true
package_update: false
package_upgrade: false
EOF

cat > "$WORK/meta-data" <<EOF
instance-id: homelab-it-$(date +%s)
local-hostname: homelab-it
EOF

if [ "$BACKEND" = "firecracker" ]; then
  ensure_firecracker_bin
  ensure_firecracker_cache

  log "Cloning pristine rootfs for this run"
  cp --reflink=auto --sparse=always "$FC_CACHE/rootfs.ext4" "$WORK/rootfs.ext4" \
    || die "failed to clone the Firecracker rootfs"
  chmod 0644 "$WORK/rootfs.ext4"

  log "Configuring Firecracker host networking"
  setup_fc_network

  VM_HOST=172.16.0.2
  VM_PORT=22

  cat > "$WORK/network-config" <<'EOF'
version: 2
ethernets:
  eth0:
    match: {name: "e*"}
    set-name: eth0
    dhcp4: false
    addresses: [172.16.0.2/30]
    routes: [{to: default, via: 172.16.0.1}]
    nameservers: {addresses: [1.1.1.1]}
EOF

  xorriso -as mkisofs -output "$WORK/seed.iso" -volid cidata -joliet -rock \
    "$WORK/user-data" "$WORK/meta-data" "$WORK/network-config" >/dev/null 2>&1

  cat > "$WORK/fc.json" <<EOF
{
  "boot-source": {
    "kernel_image_path": "$FC_CACHE/vmlinux",
    "initrd_path": "$FC_CACHE/initrd.img",
    "boot_args": "console=ttyS0 reboot=k panic=1 pci=off root=/dev/vda rw ds=nocloud"
  },
  "drives": [
    {"drive_id": "rootfs", "path_on_host": "$WORK/rootfs.ext4", "is_root_device": true, "is_read_only": false},
    {"drive_id": "seed", "path_on_host": "$WORK/seed.iso", "is_root_device": false, "is_read_only": true}
  ],
  "network-interfaces": [
    {"iface_id": "eth0", "host_dev_name": "$TAP", "guest_mac": "AA:FC:00:00:00:01"}
  ],
  "machine-config": {"vcpu_count": $VM_CPUS, "mem_size_mib": $VM_MEM, "smt": false}
}
EOF

  log "Booting Firecracker MicroVM (ssh $VM_HOST:$VM_PORT)"
  "$FIRECRACKER_BIN" --no-api --config-file "$WORK/fc.json" \
    --log-path "$WORK/fc.log" --level Info >"$WORK/serial.log" 2>&1 &
  FC_PID=$!
  echo "$FC_PID" > "$WORK/firecracker.pid"
else
  VM_HOST=127.0.0.1
  PORT=$(pick_port)
  VM_PORT=$PORT

  log "Creating qemu VM disk and seed"
  qemu-img create -q -f qcow2 -F qcow2 -b "$IMAGE" "$WORK/disk.qcow2" 8G
  xorriso -as mkisofs -output "$WORK/seed.iso" -volid cidata -joliet -rock \
    "$WORK/user-data" "$WORK/meta-data" >/dev/null 2>&1

  log "Booting qemu MicroVM (ssh $VM_HOST:$VM_PORT)"
  qemu-system-x86_64 \
    -machine q35,accel=kvm \
    -cpu host -smp "$VM_CPUS" -m "$VM_MEM" \
    -drive if=virtio,format=qcow2,file="$WORK/disk.qcow2" \
    -drive if=virtio,format=raw,file="$WORK/seed.iso" \
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:${PORT}-:22" \
    -device virtio-net-pci,netdev=net0 \
    -display none -serial "file:$WORK/serial.log" \
    -pidfile "$WORK/qemu.pid" -daemonize
fi

SSH_OPTS=(-o BatchMode=yes -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15 \
  -o ConnectionAttempts=3 -o ServerAliveInterval=10 -o ServerAliveCountMax=6 \
  -o LogLevel=ERROR -i "$WORK/id_ed25519")

ssh_vm() { ssh "${SSH_OPTS[@]}" -p "$VM_PORT" "$VM_USER@$VM_HOST" "$@"; }

ready=0
for _ in $(seq 1 90); do
  if ssh_vm true 2>/dev/null; then ready=1; break; fi
  sleep 2
done
if [ "$ready" -ne 1 ]; then
  echo "--- serial.log (tail) ---"
  tail -30 "$WORK/serial.log" || true
  die "VM did not become reachable over SSH"
fi

log "Waiting for cloud-init"
ssh_vm 'sudo cloud-init status --wait' || {
  echo "--- serial.log (tail) ---"
  tail -50 "$WORK/serial.log" || true
  die "cloud-init failed"
}

cat > "$WORK/inventory.yml" <<EOF
all:
  hosts:
    integration:
      ansible_host: $VM_HOST
      ansible_port: $VM_PORT
      ansible_user: $VM_USER
      ansible_ssh_private_key_file: $WORK/id_ed25519
      ansible_ssh_common_args: >-
        -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR
      ansible_python_interpreter: /usr/bin/python3
EOF

EXTRA_VARS=(-e "@$ANSIBLE_DIR/integration/vars.yml")

run_playbook() {
  local logfile=$1
  shift
  ( cd "$ANSIBLE_DIR" && ANSIBLE_HOST_KEY_CHECKING=False \
    ansible-playbook -i "$WORK/inventory.yml" "$@" "${EXTRA_VARS[@]}" ) \
    | tee "$logfile"
}

changed_of() {
  awk '/^integration[[:space:]]*:/ { line=$0 } END { if (line ~ /changed=/) { sub(/.*changed=/, "", line); sub(/[^0-9].*/, "", line); print line } else print 99 }' "$1"
}

assert_zero_changes() {
  local logfile=$1 label=$2 changed
  changed=$(changed_of "$logfile")
  if [ "$changed" -ne 0 ]; then
    echo "--- recap ($label) ---"
    grep -E '^integration[[:space:]]*:' "$logfile" || true
    FAILED=1
    die "$label is not idempotent: changed=$changed"
  fi
  echo "idempotent: $label changed=0"
}

assert_fresh_changes() {
  local logfile=$1 label=$2 changed
  changed=$(changed_of "$logfile")
  if [ "$changed" -eq 0 ] || [ "$changed" -eq 99 ]; then
    echo "--- recap ($label) ---"
    grep -E '^integration[[:space:]]*:' "$logfile" || true
    FAILED=1
    die "$label made no changes on a fresh VM (dirty cache or missing converge?)"
  fi
  echo "fresh VM: $label changed=$changed"
}

log "Converge #1: bootstrap"
run_playbook "$WORK/bootstrap-1.log" playbooks/bootstrap.yml
assert_fresh_changes "$WORK/bootstrap-1.log" "bootstrap"

log "Converge #1: deploy ($SCOPE)"
run_playbook "$WORK/deploy-$SCOPE-1.log" playbooks/deploy.yml --tags "$DEPLOY_TAGS"
assert_fresh_changes "$WORK/deploy-$SCOPE-1.log" "deploy ($SCOPE)"

assert_monitoring_containers() {
  local c status
  for c in monitoring-prometheus monitoring-grafana monitoring-loki \
    monitoring-alertmanager monitoring-node-exporter monitoring-cadvisor \
    monitoring-blackbox-exporter monitoring-tempo monitoring-alloy; do
    if ! ssh_vm "sudo docker inspect -f '{{.State.Status}}' '$c'" >/dev/null 2>&1; then
      FAILED=1
      echo "--- docker ps -a ---"
      ssh_vm 'sudo docker ps -a --format "{{.Names}} {{.Status}}"' || true
      die "monitoring container '$c' does not exist"
    fi
    status=$(ssh_vm "sudo docker inspect -f '{{.State.Status}}' '$c'")
    if [ "$status" != "running" ]; then
      FAILED=1
      echo "--- docker ps -a ---"
      ssh_vm 'sudo docker ps -a --format "{{.Names}} {{.Status}}"' || true
      echo "--- $c logs ---"
      ssh_vm "sudo docker logs --tail 40 '$c'" || true
      die "monitoring container '$c' is not running (status=$status)"
    fi
    echo "monitoring container running: $c"
  done
}

assert_monitoring_http() {
  local spec name url container
  for spec in \
    "grafana|http://127.0.0.1:3000/api/health" \
    "prometheus|http://127.0.0.1:9090/-/ready" \
    "loki|http://127.0.0.1:3100/ready" \
    "tempo|http://127.0.0.1:3200/ready" \
    "alloy|http://127.0.0.1:12345/-/ready" \
    "alertmanager|http://127.0.0.1:9093/-/ready" \
    "node-exporter|http://127.0.0.1:9100/metrics"; do
    name=${spec%%|*}
    url=${spec#*|}
    container="monitoring-$name"
    if ! ssh_vm "curl -fsS -m 10 --retry 24 --retry-delay 5 --retry-connrefused --retry-all-errors --max-time 10 -o /dev/null '$url'"; then
      FAILED=1
      echo "--- docker ps -a ---"
      ssh_vm 'sudo docker ps -a --format "{{.Names}} {{.Status}}"' || true
      echo "--- docker ps ports ---"
      ssh_vm 'sudo docker ps --format "{{.Names}} {{.Ports}}"' || true
      echo "--- docker port $container ---"
      ssh_vm "sudo docker port '$container'" || true
      echo "--- host listeners ---"
      ssh_vm 'sudo ss -ltnp' || true
      echo "--- $container logs ---"
      ssh_vm "sudo docker logs --tail 40 '$container'" || true
      die "monitoring endpoint $name did not answer ($url)"
    fi
    echo "monitoring endpoint OK: $name ($url)"
  done
}

assert_monitoring_rules() {
  local cmd
  for cmd in \
    "promtool check config /etc/prometheus/prometheus.yml" \
    "promtool check rules /etc/prometheus/rules.yml"; do
    if ! ssh_vm "sudo docker exec monitoring-prometheus $cmd"; then
      FAILED=1
      echo "--- monitoring-prometheus logs ---"
      ssh_vm 'sudo docker logs --tail 60 monitoring-prometheus' || true
      die "$cmd failed in monitoring-prometheus"
    fi
  done
  echo "promtool check config/rules OK"
}

assert_monitoring_queries() {
  local out count_sum
  for _ in $(seq 1 40); do
    out=$(ssh_vm "sudo docker exec monitoring-prometheus promtool query instant http://localhost:9090 'count(probe_success)'" 2>/dev/null || true)
    case "$out" in
      *"=> 0"|"") sleep 2 ;;
      *) break ;;
    esac
  done
  if ! printf '%s' "$out" | grep -Eq '=> [1-9][0-9]*'; then
    FAILED=1
    echo "--- probe count query ---"
    printf '%s\n' "$out" || true
    echo "--- prometheus targets ---"
    ssh_vm 'sudo docker exec monitoring-prometheus promtool query instant http://localhost:9090 "up"' || true
    die "Prometheus has no successful synthetic probe series"
  fi
  echo "Prometheus synthetic probes present: $out"

  count_sum=""
  for _ in $(seq 1 30); do
    count_sum=$(ssh_vm "sudo docker exec monitoring-prometheus promtool query instant http://localhost:9090 'sum(probe_success) - count(probe_success)'" 2>/dev/null || true)
    if printf '%s' "$count_sum" | grep -Eq '=> 0( |$)'; then
      break
    fi
    sleep 2
  done
  if ! printf '%s' "$count_sum" | grep -Eq '=> 0( |$)'; then
    FAILED=1
    echo "--- probe success equality ---"
    printf '%s\n' "$count_sum" || true
    echo "--- failing probes ---"
    ssh_vm 'sudo docker exec monitoring-prometheus promtool query instant http://localhost:9090 "probe_success == 0"' || true
    echo "--- blackbox logs ---"
    ssh_vm 'sudo docker logs --tail 60 monitoring-blackbox-exporter' || true
    die "one or more synthetic probes are failing (sum(probe_success) - count(probe_success) != 0)"
  fi
  echo "Prometheus all synthetic probes successful"
}

assert_loki_ingestion() {
  local out="" hit=0
  for _ in $(seq 1 30); do
    out=$(ssh_vm 'curl -fsS "http://127.0.0.1:3100/loki/api/v1/series?match[]=%7Bcontainer%3D~%22.%2B%22%7D"' 2>/dev/null || true)
    case "$out" in
      *'"data":['*)
        hit=1
        break
        ;;
    esac
    sleep 2
  done
  if [ "$hit" -ne 1 ]; then
    FAILED=1
    echo "--- loki series response ---"
    printf '%s\n' "$out" || true
    echo "--- monitoring-alloy logs ---"
    ssh_vm 'sudo docker logs --tail 60 monitoring-alloy' || true
    die "Loki has no container log series; Alloy -> Loki pipeline is broken"
  fi
  echo "Loki ingestion OK (Alloy -> Loki has container series)"
}

assert_tempo_trace() {
  local now start out="" hit=0
  now=$(date +%s%N)
  start=$((now - 1000000))
  ssh_vm 'cat > /tmp/otlp-trace.json' <<JSON
{"resourceSpans":[{"resource":{"attributes":[{"key":"service.name","value":{"stringValue":"integration-trace"}}]},"scopeSpans":[{"scope":{"name":"integration"},"spans":[{"traceId":"5b8efff798038103d269b633813fc60c","spanId":"eee19b7ec3c1b174","name":"integration-span","kind":1,"startTimeUnixNano":"$start","endTimeUnixNano":"$now","attributes":[]}]}]}]}
JSON
  if ! ssh_vm "curl -fsS -X POST -H 'Content-Type: application/json' --data-binary @/tmp/otlp-trace.json http://127.0.0.1:4318/v1/traces"; then
    FAILED=1
    echo "--- monitoring-alloy logs ---"
    ssh_vm 'sudo docker logs --tail 60 monitoring-alloy' || true
    die "failed to POST OTLP trace to Alloy on :4318"
  fi

  for _ in $(seq 1 30); do
    out=$(ssh_vm "curl -fsS -G --data-urlencode 'tags=service.name=integration-trace' http://127.0.0.1:3200/api/search" 2>/dev/null || true)
    case "$out" in
      *integration-trace*)
        hit=1
        break
        ;;
    esac
    sleep 2
  done
  if [ "$hit" -ne 1 ]; then
    FAILED=1
    echo "--- tempo search response ---"
    printf '%s\n' "$out" || true
    echo "--- monitoring-alloy logs ---"
    ssh_vm 'sudo docker logs --tail 60 monitoring-alloy' || true
    echo "--- monitoring-tempo logs ---"
    ssh_vm 'sudo docker logs --tail 60 monitoring-tempo' || true
    die "Tempo did not return the synthetic trace; Alloy -> Tempo pipeline is broken"
  fi
  echo "Tempo ingestion OK (Alloy -> Tempo returned integration-trace)"
}

assert_grafana_dashboard() {
  local query out hit
  for query in Homelab "Node USE" "Container USE"; do
    hit=0
    for _ in $(seq 1 30); do
      out=$(ssh_vm "curl -fsS -u 'admin:integration-grafana-password' --get --data-urlencode 'query=$query' 'http://127.0.0.1:3000/api/search'" 2>/dev/null || true)
      case "$out" in
        *"$query"*)
          hit=1
          break
          ;;
      esac
      sleep 1
    done
    if [ "$hit" -ne 1 ]; then
      FAILED=1
      echo "--- grafana search response ($query) ---"
      printf '%s\n' "$out" || true
      echo "--- monitoring-grafana logs ---"
      ssh_vm 'sudo docker logs --tail 80 monitoring-grafana' || true
      die "Grafana /api/search?query=$query returned no hit"
    fi
    echo "Grafana dashboard search hit: $query"
  done
}

stop_alert_receiver() {
  if [ -n "${ALERT_RECEIVER_PID:-}" ]; then
    ssh_vm "kill '$ALERT_RECEIVER_PID'" 2>/dev/null || true
    ALERT_RECEIVER_PID=""
  fi
}

assert_alertmanager_webhook() {
  ssh_vm 'cat > /tmp/alert-receiver.py' <<'PY'
import http.server
import socketserver


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get('Content-Length', 0))
        body = self.rfile.read(length)
        with open('/tmp/alert-delivery.json', 'ab') as handle:
            handle.write(body + b'\n')
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'ok')

    def log_message(self, *args):
        pass


with socketserver.TCPServer(('0.0.0.0', 9999), Handler) as httpd:
    httpd.serve_forever()
PY

  ssh_vm 'rm -f /tmp/alert-delivery.json /tmp/alert-receiver.log /tmp/alert-receiver.pid'
  # shellcheck disable=SC2016  # $! is expanded by the remote shell
  ALERT_RECEIVER_PID=$(ssh_vm 'nohup python3 /tmp/alert-receiver.py >/tmp/alert-receiver.log 2>&1 </dev/null & echo $!')

  local ready=0
  for _ in $(seq 1 15); do
    if ssh_vm 'ss -ltn 2>/dev/null | grep -q ":9999"'; then
      ready=1
      break
    fi
    sleep 1
  done
  if [ "$ready" -ne 1 ]; then
    FAILED=1
    echo "--- alert-receiver.log ---"
    ssh_vm 'cat /tmp/alert-receiver.log' || true
    stop_alert_receiver
    die "alert receiver did not start listening on :9999"
  fi

  local alert_json='[{"labels":{"alertname":"IntegrationTest","severity":"warning"}}]'
  if ! ssh_vm "curl -fsS -X POST -H 'Content-Type: application/json' -d '$alert_json' http://127.0.0.1:9093/api/v2/alerts"; then
    FAILED=1
    stop_alert_receiver
    die "failed to POST the IntegrationTest alert to Alertmanager"
  fi

  local delivered=0
  for _ in $(seq 1 30); do
    if ssh_vm 'grep -q IntegrationTest /tmp/alert-delivery.json' 2>/dev/null; then
      delivered=1
      break
    fi
    sleep 1
  done

  stop_alert_receiver

  if [ "$delivered" -ne 1 ]; then
    FAILED=1
    echo "--- alert-receiver.log ---"
    ssh_vm 'cat /tmp/alert-receiver.log' || true
    echo "--- monitoring-alertmanager logs ---"
    ssh_vm 'sudo docker logs --tail 80 monitoring-alertmanager' || true
    die "Alertmanager did not deliver IntegrationTest within 30s"
  fi
  echo "Alertmanager delivered IntegrationTest webhook"
  ssh_vm 'cat /tmp/alert-delivery.json' || true
}

log "Assertions"
ssh_vm 'systemctl is-active --quiet docker' || { FAILED=1; die "docker is not active"; }
ssh_vm 'sudo docker network inspect traefik >/dev/null' || { FAILED=1; die "traefik network missing"; }

if scope_has_traefik; then
  # shellcheck disable=SC2016  # the $(...) is evaluated on the remote host
  ssh_vm 'test "$(sudo docker inspect -f "{{.State.Status}}" traefik)" = running' \
    || { FAILED=1; ssh_vm 'sudo docker logs --tail 40 traefik' || true; die "traefik is not running"; }
  code=$(ssh_vm 'curl -s -m 5 -o /dev/null -w "%{http_code}" http://127.0.0.1/ || true')
  case "$code" in
    2*|3*|4*) echo "traefik HTTP status: $code" ;;
    *)
      FAILED=1
      echo "--- docker ps -a ---"
      ssh_vm 'sudo docker ps -a --format "{{.Names}} {{.Status}}"' || true
      echo "--- traefik logs ---"
      ssh_vm 'sudo docker logs --tail 60 traefik' || true
      die "traefik did not answer on :80 (status=${code:-none})"
      ;;
  esac
fi

if scope_has_monitoring; then
  # Nine containers (Grafana, Prometheus, Loki, Tempo, Alloy, exporters) need a
  # moment to finish first boot before HTTP readiness and rule assertions.
  sleep 15
  assert_monitoring_containers
  assert_monitoring_http
  assert_monitoring_rules
  assert_monitoring_queries
  assert_loki_ingestion
  assert_tempo_trace
  assert_grafana_dashboard
  assert_alertmanager_webhook
fi

log "Converge #2: bootstrap (idempotency)"
run_playbook "$WORK/bootstrap-2.log" playbooks/bootstrap.yml
assert_zero_changes "$WORK/bootstrap-2.log" "bootstrap"

log "Converge #2: deploy ($SCOPE) (idempotency)"
run_playbook "$WORK/deploy-$SCOPE-2.log" playbooks/deploy.yml --tags "$DEPLOY_TAGS"
assert_zero_changes "$WORK/deploy-$SCOPE-2.log" "deploy ($SCOPE)"

log "Integration PASSED"
