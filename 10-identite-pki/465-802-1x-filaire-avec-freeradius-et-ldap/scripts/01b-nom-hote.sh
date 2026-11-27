#!/bin/bash
# 01b — le preseed n'applique pas le nom d'hôte : on le pose après coup.
set -euo pipefail

echo "=== Avant ==="
hostname
grep -n '127.0.1.1' /etc/hosts | sed 's/^/  /'

echo
echo "=== Correction ==="
hostnamectl set-hostname srv-dot1x
sed -i 's/^127\.0\.1\.1.*/127.0.1.1\tsrv-dot1x.lab.local srv-dot1x/' /etc/hosts

echo
echo "=== Après ==="
hostname
hostname -f
grep -n '127.0.1.1' /etc/hosts | sed 's/^/  /'
