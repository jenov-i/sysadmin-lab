#!/bin/bash
# Capture 05 — alerte automatique du timer et rapport (journal 04).
printf '\033[?25l'
echo
echo "=== 11-516 · Alerte automatique du timer AIDE (journal 04) ==="
echo
echo "-- Attente du cycle planifie (60 s) --"
grep -E 'alertes avant|alerte automatique|rapport complet' /tmp/516-preuves/04-modifications-et-detection.txt | cut -c1-92 | sed 's/^/  /'
echo
echo "-- Ligne d alerte dans /var/log/aide-fim.log --"
grep 'ALERTE FIM' /tmp/516-preuves/04-modifications-et-detection.txt | tail -1 | fold -s -w 72 | sed 's/^/  /'
echo
echo "-- Resume du rapport AIDE produit par le timer --"
grep -E 'Total number|Added entries|Removed entries|Changed entries' /tmp/516-preuves/04-modifications-et-detection.txt | tail -4 | cut -c1-80 | sed 's/^/  /'
echo
echo "-- Ce que voit l operateur SOC --"
echo "  1. code retour AIDE 5 = ajouts (1) + modifications (4)"
echo "  2. 2 fichiers ajoutes : cron 516-persistance, sudoers ops-backdoor"
echo "  3. 8 entrees modifiees : passwd/group/shadow, config.yml, appctl, dossiers"
echo "  4. rapport horodate /var/log/aide-fim-20270101T111219.txt (4095 octets)"
echo "  5. alerte syslog : logger -p auth.warning -t aide-fim"
echo
echo "-- Action : nettoyage et rebase controles (journal 05) --"
grep -E 'code retour aide --check|OK aucune modification|timer :' /tmp/516-preuves/05-nettoyage-et-preuve.txt | cut -c1-92 | sed 's/^/  /'
