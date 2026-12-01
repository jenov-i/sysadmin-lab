#!/bin/bash
# 01-installer-serveur-borg.sh — prépare le serveur de sauvegarde (lab-linux-01).
#
# A executer en root sur le serveur :
#   sudo bash 01-installer-serveur-borg.sh
#
# Crée l'utilisateur système `borg`, le répertoire /srv/backup et installe
# BorgBackup. Les clés des clients sont ajoutées ensuite dans
# /home/borg/.ssh/authorized_keys avec une commande forcée « borg serve ».

set -euo pipefail

echo "== Installation de borgbackup =="
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq borgbackup

echo "== Utilisateur borg =="
if ! id borg >/dev/null 2>&1; then
    useradd -m -s /bin/bash borg
fi

echo "== Répertoire de stockage =="
install -d -o borg -g borg -m 750 /srv/backup
install -d -o borg -g borg -m 700 /home/borg/.ssh

echo "== Emplacement des clés autorisées =="
echo "Ajoutez dans /home/borg/.ssh/authorized_keys, pour chaque client :"
echo '  command="borg serve --restrict-to-path /srv/backup",restrict ssh-ed25519 AAAA... client'
echo
echo "Serveur prêt : /srv/backup appartient à borg, BorgBackup $(borg --version)."
