#!/bin/bash
# /opt/soc-tools/backup.sh — script exécuté par root via /etc/cron.d/soc-backup.
# Version d'origine publiée ; dans la VM vulnérable il appartient à
# stagiaire:stagiaire (mode 775), d'où l'injection de commandes racine.
echo "$(date -Is) sauvegarde OK" >> /var/log/soc-backup.log
