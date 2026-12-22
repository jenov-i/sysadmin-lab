# Rapport d’audit — Assistant IA local avec Ollama et qwen2.5-coder

Projet `21-14` · *Projets personnels & académiques* · 22 décembre 2026

## Fiche 1 — Contexte et besoin

Faire tourner un assistant IA local sur Debian 13, sans cloud : Ollama installé et modèles de code/sécurité (dont qwen2.5-coder) servis sur `127.0.0.1:11434`, interface web maison sur `127.0.0.1:8787`, unités systemd utilisateur, sauvegarde automatique du dépôt et banc d’essai CTF pour mesurer vitesse, refus et qualité des réponses.

## Fiche 2 — Périmètre

| Élément | Valeur |
|---|---|
| Machine cible | Debian 13 (trixie), 12 cœurs CPU, 15 Go RAM, sans GPU NVIDIA (inférence CPU) |
| Dépôt | `https://github.com/jenov-i/ollama-ctf-lab` — commit `8b96d77` |
| API Ollama | `http://127.0.0.1:11434` — `OLLAMA_NUM_PARALLEL=1`, `OLLAMA_MAX_LOADED_MODELS=1`, keep-alive 30 min |
| Interface | `server.py` (stdlib) + `static/` HTML/CSS/JS vanilla sur `http://127.0.0.1:8787` |
| Modèles installés | `huihui_ai/qwen2.5-coder-abliterate:7b` (4,7 Go), `WhiteRabbitNeo-2-8B` (5,7 Go), `qwen3:8b` (5,2 Go) ; variantes expertes `sec-…` |
| Services | `ollama.service`, `ollama-chat.service`, `ollama-pipeline.service`, `ollama-chat-backup.timer` (systemd utilisateur, linger activé) |
| Arsenal CTF | Image Docker `ctf-lab` (gdb+GEF, pwntools, r2, SecLists, SageMath…) |

## Fiche 3 — Prérequis

- Debian 13, 12 cœurs CPU, 15 Go RAM minimum, pas de GPU requis ; ~20 Go d’espace disque pour les modèles.
- Accès réseau pour le clonage initial et le téléchargement des modèles ; `systemd --user` et linger activés.
- Docker pour l’arsenal CTF ; Python 3 pour `server.py` et le banc d’évaluation.

## Fiche 4 — Architecture et flux

```
Navigateur (http://127.0.0.1:8787)
   │
   ▼
server.py (stdlib) — statique + proxy Ollama + CRUD conversations
   │ HTTP local
   ▼
Ollama (127.0.0.1:11434) — inférence CPU
 ├── qwen2.5-coder-abliterate 7B (code, scripts)
 ├── WhiteRabbitNeo-2 8B (cybersécurité offensive)
 └── qwen3:8b (raisonnement, thinking)
Conversations : ~/.local/share/ollama-chat/chats/ (hors dépôt)
Sauvegarde : ollama-chat-backup.timer (commit + push si changement)
Évaluation : tools/ctf_eval.py (5 épreuves) · Docker ctf-lab
```

## Fiche 5 — Étapes clés

1. **Restauration** — `install.sh` idempotent : binaire Ollama, services systemd utilisateur, téléchargement des modèles (`./install.sh --models`).
2. **Choix des modèles** — contrainte 15 Go RAM sans GPU : modèles ≤ 9 Go, un seul chargé à la fois ; qwen2.5-coder-abliterate pour le code, WhiteRabbitNeo-2 pour l’offensif, qwen3:8b pour le raisonnement.
3. **Variantes expertes** — `tools/make_sec_models.sh` crée `sec-qwen-coder:7b`, `sec-whiterabbit:8b` et `sec-qwen3:8b` avec le prompt `prompts/offensive-security.md` cuit en SYSTEM et des paramètres adaptés.
4. **Interface et API** — `server.py` sert le statique, proxifie l’API Ollama et gère les conversations stockées hors dépôt.
5. **Services** — unités systemd utilisateur pour Ollama, l’interface, le pipeline d’installation et la sauvegarde quotidienne (`ollama-chat-backup.timer`).
6. **Arsenal CTF** — image Docker `ctf-lab` avec gdb+GEF, pwntools, radare2, SecLists, SageMath ; lanceurs sur l’hôte.
7. **Évaluation** — `tools/ctf_eval.py` envoie 5 épreuves (reverse, RSA/Bezout, SQLi, pwn/pwntools, forensics) et mesure tok/s, code fourni, refus et troncature.

## Fiche 6 — Résultats et preuves

Le dépôt documente une installation 100 % locale fonctionnelle : interface sur `127.0.0.1:8787`, API Ollama sur `127.0.0.1:11434`, services systemd et sauvegarde automatique. Mesures du 18 novembre 2026 (`docs/MODELES.md`) : qwen2.5-coder-abliterate 7B 5,1 tok/s, 5/5 codes fournis, 0/5 refus ; WhiteRabbitNeo-2 8B 4,3 tok/s, 5/5, 0/5 ; qwen3:8b (thinking désactivé) 4,0 tok/s, 5/5, 0/5. Limite constatée : flag reverse incorrect sur une rotation de bits, à vérifier systématiquement. Le portfolio résume un assistant local opérationnel, utilisable hors ligne pour des tâches de code simples.

## Fiche 7 — Sécurité et données sensibles

Écoute limitée à `127.0.0.1` (Ollama et interface), aucune donnée envoyée dans le cloud, conversations stockées hors du dépôt dans `~/.local/share/ollama-chat/chats/`, sauvegarde du dépôt par timer. Les modèles « abliterated »/offensifs sont destinés au laboratoire CTF ; les payloads générés doivent être utilisés uniquement dans un cadre autorisé.

## Fiche 8 — Problèmes rencontrés

- **RAM limitée** — au-delà de ~9 Go de poids, le modèle entre en swap ; les modèles 14B/32B sont écartés.
- **Vitesse CPU** — 4 à 5 tok/s ; qwen3 avec raisonnement activé est beaucoup plus lent (plusieurs minutes par épreuve).
- **Fiabilité arithmétique** — erreur constatée sur une rotation inverse (`rotl8`) produisant un flag faux.
- **WhiteRabbitNeo** — tendance aux boucles de répétition, atténuée par `repeat_penalty 1.12`.
- **Téléchargements** — pipeline interrompu volontairement après qwen3:8b ; reprise possible grâce aux blobs partiels.

## Fiche 9 — Limites

- Pas de GPU : débit faible (4–5 tok/s) et un seul modèle chargé à la fois.
- Qualité perfectible sur les détails d’arithmétique de bits.
- Les conversations ne sont pas sauvegardées par le timer (seulement le dépôt).
- Les mesures portent sur 5 épreuves CTF, pas sur un usage généraliste étendu.

## Fiche 10 — Traçabilité

- Dépôt cloné : `/tmp/work/ollama-ctf-lab/README.md` — https://github.com/jenov-i/ollama-ctf-lab (commit `8b96d77`).
- Dépôt cloné : `/tmp/work/ollama-ctf-lab/docs/MODELES.md` — https://github.com/jenov-i/ollama-ctf-lab (commit `8b96d77`).
- Dépôt cloné : `/tmp/work/ollama-ctf-lab/docs/OUTILS-CTF.md` — https://github.com/jenov-i/ollama-ctf-lab (commit `8b96d77`).
- Complément : https://github.com/jenov-i/ollama-ctf-lab (commit 8b96d77)

Journal de provenance : [`../logs/00-source.txt`](../logs/00-source.txt).
Aucun journal d’exécution original n’est joint ; cette fiche distingue les faits
documentés des résultats attendus et ne publie aucun secret.
