#!/bin/bash
# 03-preparer-cible.sh — résolveur DNS local du serveur surveillé (lab-linux-02).
# Usage : sudo bash 03-preparer-cible.sh /tmp/zeek-bundle
set -euo pipefail

BUNDLE="${1:-/tmp/zeek-bundle}"
export DEBIAN_FRONTEND=noninteractive

echo "== Installation de dnsmasq =="
for essai in $(seq 1 15); do
  if apt-get install -y -qq dnsmasq; then
    break
  fi
  if [ "$essai" = 15 ]; then
    echo "échec après 15 essais : verrou dpkg toujours tenu"
    exit 1
  fi
  echo "verrou dpkg, nouvel essai dans 20 s ($essai/15)"
  sleep 20
done

echo
echo "== Configuration du résolveur de labo =="
install -m 0644 "$BUNDLE/dnsmasq-lab.conf" /etc/dnsmasq.d/lab-zeek.conf
systemctl enable dnsmasq >/dev/null
systemctl restart dnsmasq
sleep 2
systemctl is-active dnsmasq

echo
echo "== Écoute sur 192.168.99.12:53 =="
ss -ulnp | grep ':53 ' || true

echo
echo "== Test local des deux zones =="
python3 - <<'EOF'
import socket, struct

def requete(nom):
    q = b"\x12\x34\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00"
    q += b"".join(bytes([len(p)]) + p.encode() for p in nom.split(".")) + b"\x00"
    q += b"\x00\x01\x00\x01"
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.settimeout(3)
    s.sendto(q, ("192.168.99.12", 53))
    data, _ = s.recvfrom(512)
    return len(data)

for nom in ("www.lab.test", "exfil.lab.test"):
    print(f"  {nom} → réponse DNS de {requete(nom)} octets")
EOF

echo
echo "== Services d'appui =="
for s in apache2 ssh dnsmasq suricata; do
  printf '  %-10s %s\n' "$s" "$(systemctl is-active "$s" 2>/dev/null || echo absent)"
done
