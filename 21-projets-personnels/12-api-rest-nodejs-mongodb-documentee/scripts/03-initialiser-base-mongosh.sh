#!/bin/bash
# ============================================================
# 03 — Prise en main de MongoDB avec mongosh (rapport p. 4, partie C)
# Rejoue les commandes du rapport sur la base banque :
# insertion d'un client d'exemple, lecture, incrément du solde de 2 000 000.
# Ce script MODIFIE la base banque : à réserver au laboratoire.
# ============================================================
set -euo pipefail

if ! command -v mongosh >/dev/null 2>&1; then
    echo "mongosh est absent : lancer d'abord 02-installer-mongodb-7.sh." >&2
    exit 1
fi
if command -v systemctl >/dev/null 2>&1; then
    systemctl is-active --quiet mongod || {
        echo "Le service mongod n'est pas actif." >&2
        exit 1
    }
fi

echo "== Commandes du guide sur la base banque =="
mongosh "mongodb://localhost:27017/banque" --quiet <<'JS'
use banque

db.clients.insertOne({
  nom: "N",
  prenom: "Philippe",
  numcompte: "1001",
  solde: 1000000,
  code: "12345"
})

db.clients.find()

db.clients.findOneAndUpdate({numcompte: '1001'}, {$inc: {solde: 2000000}})

db.clients.find()
JS
