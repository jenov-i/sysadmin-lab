#!/bin/bash
# Le serveur du « réseau protégé » : joignable seulement après authentification.
set -euo pipefail
exec ip netns exec lan python3 -m http.server 8080 --bind 10.10.0.1 --directory /srv/www
