#!/bin/bash
# 02-configurer-client-borg.sh — configure un client de sauvegarde.
#
# A executer en root sur chaque client (lab-linux-02 / lab-linux-03) :
#   sudo bash 02-configurer-client-borg.sh lab-linux-02
#
# Paramètres :
#   $1 = nom du dépôt (par défaut : nom d'hôte court)
#   $2 = serveur Borg (par défaut : 192.168.99.11)
#
# La phrase secrète est générée aléatoirement dans /etc/borg/passphrase
# (600 root) : elle n'est jamais écrite dans le dépôt Git.

set -euo pipefail

REPO_NAME="${1:-$(hostname -s)}"
SERVEUR="${2:-192.168.99.11}"

echo "== Installation de borgbackup =="
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq borgbackup

echo "== Clé SSH dédiée =="
test -f /root/.ssh/id_ed25519_borg || \
    ssh-keygen -t ed25519 -N "" -C "borg-client-${REPO_NAME}" -f /root/.ssh/id_ed25519_borg

echo "== Phrase secrète locale =="
install -d -m 700 /etc/borg
if [ ! -s /etc/borg/passphrase ]; then
    head -c 32 /dev/urandom | base64 | tr -d '\n' > /etc/borg/passphrase
    chmod 600 /etc/borg/passphrase
fi

echo "== Fichier d'environnement =="
cat > /etc/borg/borg.env <<EOF
export BORG_REPO="ssh://borg@${SERVEUR}/srv/backup/${REPO_NAME}"
export BORG_RSH="ssh -i /root/.ssh/id_ed25519_borg -o StrictHostKeyChecking=accept-new"
export BORG_PASSCOMMAND="cat /etc/borg/passphrase"
EOF
chmod 600 /etc/borg/borg.env

echo
echo "Clé publique du client à autoriser sur le serveur :"
cat /root/.ssh/id_ed25519_borg.pub
echo
echo "Puis initialiser le dépôt :"
echo "  source /etc/borg/borg.env && borg init --encryption=repokey-blake2"
