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

**26 projets publiés** dans **9 catégories**, du 2026-11-15 au 2026-12-02.

## Comment c'est construit

| Étape | Ce qui est produit |
|---|---|
| **Exécution** | la manipulation tourne dans une VM Debian ou sur le parc VMware |
| **Preuve** | captures de console et journaux horodatés |
| **Documentation** | README, schéma d'architecture, fichiers de configuration |
| **Contrôle** | liens, images et secrets vérifiés avant publication |

## Projets

<!-- PROJETS:START -->
| Projet | Catégorie | Date |
|---|---|---|
| [02-51 — Installer Windows Server 2022 et configurer les rôles de base](02-windows/51-installer-windows-server-2022-et-configurer-les-roles-de-base) | Windows Server & Active Directory | 2026-12-02 |
| [Mettre en place un PKI à deux niveaux (racine hors ligne, intermédiaire en ligne)](10-identite-pki/471-mettre-en-place-un-pki-a-deux-niveaux-racine-hors-ligne-intermediaire-en-ligne) | Identité, annuaires & PKI | 2026-12-01 |
| [Construire un cluster web haute disponibilité avec Keepalived et HAProxy](07-sauvegarde/338-cluster-web-haute-disponibilite-keepalived-haproxy) | Sauvegarde & plan de reprise | 2026-12-01 |
| [Mettre en place Restic ou BorgBackup avec déduplication et chiffrement](07-sauvegarde/314-mettre-en-place-restic-ou-borgbackup-avec-deduplication) | Sauvegarde & plan de reprise | 2026-12-01 |
| [Déployer un VPN WireGuard multi-sites avec routage](04-pare-feu-vpn/163-deployer-un-vpn-wireguard-multi-sites-avec-routage) | Pare-feu, VPN & sécurité périmétrique | 2026-12-01 |
| [Créer un tableau de bord d'état système en temps réel avec un script et un serveur web léger](01-linux/48-creer-un-tableau-de-bord-d-etat-systeme-en-temps-reel-avec-u) | Linux | 2026-12-01 |
| [Personnaliser le shell : alias, prompt, .bashrc et profils par utilisateur](01-linux/07-personnaliser-le-shell-alias-prompt-bashrc-et-profils-par-ut) | Linux | 2026-12-01 |
| [Réaliser un test d’intrusion complet sur une application volontairement vulnérable (Juice Shop)](12-tests-intrusion/561-test-dintrusion-sur-juice-shop) | Tests d'intrusion (lab) | 2026-11-30 |
| [Mettre en place SELinux ou AppArmor sur un service web et corriger les refus](01-linux/38-mettre-en-place-selinux-ou-apparmor-sur-un-service-web-et-co) | Linux | 2026-11-30 |
| [Mettre en place du 802.1X filaire avec FreeRADIUS et LDAP](10-identite-pki/465-802-1x-filaire-avec-freeradius-et-ldap) | Identité, annuaires & PKI | 2026-11-27 |
| [Réaliser une attaque CSRF sur une application de test et la corriger](12-tests-intrusion/554-attaque-csrf-sur-application-de-test-et-correction) | Tests d'intrusion (lab) | 2026-11-23 |
| [Configurer le fuseau horaire et la synchronisation NTP avec chrony](01-linux/06-fuseau-horaire-et-synchronisation-ntp-avec-chrony) | Linux | 2026-11-19 |
| [Installer Nginx et configurer un site statique avec HTTPS](08-services-reseau/354-installer-nginx-et-configurer-un-site-statique-avec-https) | Services réseau & applicatifs | 2026-11-18 |
| [Mettre en place un serveur NAS (OpenMediaVault ou TrueNAS) pour les sauvegardes](07-sauvegarde/18-serveur-nas-openmediavault-avec-comptes-et-quotas) | Sauvegarde & plan de reprise | 2026-11-17 |
| [Mettre en place une procédure de migration de schéma de base de données sans interruption](16-bases-de-donnees/74-mettre-en-place-une-procedure-de-migration-de-schema-de-base) | Bases de données & données | 2026-11-15 |
| [PostgreSQL : première base avec des tables liées](16-bases-de-donnees/01-postgresql-premiere-base-avec-des-tables-liees) | Bases de données & données | 2026-11-15 |
| [Créer sa propre autorité de certification avec OpenSSL](10-identite-pki/04-creer-sa-propre-autorite-de-certification-avec-openssl) | Identité, annuaires & PKI | 2026-11-15 |
| [Mettre en place un serveur de base de données MariaDB avec réplication](08-services-reseau/75-serveur-de-base-de-donnees-mariadb-avec-replication) | Services réseau & applicatifs | 2026-11-15 |
| [Mettre en place un serveur NTP pour tout le réseau](08-services-reseau/08-mettre-en-place-un-serveur-ntp-pour-tout-le-reseau) | Services réseau & applicatifs | 2026-11-15 |
| [Serveur DNS local avec Bind9 : zones directe et inverse](08-services-reseau/01-serveur-dns-local-avec-bind9-zones-directe-et-inverse) | Services réseau & applicatifs | 2026-11-15 |
| [Configurer le routage statique entre trois routeurs](03-reseaux/03-configurer-le-routage-statique-entre-trois-routeurs) | Réseaux (LAN/WAN) | 2026-11-15 |
| [Maîtriser journalctl : filtres, priorités, persistance des logs](01-linux/05-maitriser-journalctl-filtres-priorites-persistance-des-logs) | Linux | 2026-11-15 |
| [Planifier des tâches avec cron et les timers systemd](01-linux/04-planifier-des-taches-avec-cron-et-les-timers-systemd) | Linux | 2026-11-15 |
| [Configuration réseau avec netplan : IP fixe, passerelle et DNS](01-linux/03-configuration-reseau-avec-netplan-ip-fixe-passerelle-et-dns) | Linux | 2026-11-15 |
| [Dépôt APT local avec apt-ftparchive et nginx](01-linux/02-depot-apt-local-avec-apt-ftparchive-et-nginx) | Linux | 2026-11-15 |
| [Installation de Debian 13 avec partitionnement LVM](01-linux/01-installation-de-debian-13-avec-partitionnement-lvm) | Linux | 2026-11-15 |

<!-- PROJETS:END -->

## Contact

Jenovi Dandou · [LinkedIn](https://www.linkedin.com/in/jenovi-dandou) · [Portfolio](https://jenov-i.github.io)
