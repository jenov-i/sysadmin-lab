#!/usr/bin/env python3
"""Publie le dépôt sysadmin-lab : régénère le README racine, commit et push.

Le tableau du README est déduit du dépôt lui-même :
  - un dossier de catégorie  = NN-slug/
  - un projet publié         = NN-slug/NN-slug-projet/ contenant un README.md
  - titre                    = premier titre "# ..." du README du projet
  - date                     = date du premier commit qui a ajouté le dossier

Usage :
  python3 bin/publish.py            # contrôle, régénère, commit, push
  python3 bin/publish.py --dry-run  # affiche le README sans rien publier
  python3 bin/publish.py --force    # publie malgré les erreurs du contrôleur

Le contrôle (`tools/check_projects.py`) passe avant le commit : lien mort,
image vide, secret repéré ou incohérence de catalogue arrêtent la publication.
La CI GitHub lance le même fichier sur chaque push : une règle, deux endroits.
"""
import argparse
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPO = ROOT
LINKEDIN = "https://www.linkedin.com/in/jenovi-dandou"

CATEGORIES = {
    "01-linux": "Linux",
    "02-windows": "Windows Server & Active Directory",
    "03-reseaux": "Réseaux (LAN/WAN)",
    "04-pare-feu-vpn": "Pare-feu, VPN & sécurité périmétrique",
    "05-supervision": "Supervision & journalisation",
    "06-virtualisation": "Virtualisation & cloud privé",
    "07-sauvegarde": "Sauvegarde & plan de reprise",
    "08-services-reseau": "Services réseau & applicatifs",
    "09-voip": "VoIP & télécoms",
    "10-identite-pki": "Identité, annuaires & PKI",
    "11-cyberdefense": "Cybersécurité défensive & SOC",
    "12-tests-intrusion": "Tests d'intrusion (lab)",
    "13-cloud": "Cloud public",
    "14-conteneurs": "Conteneurs & Kubernetes",
    "15-scripting": "Scripting & développement",
    "16-bases-de-donnees": "Bases de données & données",
    "17-gouvernance": "Gouvernance & organisation IT",
    "18-veille": "Veille & renseignement technique",
    "19-certifications": "Certifications & parcours",
    "20-visibilite": "Visibilité professionnelle",
    "21-projets-personnels": "Projets personnels & académiques",
}

HEAD = """<p align="center">
  <img src="assets/banner.svg" alt="sysadmin-lab, administration systèmes, réseaux et cybersécurité" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Debian-A81D33?style=flat-square&logo=debian&logoColor=white" alt="Debian">
  <img src="https://img.shields.io/badge/Windows_Server-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Windows Server">
  <img src="https://img.shields.io/badge/VMware-607078?style=flat-square&logo=vmware&logoColor=white" alt="VMware">
  <img src="https://img.shields.io/badge/Docker-2496ED?style=flat-square&logo=docker&logoColor=white" alt="Docker">
  <img src="https://img.shields.io/badge/Ansible-EE0000?style=flat-square&logo=ansible&logoColor=white" alt="Ansible">
</p>

## Le laboratoire

Des projets d'administration systèmes, réseaux et cybersécurité, exécutés dans un laboratoire virtualisé puis documentés jusqu'à la preuve : configurations, captures d'écran et journaux de session.

Rien n'est publié sans avoir tourné sur une machine réelle. Chaque projet part d'un besoin, se déroule sur une VM ou un conteneur, et laisse un résultat vérifiable.

{stats}

## Comment c'est construit

| Étape | Ce qui est produit |
|---|---|
| **Exécution** | la manipulation tourne dans une VM Debian ou sur le parc VMware |
| **Preuve** | captures de console et journaux horodatés |
| **Documentation** | README, schéma d'architecture, fichiers de configuration |
| **Contrôle** | liens, images et secrets vérifiés avant publication |

## Projets

<!-- PROJETS:START -->
{rows}<!-- PROJETS:END -->

## Contact

Jenovi Dandou · [LinkedIn]({linkedin}) · [Portfolio](https://jenov-i.github.io)
"""


def git(*args: str) -> str:
    return subprocess.run(
        ["git", *args], cwd=REPO, capture_output=True, text=True, check=False
    ).stdout


def project_title(readme: Path) -> str:
    for line in readme.read_text(encoding="utf-8").splitlines():
        if line.startswith("# "):
            return line[2:].strip()
    return readme.parent.name


def added_date(path: Path) -> str:
    out = git("log", "--diff-filter=A", "--follow", "--format=%ad",
              "--date=short", "--", str(path.relative_to(REPO))).strip().splitlines()
    if out:
        return out[-1]
    from datetime import date
    return date.today().isoformat()


def collect() -> list[dict]:
    projects = []
    for cat_dir in sorted(p for p in REPO.iterdir() if p.is_dir() and re.match(r"^\d{2}-", p.name)):
        for proj in sorted(p for p in cat_dir.iterdir() if p.is_dir()):
            readme = proj / "README.md"
            if not readme.exists():
                continue
            projects.append(
                {
                    "title": project_title(readme),
                    "category": CATEGORIES.get(cat_dir.name, cat_dir.name),
                    "date": added_date(proj),
                    "path": proj.relative_to(REPO).as_posix(),
                }
            )
    projects.sort(key=lambda p: (p["date"], p["path"]), reverse=True)
    return projects


def build_readme(projects: list[dict]) -> str:
    if not projects:
        rows = "_(aucun projet publié pour l'instant)_\n"
        stats = ""
    else:
        dates = sorted(p["date"] for p in projects)
        groupes: dict[str, list[dict]] = {}
        for p in projects:
            groupes.setdefault(p["path"].split("/")[0], []).append(p)
        rows = ""
        for cat in sorted(groupes):
            items = sorted(groupes[cat], key=lambda p: p["path"])
            rows += f"### {items[0]['category']} · {len(items)}\n\n"
            for p in items:
                rows += f"- [{p['title']}]({p['path']})\n"
            rows += "\n"
        stats = (
            f"**{len(projects)} projets publiés** dans **{len(groupes)} catégories**, "
            f"du {dates[0]} au {dates[-1]}."
        )
    return HEAD.format(linkedin=LINKEDIN, rows=rows, stats=stats)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--message", "-m", default=None)
    ap.add_argument("--force", action="store_true",
                    help="publier même si le contrôle des projets échoue")
    args = ap.parse_args()

    projects = collect()
    readme = REPO / "README.md"
    content = build_readme(projects)
    readme.write_text(content, encoding="utf-8")
    print(content)

    if args.dry_run:
        return 0

    if not args.force:
        controle = subprocess.run(
            [sys.executable, str(REPO / "tools/check_projects.py")],
            cwd=REPO, capture_output=True, text=True,
        )
        if controle.returncode != 0:
            print(controle.stdout)
            print("Publication annulée : corrige les erreurs ci-dessus "
                  "(ou relance avec --force).", file=sys.stderr)
            return 1
        print(controle.stdout.strip().splitlines()[-1])

        coherence = subprocess.run(
            [sys.executable, str(ROOT / "bin/verifier_catalogue.py")],
            cwd=REPO, capture_output=True, text=True,
        )
        if coherence.returncode != 0:
            print(coherence.stdout)
            print("Publication annulée : le catalogue et le dépôt divergent.",
                  file=sys.stderr)
            return 1
        print(coherence.stdout.strip())

    if git("remote", "get-url", "origin").strip().startswith("https://"):
        git("remote", "set-url", "origin", "git@github.com:jenov-i/sysadmin-lab.git")

    git("add", "-A")
    status = git("status", "--porcelain")
    if not status.strip():
        print("Rien à publier.")
        return 0
    msg = args.message or (
        f"Ajout : {projects[0]['title']}" if projects else "Mise à jour du README"
    )
    print(git("commit", "-m", msg))
    print(git("push", "origin", "HEAD"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
