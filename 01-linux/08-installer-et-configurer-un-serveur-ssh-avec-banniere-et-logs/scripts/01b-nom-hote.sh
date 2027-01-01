#!/bin/bash
# 01b — Corrige le nom d'hôte : le preseed est lu après netcfg.
set -uo pipefail

echo "=== Avant ==="
hostnamectl --static
grep -n '127' /etc/hosts || true

if [ "$(hostnamectl --static)" != "srv-ssh" ]; then
  hostnamectl set-hostname srv-ssh
  if grep -q '^127\.0\.1\.1' /etc/hosts; then
    sed -i 's/^127\.0\.1\.1.*/127.0.1.1\tsrv-ssh/' /etc/hosts
  else
    printf '127.0.1.1\tsrv-ssh\n' >> /etc/hosts
  fi
fi

echo
echo "=== Après ==="
echo "hostname    : $(hostname)"
echo "hostname -f : $(hostname -f 2>&1)"
echo "statique    : $(hostnamectl --static)"
grep -n '127' /etc/hosts || true
