#!/bin/bash
# 01-configurer-shell.sh — configure le shell de l'utilisateur sysadmin.
#
# A executer en root sur une VM Debian :
#   sudo bash 01-configurer-shell.sh
#
# Idempotent : les blocs sont reecrits, pas dupliques.

set -euo pipefail

UTILISATEUR="${1:-sysadmin}"

echo "== Creation du compte ${UTILISATEUR} si absent =="
id "$UTILISATEUR" >/dev/null 2>&1 || useradd -m -s /bin/bash "$UTILISATEUR"

echo "== Ecriture de ~/.bashrc =="
cat > "/home/${UTILISATEUR}/.bashrc" <<'EOF'
# ~/.bashrc : prompt colore et aliases
PS1='\[\e[01;34m\]\u@\h\[\e[00m\]:\[\e[01;32m\]\w\[\e[00m\]\$ '

# Couleurs de ls
alias ls='ls --color=auto'
alias ll='ls -lhF'
alias la='ls -AlhF'

# Raccourcis
alias ..='cd ..'
alias ...='cd ../..'
alias grep='grep --color=auto'
alias update='apt-get update && apt-get upgrade -y'
alias reboot='systemctl reboot'
alias py='python3'
alias ipa='ip addr show'
EOF

echo "== Ecriture de ~/.bash_profile =="
cat > "/home/${UTILISATEUR}/.bash_profile" <<'EOF'
# Personal profile for the user
if [ -n "$BASH_VERSION" ]; then
    [ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"
fi
alias h='history'
alias j='jobs -l'
export PATH="$PATH":$HOME/.local/bin
EOF

chown -R "${UTILISATEUR}:${UTILISATEUR}" "/home/${UTILISATEUR}/.bashrc" "/home/${UTILISATEUR}/.bash_profile"

echo "== Verification =="
su - "$UTILISATEUR" -c 'alias | grep -E "ll|la|update"' || true
echo "Shell configure pour ${UTILISATEUR}."
