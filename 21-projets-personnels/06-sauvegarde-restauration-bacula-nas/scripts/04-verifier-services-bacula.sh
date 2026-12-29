#!/usr/bin/env bash
# 04-verifier-services-bacula.sh — contrôles de santé Bacula et connectivité.
# Synthèse du mémoire (p. 47, 50-52). Lecture seule.
set -euo pipefail

echo "=== Syntaxe des fichiers de configuration ==="
bacula-dir -tc /etc/bacula/bacula-dir.conf
bacula-sd  -tc /etc/bacula/bacula-sd.conf
bacula-fd  -tc /etc/bacula/bacula-fd.conf

echo "=== Services ==="
systemctl status bacula-director --no-pager || true
systemctl status bacula-sd --no-pager || true
systemctl status bacula-fd --no-pager || true

echo "=== Ports en écoute ==="
ss -tlnp | grep -E '9101|9102|9103' || true

echo "=== Console Bacula : état Director, client et stockage ==="
if command -v bconsole >/dev/null 2>&1; then
  bconsole -c /etc/bacula/bconsole.conf <<'CMDS' || true
status dir
status client=client-server-fd
status storage=nas-storage
list jobs
list volumes
quit
CMDS
fi

echo "=== Dernières lignes du journal ==="
tail -n 20 /var/log/bacula/bacula.log 2>/dev/null || true
