#!/bin/bash
# Capture 06 — nettoyage et contre-vérification AIDE (état live).
printf '\033[?25l'
echo
echo "=== 11-516 · Nettoyage et contre-verification (lab-linux-04) ==="
echo "  date : $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo
echo "-- Artefacts de l attaque simulee --"
if id soc-backdoor >/dev/null 2>&1; then echo "  compte soc-backdoor : PRESENT"; else echo "  compte soc-backdoor : absent (no such user)"; fi
printf '  /etc/sudoers.d/ops-backdoor : %s\n' "$([ -e /etc/sudoers.d/ops-backdoor ] && echo PRESENT || echo absent)"
printf '  /etc/cron.d/516-persistance : %s\n' "$([ -e /etc/cron.d/516-persistance ] && echo PRESENT || echo absent)"
echo
echo "-- Fichiers restaures (sha256 d origine, tronque) --"
sha256sum /srv/app/config.yml /usr/local/bin/appctl | awk '{print "  "substr($1,1,16)"...  "$2}'
echo
echo "-- Controle AIDE apres rebase --"
aide --config=/etc/aide/aide-soc.conf --check >/tmp/516-shot-check.txt 2>&1
echo "  code retour aide --check : $? (0 = aucune difference)"
echo "  base : $(stat -c '%s octets' /var/lib/aide/aide-soc.db) · sha256 $(sha256sum /var/lib/aide/aide-soc.db | cut -c1-32)..."
echo
echo "-- Journal du timer (remis a zero puis cycle propre) --"
tail -2 /var/log/aide-fim.log | sed 's/^/  /'
echo "  timer : $(systemctl is-active aide-fim.timer) / $(systemctl is-enabled aide-fim.timer)"
echo "  rapports de test restants : $(ls /var/log/aide-fim-2*.txt 2>/dev/null | wc -l)"
