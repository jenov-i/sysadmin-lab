#!/bin/bash
# 03 — déploiement de la cible Juice Shop dans un conteneur, via systemd.
set -euo pipefail

IMAGE=bkimminich/juice-shop:latest

echo "=== Récupération de l’image ==="
docker pull "$IMAGE" 2>&1 | tail -2 | sed 's/^/  /'

echo
echo "=== Unité systemd et démarrage ==="
install -m 644 /root/projet/configs/juice-shop.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now juice-shop >/dev/null 2>&1
for i in $(seq 1 60); do
    code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3000/ || true)
    [ "$code" = "200" ] && break
    sleep 1
done
printf '  HTTP / : %s après %s s\n' "$code" "$i"
printf '  unité  : %s / %s\n' "$(systemctl is-enabled juice-shop)" "$(systemctl is-active juice-shop)"

echo
echo "=== Conteneur ==="
docker ps --format '  {{.Names}} · {{.Image}} · {{.Status}} · {{.Ports}}'
printf '  version applicative : %s\n' \
    "$(docker inspect juice --format '{{index .Config.Labels "org.opencontainers.image.version"}}')"
printf '  digest de l’image   : %s…\n' \
    "$(docker image inspect --format '{{index .RepoDigests 0}}' "$IMAGE" \
       | cut -d@ -f2 | cut -c1-28)"

echo
echo "=== Réponse HTTP ==="
curl -sI http://127.0.0.1:3000/ | sed -n '1p;/^[Ss]erver:/p;/^[Xx]-[Pp]owered-[Bb]y:/p' \
    | tr -d '\r' | sed 's/^/  /'
