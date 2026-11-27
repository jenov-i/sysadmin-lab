#!/bin/bash
# 02-installer-wazuh-serveur.sh — Wazuh 4.14 all-in-one sur lab-linux-02.
# Installe l'indexer, le manager et le dashboard sur le port 8443.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

echo "== Préparation de l'assistant Wazuh 4.14 =="
systemctl stop unattended-upgrades apt-daily.timer apt-daily-upgrade.timer apt-daily.service apt-daily-upgrade.service 2>/dev/null || true
systemctl disable unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null || true
apt-get update -qq
apt-get install -y -qq curl gnupg ca-certificates
cd /tmp
curl -sO https://packages.wazuh.com/4.14/wazuh-install.sh
chmod +x wazuh-install.sh
grep -m2 -E '^readonly wazuh_(major|version)=' wazuh-install.sh || true

# Le disque du laboratoire (28 Go, ~14 Go libres) ne permet pas le miroir local
# des détections de vulnérabilités (~19 Go dans /var/ossec/queue/indexer/db).
# On désactive donc le module vulnerability-detection et le connecteur indexer
# du manager juste avant son démarrage, sans toucher au flux alertes ->
# Filebeat -> Wazuh indexer.
python3 - <<'PY'
p = '/tmp/wazuh-install.sh'
s = open(p).read()
needle = '    common_logger "Wazuh manager vulnerability detection configuration finished."'
if 'SOC-DEMO-11-538-DISABLE-VD' not in s:
    patch = (
        '    # SOC-DEMO-11-538-DISABLE-VD : disque du lab trop petit pour le miroir VD\n'
        "    sed -i '/<vulnerability-detection>/,/<\\/vulnerability-detection>/ s|<enabled>yes</enabled>|<enabled>no</enabled>|' /var/ossec/etc/ossec.conf\n"
        "    sed -i '/<indexer>/,/<\\/indexer>/ s|<enabled>yes</enabled>|<enabled>no</enabled>|' /var/ossec/etc/ossec.conf\n"
        + needle
    )
    assert needle in s, 'ancre manager_configure introuvable'
    s = s.replace(needle, patch, 1)
    open(p, 'w').write(s)
    print('  patch SOC-DEMO-11-538-DISABLE-VD appliqué à wazuh-install.sh')
else:
    print('  patch SOC-DEMO-11-538-DISABLE-VD déjà présent')
PY
grep -n "SOC-DEMO-11-538-DISABLE-VD" wazuh-install.sh | head -2 || true

# Nettoyage des processus Wazuh/Filebeat résiduels d'une tentative précédente
# (un rollback peut laisser des daemons orphelins qui gardent les ports 1515/55000).
pkill -9 -f '/var/os[s]ec/' 2>/dev/null || true
pkill -9 -x filebeat 2>/dev/null || true
sleep 1
if ss -ltn 2>/dev/null | grep -qE ':(1514|1515|55000|9200|8443)\b'; then
  echo "ERREUR : ports Wazuh encore occupés" >&2
  ss -ltnp | grep -E ':(1514|1515|55000|9200|8443)\b' >&2 || true
  exit 1
fi
echo "  ports Wazuh libres"

echo
echo "== Installation all-in-one (indexer + manager + dashboard, port 8443) =="
bash wazuh-install.sh -a -p 8443 > /tmp/wazuh-install-raw.log 2>&1
echo "code de sortie de l'assistant : $?"

echo
echo "== Extrait de l'installation (lignes sensibles masquées) =="
grep -E "Wazuh (indexer|manager|dashboard)|Installation finished|Cluster|Plugins|Starting|Started|Waiting for|Finished|INFO: You can access" /tmp/wazuh-install-raw.log \
  | tail -35 | sed -E 's/(password[^:]*:).*/\1 [masqué]/I'

echo
echo "== Unités systemd =="
for s in wazuh-indexer wazuh-manager wazuh-dashboard; do
  printf '  %-16s %s (%s)\n' "$s" "$(systemctl is-active "$s" 2>/dev/null || true)" "$(systemctl is-enabled "$s" 2>/dev/null || true)"
done

echo
echo "== Ports d'écoute Wazuh =="
ss -ltnp 2>/dev/null | awk '/:8443|:9200|:1514|:1515|:55000/ {print "  " $4 "  " $6}' | sort -u
