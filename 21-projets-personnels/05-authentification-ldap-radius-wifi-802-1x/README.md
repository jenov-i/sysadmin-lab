# Authentification centralisée LDAP / RADIUS & Wi-Fi 802.1X

## Objectif

Centraliser les identités dans un annuaire OpenLDAP et authentifier les accès réseau, notamment Wi-Fi en 802.1X, via un serveur FreeRADIUS couplé à l’annuaire. Le support couvre aussi la gestion des certificats, la sécurisation des transactions LDAP par TLS, la protection d’un site web par authentification LDAP et le couplage avec des applications.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Support de travaux pratiques « Services avancés et sécurité » (90 pages, 2023) — projet académique ESGAE / M1 |
| Annuaire | OpenLDAP (`slapd`, `ldap-utils`), configuration OLC, schémas, fichiers LDIF |
| Authentification | FreeRADIUS 3 et modules `ldap`, clients et utilisateurs RADIUS |
| Sécurité | Certificats et TLS/SSL, test `ldaps`, mots de passe SSHA, ACL LDAP |
| Accès web | Apache avec authentification par annuaire LDAP |
| Wi-Fi | RADIUS + 802.1X avec pfSense / point d’accès et VLAN d’accès |
| Réseau | Exemple d’adressage `192.168.5.187` → `ldap.ist.cf` ; port RADIUS 1812 et accounting 1813 |

## Architecture

```
Postes / clients Wi-Fi 802.1X
   │ EAPOL-RADIUS
   ▼
Point d’accès / pfSense (VLAN d’accès) ──► FreeRADIUS 3 (UDP 1812/1813)
                                                  │ module ldap (TLS)
                                                  ▼
                                     OpenLDAP (slapd) — DIT, OU, comptes, groupes
                                                  ▲
Navigateur / application ── HTTPS ──► Apache (auth LDAP) ou client LDAP
Certificats : CA, certificat serveur, clés privées hors du dépôt
```

## Étapes clés

1. **Installation OpenLDAP** — paquets `slapd` et `ldap-utils`, configuration OLC, annuaire de base et création des unités d’organisation.
2. **Fichiers LDIF et comptes** — création d’utilisateurs et de groupes, alimentation avec `ldapadd`, contrôle des attributs et des mots de passe SSHA.
3. **ACL et requêtes** — contrôle des accès par ACL, tests `ldapsearch`, authentification et recherche d’entrées.
4. **Certificats et TLS** — mise en place de l’autorité et des certificats, configuration `ldap.conf`/`slapd` pour TLS, tests `ldaps` et TLS 1.3.
5. **Accès web** — protection d’un site Apache par authentification LDAP et comparaison des comportements selon les comptes.
6. **FreeRADIUS** — installation, configuration du client local, du module LDAP et des utilisateurs, tests `radtest` et écoute du port 1812.
7. **Wi-Fi 802.1X** — configuration du contrôleur/pfSense et du point d’accès pour l’authentification RADIUS et le VLAN d’accès, tests avec clients Wi-Fi.

## Résultat prouvé

Le support documente l’ensemble de la chaîne : annuaire OpenLDAP opérationnel (requêtes, ACL, comptes), certificats et connexions TLS/`ldaps` validées, authentification web par LDAP, serveur FreeRADIUS couplé à l’annuaire avec tests `radtest`, et configuration 802.1X côté accès Wi-Fi. Le portfolio résume le résultat par une authentification 802.1X validée : seuls les comptes de l’annuaire accèdent au réseau Wi-Fi. Les mots de passe et secrets du support ne sont pas recopiés dans cette fiche.

Traçabilité détaillée : [rapport/audit.md](rapport/audit.md) et
[logs/00-source.txt](logs/00-source.txt).

## Problèmes rencontrés

- **Mots de passe et hachage** — nécessité de générer des mots de passe SSHA avec `slappasswd` et de ne jamais publier les secrets.
- **Certificats** — bonne correspondance CN/SAN, permissions des clés privées et tests TLS/`ldaps` à refaire à chaque renouvellement.
- **ACL LDAP** — réglage fin des droits pour que les comptes ne voient que ce qui les concerne.
- **Couplage RADIUS/LDAP** — paramètres de bind, base de recherche et filtres du module `ldap` à valider avant les tests `radtest`.
- **Wi-Fi 802.1X** — configuration coordonnée du point d’accès, du VLAN et du serveur RADIUS ; délais et ports à ouvrir.

## Durée et publication

Fiche publiée le **22 décembre 2026** dans `sysadmin-lab`, catégorie
*Projets personnels & académiques* (`21-projets-personnels`). Elle reprend le projet
« Authentification centralisée LDAP / RADIUS & Wi-Fi 802.1X » de la section « Hors lab » du portfolio. La durée d’exécution n’est pas documentée dans les sources ; aucune durée n’est donc avancée.
