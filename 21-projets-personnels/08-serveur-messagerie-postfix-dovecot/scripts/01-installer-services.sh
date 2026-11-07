#!/usr/bin/env bash
# Projet 21-08 — Socle serveur de messagerie (extrait reproductible du document, p. 3–24)
# À exécuter sur VM1 (Ubuntu Server 22.04, 192.168.20.10) avec sudo.
# Aucun secret n'est stocké dans ce script : les comptes sont créés interactivement.

set -euo pipefail

# ── 1. Nom d'hôte FQDN et résolution locale (p. 4) ──────────────────────
sudo hostnamectl set-hostname mail-srv.lab.local
if ! grep -q '192.168.20.10' /etc/hosts; then
  sudo tee -a /etc/hosts >/dev/null <<'EOF'
192.168.20.10     mail.lab.local mail
192.168.20.20     client1.lab.local client1
192.168.20.30     client2.lab.local client2
EOF
fi

# ── 2. Mise à jour et paquets (p. 5, 10, 17, 19, 20) ────────────────────
sudo apt-get update && sudo apt-get upgrade -y

# Réponses non interactives pour l'assistant Postfix (p. 5)
sudo debconf-set-selections <<'EOF'
postfix postfix/main_mailer_type select Internet Site
postfix postfix/mailname string lab.local
EOF

sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
  postfix mailutils \
  dovecot-core dovecot-imapd dovecot-pop3d dovecot-lmtpd \
  spamassassin spamc spamass-milter \
  clamav clamav-daemon \
  bind9 bind9utils

# ── 3. Activation des services (extrait p. 10, 17, 20) ──────────────────
sudo systemctl enable --now postfix dovecot
sudo systemctl enable --now spamassassin spamass-milter
sudo systemctl stop clamav-freshclam
sudo freshclam || echo "freshclam : réessayer ultérieurement (réseau)"
sudo systemctl enable --now clamav-freshclam clamav-daemon
sudo systemctl enable --now bind9

# ── 4. Utilisateurs et Maildir (p. 13–14) ───────────────────────────────
# Les mots de passe sont saisis interactivement par passwd, jamais en clair ici.
for user in test steven jeremy jenovi; do
  if ! id -u "$user" >/dev/null 2>&1; then
    sudo useradd -m -s /bin/bash "$user"
    echo "Définir le mot de passe du compte Linux $user :"
    sudo passwd "$user"
  fi
  USER_HOME="$(getent passwd "$user" | cut -d: -f6)"
  sudo -u "$user" mkdir -p "$USER_HOME/Maildir"/{cur,new,tmp}
  sudo chmod 700 "$USER_HOME/Maildir"
done

echo "[OK] Paquets, services et comptes préparés. Appliquer ensuite les fichiers de configs/."
