#!/usr/bin/env bash
# VM client-srv (Site A) : génère des journaux de test et vérifie la chaîne Filebeat.
# Source : mémoire ESGAE 2025-2026, pages 50-52 et 62-63 (figures 18 à 21, captures 14 à 17).
set -euo pipefail

logger -t beats-test -p user.notice "test filebeat vers Graylog $(date -Is)"
echo "$(date -Is) beats-test test filebeat vers Graylog" | sudo tee -a /var/log/syslog >/dev/null

sleep 2
sudo systemctl status --no-pager filebeat
sudo filebeat test output

cat <<'MSG'
Requêtes à saisir dans Graylog > Search :
  filebeat_site:site\-A     (valeur visible dans la capture 17, 9 résultats à 17:31:18)
  site:site-A               (formulation du texte du mémoire, page 52)
Depuis winserv25 (Site B) :
  site:site-B
  EventID:4624              (connexions réussies)
  EventID:4625              (échecs de connexion)
MSG
