#!/bin/bash
# borg-backup.sh — sauvegarde chiffrée et dédupliquée vers le serveur Borg.
#
# Executé par borg-backup.service (systemd, root). Lit la configuration dans
# /etc/borg/borg.env (hors dépôt) : BORG_REPO, BORG_RSH, BORG_PASSCOMMAND.
#
# Archives conservées : 7 quotidiennes, 4 hebdomadaires, 6 mensuelles.

set -euo pipefail

# shellcheck source=/dev/null
source /etc/borg/borg.env

HOST="$(hostname -s)"
ARCHIVE="auto-${HOST}-$(date +%Y-%m-%dT%H-%M-%S)"

echo "[$(date -Iseconds)] Début de la sauvegarde vers ${BORG_REPO}"

borg create \
    --stats \
    --compression zstd,6 \
    --exclude '/var/cache' \
    --exclude '/var/tmp' \
    --exclude '/tmp' \
    --exclude '/proc' \
    --exclude '/sys' \
    --exclude '/dev' \
    --exclude '/run' \
    --exclude '/srv/data/app/*.tmp' \
    "::${ARCHIVE}" \
    /etc /srv/data

echo "[$(date -Iseconds)] Rétention"
borg prune \
    --list \
    --keep-daily=7 \
    --keep-weekly=4 \
    --keep-monthly=6 \
    --glob-archives 'auto-*'

borg compact

echo "[$(date -Iseconds)] Sauvegarde terminée : ${ARCHIVE}"
