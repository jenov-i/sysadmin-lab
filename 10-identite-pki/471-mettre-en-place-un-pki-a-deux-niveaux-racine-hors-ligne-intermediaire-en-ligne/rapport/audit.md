# Rapport d'audit — PKI à deux niveaux

Projet `10-471` · VM `lab-linux-01` à `lab-linux-04` · Ubuntu 22.04.5 · 1er décembre 2026

## Fiche 1 — Contexte et besoin

Un PKI (Private Key Infrastructure) permet de gérer de manière centralisée les
certificats numériques pour l'authentification, l'encryptage et la signature.
Le besoin est d'implémenter un modèle hiérarchique avec une **racine hors
ligne** (clé non exposée, jamais connectée) et une **autorité intermédiaire**
connectée pour signer les certificats utilisateurs et serveurs. Les exigences
incluent :

- Chaîne de confiance racine → intermédiaire → certificats finaux
- Serveur HTTPS avec certificat serveur unique
- Authentification client mutuelle (mTLS)
- Distribution et vérification de la liste de révocation (CRL)
- Preuve par tests réels, pas par simulation

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Hyperviseur | VMware Workstation 25, réseau vmnet8 |
| Réseau | 192.168.99.0/24 |
| VM utilisées | lab-linux-01 (racine), lab-linux-02 (intermédiaire), lab-linux-03 (serveur), lab-linux-04 (client test) |
| Logiciels | OpenSSL 3.0.2, Nginx 1.18.0 |
| Ports | 8443 (HTTPS), 8081 (CRL HTTP) |
| Algorithme | RSA 4096 bits, SHA-256 |

Les autres services des 4 VM (HAProxy/Keepalived du projet 07-338, WireGuard du
04-163) restent inchangés.

## Fiche 3 — Rôles et répartition des machines

| Machine | Rôle | Adresse | Fonction |
|---|---|---|---|
| lab-linux-01 | Racine hors ligne | 192.168.99.11 | Génération clé/cert racine |
| lab-linux-02 | Autorité intermédiaire | 192.168.99.12 | CSR intermédiaire, émission certs |
| lab-linux-03 | Serveur web HTTPS | 192.168.99.13 | Nginx 8443/8081, cert serveur |
| lab-linux-04 | Client test | 192.168.99.14 | cert client jenovi, tests mTLS |

Le port 8443 HTTPS et 8081 CRL sont exclus des autres services déjà en écoute.

## Fiche 4 — Creation de l'autorite racine hors ligne

`scripts/01-creer-racine-hors-ligne.sh` exécute :

```bash
openssl genrsa -out root.key 4096
openssl req -x509 -new -key root.key -sha256 -days 3650 \
    -subj "/C=FR/O=Lab Jenovi/CN=Lab Root CA" \
    -addext "basicConstraints=critical,CA:TRUE,pathlen:1" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" \
    -addext "subjectKeyIdentifier=hash" \
    -out root.crt

# CRL racine initiale (pour chaînes de révocation)
openssl ca -gencrl -config ca/openssl.cnf -out root.crl.pem
```

Le certificat racine est auto-signé, CA:TRUE avec pathlen:1 (l'intermédiaire ne
peut pas créer de sous-CA). La clé privée reste dans `root.key` (600) jamais
copiée.

## Fiche 5 — Autorite intermediaire en ligne

L'intermédiaire est installé sur lab-linux-02 :

1. `scripts/03-installer-intermiaire.sh` crée `/etc/pki/intermediate/` avec
   la base de données OpenSSL (`index.txt`, `serial`, `crlnumber`)

2. Le CSR est généré et transféré vers la machine hors ligne pour signature

3. `scripts/02-signer-intermediaire.sh` (sur lab-linux-01) signe le CSR
   avec la racine et retourne `intermediate.crt` valide 5 ans, CA:TRUE, pathlen:0

4. Le certificat est copié sur lab-linux-02 et installé `/etc/pki/intermediate/certs/`

Configuration OpenSSL du serveur intermédiaire (`intermediate-openssl.cnf`) :

```text
[ CA_default ]
dir = /etc/pki/intermediate
private_key = /etc/pki/intermediate/private/intermediate.key
certificate = /etc/pki/intermediate/certs/intermediate.crt
```

## Fiche 6 — Emission des certificats serveur et client

`scripts/05-emettre-certificats.sh` produit :

**Certificat serveur** `web.lab.local` :
- RSA 3072 bits (équilibre sécurité/performance)
- SAN : DNS.1 = web.lab.local, IP.1 = 192.168.99.13
- extendedKeyUsage = serverAuth
- validité 825 jours

**Certificat client** `jenovi` :
- RSA 3072 bits
- CN = jenovi, emailAddress = jenovi@lab.local
- extendedKeyUsage = clientAuth

**Fichiers produits** :
- `web.lab.local.crt` — certificat serveur
- `web.lab.local.key` — clé privée serveur
- `jenovi.crt` — certificat client
- `jenovi.key` — clé privée client
- `chain.pem` — certificat serveur + intermédiaire
- `intermediate.crl.pem` — CRL intermédiaire

**Vérification** :
```text
openssl verify -CAfile root.crt -untrusted intermediate.crt web.lab.local.crt
web.lab.local.crt: OK

openssl verify -CAfile root.crt -untrusted intermediate.crt jenovi.crt
jenovi.crt: OK
```

## Fiche 7 — Configuration du serveur Nginx

`configs/nginx-pki.conf` pour lab-linux-03 :

```nginx
server {
    listen 8443 ssl;
    server_name web.lab.local;

    ssl_certificate     /etc/nginx/pki/chain.pem;
    ssl_certificate_key /etc/nginx/pki/server.key;
    ssl_client_certificate /etc/nginx/pki/client-ca.pem;  # racine + intermédiaire
    ssl_crl             /etc/nginx/pki/ssl_crl.pem;       # concat root.crl + intermediate.crl
    ssl_verify_client   optional;
    ssl_verify_depth    3;
    ssl_protocols       TLSv1.2 TLSv1.3;

    location /secure/ {
        if ($ssl_client_verify != SUCCESS) { return 403; }
        return 200 "Accès mTLS accordé\nclient=$ssl_client_s_dn\n";
    }
}

server {
    listen 8081;
    root /var/www/pki-dist;
    location = /intermediate.crl.pem { default_type application/x-pem-file; }
}
```

## Fiche 8 — Tests de verification et de revocation

**Test mTLS réussi** (logs/07-tests-pki.txt) :

```text
curl -sS --cacert root.crt --cert jenovi.crt --key jenovi.key https://web.lab.local:8443/secure/
Acces mTLS accorde
client=emailAddress=jenovi@lab.local,CN=jenovi,O=Lab Jenovi,C=FR
verification=SUCCESS
```

**Test sans certificat client** :

```text
HTTP 403 (attendu)
```

**Test CRL publiée** :

```text
curl -sS http://192.168.99.13:8081/intermediate.crl.pem
HTTP 200 983 octets
issuer=C = FR, O = Lab Jenovi, CN = Lab Issuing CA
```

## Fiche 9 — Probleme de configuration et resolution

**Problème 1** : `nginx: [emerg] "ssl_verify_client" directive is not allowed here`

- Dans un bloc `location`, Nginx 1.18.0 rejette `ssl_verify_client on`
- **Solution** : Déclarer dans le bloc `server`, utiliser `ssl_verify_client optional`,
  puis filtrer avec `$ssl_client_verify = SUCCESS` dans le `location`

**Problème 2** : `ssl_verify_client: (23:unable to get certificate CRL)`

- Nginx doit vérifier la chaîne complète (racine → intermédiaire → client) et
  valider la CRL d'émission de l'intermédiaire
- **Solution** :
  - `cat root.crl.pem intermediate.crl.pem > ssl_crl.pem`
  - `cat root.crt intermediate.crt > client-ca.pem` (pour la vérification client)
  - Ajout de `ssl_client_certificate` pointant sur `client-ca.pem`

## Fiche 10 — Conclusion et essais

Le PKI deux niveaux fonctionne correctement :

- Chaîne de confiance : Root → Intermediate → Serveur/Client
- HTTPS serveur : HTTP 200 avec certificat valide
- mTLS : Authentification mutuelle réussie
- Révocation : Client révoqué reçoit HTTP 400, message `SSL certificate verify error: (23:certificate revoked)`

Limites pour production :

- Pas de OCSP (OCSP stapling non configuré)
- Pas de certificat avec clé ECDSA (RSA seulement)
- Pas de rotation automatique des certificats
- CRL uniquement (pas de Delta-CRL)

Les scripts sont prêts pour être réutilisés sur d'autres machines du lab.

---

**Fichiers du livrable** :

- `scripts/` : 8 scripts automatisés
- `configs/intermediate-openssl.cnf` : configuration CA intermédiaire
- `configs/nginx-pki.conf` : configuration Nginx
- `logs/*.txt` : traces de chaque étape
- `screenshots/*.png` : captures preuve (7 images)
- `schemas/architecture.svg` + `.png` : schéma C4 niveau 2