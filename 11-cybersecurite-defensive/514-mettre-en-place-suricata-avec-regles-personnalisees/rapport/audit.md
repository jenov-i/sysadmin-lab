# Rapport d'audit — Suricata avec règles personnalisées

Projet `11-514` · parc VMware `lab-linux-01/02/03` · 17 décembre 2026

## Fiche 1 — Contexte et besoin

Le serveur `lab-linux-02` expose un site Apache et SSH, mais rien n'observait
son trafic réseau : une reconnaissance web, une tentative de lecture de fichier
de secrets ou une série de connexions SSH n'auraient laissé aucune trace
exploitable. Le besoin est un IDS local, avec des règles écrites pour ce
serveur précis, capables de prouver ce qu'elles détectent et ce qu'elles
laissent passer.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Capteur | `lab-linux-02` (192.168.99.12), interface `ens33` |
| Source de test | `lab-linux-01` (192.168.99.11) |
| Logiciel | Suricata 1:6.0.4-3 en mode IDS (AF_PACKET) |
| Réseau protégé | HOME_NET = 192.168.99.0/24 |
| Règles | 5 règles locales, SID 1000001 à 1000005 |
| Sorties | `eve.json`, `fast.log`, `log.pcap.*`, `stats.log` |

## Fiche 3 — Prérequis vérifiés

1. `suricata` absent des trois VM, `ens33` identifiée sur chaque machine.
2. Apache 2.4 déjà actif sur :80 de `lab-linux-02`, SSH sur :22.
3. Suricata 6.0.4 disponible dans les dépôts Ubuntu 22.04.
4. Le serveur dispose de 1,5 Go de RAM disponible et de 17 Go libres sur `/` (relevé le 17/12/2026).
5. Le réseau 192.168.99.0/24 est plat, sans filtrage entre les VM.
6. Le capteur voit le trafic qui lui est destiné (AF_PACKET sans perte).

## Fiche 4 — Architecture et flux

```
lab-linux-01 (.11)                         lab-linux-02 (.12)
  curl / ping / nc ──── HTTP 80, ICMP, SSH 22 ────►  Apache :80, sshd :22
                                                     │
                                              Suricata sur ens33
                                              (AF_PACKET, 2 threads)
                                                     │
                              ┌──────────────────────┼──────────────────┐
                              ▼                      ▼                  ▼
                         eve.json               fast.log          log.pcap.*
                      (JSON structuré)        (1 ligne/alerte)   (paquets bruts)
```

L'approche « capteur sur la cible » convient à un lab de trois machines : le
trafic redirigé vers `.12` traverse forcément l'interface du capteur. En
production, on placerait plutôt Suricata derrière un port miroir du commutateur
ou sur le routeur de sortie (SPAN/TAP).

## Fiche 5 — Règles personnalisées

| SID | Cible | Condition | Classification | Sévérité |
|---|---|---|---|---|
| 1000001 | ICMP vers .12 | `itype:8; icode:0;` | icmp-event | prio 3 |
| 1000002 | HTTP vers .12 | `http.uri; content:"/.env"; nocase` | attempted-recon | prio 2 |
| 1000003 | HTTP vers .12 | `http.user_agent; content:"Nikto"; nocase` | attempted-recon | prio 2 |
| 1000004 | SSH vers .12:22 | `flags:S; flow:to_server,not_established; threshold 5/10 s par src; src ≠ .1` | attempted-admin | prio 1 |
| 1000005 | HTTP vers .12 | `http.uri; content:"/.git/config"; nocase` | attempted-recon | prio 2 |

Les règles ciblent l'adresse `192.168.99.12` plutôt que tout `$HOME_NET` : un
serveur compromis ou bavard sur le même segment ne pollue pas les alertes. La
règle 1000004 utilise un seuil (`type both`, compteur par source) pour
transformer une rafale de SYN en une seule alerte de force brute.

## Fiche 6 — Configuration de Suricata

Modifications appliquées à `/etc/suricata/suricata.yaml` (original conservé en
`suricata.yaml.orig`) :

- `vars.address-groups.HOME_NET` : `[192.168.99.0/24]` ;
- `af-packet` et sections interface : `eth0` → `ens33` ;
- `rule-files` : `suricata.rules` (absent) → `local.rules` ;
- `outputs.pcap-log.enabled` : `no` → `yes`.

Validation : `suricata -T -v` charge les 5 règles sans échec ni avertissement.
Le service `suricata.service` est activé au démarrage.

## Fiche 7 — Journalisation et rotation

- `eve.json` : événements typés (`alert`, `http`, `ssh`, `dns`, `tls`,
  `fileinfo`, `stats`, `flow`), alertes complètes en JSON.
- `fast.log` : une ligne lisible par alerte, avec SID, classification, priorité
  et flux.
- `log.pcap.<epoch>` : capture brute en rotation horodatée, utile pour rejouer
  l'attaque dans Wireshark.
- `stats.log` / événements `stats` : paquets noyau, pertes, compteurs.
- Avant le test, les journaux sont déplacés dans `avant-test/` plutôt que
  supprimés : la campagne repart d'une base propres sans perdre l'historique.

## Fiche 8 — Tests et preuves

| Test | Résultat | Preuve |
|---|---|---|
| 5 règles chargées, 0 échec | ✅ | capture 06, journal 06 |
| Trafic légitime (2 GET) | ✅ 0 alerte | journal 04 |
| Ping ICMP | ✅ 3 alertes SID 1000001 | captures 03/04, journal 04 |
| `GET /.env` | ✅ 1 alerte SID 1000002 | captures 03/04, journal 04 |
| `User-Agent: Nikto` | ✅ 1 alerte SID 1000003 | captures 03/04, journal 04 |
| `GET /.git/config` | ✅ 1 alerte SID 1000005 | captures 03/04, journal 04 |
| 7 SYN SSH en < 10 s | ✅ 1 alerte SID 1000004 | captures 03/04, journal 04 |
| Capture sans perte | ✅ 5 378 paquets, `kernel_drops: 0` | capture 05 |
| Paquets du test dans le pcap | ✅ ICMP echo + SYN :22 | capture 05, journal 06 |

## Fiche 9 — Problèmes et correctifs

| Problème | Diagnostic | Correctif |
|---|---|---|
| Verrou dpkg plusieurs minutes | `unattended-upgrades` au démarrage | boucle d'attente 15 × 20 s |
| Alertes ICMP parasites de keepalived | `-> $HOME_NET` couvrait .11 et .12 | ciblage strict de `.12` |
| Risque d'auto-alerte SSH | scripts d'admin depuis 192.168.99.1 | exclusion de `.1` dans la règle |
| `SC_WARN_POOR_RULE` sur la règle SYN | pas de direction de flux | `flow:to_server,not_established` |
| Nom de pcap horodaté | comportement Suricata 6 | lecture via `ls -t log.pcap*` |

## Fiche 10 — Conclusion et suite

L'IDS est opérationnel et chaque règle a été déclenchée par un trafic réel
depuis une autre VM, sans faux positif sur le trafic légitime ; les paquets
correspondants sont conservés. Limites assumées :

- jeu de règles limité à 5 signatures maison, sans règles communautaires ;
- mode IDS seul : Suricata alerte mais ne bloque pas ;
- le capteur voit le trafic de sa propre interface ; un vrai point de coupure
  (miroir, TAP, passerelle) est nécessaire hors lab ;
- pas d'expédition des alertes vers un SIEM ni de corrélation.

Suite recommandée : intégrer ET Open avec `suricata-update`, expédier
`eve.json` vers Wazuh ou Graylog, ajouter des règles sur les chemins
d'administration et les User-Agent de scanners connus, puis tester le mode IPS
sur un VLAN isolé.
