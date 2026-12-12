#!/bin/bash
# 03-deployer-regles.sh — installe les règles 55-soc-privileges.rules et les charge.
# À exécuter en root sur lab-linux-04.
set -uo pipefail

echo "== Déploiement des règles auditd · $(date -Is) =="
echo "  hôte : $(hostname) · $(uname -sr)"
echo "  paquet auditd : $(dpkg-query -W -f='${Package} ${Version}' auditd)"
echo

echo "== Règles chargées avant déploiement =="
auditctl -l 2>&1 | sed 's/^/  /'
echo "  total : $(auditctl -l 2>/dev/null | wc -l) ligne(s)"
echo

echo "== Installation du fichier de règles =="
cat > /etc/audit/rules.d/55-soc-privileges.rules <<'RULES'
## 55-soc-privileges.rules — détection des élévations de privilèges et des persistances
## Projet 11-518 · lab-linux-04 · Ubuntu 22.04.5 (auditd 3.0.7)
## Installé dans /etc/audit/rules.d/ et chargé par `augenrules --load`.

# 1. Exécution d'un binaire qui change d'identité (SUID root) par un utilisateur
-a always,exit -F arch=b64 -S execve -C uid!=euid -F euid=0 -F auid>=1000 -F auid!=4294967295 -F success=1 -k priv_suid_exec

# 2. Changement d'identité ou de capacités par un processus utilisateur
-a always,exit -F arch=b64 -S setuid -S setgid -S setreuid -S setregid -S setresuid -S setresgid -S setfsuid -S setfsgid -C uid!=euid -F auid>=1000 -F auid!=4294967295 -F success=1 -k priv_cred_change
-a always,exit -F arch=b64 -S capset -C uid!=euid -F auid>=1000 -F auid!=4294967295 -F success=1 -k priv_cap_change

# 3. Modification des fichiers d'autorisation et d'identité
-w /etc/sudoers -p wa -k sudoers_mod
-w /etc/sudoers.d/ -p wa -k sudoers_mod
-w /etc/passwd -p wa -k identity_mod
-w /etc/shadow -p wa -k identity_mod
-w /etc/group -p wa -k identity_mod
-w /etc/gshadow -p wa -k identity_mod
-w /etc/pam.d/ -p wa -k pam_mod

# 4. Persistance : cron et chargement de module noyau
-w /etc/crontab -p wa -k cron_mod
-w /etc/cron.d/ -p wa -k cron_mod
-w /etc/cron.daily/ -p wa -k cron_mod
-w /var/spool/cron/crontabs/ -p wa -k cron_mod
-a always,exit -F arch=b64 -S init_module -S finit_module -S delete_module -F auid>=1000 -F auid!=4294967295 -k kernel_module

# 5. Altération des règles et du service d'audit (anti-forensique)
-w /etc/audit/ -p wa -k audit_tamper
-w /etc/audit/rules.d/ -p wa -k audit_tamper

# 6. Changements de permissions, de propriétaire et d'attributs étendus (setcap, SUID)
-a always,exit -F arch=b64 -S chmod -S fchmod -S fchmodat -S chown -S fchown -S lchown -S fchownat -F auid>=1000 -F auid!=4294967295 -k perm_mod
-a always,exit -F arch=b64 -S setxattr -S lsetxattr -S fsetxattr -S removexattr -S lremovexattr -S fremovexattr -F auid>=1000 -F auid!=4294967295 -k xattr_mod

# 7. Règles conservées : pas de verrouillage immédiat (-e 1), pour pouvoir rejouer les tests
-e 1
RULES
chmod 640 /etc/audit/rules.d/55-soc-privileges.rules
echo "  fichier : $(stat -c '%A %U:%G %s octets %n' /etc/audit/rules.d/55-soc-privileges.rules)"
echo "  sha256  : $(sha256sum /etc/audit/rules.d/55-soc-privileges.rules | cut -d' ' -f1)"
echo

echo "== Chargement par augenrules --load =="
augenrules --load 2>&1 | sed 's/^/  /'
echo "  code retour augenrules = ${PIPESTATUS[0]}"
echo

echo "== Règles actives après chargement =="
auditctl -l | sed 's/^/  /'
echo "  total : $(auditctl -l | wc -l) ligne(s)"
echo

echo "== Statut du moteur d'audit =="
auditctl -s | sed 's/^/  /'
echo

echo "== Journal généré par augenrules (/etc/audit/audit.rules) =="
sed -n '1,80p' /etc/audit/audit.rules | sed 's/^/  /'
echo

echo "== Marqueur de début de scénario =="
auditctl -m "DEBUT-SCENARIO-518 regles chargees $(date -Is)"
sleep 1
ausearch --input /var/log/audit/audit.log -m USER 2>/dev/null | tail -6 | sed 's/^/  /'
