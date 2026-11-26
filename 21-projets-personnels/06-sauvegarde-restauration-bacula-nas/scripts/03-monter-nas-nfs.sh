#!/usr/bin/env bash
# 03-monter-nas-nfs.sh — monte le partage NFS du NAS sur bacula-server.
# Synthèse du mémoire (p. 33 et 48). Aucun secret n'est manipulé ici.
set -euo pipefail

NAS_HOST="192.168.20.20"
NAS_EXPORT="/srv/dev-disk-by-label-bacula-data/backups"
MOUNT_POINT="/mnt/nas-backups"
FSTAB_LINE="${NAS_HOST}:${NAS_EXPORT}  ${MOUNT_POINT}  nfs  rw,sync,hard,intr,timeo=14,_netdev  0  0"

if [[ ${EUID} -ne 0 ]]; then
  echo "Exécuter avec sudo." >&2
  exit 1
fi

apt install -y nfs-common
mkdir -p "${MOUNT_POINT}"

echo "Test de montage manuel :"
mount -t nfs -o rw,sync "${NAS_HOST}:${NAS_EXPORT}" "${MOUNT_POINT}"
df -h "${MOUNT_POINT}"

if ! grep -qF "${MOUNT_POINT}" /etc/fstab; then
  echo "Ajout de la ligne dans /etc/fstab"
  cp /etc/fstab "/etc/fstab.bak.$(date +%Y%m%d%H%M%S)"
  printf '%s\n' "${FSTAB_LINE}" >> /etc/fstab
fi

echo "Validation fstab : sudo mount -a"
mount -a
mount | grep nas-backups || true
df -h "${MOUNT_POINT}"
