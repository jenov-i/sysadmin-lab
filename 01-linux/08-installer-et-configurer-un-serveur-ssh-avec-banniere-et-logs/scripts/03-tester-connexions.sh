#!/bin/bash
# 03 — Prépare le compte ops, les clés clientes et exécute la batterie de tests SSH.
set -uo pipefail

CLIENT=/root/.ssh-lab-client
LOG=/var/log/ssh/sshd.log
BILAN=/root/ssh-lab-bilan.txt
SSH_BASE=(ssh -p 22 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/root/.ssh-lab-client/known_hosts -o LogLevel=INFO -o ConnectTimeout=5)

: > "$BILAN"
mkdir -p /var/log/ssh
OFFSET=$(wc -l < "$LOG" 2>/dev/null || echo 0)
echo "$OFFSET" > /root/ssh-log-offset
echo "offset journal avant tests : $OFFSET lignes"

# Compte ops : clé uniquement, mot de passe verrouillé.
if ! id ops >/dev/null 2>&1; then
  useradd -m -s /bin/bash ops
fi
passwd -l ops >/dev/null 2>&1 || true
echo "compte ops : $(id ops)"
echo "mot de passe : $(passwd -S ops | awk '{print $2, $3}')"

# Clés clientes générées dans la VM ; la clé privée sera supprimée au nettoyage.
rm -rf "$CLIENT"
install -d -m 700 "$CLIENT"
ssh-keygen -q -t ed25519 -N '' -C 'ops@lab-01-08' -f "$CLIENT/id_ed25519"
for i in 1 2 3 4; do
  ssh-keygen -q -t ed25519 -N '' -C "mauvaise-$i@lab-01-08" -f "$CLIENT/mauvaise-$i"
done
ssh-keyscan -T 5 -t ed25519 127.0.0.1 > "$CLIENT/known_hosts" 2>/dev/null || true
install -d -m 700 -o ops -g ops /home/ops/.ssh
install -m 600 -o ops -g ops "$CLIENT/id_ed25519.pub" /home/ops/.ssh/authorized_keys
echo "clé publique ops : $(ssh-keygen -lf /home/ops/.ssh/authorized_keys | awk '{print $2}')"

resume() {
  local label="$1" rc="$2" out="$3" msg
  msg=$(printf '%s\n' "$out" | grep -v '^\*' | grep -v '^$' | tail -n 2 | tr '\n' ' ' | sed 's/  */ /g')
  printf '%-44s code=%s | %s\n' "$label" "$rc" "$msg" >> "$BILAN"
}

echo
echo "=== 1. Connexion ops par clé : bannière + commande ==="
out=$("${SSH_BASE[@]}" -i "$CLIENT/id_ed25519" -o IdentitiesOnly=yes -o BatchMode=yes \
  ops@127.0.0.1 'echo "id=$(id -un) uid=$(id -u)"; echo "hote=$(hostname)"; echo "session=$SSH_CONNECTION"' 2>&1)
rc=$?
printf '%s\n' "$out"
echo "code=$rc"
resume "1. ops clé autorisée + bannière" "$rc" "$out"

echo
echo "=== 2. Clé non autorisée pour ops ==="
out=$("${SSH_BASE[@]}" -i "$CLIENT/mauvaise-1" -o IdentitiesOnly=yes -o BatchMode=yes \
  ops@127.0.0.1 'id' 2>&1)
rc=$?
printf '%s\n' "$out"
echo "code=$rc"
resume "2. ops clé non autorisée" "$rc" "$out"

echo
echo "=== 3. Compte inconnu avec la clé autorisée ==="
out=$("${SSH_BASE[@]}" -i "$CLIENT/id_ed25519" -o IdentitiesOnly=yes -o BatchMode=yes \
  inconnu@127.0.0.1 'id' 2>&1)
rc=$?
printf '%s\n' "$out"
echo "code=$rc"
resume "3. compte inconnu" "$rc" "$out"

echo
echo "=== 4. Méthode mot de passe pour ops ==="
out=$("${SSH_BASE[@]}" -o PubkeyAuthentication=no -o PreferredAuthentications=password -o BatchMode=yes \
  ops@127.0.0.1 'id' 2>&1)
rc=$?
printf '%s\n' "$out"
echo "code=$rc"
resume "4. mot de passe désactivé (ops)" "$rc" "$out"

echo
echo "=== 5. root depuis 127.0.0.1 avec une clé pourtant autorisée ==="
cp -a /root/.ssh/authorized_keys /root/.ssh/authorized_keys.avant-test
cat "$CLIENT/id_ed25519.pub" >> /root/.ssh/authorized_keys
out=$("${SSH_BASE[@]}" -i "$CLIENT/id_ed25519" -o IdentitiesOnly=yes -o BatchMode=yes \
  root@127.0.0.1 'id' 2>&1)
rc=$?
printf '%s\n' "$out"
echo "code=$rc"
resume "5. root depuis 127.0.0.1 (clé valide)" "$rc" "$out"
mv /root/.ssh/authorized_keys.avant-test /root/.ssh/authorized_keys
echo "clés de test retirées de /root/.ssh/authorized_keys : $(grep -c 'ops@lab-01-08' /root/.ssh/authorized_keys || true)"

echo
echo "=== 6. Quatre mauvaises clés successives (MaxAuthTries 3) ==="
out=$("${SSH_BASE[@]}" \
  -i "$CLIENT/mauvaise-1" -i "$CLIENT/mauvaise-2" -i "$CLIENT/mauvaise-3" -i "$CLIENT/mauvaise-4" \
  -o IdentitiesOnly=yes -o BatchMode=yes ops@127.0.0.1 'id' 2>&1)
rc=$?
printf '%s\n' "$out"
echo "code=$rc"
resume "6. quatre mauvaises clés (max 3)" "$rc" "$out"

echo
echo "=== Bilan des tests ==="
cat "$BILAN"
echo
echo "terminé : $(date --iso-8601=seconds)"
