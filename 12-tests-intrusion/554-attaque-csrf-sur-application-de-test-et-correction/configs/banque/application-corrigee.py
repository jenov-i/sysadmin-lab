#!/usr/bin/env python3
"""Banque de labo — application de test pour l'exercice CSRF.

Version corrigée : chaque session porte un jeton anti-CSRF imprévisible, exigé
sur le POST de virement, et l'en-tête `Origin` doit correspondre à l'application.
L'application ne sert qu'au laboratoire : deux comptes, aucune donnée réelle, et
un journal de chaque requête dans /var/log/banque/evenements.log.

  PORT=8080 python3 application.py

Pages :
  /                    → redirige vers /compte ou /connexion
  /connexion           → formulaire ; GET ou POST, utilisateur + mot de passe
  /compte              → solde et formulaire de virement
  /virement            → POST uniquement, montant + destinataire
  /deconnexion         → efface le cookie
"""
import hmac
import html
import json
import os
import secrets
import time
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

PORT = int(os.environ.get("PORT", "8080"))
ETAT = Path("/var/lib/banque/etat.json")
JOURNAL = Path("/var/log/banque/evenements.log")

COMPTES = {"alice": "lab", "bob": "lab"}
DESTINATAIRES = ("bob", "mallory")
ETAT_INITIAL = {
    "soldes": {"alice": 1000.0, "bob": 250.0, "mallory": 0.0},
    "virements": [],
    "sessions": {},
}


def charger() -> dict:
    if not ETAT.exists():
        ETAT.parent.mkdir(parents=True, exist_ok=True)
        ETAT.write_text(json.dumps(ETAT_INITIAL, indent=2), encoding="utf-8")
    return json.loads(ETAT.read_text(encoding="utf-8"))


def sauver(etat: dict) -> None:
    ETAT.write_text(json.dumps(etat, indent=2), encoding="utf-8")


def journaliser(ligne: str) -> None:
    JOURNAL.parent.mkdir(parents=True, exist_ok=True)
    horodatage = time.strftime("%Y-%m-%dT%H:%M:%S")
    with JOURNAL.open("a", encoding="utf-8") as fh:
        fh.write(f"{horodatage} {ligne}\n")
    print(ligne, flush=True)


def page(titre: str, corps: str) -> bytes:
    return f"""<!DOCTYPE html>
<html lang="fr">
<head>
  <meta charset="utf-8">
  <title>{html.escape(titre)} — Banque du Labo</title>
  <style>
    body {{ font-family: system-ui, sans-serif; background: #0f1720; color: #e6edf3;
            margin: 0; padding: 2rem; }}
    main {{ max-width: 640px; margin: 0 auto; }}
    h1 {{ font-size: 1.3rem; border-bottom: 1px solid #24333f; padding-bottom: .6rem; }}
    .solde {{ font-size: 2rem; margin: .5rem 0 1.5rem; color: #4cc2a4; }}
    table {{ width: 100%; border-collapse: collapse; font-size: .9rem; }}
    td, th {{ text-align: left; padding: .35rem .5rem; border-bottom: 1px solid #24333f; }}
    input, button {{ font: inherit; padding: .45rem .6rem; border-radius: 6px;
                     border: 1px solid #24333f; background: #17222e; color: inherit; }}
    button {{ background: #2f8f7b; border-color: #2f8f7b; color: #06110d;
              font-weight: 600; cursor: pointer; }}
    .note {{ color: #96a7b8; font-size: .85rem; }}
    a {{ color: #4cc2a4; }}
  </style>
</head>
<body><main>
{corps}
<p class="note">Application de test du laboratoire — aucune donnée réelle.</p>
</main></body></html>
""".encode()


class Banque(BaseHTTPRequestHandler):
    server_version = "BanqueLabo/1.0"

    # --- outils ---------------------------------------------------------
    def session(self, etat: dict):
        brut = self.headers.get("Cookie")
        if not brut:
            return None, None
        cookies = SimpleCookie(brut)
        sid = cookies["sid"].value if "sid" in cookies else None
        if sid and sid in etat["sessions"]:
            return sid, etat["sessions"][sid]
        return None, None

    def envoyer(self, code: int, corps: bytes, entetes=None) -> None:
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(corps)))
        for cle, valeur in (entetes or []):
            self.send_header(cle, valeur)
        self.end_headers()
        self.wfile.write(corps)

    def rediriger(self, vers: str, entetes=None) -> None:
        self.send_response(303)
        self.send_header("Location", vers)
        self.send_header("Content-Length", "0")
        for cle, valeur in (entetes or []):
            self.send_header(cle, valeur)
        self.end_headers()

    def corps(self) -> dict:
        if self.command == "GET":
            return {k: v[0] for k, v in parse_qs(urlparse(self.path).query).items()}
        taille = int(self.headers.get("Content-Length") or 0)
        brut = self.rfile.read(taille).decode("utf-8", "replace")
        return {k: v[0] for k, v in parse_qs(brut).items()}

    # --- pages ----------------------------------------------------------
    def do_GET(self) -> None:
        chemin = urlparse(self.path).path
        etat = charger()
        sid, sess = self.session(etat)

        if chemin == "/":
            return self.rediriger("/compte" if sess else "/connexion")

        if chemin == "/connexion":
            return self.connexion(etat)

        if chemin == "/compte":
            if not sess:
                return self.rediriger("/connexion")
            return self.compte(etat, sess)

        if chemin == "/deconnexion":
            etat["sessions"].pop(sid, None)
            sauver(etat)
            return self.rediriger("/connexion",
                                  [("Set-Cookie", "sid=; Max-Age=0; Path=/")])

        journaliser(f"{self.client_address[0]} GET {chemin} 404")
        self.envoyer(404, page("Introuvable", "<h1>Page inconnue</h1>"))

    def do_POST(self) -> None:
        chemin = urlparse(self.path).path
        etat = charger()
        sid, sess = self.session(etat)

        if chemin == "/connexion":
            return self.connexion(etat, self.corps())

        if chemin == "/virement":
            if not sess:
                journaliser(f"{self.client_address[0]} POST /virement 401 "
                            "session absente")
                return self.envoyer(401, page(
                    "Refusé", "<h1>Session absente</h1><p>Reconnectez-vous.</p>"))
            return self.virement(etat, sess, self.corps())

        journaliser(f"{self.client_address[0]} POST {chemin} 404")
        self.envoyer(404, page("Introuvable", "<h1>Page inconnue</h1>"))

    # --- actions --------------------------------------------------------
    def connexion(self, etat: dict, donnees=None) -> None:
        donnees = donnees if donnees is not None else self.corps()
        utilisateur = donnees.get("utilisateur", "")
        motdepasse = donnees.get("motdepasse", "")

        if utilisateur:
            if COMPTES.get(utilisateur) != motdepasse:
                journaliser(f"{self.client_address[0]} POST /connexion 401 "
                            f"mot de passe refusé pour {utilisateur!r}")
                return self.envoyer(401, page(
                    "Refusé", "<h1>Identifiants refusés</h1>"
                    '<p><a href="/connexion">Réessayer</a></p>'))
            sid = secrets.token_urlsafe(18)
            etat["sessions"][sid] = {
                "utilisateur": utilisateur,
                "csrf": secrets.token_urlsafe(24),
            }
            sauver(etat)
            journaliser(f"{self.client_address[0]} POST /connexion 303 "
                        f"session ouverte pour {utilisateur}")
            # SameSite=Lax explicite : le cookie ne suit pas une navigation
            # cross-site. Ce n'est qu'une couche : deux applications du même hôte
            # restent « same-site », et un ancien navigateur peut l'ignorer. Le
            # jeton et le contrôle d'origine restent les vraies protections.
            return self.rediriger("/compte", [
                ("Set-Cookie",
                 f"sid={sid}; Path=/; Max-Age=3600; HttpOnly; SameSite=Lax")])

        corps = """
<h1>Connexion</h1>
<form method="post" action="/connexion">
  <p><label>Utilisateur <input name="utilisateur" value="alice"></label></p>
  <p><label>Mot de passe <input name="motdepasse" type="password" value="lab"></label></p>
  <p><button type="submit">Se connecter</button></p>
</form>
<p class="note">Comptes du labo : alice / lab, bob / lab.</p>
"""
        self.envoyer(200, page("Connexion", corps))

    def compte(self, etat: dict, sess: dict) -> None:
        utilisateur = sess["utilisateur"]
        # Un jeton par session : régénéré si la session date de la version
        # précédente, pour que la correction s'applique aux sessions ouvertes.
        if "csrf" not in sess:
            sess["csrf"] = secrets.token_urlsafe(24)
            sauver(etat)
        jeton = sess["csrf"]
        solde = etat["soldes"].get(utilisateur, 0.0)
        lignes = "".join(
            f"<tr><td>{html.escape(v['quand'][11:19])}</td>"
            f"<td>{html.escape(v['de'])} → {html.escape(v['vers'])}</td>"
            f"<td>{v['montant']:.2f} €</td></tr>"
            for v in etat["virements"] if v["de"] == utilisateur
        ) or '<tr><td colspan="3" class="note">aucun virement</td></tr>'

        options = "".join(
            f'<option value="{d}">{d}</option>' for d in DESTINATAIRES)

        corps = f"""
<h1>Compte de {html.escape(utilisateur)}</h1>
<p class="solde">{solde:.2f} €</p>
<h2 style="font-size:1rem">Nouveau virement</h2>
<form method="post" action="/virement">
  <input type="hidden" name="csrf" value="{jeton}">
  <p><label>Montant <input name="montant" value="10.00" size="8"></label>
     <label>vers <select name="vers">{options}</select></label></p>
  <p><button type="submit">Envoyer</button></p>
</form>
<h2 style="font-size:1rem">Derniers virements</h2>
<table><tr><th>heure</th><th>trajet</th><th>montant</th></tr>{lignes}</table>
<p class="note"><a href="/deconnexion">Se déconnecter</a></p>
"""
        self.envoyer(200, page("Compte", corps))

    def virement(self, etat: dict, sess: dict, donnees: dict) -> None:
        utilisateur = sess["utilisateur"]
        origine = self.headers.get("Origin")
        attendu = f"http://{self.headers.get('Host', '127.0.0.1:%d' % PORT)}"

        # Premier contrôle : d'où vient le POST ? Un navigateur envoie `Origin`
        # dès que la requête est cross-origin, y compris depuis un autre port.
        if origine and origine != attendu:
            journaliser(f"{self.client_address[0]} POST /virement 403 "
                        f"origine refusée : {origine} ≠ {attendu}")
            return self.envoyer(403, page(
                "Refusé", "<h1>403 — origine refusée</h1>"
                f"<p>Cette requête vient de <code>{html.escape(origine)}</code>, "
                f"le site attend <code>{html.escape(attendu)}</code>.</p>"))

        # Second contrôle : le jeton de la session, présent dans le formulaire.
        # Un site attaquant ne peut pas lire la page pour le récupérer.
        jeton = donnees.get("csrf", "")
        if not hmac.compare_digest(jeton, sess.get("csrf", "")):
            journaliser(f"{self.client_address[0]} POST /virement 403 "
                        f"jeton CSRF absent ou invalide (reçu {jeton!r})")
            return self.envoyer(403, page(
                "Refusé", "<h1>403 — jeton CSRF absent ou invalide</h1>"
                "<p>Rechargez le formulaire depuis votre compte.</p>"))

        try:
            montant = round(float(donnees.get("montant", "0")), 2)
        except ValueError:
            montant = 0.0
        vers = donnees.get("vers", "")

        if montant <= 0 or vers not in DESTINATAIRES:
            journaliser(f"{self.client_address[0]} POST /virement 400 "
                        f"montant={montant} vers={vers!r}")
            return self.envoyer(400, page(
                "Refusé", "<h1>Virement invalide</h1>"))

        if montant > etat["soldes"].get(utilisateur, 0.0):
            journaliser(f"{self.client_address[0]} POST /virement 409 "
                        f"solde insuffisant pour {utilisateur}")
            return self.envoyer(409, page(
                "Refusé", "<h1>Solde insuffisant</h1>"))

        etat["soldes"][utilisateur] -= montant
        etat["soldes"][vers] += montant
        etat["virements"].append({
            "quand": time.strftime("%Y-%m-%dT%H:%M:%S"),
            "de": utilisateur, "vers": vers, "montant": montant,
            "origine": self.headers.get("Origin", "(absent)"),
        })
        sauver(etat)
        journaliser(f"{self.client_address[0]} POST /virement 303 "
                    f"{utilisateur} → {vers} {montant:.2f} € "
                    f"origine={origine or '(absent)'} jeton valide")
        return self.rediriger("/compte")

    def log_message(self, fmt, *args):  # pas de log par défaut sur stderr
        pass


if __name__ == "__main__":
    serveur = ThreadingHTTPServer(("0.0.0.0", PORT), Banque)
    journaliser(f"écoute sur 0.0.0.0:{PORT} (version corrigée)")
    serveur.serve_forever()
