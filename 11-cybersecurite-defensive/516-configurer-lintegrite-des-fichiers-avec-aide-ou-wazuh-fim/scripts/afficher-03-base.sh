#!/bin/bash
# Capture 03 — initialisation de la base (extrait du journal 03).
printf '\033[?25l'
echo
echo "=== 11-516 · Initialisation de la base AIDE (journal 03) ==="
echo
echo "-- aide --init (2027-01-01 11:06:52 UTC) --"
grep -E 'End timestamp|code retour|base active' /tmp/516-preuves/03-initialisation-base.txt | head -3 | cut -c1-74 | sed 's/^/  /'
echo "  sha256 base initiale :"
grep 'sha256 base' /tmp/516-preuves/03-initialisation-base.txt | sed 's/.*: //' | sed 's/^/    /'
echo
echo "-- Controle immediat (aide --check) --"
sed -n '32,33p' /tmp/516-preuves/03-initialisation-base.txt | cut -c1-92 | sed 's/^/  /'
echo
echo "-- Timer de surveillance --"
grep 'timer :' /tmp/516-preuves/03-initialisation-base.txt | sed 's/^/  /'
echo
echo "-- Cycles du timer avant la base --"
grep -E 'BASE ABSENTE' /tmp/516-preuves/03-initialisation-base.txt | cut -c1-88 | sed 's/^/    /'
echo
echo "-- Base livree --"
ls -l /var/lib/aide/aide-soc.db | awk '{print "  "$1" "$3":"$4" "$5" octets"}'
echo "  entrees suivies (Summary AIDE) : 166"
echo "  sha256 actif : $(sha256sum /var/lib/aide/aide-soc.db | cut -c1-32)..."
