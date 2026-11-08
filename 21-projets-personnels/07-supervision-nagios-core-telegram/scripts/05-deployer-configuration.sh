#!/bin/bash
# ============================================================
# 05 — Déploiement de la configuration de supervision
# Copie les fichiers de configs/ dans le répertoire dédié,
# active cfg_dir, désactive localhost.cfg et valide avec nagios -v.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

CONFIG_DIR="$(cd "$(dirname "$0")/../configs" && pwd)"
SERVERS="/usr/local/nagios/etc/servers"
NAGIOS_CFG="/usr/local/nagios/etc/nagios.cfg"

echo "== Sauvegarde et répertoire dédié =="
if [[ ! -f "${NAGIOS_CFG}.orig" ]]; then
    cp -p "$NAGIOS_CFG" "${NAGIOS_CFG}.orig"
fi
mkdir -p "$SERVERS"

for fichier in commands-m1.cfg contacts-m1.cfg templates-m1.cfg hosts-m1.cfg services-m1.cfg; do
    install -m 640 -o nagios -g nagios "$CONFIG_DIR/$fichier" "$SERVERS/$fichier"
done

echo "== Script de notification =="
install -m 750 -o nagios -g nagios "$CONFIG_DIR/notify_telegram.sh" /usr/local/nagios/libexec/notify_telegram.sh
touch /usr/local/nagios/var/telegram.log
chown nagios:nagios /usr/local/nagios/var/telegram.log
chmod 640 /usr/local/nagios/var/telegram.log

echo "== Activation de cfg_dir et désactivation de localhost.cfg =="
sed -i 's|^#cfg_dir=/usr/local/nagios/etc/servers|cfg_dir=/usr/local/nagios/etc/servers|' "$NAGIOS_CFG"
sed -i 's|^cfg_file=/usr/local/nagios/etc/objects/localhost.cfg|#&|' "$NAGIOS_CFG"
grep -nE '^#?cfg_(dir|file)=.*(servers|localhost)' "$NAGIOS_CFG"

chown -R nagios:nagios /usr/local/nagios/etc/servers

echo "== Validation avant redémarrage =="
/usr/local/nagios/bin/nagios -v /usr/local/nagios/etc/nagios.cfg
systemctl restart nagios
systemctl is-active nagios

echo "Penser à créer /usr/local/nagios/etc/telegram.conf (600, nagios:nagios)"
echo "à partir de configs/telegram.conf.exemple avant le premier test Telegram."
