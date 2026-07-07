#!/bin/bash
# 03-tester-restauration.sh — restaure une archive et vérifie son intégrité.
#
# A executer en root sur un client :
#   sudo bash 03-tester-restauration.sh [archive]
#
# Sans argument, restaure la dernière archive. Compare ensuite l'arborescence
# restaurée à la source par `diff -r` et par empreintes SHA-256.

set -euo pipefail

# shellcheck source=/dev/null
source /etc/borg/borg.env

ARCHIVE="${1:-$(borg list --last 1 --format '{archive}{NL}')}"
CIBLE="/tmp/restauration-borg"

echo "== Archive restaurée : ${ARCHIVE} =="
rm -rf "$CIBLE"
mkdir -p "$CIBLE"
cd "$CIBLE"
borg extract "::${ARCHIVE}"

echo "== Comparaison de l'arborescence =="
if diff -r /srv/data "$CIBLE/srv/data"; then
    echo "OK : aucune différence sur /srv/data"
else
    echo "ECHEC : différences détectées" >&2
    exit 1
fi

echo "== Empreintes SHA-256 des fichiers =="
( cd /srv/data && find . -type f -print0 | sort -z | xargs -0 sha256sum ) > /tmp/empreintes-source.txt
( cd "$CIBLE/srv/data" && find . -type f -print0 | sort -z | xargs -0 sha256sum ) > /tmp/empreintes-restaurees.txt
if diff -u /tmp/empreintes-source.txt /tmp/empreintes-restaurees.txt; then
    echo "OK : toutes les empreintes correspondent"
else
    echo "ECHEC : empreintes divergentes" >&2
    exit 1
fi

echo "Restauration vérifiée dans ${CIBLE}."
