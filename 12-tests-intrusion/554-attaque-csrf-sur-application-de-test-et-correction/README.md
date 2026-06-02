# Réaliser une attaque CSRF sur une application de test et la corriger

## Objectif

Montrer, sur une application bancaire volontairement naïve, ce qu'est une requête
forgée par un autre site : le navigateur d'Alice envoie son cookie de session à un
virement qu'elle n'a pas demandé, et 500 € partent chez l'attaquant. Puis ajouter
les deux contrôles qui cassent l'attaque, sans gêner le virement normal.

Trois choses doivent être vraies à la fin :

1. la version vulnérable **accepte** un POST venu d'une autre origine : réponse
   `303`, solde débité de 500 € ;
2. la version corrigée **refuse** ce même POST (`403`) et accepte toujours le
   virement légitime muni du jeton (`303`) ;
3. après redémarrage, les soldes sont conservés et l'attaque reste refusée.

## Environnement

| Élément | Détail |
|---|---|
| Hyperviseur | QEMU/KVM, VM jetable `srv-csrf` (2 vCPU, 2 Go) |
| Système | Debian GNU/Linux 13.2 « trixie », noyau 6.12.57+deb13-amd64 |
| Langage | Python **3.13.5-1**, bibliothèque standard seulement (`http.server`, `hmac`, `secrets`) |
| Application | `banque.service` sur `0.0.0.0:8080`, deux comptes, état dans un fichier JSON |
| Attaquant | `attaquant.service` sur `0.0.0.0:8081`, une page statique |
| Réseau | NAT QEMU `10.0.2.15/24` sur `ens3`, SSH redirigé sur le port `2299` |
| Comptes | `alice` / `lab`, `bob` / `lab` — mots de passe de laboratoire |
| État | `/var/lib/banque/etat.json` : soldes, virements, sessions |
| Journal | `/var/log/banque/evenements.log`, une ligne par requête utile |

## Architecture

![Architecture de l'attaque et de la correction](schemas/architecture.png)

Source : [`schemas/architecture.svg`](schemas/architecture.svg).

Les deux applications tournent sur le **même hôte**, à deux ports différents. C'est
volontaire : pour un navigateur, deux ports du même hôte font partie du même
« site », donc le cookie de session suit la requête. Le serveur, lui, ne voit
qu'un POST valide — il n'a aucun moyen de savoir que la page d'origine n'est pas
la sienne.

## Étapes clés

1. **Préparation** ([`scripts/01-preparer-serveur.sh`](scripts/01-preparer-serveur.sh)) :
   répertoires de l'application et du site attaquant, contrôle de Python et de
   `curl`. Le nom d'hôte est réappliqué par
   [`scripts/01b-nom-hote.sh`](scripts/01b-nom-hote.sh) — le preseed ne l'applique
   pas (voir les incidents).
2. **Version vulnérable** ([`configs/banque/application.py`](configs/banque/application.py),
   [`configs/attaquant/index.html`](configs/attaquant/index.html),
   [`scripts/02-deployer-vulnerable.sh`](scripts/02-deployer-vulnerable.sh)) :
   le formulaire de virement est un simple POST, sans jeton ; le cookie de session
   n'a pas d'attribut `SameSite`. Un virement légitime de 10 € vérifie que tout
   fonctionne : 1000 € → 990 €.
3. **L'attaque** ([`scripts/03-attaquer.sh`](scripts/03-attaquer.sh)) : la page de
   l'attaquant contient un formulaire invisible qui part au chargement. Alice est
   connectée ; le POST vers `/virement` emporte son cookie, le serveur répond
   `303` et débite 500 € : 990 € → 490 €.
4. **La correction** ([`configs/banque/application-corrigee.py`](configs/banque/application-corrigee.py),
   [`scripts/04-corriger.sh`](scripts/04-corriger.sh)) : jeton aléatoire par
   session (32 caractères), comparé avec `hmac.compare_digest`, et contrôle de
   l'en-tête `Origin`. Le tout tient en 43 lignes ajoutées, 12 retirées.
5. **Nouvelle tentative** ([`scripts/05-retester.sh`](scripts/05-retester.sh)) :
   la même attaque donne `403 — origine refusée` ; une origine imitée mais sans
   jeton donne `403 — jeton CSRF absent ou invalide` ; le virement légitime avec
   le jeton passe (`303`) et débite 10 €.
6. **Persistance** ([`scripts/11-persistance.sh`](scripts/11-persistance.sh)) :
   après redémarrage, les deux services sont `enabled / active`, les soldes sont
   intacts et l'attaque est toujours refusée.

## Résultat prouvé

| Capture | Ce qu'elle montre |
|---|---|
| ![installation](screenshots/01-installation-et-services.png) | `srv-csrf`, Debian 13, Python 3.13.5 ; `banque` et `attaquant` actifs sur `0.0.0.0:8080` et `:8081` ; la page `/` redirige vers `/connexion` (`303`), `/compte` aussi sans session ; **0 occurrence de « csrf »** dans le code déployé |
| ![vulnérable](screenshots/02-application-vulnerable.png) | Le formulaire du compte d'Alice (solde **990,00 €**) ne porte que `montant` et `vers`, **0 champ caché** ; celui de l'attaquant envoie `montant=500.00, vers=mallory` vers `http://127.0.0.1:8080/virement` et se soumet tout seul |
| ![attaque](screenshots/03-attaque-enregistree.png) | Le journal a la ligne `POST /virement 303 alice → mallory 500.00 € origine=http://127.0.0.1:8081 aucun contrôle CSRF` ; soldes **alice 490 €**, bob 260 €, **mallory 500 €** ; Alice voit le virement de 500 € dans son historique |
| ![correction](screenshots/04-formulaire-corrige.png) | Trois lignes du code corrigé : le champ `csrf` dans le formulaire, le contrôle d'`Origin`, la comparaison `hmac.compare_digest` ; le formulaire réel porte un jeton de 32 caractères, et deux sessions obtiennent deux jetons différents |
| ![bloquées](screenshots/05-attaques-bloquees.png) | Même POST depuis le port 8081 : **403 — origine refusée** ; origine imitée sans jeton : **403 — jeton CSRF absent ou invalide** ; soldes inchangés (480 / 270 / 500) ; le journal montre le virement légitime en `303` à côté des deux `403` |
| ![redémarrage](screenshots/06-apres-redemarrage.png) | Après redémarrage : `banque` et `attaquant` `enabled / active` ; soldes **480 / 270 / 500** relus dans le fichier d'état ; l'attaque renvoie `403 — origine refusée` |

Journaux :

- [`logs/02-deploiement.txt`](logs/02-deploiement.txt) — déploiement, pages servies,
  cookie `HttpOnly` sans `SameSite`, virement légitime de 10 €.
- [`logs/03-attaque.txt`](logs/03-attaque.txt) — la page piégée, le POST accepté
  (`303`), les soldes avant/après et la ligne de journal.
- [`logs/04-correction.txt`](logs/04-correction.txt) — diff résumé, redémarrage,
  jeton présent dans le formulaire.
- [`logs/05-retest.txt`](logs/05-retest.txt) — les deux refus `403` et le virement
  légitime `303`, avec le journal complet.
- [`logs/06-persistance.txt`](logs/06-persistance.txt) — état après redémarrage.

## Ce que la correction ne fait pas

- **`SameSite` n'est pas la protection.** Le cookie corrigé porte `SameSite=Lax`,
  mais un cookie sans attribut est déjà traité comme `Lax` par Chrome : la
  différence ne se voit pas dans ce laboratoire. Et deux applications du même
  hôte restent « same-site » — le cookie suit quand même. C'est le jeton et le
  contrôle d'origine qui bloquent, pas l'attribut.
- **Pas de navigateur graphique dans la VM.** La requête a été rejouée à
  l'identique avec `curl`, en-têtes compris. `curl` n'applique pas de politique
  `SameSite` : ce qui est démontré ici est le contrôle **côté serveur**, pas le
  comportement d'un navigateur donné.
- **Sessions sans expiration ni purge.** Le fichier d'état garde les sessions
  indéfiniment — suffisant pour un exercice, à remplacer par un vrai magasin de
  sessions.
- **HTTP en clair et mots de passe en clair** dans le formulaire : hors sujet ici,
  mais à ne pas reproduire ailleurs.

## Problèmes rencontrés

| Problème | Cause | Correctif |
|---|---|---|
| `FileNotFoundError: /var/lib/banque/etat.json` au premier lancement | L'état est créé à la **première requête**, et le script le lisait avant | Un `curl /connexion` avant la lecture, dans [`scripts/02-deployer-vulnerable.sh`](scripts/02-deployer-vulnerable.sh) |
| Après redémarrage, les scripts 03 à 05 ne trouvaient plus le cookie d'Alice | `/tmp` est vidé au démarrage par `systemd-tmpfiles` | Chaque script ouvre sa propre session : plus aucune dépendance entre étapes |
| Le correctif semblait sans effet : le formulaire affichait toujours l'ancien code | `systemctl enable --now` ne redémarre pas un service **déjà actif** ; l'ancien processus restait en mémoire | `systemctl restart` explicite après le remplacement du fichier |
| Le script de correction s'arrêtait avant le déploiement (code 141) | `diff \| head -26` avec `set -o pipefail` : `head` ferme le tube, `diff` reçoit `SIGPIPE` | Le diff est écrit dans un fichier, puis découpé avec `sed -n '1,14p'` |
| La console affichait `Â` et `•` à la place de `●` et `—` | Ces deux glyphes ne sont pas dans la police `Lat2-Terminus28x14` | Afficher `systemctl show -p Description` et un tiret ASCII |
| `pkill -f "sleep 900"` tuait le shell appelant | Le motif figure dans sa propre ligne de commande | `pkill -x` (nom exact) ; règle déjà notée dans `AGENT.md` |
| La capture sur `tty1` ne montrait que le prompt de connexion | `getty` occupe `tty1` ; et sur `tty2`, `autovt@tty2.service` reprend le terminal | Arrêter puis masquer `autovt@tty2`, `setfont -C /dev/tty2`, capture sur `tty2` |
| La VM s'appelait `debian`, le preseed demandait `srv-csrf` | Le fichier de preseed est lu **après** `netcfg` : `netcfg/get_hostname` arrive trop tard | [`scripts/01b-nom-hote.sh`](scripts/01b-nom-hote.sh) (`hostnamectl` + `/etc/hosts`) |
| Premier lancement après installation : 5 min d'attente sans message | Cause non identifiée, non reproduite : les relances prennent 0,2 s | Aucune action, surveillé |

## Durée et publication

- Durée : environ 2 h de travail effectif, pause de nuit comprise (installation et
  attaque le 22, correction et captures le 23 au matin).
- Post LinkedIn : à venir.
