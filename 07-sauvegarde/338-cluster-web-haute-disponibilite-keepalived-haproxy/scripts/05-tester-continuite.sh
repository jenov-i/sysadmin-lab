#!/bin/bash
# 05-tester-continuite.sh — mesure la disponibilité du service derrière la VIP.
#
#   sudo bash 05-tester-continuite.sh [nombre] [intervalle]
#
# Envoie N requêtes HTTP à l'adresse virtuelle et affiche :
#   - le taux de réussite et l'interruption la plus longue,
#   - la répartition des réponses entre les serveurs web (en-tête X-Serveur).
#
# Pendant l'exécution, couper le nœud actif sur l'autre VM :
#   sudo systemctl stop keepalived        (nœud MASTER)
# puis le redémarrer une fois le test terminé.

set -euo pipefail

NOMBRE="${1:-100}"
INTERVALLE="${2:-0.2}"
VIP="192.168.99.100"
PORT="8088"

ok=0
ko=0
interruption_max=0
debut_interruption=""
declare -A SERVEURS=()

echo "== ${NOMBRE} requêtes vers http://${VIP}:${PORT}/ =="

debut="$(date +%s.%N)"
for _ in $(seq 1 "$NOMBRE"); do
    maintenant="$(date +%s.%N)"
    if curl -fsS --max-time 2 -D /tmp/entetes -o /dev/null \
            "http://${VIP}:${PORT}/" 2>/dev/null; then
        ok=$((ok + 1))
        if [ -n "$debut_interruption" ]; then
            duree="$(awk -v a="$debut_interruption" -v b="$maintenant" 'BEGIN{print b-a}')"
            interruption_max="$(awk -v a="$interruption_max" -v b="$duree" 'BEGIN{print (b>a?b:a)}')"
            debut_interruption=""
        fi
        serveur="$(awk 'BEGIN{IGNORECASE=1} /^X-Serveur:/{gsub(/\r/,""); print $2}' /tmp/entetes)"
        SERVEURS["${serveur:-inconnu}"]=$(( ${SERVEURS["${serveur:-inconnu}"]:-0} + 1 ))
    else
        ko=$((ko + 1))
        [ -n "$debut_interruption" ] || debut_interruption="$maintenant"
    fi
    sleep "$INTERVALLE"
done
fin="$(date +%s.%N)"

if [ -n "$debut_interruption" ]; then
    duree="$(awk -v a="$debut_interruption" -v b="$fin" 'BEGIN{print b-a}')"
    interruption_max="$(awk -v a="$interruption_max" -v b="$duree" 'BEGIN{print (b>a?b:a)}')"
fi

echo
echo "== Résultat =="
echo "Requêtes réussies : ${ok}/${NOMBRE}"
echo "Requêtes échouées : ${ko}/${NOMBRE}"
printf 'Taux de réussite  : %.1f %%\n' "$(awk -v o="$ok" -v n="$NOMBRE" 'BEGIN{print 100*o/n}')"
echo "Durée du test     : $(awk -v d="$debut" -v f="$fin" 'BEGIN{printf "%.1f s", f-d}')"
echo "Interruption max  : $(printf '%.2f s' "$interruption_max")"

echo
echo "== Répartition par serveur (en-tête X-Serveur) =="
for s in "${!SERVEURS[@]}"; do
    echo "  ${s} : ${SERVEURS[$s]}"
done
