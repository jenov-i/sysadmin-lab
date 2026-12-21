#!/bin/bash
# Démarre la VM QEMU/KVM pfSense CE 2.7.2 du lab (3 NICs WAN, LAN et DMZ).
# Usage : 01-demarrer-vm-pfsense.sh [disk|iso]
#   disk : démarre le disque qcow2 installé (défaut)
#   iso  : démarre en bootant sur l'ISO d'installation (premier boot)
set -euo pipefail

MODE="${1:-disk}"
RACINE="$(cd "$(dirname "$0")/../../.." && pwd)"
DIR="$RACINE/lab/vms/pfsense-fw"
ISO="${PFSENSE_ISO:-/home/jenos/Documents/ISO/pfSense-CE-2.7.2-RELEASE-amd64.iso}"

mkdir -p "$DIR"
if [ -f "$DIR/qemu.pid" ] && kill -0 "$(cat "$DIR/qemu.pid")" 2>/dev/null; then
  echo "VM pfSense déjà démarrée (PID $(cat "$DIR/qemu.pid"))." >&2
  exit 1
fi
if [ ! -f "$DIR/disk.qcow2" ]; then
  qemu-img create -f qcow2 "$DIR/disk.qcow2" 20G >/dev/null
fi
rm -f "$DIR/monitor.sock"

ARGS=(
  -name pfsense-fw -m 2048 -smp 2 -enable-kvm -cpu host
  -drive "file=$DIR/disk.qcow2,if=none,id=disk0,format=qcow2"
  -device ahci,id=ahci -device ide-hd,drive=disk0,bus=ahci.0
  -netdev user,id=wan -device virtio-net-pci,netdev=wan,mac=52:54:00:15:10:01
  -netdev user,id=lan,net=10.10.0.0/24,hostfwd=tcp:127.0.0.1:8443-10.10.0.1:443,hostfwd=tcp:127.0.0.1:8080-10.10.0.1:80,hostfwd=tcp:127.0.0.1:2222-10.10.0.1:22
  -device virtio-net-pci,netdev=lan,mac=52:54:00:15:10:02
  -netdev user,id=dmz,net=10.20.0.0/24 -device virtio-net-pci,netdev=dmz,mac=52:54:00:15:10:03
  -vga std -display none
  -monitor "unix:$DIR/monitor.sock,server=on,wait=off"
  -serial "file:$DIR/console.log"
  -pidfile "$DIR/qemu.pid"
)

if [ "$MODE" = "iso" ]; then
  ARGS+=(-boot order=d -drive "file=$ISO,media=cdrom,readonly=on")
fi

qemu-system-x86_64 "${ARGS[@]}" -daemonize
echo "VM pfSense démarrée (mode=$MODE, PID $(cat "$DIR/qemu.pid"))"
