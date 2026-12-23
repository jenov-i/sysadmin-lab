#!/bin/bash
# ============================================================
# 04 — Installation d'Asterisk 20 LTS (asterisk-server 192.168.50.30)
# Reprend le TP6 du guide (p. 37–38). Compilation depuis les sources
# officielles ; durée annoncée par le guide : 10 à 20 minutes.
# ============================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être lancé avec sudo." >&2
    exit 1
fi

CONFIG_DIR="$(cd "$(dirname "$0")/../configs" && pwd)"

echo "== Installation des dépendances de compilation =="
apt update
apt install -y build-essential libssl-dev libncurses5-dev \
    libnewt-dev libxml2-dev libsqlite3-dev uuid-dev libjansson-dev \
    libedit-dev wget git curl

echo "== Téléchargement d'Asterisk 20 LTS =="
cd /usr/src
wget -q https://downloads.asterisk.org/pub/telephony/asterisk/asterisk-20-current.tar.gz
tar xzf asterisk-20-current.tar.gz
cd asterisk-20*/

echo "== Installation des prérequis et configuration =="
bash contrib/scripts/install_prereq install
./configure --with-jansson-bundled

echo "== Sélection des modules (interface ncurses interactive) =="
echo "Activer CORE-SOUNDS-FR-GSM et codec_opus si disponible, puis quitter."
make menuselect

echo "== Compilation et installation (10–20 minutes selon le CPU) =="
make -j"$(nproc)"
make install
make samples
make config
ldconfig

echo "== Compte système et permissions =="
id asterisk >/dev/null 2>&1 || \
    adduser --system --group --home /var/lib/asterisk --no-create-home asterisk
usermod -a -G audio,dialout asterisk
chown -R asterisk:asterisk /etc/asterisk /var/lib/asterisk /var/log/asterisk /var/spool/asterisk

echo "== Déploiement des configurations extraites (placeholders à remplacer) =="
for pair in \
    "asterisk-pjsip.conf:pjsip.conf" \
    "asterisk-extensions.conf:extensions.conf" \
    "asterisk-voicemail.conf:voicemail.conf" \
    "asterisk-confbridge.conf:confbridge.conf"
do
    src="${pair%%:*}"
    dst="/etc/asterisk/${pair##*:}"
    if [[ -f "$dst" ]]; then
        cp -a "$dst" "${dst}.bak.$(date +%s)"
    fi
    install -m 640 -o asterisk -g asterisk "$CONFIG_DIR/$src" "$dst"
done

echo "== Démarrage du service =="
systemctl enable --now asterisk
systemctl --no-pager --full status asterisk | head -20

cat <<'MSG'

Configurations déployées avec des placeholders :
  <MOT_DE_PASSE_1000>, <MOT_DE_PASSE_2000> dans pjsip.conf
  <PIN_1000>, <PIN_2000> dans voicemail.conf
  <PIN_CONFERENCE> dans extensions.conf
Remplacer ces valeurs avant tout enregistrement de client et recharger :
  asterisk -rx "module reload res_pjsip"
  asterisk -rx "dialplan reload"
  asterisk -rx "voicemail reload"
MSG
