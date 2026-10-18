# Téléphonie IP avec Kamailio, Asterisk et Linphone

## Objectif

Construire un laboratoire VoIP/SIP avancé sous VMware : Kamailio comme proxy et registrar SIP, Asterisk comme IP-PBX avec Bind9 pour la résolution, et des clients Linphone pour les appels internes, la messagerie vocale, la conférence audio et l’analyse des traces SIP/RTP avec Wireshark.

## Environnement

| Élément | Détail |
|---|---|
| Cadre | Guide de laboratoire VoIP/SIP TP0 à TP8 (49 pages) ; rapport « Téléphonie sur IP et Services » (107 pages) |
| Réseau | VMware Workstation, réseau host-only `192.168.50.0/24` |
| Serveurs | Ubuntu Server 24.04 LTS |
| Proxy SIP | Kamailio — `192.168.50.20` |
| IP-PBX et DNS | Asterisk + Bind9 — `192.168.50.30` |
| Clients | Ubuntu Desktop 24.04 LTS avec Linphone — `192.168.50.40` et `192.168.50.41` |
| Outils | Wireshark, clients et serveurs SIP, protocoles SIP/SDP/RTP/RTCP, DNS ENUM |

## Architecture

```
Linphone client 1 .40            Linphone client 2 .41
        │ SIP register/invite             ▲
        ▼                                 │
Kamailio .20 (proxy/registrar SIP) ──────┘
        │ trunk SIP (PJSIP)
        ▼
Asterisk .30 (IP-PBX : dialplan, voicemail, confbridge)
        │ Bind9 : résolution des noms de domaine SIP / ENUM
        ▼
Flux média RTP/RTCP entre clients (codecs audio) — analysés par Wireshark
SIP : 5060/UDP ou TCP · RTP : plage dynamique
```

## Étapes clés

1. **TP0–TP1 : socle** — préparation de VMware, réseau host-only `192.168.50.0/24`, VM serveurs et clients, bases SIP/SDP/RTP/RTCP.
2. **TP2 : DNS** — configuration de Bind9 et résolution des noms de domaine SIP / ENUM.
3. **TP3–TP4 : Kamailio** — installation, configuration du proxy/registrar, écoute et enregistrement des clients Linphone.
4. **TP5 : plan de numérotation** — routes et règles de routage entre clients et serveur.
5. **TP6 : Asterisk** — installation, configuration PJSIP (`pjsip.conf`), trunk vers Kamailio, dialplan (`extensions.conf`) et tests d’appels.
6. **TP7 : messagerie vocale** — `voicemail.conf`, intégration au dialplan et test.
7. **TP8 : conférence** — `confbridge.conf`, dialplan de conférence et analyse RTP.
8. **Analyse** — captures Wireshark des échanges SIP et des flux RTP/RTCP ; diagnostic des erreurs fréquentes Asterisk.

## Résultat prouvé

Le guide de 49 pages couvre les TP0 à TP8 avec objectifs, configurations, commandes de vérification et conclusions par TP ; le rapport de 107 pages apporte le cadre académique de la téléphonie sur IP. Le portfolio indique que les appels internes entre clients SIP fonctionnent, avec enregistrement et routage maîtrisés, et des traces SIP analysées. **Réserve** : le guide fourni est un support de TP ; les captures d’exécution ne sont pas jointes à ce dépôt.

Traçabilité détaillée : [rapport/audit.md](rapport/audit.md) et
[logs/00-source.txt](logs/00-source.txt).

## Problèmes rencontrés

- **Enregistrement SIP** — mauvaise adresse/port du registrar ou du trunk PJSIP empêchant l’enregistrement des clients.
- **NAT et réseau host-only** — flux SIP/RTP asymétriques ou bloqués si l’adresse annoncée dans SDP est incorrecte.
- **Dialplan** — contexte, priorités et motifs de numérotation à vérifier avant chaque test d’appel.
- **Codecs** — négociation SDP et codecs disponibles entre Linphone et Asterisk.
- **Erreurs fréquentes** — le guide consacre une section aux erreurs Asterisk courantes et aux vérifications CLI.

## Durée et publication

Fiche publiée le **22 décembre 2026** dans `sysadmin-lab`, catégorie
*Projets personnels & académiques* (`21-projets-personnels`). Elle reprend le projet
« Téléphonie IP — Kamailio, Asterisk & Linphone » de la section « Hors lab » du portfolio. La durée d’exécution n’est pas documentée dans les sources ; aucune durée n’est donc avancée.
