#!/bin/bash
# 06 — vue courte pour la capture : état de la machine et services.
set -uo pipefail
. /etc/os-release

printf 'hôte    %s · %s\n' "$(hostname)" "$PRETTY_NAME"
printf 'noyau   %s\n' "$(uname -r)"
printf 'python  %s\n' "$(python3 --version)"
echo
echo '--- services ---'
for u in banque attaquant; do
  printf '  %-9s %-7s %s\n' "$u" "$(systemctl is-active "$u")" \
    "$(systemctl show -p Description --value "$u" | sed 's/ — / - /')"
done
echo
echo '--- écoute ---'
ss -tln | grep -E ':(8080|8081)\b' | awk '{print "  " $4}'
echo
echo '--- pages ---'
printf '  /        %s\n' "$(curl -sS -o /dev/null -w '%{http_code} → %{redirect_url}' http://127.0.0.1:8080/)"
printf '  /compte  %s\n' "$(curl -sS -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/compte)"
printf '  8081     %s\n' "$(curl -sS -o /dev/null -w '%{http_code} · %{size_download} o' http://127.0.0.1:8081/)"
echo
echo '--- code en place ---'
printf '  %s\n' "$(grep -c 'csrf' /opt/banque/application.py) occurrence(s) de « csrf » dans /opt/banque/application.py"
