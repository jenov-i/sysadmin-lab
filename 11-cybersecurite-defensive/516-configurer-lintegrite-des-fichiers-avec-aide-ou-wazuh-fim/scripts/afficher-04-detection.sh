#!/bin/bash
# Capture 04 — modifications simulées et détection immédiate (journal 04).
printf '\033[?25l'
echo "=== 11-516 · Modifications simulees et detection AIDE (journal 04) ==="
echo "-- 5 alterations (2027-01-01 11:11:23 UTC) --"
sed -n '14,19p' /tmp/516-preuves/04-modifications-et-detection.txt | cut -c1-72 | sed 's/^/  /'
echo "-- Empreintes des fichiers altères --"
grep -E 'config.yml|appctl|ops-backdoor|516-persistance' /tmp/516-preuves/04-modifications-et-detection.txt | grep -E '^  [0-9a-f]{12}' | awk '{print "  "substr($1,1,16)"..." substr($0,65)}' | cut -c1-88
echo
echo "-- aide --check immediat --"
echo "  code retour AIDE : 5 (1=ajouts + 4=modifications)"
sed -n '31,37p' /tmp/516-preuves/04-modifications-et-detection.txt | cut -c1-76 | sed 's/^/  /'
echo "-- entrees ajoutees / modifiees --"
sed -n '39,48p' /tmp/516-preuves/04-modifications-et-detection.txt | cut -c1-80 | sed 's/^/  /'
