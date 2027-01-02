<p align="center">
  <img src="assets/banner.svg" alt="sysadmin-lab, administration systèmes, réseaux et cybersécurité" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Debian-A81D33?style=flat-square&logo=debian&logoColor=white" alt="Debian">
  <img src="https://img.shields.io/badge/Windows_Server-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Windows Server">
  <img src="https://img.shields.io/badge/VMware-607078?style=flat-square&logo=vmware&logoColor=white" alt="VMware">
  <img src="https://img.shields.io/badge/Docker-2496ED?style=flat-square&logo=docker&logoColor=white" alt="Docker">
  <img src="https://img.shields.io/badge/Ansible-EE0000?style=flat-square&logo=ansible&logoColor=white" alt="Ansible">
</p>

## Le laboratoire

Des projets d'administration systèmes, réseaux et cybersécurité, exécutés dans un laboratoire virtualisé puis documentés jusqu'à la preuve : configurations, captures d'écran et journaux de session.

Rien n'est publié sans avoir tourné sur une machine réelle. Chaque projet part d'un besoin, se déroule sur une VM ou un conteneur, et laisse un résultat vérifiable.

**55 projets publiés** dans **13 catégories**, du 2026-03-08 au 2027-01-02.

## Comment c'est construit

| Étape | Ce qui est produit |
|---|---|
| **Exécution** | la manipulation tourne dans une VM Debian ou sur le parc VMware |
| **Preuve** | captures de console et journaux horodatés |
| **Documentation** | README, schéma d'architecture, fichiers de configuration |
| **Contrôle** | liens, images et secrets vérifiés avant publication |

## Projets

<!-- PROJETS:START -->
### Linux · 12

- [Installation de Debian 13 avec partitionnement LVM](01-linux/01-installation-de-debian-13-avec-partitionnement-lvm)
- [Dépôt APT local avec apt-ftparchive et nginx](01-linux/02-depot-apt-local-avec-apt-ftparchive-et-nginx)
- [Configuration réseau avec netplan : IP fixe, passerelle et DNS](01-linux/03-configuration-reseau-avec-netplan-ip-fixe-passerelle-et-dns)
- [Planifier des tâches avec cron et les timers systemd](01-linux/04-planifier-des-taches-avec-cron-et-les-timers-systemd)
- [Maîtriser journalctl : filtres, priorités, persistance des logs](01-linux/05-maitriser-journalctl-filtres-priorites-persistance-des-logs)
- [Configurer le fuseau horaire et la synchronisation NTP avec chrony](01-linux/06-fuseau-horaire-et-synchronisation-ntp-avec-chrony)
- [Personnaliser le shell : alias, prompt, .bashrc et profils par utilisateur](01-linux/07-personnaliser-le-shell-alias-prompt-bashrc-et-profils-par-ut)
- [Installer et configurer un serveur SSH avec bannière et logs détaillés](01-linux/08-installer-et-configurer-un-serveur-ssh-avec-banniere-et-logs)
- [Mettre en place SELinux ou AppArmor sur un service web et corriger les refus](01-linux/38-mettre-en-place-selinux-ou-apparmor-sur-un-service-web-et-co)
- [Mettre en place un cluster de deux nœuds avec Pacemaker et Corosync](01-linux/42-mettre-en-place-un-cluster-de-deux-nuds-avec-pacemaker-et-co)
- [Créer un tableau de bord d'état système en temps réel avec un script et un serveur web léger](01-linux/48-creer-un-tableau-de-bord-d-etat-systeme-en-temps-reel-avec-u)
- [Configurer rsyslog pour centraliser les logs de plusieurs serveurs Linux](01-linux/50-configurer-rsyslog-pour-centraliser-les-logs-de-plusieurs-serveurs-linux)

### Windows Server & Active Directory · 2

- [02-51 — Installer Windows Server 2022 et configurer les rôles de base](02-windows/51-installer-windows-server-2022-et-configurer-les-roles-de-base)
- [Installer Active Directory avec un contrôleur de domaine principal](02-windows/60-installer-active-directory-avec-un-controleur-de-domaine-principal)

### Réseaux (LAN/WAN) · 2

- [Configurer le routage statique entre trois routeurs](03-reseaux/03-configurer-le-routage-statique-entre-trois-routeurs)
- [Concevoir un plan d’adressage IPv4 avec VLSM pour une entreprise de 4 sites](03-reseaux/101-concevoir-un-plan-dadressage-ipv4-avec-vlsm-pour-une-entrepr)

### Pare-feu, VPN & sécurité périmétrique · 2

- [Installer pfSense en VM avec interfaces WAN, LAN et DMZ](04-pare-feu-vpn/151-installer-pfsense-en-vm-avec-interfaces-wan-lan-et-dmz)
- [Déployer un VPN WireGuard multi-sites avec routage](04-pare-feu-vpn/163-deployer-un-vpn-wireguard-multi-sites-avec-routage)

### Supervision & journalisation · 2

- [Installer Zabbix server et superviser un premier hôte Linux](05-supervision/201-installer-zabbix-server-et-superviser-un-premier-hote-linux)
- [Mettre en place Prometheus et node_exporter sur plusieurs serveurs](05-supervision/215-mettre-en-place-prometheus-et-node-exporter-sur-plusieurs-serveurs)

### Sauvegarde & plan de reprise · 3

- [Mettre en place un serveur NAS (OpenMediaVault ou TrueNAS) pour les sauvegardes](07-sauvegarde/18-serveur-nas-openmediavault-avec-comptes-et-quotas)
- [Mettre en place Restic ou BorgBackup avec déduplication et chiffrement](07-sauvegarde/314-mettre-en-place-restic-ou-borgbackup-avec-deduplication)
- [Construire un cluster web haute disponibilité avec Keepalived et HAProxy](07-sauvegarde/338-cluster-web-haute-disponibilite-keepalived-haproxy)

### Services réseau & applicatifs · 4

- [Serveur DNS local avec Bind9 : zones directe et inverse](08-services-reseau/01-serveur-dns-local-avec-bind9-zones-directe-et-inverse)
- [Mettre en place un serveur NTP pour tout le réseau](08-services-reseau/08-mettre-en-place-un-serveur-ntp-pour-tout-le-reseau)
- [Installer Nginx et configurer un site statique avec HTTPS](08-services-reseau/354-installer-nginx-et-configurer-un-site-statique-avec-https)
- [Mettre en place un serveur de base de données MariaDB avec réplication](08-services-reseau/75-serveur-de-base-de-donnees-mariadb-avec-replication)

### Identité, annuaires & PKI · 3

- [Créer sa propre autorité de certification avec OpenSSL](10-identite-pki/04-creer-sa-propre-autorite-de-certification-avec-openssl)
- [Mettre en place du 802.1X filaire avec FreeRADIUS et LDAP](10-identite-pki/465-802-1x-filaire-avec-freeradius-et-ldap)
- [Mettre en place un PKI à deux niveaux (racine hors ligne, intermédiaire en ligne)](10-identite-pki/471-mettre-en-place-un-pki-a-deux-niveaux-racine-hors-ligne-intermediaire-en-ligne)

### 11-cybersecurite-defensive · 7

- [Analyser des logs d’authentification SSH pour repérer la force brute](11-cybersecurite-defensive/503-analyser-des-logs-dauthentification-ssh-pour-reperer-la-forc)
- [Écrire des règles de détection Sigma et les convertir pour un SIEM](11-cybersecurite-defensive/512-ecrire-des-regles-de-detection-sigma-et-les-convertir-pour-u)
- [Mettre en place Suricata avec règles personnalisées](11-cybersecurite-defensive/514-mettre-en-place-suricata-avec-regles-personnalisees)
- [Mettre en place Zeek pour analyser le trafic réseau](11-cybersecurite-defensive/515-mettre-en-place-zeek-pour-analyser-le-trafic-reseau)
- [Configurer l’intégrité des fichiers avec AIDE ou Wazuh FIM](11-cybersecurite-defensive/516-configurer-lintegrite-des-fichiers-avec-aide-ou-wazuh-fim)
- [Détecter une élévation de privilèges Linux avec auditd et des règles](11-cybersecurite-defensive/518-detecter-elevation-de-privileges-linux-avec-auditd)
- [Construire un SOC complet de laboratoire (SIEM, SOAR, gestion de cas)](11-cybersecurite-defensive/538-construire-un-soc-complet-de-laboratoire-siem-soar-gestion-de-cas)

### Tests d'intrusion (lab) · 3

- [Réaliser une attaque CSRF sur une application de test et la corriger](12-tests-intrusion/554-attaque-csrf-sur-application-de-test-et-correction)
- [Réaliser un test d’intrusion complet sur une application volontairement vulnérable (Juice Shop)](12-tests-intrusion/561-test-dintrusion-sur-juice-shop)
- [Réaliser une élévation de privilèges sur une VM Linux volontairement vulnérable](12-tests-intrusion/562-elevation-de-privileges-vm-linux-vulnerable)

### 14-conteneurs-kubernetes · 1

- [Installer Docker et exécuter ses premiers conteneurs](14-conteneurs-kubernetes/01-installer-docker-et-executer-ses-premiers-conteneurs)

### Bases de données & données · 2

- [PostgreSQL : première base avec des tables liées](16-bases-de-donnees/01-postgresql-premiere-base-avec-des-tables-liees)
- [Mettre en place une procédure de migration de schéma de base de données sans interruption](16-bases-de-donnees/74-mettre-en-place-une-procedure-de-migration-de-schema-de-base)

### Projets personnels & académiques · 12

- [LOBA — messagerie instantanée et appels audio/vidéo auto-hébergés](21-projets-personnels/01-loba-messagerie-instantanee-auto-hebergee)
- [Sauvegarde et restauration centralisées avec Bacula et NAS OpenMediaVault](21-projets-personnels/06-sauvegarde-restauration-bacula-nas)
- [Supervision de services avec Nagios Core et notifications Telegram](21-projets-personnels/07-supervision-nagios-core-telegram)
- [Serveur de messagerie Postfix + Dovecot avec anti-spam et antivirus](21-projets-personnels/08-serveur-messagerie-postfix-dovecot)
- [Téléphonie IP avec Kamailio, Asterisk et Linphone](21-projets-personnels/09-telephonie-ip-kamailio-asterisk-linphone)
- [LibreOffice streamé dans le navigateur — Docker, X11 et noVNC](21-projets-personnels/10-libreoffice-streame-dans-le-navigateur-novnc)
- [Sécurité web : attaques et remédiation avec DVWA et OWASP ZAP](21-projets-personnels/11-securite-web-dvwa-attaques-et-remediation)
- [API REST Node.js / MongoDB documentée avec Swagger](21-projets-personnels/12-api-rest-nodejs-mongodb-documentee)
- [Supervision centralisée des logs avec Graylog, OpenSearch et rsyslog](21-projets-personnels/15-supervision-logs-centralises-graylog-opensearch-rsyslog)
- [Déploiement multi-sites de logs centralisés avec Graylog, Beats et WireGuard](21-projets-personnels/16-deploiement-multisites-logs-graylog-beats-wireguard)
- [Projet de Licence — Implémentation d'une solution d'authentification via pfSense, OpenLDAP et FreeRADIUS](21-projets-personnels/17-implmentation-authentification-pfsense-ldap-freeradius)
- [Test d'intrusion sur un serveur Nagios / Wazuh — de la reconnaissance à la compromission root](21-projets-personnels/18-test-dintrusion-serveur-nagios-wazuh)

<!-- PROJETS:END -->

## Contact

Jenovi Dandou · [LinkedIn](https://www.linkedin.com/in/jenovi-dandou) · [Portfolio](https://jenov-i.github.io)
