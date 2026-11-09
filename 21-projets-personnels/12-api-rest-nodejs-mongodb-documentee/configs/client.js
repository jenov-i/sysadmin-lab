// Extrait du rapport détaillé TP3 (p. 6, capture nano client.js)
// Cible : ~/mongo_app/client.js
const mongoose = require('mongoose');

const clientSchema = new mongoose.Schema({
  nom: String,
  prenom: String,
  code: Number,
  numcompte: String,
  solde: Number
});

const Client = mongoose.model('clients', clientSchema);
module.exports = Client;
