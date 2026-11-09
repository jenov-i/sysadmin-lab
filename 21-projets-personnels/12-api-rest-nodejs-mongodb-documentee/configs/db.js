// Extrait du rapport détaillé TP3 (p. 5, capture nano db.js)
// Cible : ~/mongo_app/db.js
// Version corrigée : l'option useNewUrlParser, obsolète avec les drivers
// MongoDB récents, a été retirée.
const mongoose = require('mongoose');

mongoose.connect('mongodb://localhost:27017/banque');

const db = mongoose.connection;
db.on('error', console.error.bind(console, 'connection error:'));
db.once('open', function() {
  console.log('Database connected successfully');
});
