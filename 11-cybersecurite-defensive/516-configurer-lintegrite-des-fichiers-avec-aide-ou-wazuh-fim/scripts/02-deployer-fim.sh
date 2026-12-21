#!/bin/bash
# 02-deployer-fim.sh — déploie la configuration AIDE, les fichiers surveillés
# de démonstration et le service/timer systemd de contrôle chaque minute.
# Prérequis : /tmp/516-configs/ contient aide-soc.conf, aide-fim-check.sh,
# aide-fim.service et aide-fim.timer (copiés depuis l'hôte).
set -uo pipefail
SRC=/tmp/516-configs

echo "== Déploiement de la surveillance FIM AIDE · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo

echo "-- 1. Fichiers surveillés de démonstration --"
mkdir -p /srv/app
cat > /srv/app/config.yml <<'EOF'
# Application de démonstration surveillée par AIDE (projet 11-516)
application: soc-demo
environment: lab
listen: 127.0.0.1:8080
log_level: info
integrity_check: enabled
EOF
cat > /srv/app/healthcheck.sh <<'EOF'
#!/bin/bash
# Contrôle de santé applicatif (démonstration FIM 11-516)
curl -fsS --max-time 2 http://127.0.0.1:8080/health >/dev/null 2>&1
echo "healthcheck: $?"
EOF
cat > /usr/local/bin/appctl <<'EOF'
#!/bin/bash
# Outil d'administration applicatif de démonstration (projet 11-516)
echo "appctl soc-demo : commande=$1 statut=ok"
EOF
chmod 644 /srv/app/config.yml
chmod 755 /srv/app/healthcheck.sh /usr/local/bin/appctl
sha256sum /srv/app/config.yml /srv/app/healthcheck.sh /usr/local/bin/appctl | sed 's/^/  /'
ls -l /srv/app /usr/local/bin/appctl | sed 's/^/  /'
echo

echo "-- 2. Configuration AIDE --"
install -o root -g root -m 640 "$SRC/aide-soc.conf" /etc/aide/aide-soc.conf
echo "  /etc/aide/aide-soc.conf : $(stat -c '%s octets, %A %U:%G' /etc/aide/aide-soc.conf)"
aide --config-check --config=/etc/aide/aide-soc.conf 2>&1 | sed 's/^/  /'
echo "  code config-check : ${PIPESTATUS[0]}"
echo "  portée surveillée (lignes de sélection) :"
grep -Ev '^\s*(#|$)|^database_|^report_|^log_|^gzip_|^SOC_|^!' /etc/aide/aide-soc.conf | sed 's/^/    /'
echo

echo "-- 3. Script d'alerte et unités systemd --"
install -o root -g root -m 750 "$SRC/aide-fim-check.sh" /usr/local/sbin/aide-fim-check.sh
install -o root -g root -m 644 "$SRC/aide-fim.service" /etc/systemd/system/aide-fim.service
install -o root -g root -m 644 "$SRC/aide-fim.timer" /etc/systemd/system/aide-fim.timer
touch /var/log/aide-fim.log
chmod 640 /var/log/aide-fim.log
systemctl daemon-reload
systemctl enable --now aide-fim.timer 2>&1 | sed 's/^/  /'
echo "  timer : $(systemctl is-active aide-fim.timer) / $(systemctl is-enabled aide-fim.timer)"
systemctl list-timers aide-fim.timer --no-pager 2>/dev/null | sed 's/^/  /'
echo

echo "-- 4. Premiers cycles avant initialisation de la base --"
sleep 2
systemctl start aide-fim.service 2>&1 | sed 's/^/  /'
tail -3 /var/log/aide-fim.log 2>/dev/null | sed 's/^/  /'
