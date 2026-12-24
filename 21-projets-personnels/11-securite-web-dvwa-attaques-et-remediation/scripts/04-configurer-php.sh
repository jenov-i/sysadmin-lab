#!/usr/bin/env bash
# Guide § 3.5 — activer allow_url_include dans le php.ini d'Apache puis redémarrer.
set -euo pipefail

PHP_INI="$(ls /etc/php/*/apache2/php.ini 2>/dev/null | sort -V | tail -n 1 || true)"
if [ -z "${PHP_INI}" ]; then
  echo "Aucun /etc/php/*/apache2/php.ini trouvé (paquet libapache2-mod-php installé ?)" >&2
  exit 1
fi

sudo sed -i -E 's/^[[:space:]]*allow_url_include[[:space:]]*=[[:space:]]*Off/allow_url_include = On/' "${PHP_INI}"
if ! grep -Eq '^[[:space:]]*allow_url_include[[:space:]]*=[[:space:]]*On' "${PHP_INI}"; then
  echo 'allow_url_include = On' | sudo tee -a "${PHP_INI}" >/dev/null
fi

# Rappel : sur Ubuntu 22.04 le chemin est /etc/php/8.1/apache2/php.ini,
# et non /etc/php/7.4/apache2/php.ini comme dans le guide (Ubuntu 20.04).
grep -nE '^[[:space:]]*allow_url_include' "${PHP_INI}"
sudo systemctl restart apache2
