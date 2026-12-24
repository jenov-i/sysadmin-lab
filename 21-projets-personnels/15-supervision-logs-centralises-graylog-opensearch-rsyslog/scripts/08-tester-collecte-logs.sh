#!/usr/bin/env bash
# VM srv-test : envoie un journal de test puis rappelle les requêtes de validation.
# À utiliser uniquement dans le laboratoire isolé 192.168.20.0/24.
set -euo pipefail

echo "[1/3] Message de test envoyé par rsyslog :"
logger -t graylog-test -p user.notice "test de collecte vers Graylog $(date -Is)"
systemctl is-active rsyslog

cat <<'MSG'

[2/3] Pour générer un échec d'authentification SSH, depuis une autre machine du labo :
      ssh test@192.168.20.20     (saisir volontairement un mauvais mot de passe)

[3/3] Requêtes à saisir dans Graylog > Search (stream Linux Stream) :
      source:srv\-test
      message:Failed password AND application_name:sshd
      message:Failed password AND application_name:sshd AND source:srv\-test
      message:"192.168.20.1"
MSG
