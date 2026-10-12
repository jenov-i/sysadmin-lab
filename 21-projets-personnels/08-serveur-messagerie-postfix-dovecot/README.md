# Serveur de messagerie Postfix / Dovecot avec anti-spam et antivirus

## Objectif

Déployer un serveur de messagerie complet sur Ubuntu Server 22.04 LTS : Postfix pour le SMTP, Dovecot pour IMAP/POP3, filtrage anti-spam SpamAssassin et antivirus ClamAV, chiffrement TLS/SSL et résolution DNS avec enregistrements MX, SPF, DKIM et DMARC. Le guide décrit une infrastructure de trois VM (serveur + deux clients) et des tests d’envoi/réception avec Thunderbird.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Guide complet de déploiement (43 pages) — Master 1 STN, UE Administration Système & Réseau |
| Système | Ubuntu Server 22.04 LTS ; virtualisation VMware/VirtualBox |
| Machines | 3 VM : serveur mail + 2 clients ; clients Thunderbird Linux et Windows |
| Domaine | `lab.local` |
| Logiciels | Postfix (MTA), Dovecot (MDA/IMAP/POP3), SpamAssassin, ClamAV, TLS/SSL |
| DNS | Bind9 / enregistrements MX, SPF, DKIM, DMARC (portfolio) |
| Second document | `Conception et implémentation d’un serveur de messagerie avec LDAP-Postfix et Dovecot` présenté par un autre auteur : utilisé uniquement comme contexte, non revendiqué ici. |

## Architecture

```
Clients (Thunderbird Linux/Windows)
   │ SMTP 25/587/465      │ IMAP 143/993 · POP3 110/995
   ▼                      ▼
Postfix (MTA) ──► ClamAV (antivirus) ──► SpamAssassin (anti-spam)
   │
   ▼
Dovecot (MDA, boîtes Maildir, authentification)
   ▲
Bind9 / DNS : MX, SPF, DKIM, DMARC · certificats TLS/SSL
```

## Étapes clés

1. **Théorie et architecture** — rôles MTA/MDA/MUA, SMTP, IMAP, POP3, Postfix, Dovecot, SpamAssassin, ClamAV, TLS et DNS.
2. **Conception** — schéma réseau, plan d’adressage, rôles des machines, ports et flux.
3. **Préparation des VM** — création des trois VM, Ubuntu Server 22.04, nom d’hôte, résolution, IP statique, Chrony et mises à jour.
4. **Postfix** — installation, `main.cf`, domaines et comptes, relais et paramètres TLS.
5. **Dovecot** — installation, protocoles IMAP/POP3, authentification, boîtes aux lettres et chiffrement TLS.
6. **Filtrage** — intégration de SpamAssassin et ClamAV, contre-échantillons GTUBE et EICAR.
7. **DNS** — MX, SPF, DKIM et DMARC, reverse et résolution interne.
8. **Tests** — envoi/réception entre clients Thunderbird, tests GTUBE (spam) et EICAR (virus), `doveadm auth test`, analyse des logs.

## Résultat prouvé

Le guide (43 pages) détaille l’installation, la configuration et une liste de tests de validation attendus : envoi Alice → Bob reçu dans Thunderbird, détection du test spam GTUBE avec `[SPAM]`, détection du test antivirus EICAR, authentification Dovecot et contrôle des ports. Le portfolio résume une messagerie opérationnelle en interne avec filtrage anti-spam/antivirus et DNS maîtrisé. Les résultats attendus sont documentés ; aucune capture d’exécution n’est reproduite dans ce dépôt.

Traçabilité détaillée : [rapport/audit.md](rapport/audit.md) et
[logs/00-source.txt](logs/00-source.txt).

## Problèmes rencontrés

- **DNS** — absence ou mauvaise configuration des enregistrements MX/SPF/DKIM/DMARC bloquant l’envoi ou la réputation.
- **Certificats TLS** — certificats et chemins à configurer à la fois dans Postfix et Dovecot.
- **Ports filtrés** — ports SMTP/IMAP/SMTPS/IMAPS à ouvrir dans le pare-feu.
- **Authentification Dovecot** — erreurs de format de boîte ou de mot de passe à diagnostiquer avec `doveadm auth test`.
- **Filtrage** — intégration SpamAssassin/ClamAV à tester séparément avant l’envoi réel.

## Durée et publication

Fiche publiée le **22 décembre 2026** dans `sysadmin-lab`, catégorie
*Projets personnels & académiques* (`21-projets-personnels`). Elle reprend le projet
« Serveur de messagerie Postfix / Dovecot » de la section « Hors lab » du portfolio. La durée d’exécution n’est pas documentée dans les sources ; aucune durée n’est donc avancée.
