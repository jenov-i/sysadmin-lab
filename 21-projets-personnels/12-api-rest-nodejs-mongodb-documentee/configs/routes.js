// Extrait du rapport détaillé TP3 (p. 6–7, captures nano routes.js)
// Cible : ~/mongo_app/routes.js
// Note : le message de succès du versement est tronqué à droite sur la
// capture p. 7 ; il est repris ici depuis la réponse HTTP de la Figure 5
// (p. 13) : « Versement sur le compte 1003 effectué avec succès ».
const express = require('express');
const Client = require('./client');
const router = express.Router();

// POST /client - Créer un client
router.post('/client', async (req, res) => {
  const { nom, prenom, code, numcompte, solde } = req.body;
  try {
    const client = new Client({ nom, prenom, code, numcompte, solde });
    await client.save();
    res.send(client);
  } catch (error) {
    console.error(error);
    res.status(500).send(error);
  }
});

// GET /get_clients - Obtenir tous les clients
router.get('/get_clients', async (req, res) => {
  try {
    const clients = await Client.find({});
    res.send(clients); // Corrigé : 'clients' au lieu de 'client'
  } catch (error) {
    console.error(error);
    res.status(500).send(error);
  }
});

// PUT /client/:id - Mettre à jour le solde d'un client par ID
router.put('/client/:id', async (req, res) => {
  const { id } = req.params;
  const { solde } = req.body;
  try {
    const client = await Client.findByIdAndUpdate(id, { solde }, { new: true });
    res.send(client);
  } catch (error) {
    console.error(error);
    res.status(500).send(error);
  }
});

// DELETE /client/:id - Supprimer un client par ID
router.delete('/client/:id', async (req, res) => {
  const { id } = req.params;
  try {
    const client = await Client.findByIdAndDelete(id);
    res.send(client);
  } catch (error) {
    console.error(error);
    res.status(500).send(error);
  }
});

// PUT /client/versement/:numcompte - Effectuer un versement sur un compte
router.put('/client/versement/:numcompte', async (req, res) => {
  const { numcompte } = req.params;
  const { solde } = req.body;
  try {
    const client = await Client.findOne({ numcompte });
    if (client) {
      let amount_to_update = parseInt(client.solde) + parseInt(solde);
      await Client.findOneAndUpdate({ numcompte }, { solde: amount_to_update });
      res.send({ message: 'Versement sur le compte ' + numcompte + ' effectué avec succès' });
    } else {
      res.send({ message: "Ce client n'existe pas" });
    }
  } catch (error) {
    console.error(error);
    res.status(500).send(error);
  }
});

module.exports = router;
