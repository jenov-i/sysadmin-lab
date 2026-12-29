#!/bin/bash
# 01-installer-outils.sh — installe auditd, sshpass et sigma-cli sur lab-linux-04.
# Objectif : disposer de logs réels (auth.log, syslog, audit.log) et de la
# chaîne Sigma (sigma-cli 4.x + backends Splunk et Elasticsearch) pour le projet 11-512.
#
# Note : Ubuntu 22.04 fournit Python 3.10 ; sigma-cli 4.x exige Python >= 3.11.
# On installe donc Python 3.12 dans l'espace utilisateur avec uv, puis un venv
# dédié /home/test/sigma-venv (déjà constaté lors du premier essai avec pip
# système : sigma-cli 3.1.0 seulement, sans la commande `sigma match`).
set -uo pipefail

echo "== Installation des outils Sigma et collecte de logs · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr) · $(lsb_release -ds 2>/dev/null || grep PRETTY /etc/os-release | cut -d= -f2)"
echo

echo "-- 1. État avant installation --"
for p in auditd sigma sshpass python3; do
  printf '  %-10s : %s\n' "$p" "$(dpkg-query -W -f='${Status} ${Version}' "$p" 2>/dev/null || echo 'absent')"
done
echo "  python système : $(python3 --version 2>&1) (sigma-cli 4.x exige >= 3.11)"
/home/test/sigma-venv/bin/sigma version 2>/dev/null | sed 's/^/  sigma : /' || echo "  sigma-cli : absent"
echo

echo "-- 2. Installation des paquets système --"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq 2>&1 | tail -2 | sed 's/^/  apt update : /'
apt-get install -y -qq auditd sshpass python3-venv python3-pip curl 2>&1 | tail -4 | sed 's/^/  /'
echo "  code apt : $?"
for p in auditd sshpass python3-pip python3-venv; do
  printf '  %-12s : %s\n' "$p" "$(dpkg-query -W -f='${Version}' "$p" 2>/dev/null || echo 'absent')"
done
echo

echo "-- 3. Python 3.12 + environnement Sigma 4.x --"
if [ ! -x /home/test/.local/bin/uv ]; then
  echo "  uv absent : installation dans /home/test/.local/bin"
  runuser -u test -- env HOME=/home/test bash -c 'curl -LsSf https://astral.sh/uv/install.sh | sh' 2>&1 | tail -2 | sed 's/^/  /'
else
  echo "  uv présent : $(/home/test/.local/bin/uv --version 2>&1)"
fi
if [ ! -x /home/test/sigma-venv/bin/sigma ] || ! /home/test/sigma-venv/bin/sigma match --help >/dev/null 2>&1; then
  echo "  création du venv Python 3.12 (/home/test/sigma-venv)"
  runuser -u test -- env HOME=/home/test /home/test/.local/bin/uv venv --python 3.12 --clear /home/test/sigma-venv 2>&1 | tail -3 | sed 's/^/  /'
  runuser -u test -- env HOME=/home/test /home/test/.local/bin/uv pip install --python /home/test/sigma-venv/bin/python \
    sigma-cli pySigma-backend-splunk pySigma-backend-elasticsearch 2>&1 | tail -5 | sed 's/^/  /'
fi
/home/test/sigma-venv/bin/sigma version 2>&1 | head -2 | sed 's/^/  /'
echo "  Python du venv : $(/home/test/sigma-venv/bin/python --version 2>&1)"
echo "  paquets Python :"
/home/test/.local/bin/uv pip list --python /home/test/sigma-venv/bin/python 2>/dev/null | grep -iE '^(sigma|pySigma|pysigma)' | awk '{print "    "$1"=="$2}'
echo "  cibles de conversion disponibles :"
/home/test/sigma-venv/bin/sigma list targets 2>&1 | sed 's/^/    /'
echo

echo "-- 4. État auditd et préparation des journaux --"
systemctl is-active auditd 2>/dev/null | sed 's/^/  auditd actif : /' || true
ls -l /etc/audit/rules.d /var/log/audit 2>&1 | sed 's/^/  /'
echo "  sshd actif : $(systemctl is-active ssh 2>/dev/null || systemctl is-active sshd 2>/dev/null)"
echo "  rsyslog actif : $(systemctl is-active rsyslog 2>/dev/null)"
echo
echo "== Fin de l'installation · $(date -Is) =="
