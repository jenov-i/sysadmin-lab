#!/bin/bash
# 04 — FreeRADIUS : serveur virtuel externe, tunnel TTLS/PAP, LDAP.
set -euo pipefail

FR=$(dirname "$(ls /etc/freeradius/*/radiusd.conf | head -1)")
echo "=== Configuration dans $FR ==="

install -m 644 /root/projet/configs/freeradius/dot1x       "$FR/sites-available/dot1x"
install -m 644 /root/projet/configs/freeradius/inner-dot1x "$FR/sites-available/inner-dot1x"
install -m 644 /root/projet/configs/freeradius/ldap        "$FR/mods-available/ldap"
install -m 644 /root/projet/configs/freeradius/ouvrir      "$FR/mods-available/ouvrir"

# Un seul serveur écoute : on retire les sites par défaut qui prendraient 1812.
rm -f "$FR/sites-enabled/default" "$FR/sites-enabled/inner-tunnel"
ln -sf ../sites-available/dot1x       "$FR/sites-enabled/dot1x"
ln -sf ../sites-available/inner-dot1x "$FR/sites-enabled/inner-dot1x"
ln -sf ../mods-available/ldap         "$FR/mods-enabled/ldap"
ln -sf ../mods-available/ouvrir       "$FR/mods-enabled/ouvrir"

# EAP : TTLS par défaut, mot de passe interne vérifié par LDAP.
python3 - "$FR/mods-available/eap" <<'PY'
import re
import sys

chemin = sys.argv[1]
texte = open(chemin, encoding="utf-8").read()
texte = texte.replace("default_eap_type = md5", "default_eap_type = ttls", 1)
m = re.search(r"(?ms)^\s*ttls \{.*?^\s*\}", texte)
if not m:
    raise SystemExit("bloc ttls introuvable dans le module eap")
bloc = m.group(0)
bloc = bloc.replace("default_eap_type = md5", "default_eap_type = pap")
bloc = re.sub(r"(?m)^(\s*)virtual_server = .*$",
              r"\1virtual_server = inner-dot1x", bloc)
texte = texte[:m.start()] + bloc + texte[m.end():]
open(chemin, "w", encoding="utf-8").write(texte)
print("\n".join(l for l in bloc.splitlines()
                 if l.strip() and not l.lstrip().startswith("#")))
PY

# Secret partagé entre hostapd et FreeRADIUS : le client localhost livré par
# le paquet utilise « testing123 », qui ne correspond pas à notre configuration.
python3 - <<'PY'
import re
chemin = "/etc/freeradius/3.0/clients.conf"
texte = open(chemin, encoding="utf-8").read()
texte = re.sub(r"(client localhost \{[^}]*?secret\s*=\s*)\S+",
               r"\1dot1x-lab-secret", texte, count=1, flags=re.S)
open(chemin, "w", encoding="utf-8").write(texte)
PY

# Journalise les acceptations et les refus dans radius.log : c'est la trace
# lisible cote serveur RADIUS, utile pour la preuve et le diagnostic.
python3 - "$FR/radiusd.conf" <<'PY2'
import re
import sys
chemin = sys.argv[1]
texte = open(chemin, encoding="utf-8").read()
texte, n = re.subn(r"(?m)^(\s*)auth = (?:no|yes)$", r"\1auth = yes", texte)
if n != 1:
    raise SystemExit(f"ligne 'auth = ...' introuvable ({n} occurrences)")
open(chemin, "w", encoding="utf-8").write(texte)
print("  journalisation des authentifications : auth = yes")
PY2

# Le script d'ouverture tourne comme l'utilisateur freerad : nft a besoin de
# CAP_NET_ADMIN. L'unité livrée pose NoNewPrivileges=true, qui neutralise les
# capacités de fichier ; on accorde donc les capacités ambiantes au service
# plutôt que de donner des droits à nft pour toute la machine.
setcap -r "$(command -v nft)" 2>/dev/null || true
install -d /etc/systemd/system/freeradius.service.d
cat > /etc/systemd/system/freeradius.service.d/capacites.conf <<'EOF'
[Service]
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_RAW
EOF
systemctl daemon-reload
install -d -o freerad -g freerad -m 750 /var/log/dot1x

echo
echo "=== Contrôle de la configuration ==="
freeradius -XC 2>&1 | tail -4 | sed 's/^/  /'

echo
echo "=== Redémarrage ==="
systemctl restart freeradius
sleep 1
systemctl is-active freeradius | sed 's/^/  état : /'
ss -lunp 2>/dev/null | grep -E ':(1812|18120)\b' | awk '{print "  " $4}'

echo
echo "=== Journal du service ==="
journalctl -u freeradius -n 4 --no-pager -o cat | sed 's/^/  /'
