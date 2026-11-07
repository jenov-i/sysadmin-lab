#!/usr/bin/env bash
# 04-verifier-streaming.sh — contrôles de la checklist (rapport p. 16, 21–22)
# Lecture seule sur les services ; aucune donnée sensible en argument.
set -euo pipefail

echo "== Conteneur =="
docker ps --filter name=appmetier
echo
echo "== Ports en écoute (6080 / 5900) =="
ss -tlnp | grep -E ':(6080|5900)\b' || true
echo
echo "== Réponse HTTP locale de noVNC =="
curl -sS -m 5 -o /dev/null -w 'HTTP %{http_code}\n' http://localhost:6080/vnc.html || true
echo
echo "== Processus dans le conteneur =="
docker exec appmetier ps aux | grep -E 'Xvfb|x11vnc|websockify|soffice|startxfce4' | grep -v grep || true
echo
echo "== Pare-feu UFW =="
if command -v ufw >/dev/null 2>&1; then
  sudo ufw status verbose || true
else
  echo "ufw non disponible sur cet hôte"
fi
echo
echo "== Connectivité des clients =="
for hote in 192.168.50.20 192.168.50.30; do
  ping -c 2 "$hote" || echo "hôte $hote injoignable"
done
echo
echo "== Journaux récents du conteneur =="
docker logs --tail=15 appmetier 2>&1 || true
