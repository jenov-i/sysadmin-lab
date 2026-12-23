// Extrait du rapport détaillé TP3 (p. 8, capture nano server_mongo.js)
// Cible : ~/mongo_app/server_mongo.js
// Écart relevé : le titre E.4 annonce une « version finale avec CORS » et
// le texte mentionne le middleware cors(), mais la capture ne montre ni
// require('cors') ni app.use(cors()). Le fichier reproduit la capture.
const express = require('express');
const bodyParser = require('body-parser');
const db = require('./db');
const routes = require('./routes');
const swaggerUi = require('swagger-ui-express');
const swaggerFile = require('./swagger_output.json');

const app = express();

app.use(bodyParser.json());
app.use('/', routes);
app.use('/doc', swaggerUi.serve, swaggerUi.setup(swaggerFile));

app.listen(3500, () => {
  console.log('Server started on port 3500');
});
