#!/usr/bin/env bash
# 07-joindre-linux.sh — joint une VM Ubuntu 22.04 au domaine entreprise.lab
# (realmd / SSSD / Kerberos / adcli), installe la CA racine et restreint
# l'accès SSH au groupe GG_LINUX_SSH.
#
# Exécution : sudo bash 07-joindre-linux.sh
#   stdin    : ligne 1 = mot de passe du compte Administrateur du domaine,
#              ligne 2 = mot de passe du compte de test chloe.diallo
#              (jamais journalisés, lus avant toute commande)
#   Variable : CA_FILE = chemin de la racine CA (format PEM/DER)
set -uo pipefail

IFS= read -r ADMIN_PWD || true
IFS= read -r CHLOE_PWD || true

DOMAINE="entreprise.lab"
DC="192.168.99.21"
OU="OU=Linux,OU=Postes,OU=Entreprise,DC=entreprise,DC=lab"
GROUPE="GG_LINUX_SSH@entreprise.lab"
CA_SRC="${CA_FILE:-/tmp/entreprise-lab-root-ca.crt}"
YAML="/etc/netplan/01-lab.yaml"
export DEBIAN_FRONTEND=noninteractive

echo "== 0. Contexte =="
echo "date          : $(date -Is)"
echo "hôte          : $(hostname)"
. /etc/os-release 2>/dev/null || true
echo "OS            : ${PRETTY_NAME:-inconnu}"
echo "identité      : $(id -un)"
if [ "$(id -u)" -ne 0 ]; then
    echo "ERREUR : ce script doit être exécuté en root (sudo)."
    exit 1
fi

echo ""
echo "== 1. Bascule du DNS client vers le contrôleur de domaine ($DC) =="
echo "-- avant --"
cat "$YAML"
cp -a "$YAML" "/etc/netplan/01-lab.yaml.avant-ad" 2>/dev/null || true
if grep -q "192.168.99.21" "$YAML"; then
    echo "DNS déjà réglé sur $DC"
else
    sed -i -E 's/^([[:space:]]*)addresses: \[[^]]*192\.168\.99\.[0-9]+, *1\.1\.1\.1\]/\1addresses: [192.168.99.21]\n\1search: [entreprise.lab]/' "$YAML"
fi
echo "-- après --"
cat "$YAML"
netplan generate || { echo "ERREUR : netplan generate a échoué"; exit 1; }
netplan apply
sleep 3
resolvectl flush-caches 2>/dev/null || true
echo "-- resolved --"
resolvectl status ens33 2>/dev/null | grep -E "DNS Servers|DNS Domain|Current DNS|DNS\.Entreprise" || true
resolvectl status 2>/dev/null | grep -E "Current DNS Server|DNS Servers|DNS Domain" | head -6 || true
echo "-- résolution --"
getent hosts "lab-win-01.$DOMAINE" || echo "ECHEC résolution lab-win-01.$DOMAINE"
resolvectl query "lab-win-01.$DOMAINE" 2>&1 | head -3 || true
resolvectl query --type=SRV "_ldap._tcp.dc._msdcs.$DOMAINE" 2>&1 | head -6 || true

echo ""
echo "== 2. Installation des paquets d'intégration AD =="
echo "krb5-config krb5-config/default_realm string ENTREPRISE.LAB" | debconf-set-selections
echo "krb5-config krb5-config/kerberos_servers string lab-win-01.entreprise.lab" | debconf-set-selections
echo "samba-common samba-common/workgroup string WORKGROUP" | debconf-set-selections
echo "samba-common samba-common/dhcp boolean true" | debconf-set-selections
OPT_APT="-o DPkg::Lock::Timeout=300"
apt-get $OPT_APT update -qq 2>&1 | tail -2
apt-get $OPT_APT install -y -qq \
    realmd sssd sssd-tools adcli krb5-user \
    libnss-sss libpam-sss samba-common-bin \
    oddjob oddjob-mkhomedir 2>&1 | tail -8
echo "paquets installés : $(dpkg-query -W -f='${Package} ${Version}\n' realmd sssd adcli krb5-user libnss-sss libpam-sss 2>/dev/null | tr '\n' ';')"
pam-auth-update --enable mkhomedir 2>&1 | tail -2
systemctl enable --now oddjobd 2>&1 | tail -1 || true

echo ""
echo "== 3. Installation de la CA racine Entreprise-Lab-Root-CA =="
if [ -f "$CA_SRC" ]; then
    install -m 0644 "$CA_SRC" /usr/local/share/ca-certificates/entreprise-lab-root-ca.crt
    update-ca-certificates 2>&1 | tail -3
else
    echo "AVERTISSEMENT : CA introuvable à $CA_SRC"
fi
openssl x509 -in /usr/local/share/ca-certificates/entreprise-lab-root-ca.crt -noout -subject -issuer -fingerprint -sha256 -dates 2>&1 || true
echo "-- LDAPS 636 avec validation de la chaîne --"
echo | openssl s_client -connect "$DC:636" -servername "lab-win-01.$DOMAINE" \
    -CAfile /etc/ssl/certs/ca-certificates.crt -verify_return_error 2>&1 | \
    grep -E "subject=|issuer=|Verify return code|Verification error" | head -5

echo ""
echo "== 4. Découverte du domaine =="
realm discover "$DOMAINE" 2>&1

echo ""
echo "== 5. Jonction au domaine =="
if realm list 2>/dev/null | grep -q "^$DOMAINE$"; then
    echo "Déjà membre de $DOMAINE"
else
    printf '%s\n' "$ADMIN_PWD" | realm join --user=Administrateur \
        --computer-ou="$OU" --os-name="Ubuntu" --os-version="22.04" \
        -v "$DOMAINE" 2>&1
    rc=$?
    echo "realm join : code $rc"
    if [ "$rc" -ne 0 ]; then
        echo "ERREUR : jonction impossible"
        exit "$rc"
    fi
fi
echo "-- realm list --"
realm list 2>&1
echo "-- sssd --"
systemctl is-active sssd 2>&1
sssctl domain-status "$DOMAINE" 2>&1 | head -12

echo ""
echo "== 6. Restriction des ouvertures de session au groupe GG_LINUX_SSH =="
realm deny --all 2>&1
realm permit --groups "$GROUPE" 2>&1
echo "-- politique dans realm list --"
realm list 2>&1 | grep -E "^  (login-formats|login-policy|configured|domain-name|realm-name)"
echo "-- sssd.conf (extraits) --"
grep -E "^(domains|default_domain_suffix|use_fully_qualified_names|access_provider|simple_allow_groups|ad_domain|krb5_realm|ldap_id_mapping) *=" /etc/sssd/sssd.conf 2>/dev/null || true
systemctl restart sssd 2>&1 | tail -1 || true
sleep 2
echo "-- identités AD résolues par SSSD --"
id "chloe.diallo@$DOMAINE" 2>&1
id "bruno.kone@$DOMAINE" 2>&1
id "alice.martin@$DOMAINE" 2>&1

echo ""
echo "== 7. Authentification Kerberos du compte chloe.diallo =="
# kinit 1.19 (Ubuntu 22.04) lit le mot de passe sur le terminal : on lui fournit
# un pseudo-terminal via pty.fork() et on répond au prompt depuis un fichier
# temporaire (chmod 600, supprimé immédiatement après, jamais journalisé).
umask 077
printf '%s' "$CHLOE_PWD" > /root/.kinit-pass
chmod 600 /root/.kinit-pass
python3 - <<'PY'
import os, pty, select, sys, time
mdp = open('/root/.kinit-pass', 'rb').read().strip()
pid, fd = pty.fork()
if pid == 0:
    os.execvp('kinit', ['kinit', 'chloe.diallo@ENTREPRISE.LAB'])
tampon = b''
envoye = False
debut = time.time()
statut = None
while time.time() - debut < 25:
    lus, _, _ = select.select([fd], [], [], 0.5)
    if lus:
        try:
            bloc = os.read(fd, 4096)
        except OSError:
            break
        if not bloc:
            break
        sys.stdout.write(bloc.decode('utf-8', errors='replace'))
        sys.stdout.flush()
        tampon += bloc
        if not envoye and b'assword' in tampon:
            os.write(fd, mdp + b'\n')
            envoye = True
    fini, st = os.waitpid(pid, os.WNOHANG)
    if fini == pid:
        statut = st
        break
if statut is None:
    _, statut = os.waitpid(pid, 0)
sys.exit(os.waitstatus_to_exitcode(statut))
PY
rc_kinit=$?
rm -f /root/.kinit-pass
if [ "$rc_kinit" -eq 0 ]; then echo "kinit : OK (ticket TGT obtenu)"; else echo "kinit : ECHEC (code $rc_kinit)"; fi
klist 2>&1 | head -8
kdestroy 2>&1 || true

echo ""
echo "== 8. Keytab machine =="
klist -kte /etc/krb5.keytab 2>&1 | sed -n '1,8p'
echo "fin du script : $(date -Is)"
