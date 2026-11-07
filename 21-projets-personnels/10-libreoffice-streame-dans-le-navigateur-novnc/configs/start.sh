#!/bin/bash
# start.sh — extrait du rapport (p. 11–12)
# Note : la copie d’écran de la page 12 montre une variante plus récente
# (messages « Etape 1/5 », valeurs par défaut ${SCREEN_GEOMETRY:-1280x720x24},
# x11vnc avec -bg, URL noVNC auto-connect). Le texte imprimé est reproduit ici.
set -e

echo '[*] Démarrage du serveur d affichage virtuel Xvfb...'
Xvfb :1 -screen 0 ${SCREEN_GEOMETRY} -ac +extension GLX +render -noreset &
sleep 1

echo '[*] Démarrage de l environnement graphique XFCE4...'
export DISPLAY=:1
startxfce4 &
sleep 3

echo '[*] Lancement de LibreOffice Writer (application métier)...'
libreoffice --writer &
sleep 2

echo '[*] Démarrage du serveur VNC x11vnc...'
x11vnc -display :1 -nopw -listen 0.0.0.0 -xkb -forever -shared &
sleep 1

echo '[*] Démarrage du proxy noVNC (port 6080)...'
websockify --web=/usr/share/novnc/ \
           --wrap-mode=ignore \
           0.0.0.0:${NOVNC_PORT} \
           localhost:${VNC_PORT}
