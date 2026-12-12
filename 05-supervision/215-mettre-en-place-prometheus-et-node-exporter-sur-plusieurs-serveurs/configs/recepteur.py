#!/usr/bin/env python3
"""Récepteur webhook minimal pour prouver la réception des alertes.

Écoute sur 0.0.0.0:5001, accepte les POST d'Alertmanager et ajoute une ligne
horodatée dans /var/log/alertes-webhook.log. Aucune dépendance externe.
"""
import json
from datetime import datetime
from http.server import BaseHTTPRequestHandler, HTTPServer

LOG = "/var/log/alertes-webhook.log"


class Recepteur(BaseHTTPRequestHandler):
    def do_POST(self):  # noqa: N802
        longueur = int(self.headers.get("Content-Length", "0"))
        corps = self.rfile.read(longueur).decode("utf-8", errors="replace")
        try:
            donnees = json.loads(corps)
            resume = {
                "receiver": donnees.get("receiver"),
                "status": donnees.get("status"),
                "alertes": [
                    {
                        "name": a.get("labels", {}).get("alertname"),
                        "instance": a.get("labels", {}).get("instance"),
                        "hostname": a.get("labels", {}).get("hostname"),
                        "severity": a.get("labels", {}).get("severity"),
                        "status": a.get("status"),
                        "summary": a.get("annotations", {}).get("summary"),
                    }
                    for a in donnees.get("alerts", [])
                ],
            }
            ligne = json.dumps(resume, ensure_ascii=False)
        except json.JSONDecodeError:
            ligne = corps.replace("\n", " ")[:500]

        with open(LOG, "a", encoding="utf-8") as journal:
            journal.write(f"{datetime.now().astimezone().isoformat()} {self.path} {ligne}\n")

        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok")

    def log_message(self, *args):  # silence les logs d'accès dans la console
        return


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 5001), Recepteur).serve_forever()
