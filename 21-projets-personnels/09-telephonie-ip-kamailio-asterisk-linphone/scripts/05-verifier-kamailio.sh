#!/bin/bash
# ============================================================
# 05 — Vérification de Kamailio (kamailio-server 192.168.50.20)
# Contrôle la configuration, le service, l'écoute 5060, les
# enregistrements et les statistiques (guide p. 23–26).
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

echo "== Version et validation de la configuration =="
kamailio -v | head -3
kamailio -c -f /etc/kamailio/kamailio.cfg

echo "== Service et écoute SIP =="
systemctl is-active kamailio
systemctl is-enabled kamailio
ss -tulnp | grep -E ':5060\b' || echo "Aucune écoute sur 5060"

echo "== Enregistrements et statistiques =="
kamctl ul show || true
kamctl stats || true
kamcmd core.info || true
kamcmd ul.dump || true
kamcmd stats.get_statistics all || true

echo "== Journaux récents =="
journalctl -u kamailio -n 30 --no-pager || true

echo "== Outils de capture (sngrep) =="
if command -v sngrep >/dev/null 2>&1; then
    echo "sngrep installé : lancer 'sudo sngrep' pour le trafic temps réel."
else
    echo "sngrep absent : 'sudo apt install -y sngrep'."
fi
