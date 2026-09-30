# Rapport d’audit — Authentification centralisée LDAP / RADIUS & Wi-Fi 802.1X

Projet `21-05` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Centraliser les identités dans un annuaire OpenLDAP et authentifier les accès réseau, notamment Wi-Fi en 802.1X, via un serveur FreeRADIUS couplé à l’annuaire. Le support couvre aussi la gestion des certificats, la sécurisation des transactions LDAP par TLS, la protection d’un site web par authentification LDAP et le couplage avec des applications.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Cadre | Support de travaux pratiques « Services avancés et sécurité » (90 pages, 2023) — projet académique ESGAE / M1 |
| Annuaire | OpenLDAP (`slapd`, `ldap-utils`), configuration OLC, schémas, fichiers LDIF |
| Authentification | FreeRADIUS 3 et modules `ldap`, clients et utilisateurs RADIUS |
| Sécurité | Certificats et TLS/SSL, test `ldaps`, mots de passe SSHA, ACL LDAP |
| Accès web | Apache avec authentification par annuaire LDAP |
| Wi-Fi | RADIUS + 802.1X avec pfSense / point d’accès et VLAN d’accès |
| Réseau | Exemple d’adressage `192.168.5.187` → `ldap.ist.cf` ; port RADIUS 1812 et accounting 1813 |

## Fiche 3 — Prérequis

- VM Ubuntu/Debian avec accès réseau au lab ; paquets `slapd`, `ldap-utils`, `freeradius`, `freeradius-ldap`, Apache.
- Nom DNS ou entrée `/etc/hosts` cohérente entre clients, RADIUS et annuaire.
- Autorité de certification ou certificats de test ; ports 389/636 (LDAP/LDAPS) et 1812/1813 (RADIUS) accessibles.
- Point d’accès ou contrôleur pfSense compatible 802.1X pour les tests Wi-Fi.

## Fiche 4 — Architecture et flux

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

## Fiche 5 — Étapes clés

1. **Installation OpenLDAP** — paquets `slapd` et `ldap-utils`, configuration OLC, annuaire de base et création des unités d’organisation.
2. **Fichiers LDIF et comptes** — création d’utilisateurs et de groupes, alimentation avec `ldapadd`, contrôle des attributs et des mots de passe SSHA.
3. **ACL et requêtes** — contrôle des accès par ACL, tests `ldapsearch`, authentification et recherche d’entrées.
4. **Certificats et TLS** — mise en place de l’autorité et des certificats, configuration `ldap.conf`/`slapd` pour TLS, tests `ldaps` et TLS 1.3.
5. **Accès web** — protection d’un site Apache par authentification LDAP et comparaison des comportements selon les comptes.
6. **FreeRADIUS** — installation, configuration du client local, du module LDAP et des utilisateurs, tests `radtest` et écoute du port 1812.
7. **Wi-Fi 802.1X** — configuration du contrôleur/pfSense et du point d’accès pour l’authentification RADIUS et le VLAN d’accès, tests avec clients Wi-Fi.

## Fiche 6 — Résultats et preuves

Le support documente l’ensemble de la chaîne : annuaire OpenLDAP opérationnel (requêtes, ACL, comptes), certificats et connexions TLS/`ldaps` validées, authentification web par LDAP, serveur FreeRADIUS couplé à l’annuaire avec tests `radtest`, et configuration 802.1X côté accès Wi-Fi. Le portfolio résume le résultat par une authentification 802.1X validée : seuls les comptes de l’annuaire accèdent au réseau Wi-Fi. Les mots de passe et secrets du support ne sont pas recopiés dans cette fiche.

## Fiche 7 — Sécurité et données sensibles

Mots de passe stockés en SSHA dans l’annuaire, ACL LDAP, TLS/`ldaps` et certificats, RADIUS avec clients déclarés, VLAN d’accès distinct. Aucun mot de passe, secret partagé ou clé privée du support n’est publié dans cette fiche.

## Fiche 8 — Problèmes rencontrés

- **Mots de passe et hachage** — nécessité de générer des mots de passe SSHA avec `slappasswd` et de ne jamais publier les secrets.
- **Certificats** — bonne correspondance CN/SAN, permissions des clés privées et tests TLS/`ldaps` à refaire à chaque renouvellement.
- **ACL LDAP** — réglage fin des droits pour que les comptes ne voient que ce qui les concerne.
- **Couplage RADIUS/LDAP** — paramètres de bind, base de recherche et filtres du module `ldap` à valider avant les tests `radtest`.
- **Wi-Fi 802.1X** — configuration coordonnée du point d’accès, du VLAN et du serveur RADIUS ; délais et ports à ouvrir.

## Fiche 9 — Limites

- Le support est un TP de cours : les adresses et comptes d’exemple ne sont pas une architecture de production.
- Pas de haute disponibilité ni de réplication d’annuaire décrites.
- Les tests Wi-Fi dépendent du matériel (point d’accès/pfSense) du laboratoire.

## Fiche 10 — Traçabilité

- `/home/jenos/Documents/MASTER 1/1er SEMESTRE/Administration et sécurité des systèmes d'exploitation Linux/TP_LDAP_radius_securité.pdf` — taille 10540949 octets, SHA-256 `a4315bbdbd902e0ae3b5ac0ac7a1190a8be70ecaecc6bff7a9db82edbc034ea3`, 90 pages, document daté Mon Jul  3 21:14:30 2023 WAT.

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
