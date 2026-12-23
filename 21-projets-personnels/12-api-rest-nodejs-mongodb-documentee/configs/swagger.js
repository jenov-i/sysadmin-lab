// Extrait du rapport détaillé TP3 (p. 8, capture nano swagger.js)
// Cible : ~/mongo_app/swagger.js
// Le champ host est fixé sur l'adresse IP de la VM pour que Swagger UI
// cible la bonne origine réseau depuis la machine hôte.
const swaggerAutogen = require('swagger-autogen')()

const doc = {
  info: {
    title: 'API Banque',
    description: 'API REST clients avec MongoDB/Mongoose'
  },
  host: '192.168.50.20:3500',
  schemes: ['http']
};

const outputFile = './swagger_output.json'
const endpointsFiles = ['./server_mongo.js']

swaggerAutogen(outputFile, endpointsFiles, doc);
