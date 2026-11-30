#!/usr/bin/env python3
"""serveur-web.py — serveur HTTP léger qui affiche le tableau de bord système.

Le serveur garde le module `http.server` de la bibliothèque standard : aucune
dépendance à installer. À chaque requête, il exécute `tableau-bord.sh` et
injecte le fragment HTML dans une page auto-rafraîchie.

Usage :
    python3 serveur-web.py            # écoute sur 0.0.0.0:8080
    PORT=9090 python3 serveur-web.py  # port personnalisé

Sécurité : lecture seule, pas d'accès aux fichiers du système en dehors du
script. Conçu pour un réseau de laboratoire isolé.
"""

import html
import os
import subprocess
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PORT = int(os.environ.get("PORT", "8080"))
SCRIPT = Path(__file__).with_name("tableau-bord.sh")

PAGE = """<!DOCTYPE html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta http-equiv="refresh" content="5">
  <title>Tableau de bord — {host}</title>
  <style>
    :root {{ color-scheme: dark; }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0; padding: 2rem;
      font-family: system-ui, -apple-system, "Segoe UI", sans-serif;
      background: #1a202c; color: #e2e8f0;
    }}
    h1 {{ font-size: 1.4rem; margin: 0 0 1.5rem; color: #fff; }}
    .grid {{ display: grid; gap: 1rem; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); }}
    .card {{ background: #2d3748; border-radius: 12px; padding: 1.2rem 1.4rem; box-shadow: 0 2px 8px rgba(0,0,0,.3); }}
    .card h2, .card h3 {{ margin: 0 0 .6rem; font-size: 1.05rem; color: #fff; }}
    .muted {{ color: #a0aec0; font-size: .85rem; margin: 0; }}
    .bar {{ height: 10px; background: #4a5568; border-radius: 6px; overflow: hidden; margin-top: .6rem; }}
    .bar span {{ display: block; height: 100%; border-radius: 6px; }}
    table {{ width: 100%; border-collapse: collapse; font-size: .9rem; }}
    th, td {{ text-align: left; padding: .25rem 0; border-bottom: 1px solid #4a5568; }}
    th {{ color: #a0aec0; font-weight: 600; }}
  </style>
</head>
<body>
  <h1>Tableau de bord système</h1>
  <div class="grid">
    {content}
  </div>
</body>
</html>
"""


def render() -> str:
    try:
        out = subprocess.run(
            ["bash", str(SCRIPT)],
            capture_output=True, text=True, timeout=10, check=True,
        ).stdout
    except (subprocess.SubprocessError, OSError) as exc:
        out = f'<div class="card"><h3>Erreur</h3><p>{html.escape(str(exc))}</p></div>'
    host = html.escape(os.uname().nodename)
    content = out.replace('<div class="card">', '<div class="card">').replace(
        "</div>\n", "</div>\n"
    )
    # Chaque carte doit être une cellule de la grille : on retire les sauts de
    # ligne parasites entre les cartes pour un rendu propre.
    return PAGE.format(host=host, content=content.strip())


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):  # noqa: N802 (API imposée par http.server)
        if self.path not in ("/", "/index.html"):
            self.send_error(404, "Not Found")
            return
        body = render().encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):  # journal compact
        print(f"{self.address_string()} - {fmt % args}", flush=True)


def main() -> None:
    server = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    print(f"Tableau de bord sur http://0.0.0.0:{PORT} (Ctrl+C pour arrêter)", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
