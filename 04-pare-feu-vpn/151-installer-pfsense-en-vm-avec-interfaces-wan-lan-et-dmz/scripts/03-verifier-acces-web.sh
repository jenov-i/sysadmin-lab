#!/bin/bash
# Vérifie que l'interface WebGUI et le SSH de pfSense sont exposés sur l'hôte
# QEMU (redirections hostfwd) et imprime le rapport horodaté.
set -euo pipefail

section() {
  printf '\n===== %s — %s =====\n' "$(date -Iseconds)" "$1"
}

section "Ports en écoute sur l'hôte (redirections QEMU vers 10.10.0.1)"
ss -ltn | grep -E ':(8443|8080|2222)\b' || true

section "Bannière SSH sur 127.0.0.1:2222"
timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/2222; head -1 <&3' || true

section "WebGUI HTTPS sur 127.0.0.1:8443"
PAGE="$(mktemp /tmp/pfs-login.XXXXXX.html)"
trap 'rm -f "$PAGE"' EXIT
printf 'Code HTTP : '
curl -sk -o "$PAGE" -w '%{http_code}\n' https://127.0.0.1:8443/
printf 'Titre de la page : '
grep -oE '<title>[^<]+' "$PAGE" | head -1 || true
printf 'En-tête serveur : '
curl -skI https://127.0.0.1:8443/ | grep -i '^server:' | tr -d '\r' || true

section "Redirection HTTP 127.0.0.1:8080 vers le WebGUI"
curl -sk -o /dev/null -w 'HTTP %{http_code} → %{redirect_url}\n' http://127.0.0.1:8080/
