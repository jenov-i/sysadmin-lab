#!/bin/bash
# ============================================================
# 06 — Test manuel du script de notification Telegram
# Vérifie les droits du fichier de configuration sans afficher
# son contenu, exécute le script en tant que nagios puis lit
# les dernières lignes du journal.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

CONF="/usr/local/nagios/etc/telegram.conf"
SCRIPT="/usr/local/nagios/libexec/notify_telegram.sh"
LOG="/usr/local/nagios/var/telegram.log"

if [[ ! -r "$CONF" ]]; then
    echo "Configuration absente : $CONF" >&2
    echo "Copier configs/telegram.conf.exemple, renseigner le jeton et le chat_id," >&2
    echo "puis appliquer chown nagios:nagios et chmod 600." >&2
    exit 1
fi

PERM="$(stat -c '%a %U:%G' "$CONF")"
if [[ "$PERM" != "600 nagios:nagios" ]]; then
    echo "Droits inattendus sur $CONF : $PERM (attendu 600 nagios:nagios)." >&2
    exit 1
fi

if grep -q '<jeton fourni par BotFather>' "$CONF"; then
    echo "Le fichier de configuration contient encore le modèle non renseigné." >&2
    exit 1
fi

echo "== Exécution du test manuel =="
sudo -u nagios "$SCRIPT" SERVICE PROBLEM srv-linux CRITICAL 192.168.99.20 "Test manuel du script" "$(date '+%Y-%m-%d %H:%M:%S')" HTTP || true

echo "== Journal Telegram =="
tail -n 5 "$LOG"
