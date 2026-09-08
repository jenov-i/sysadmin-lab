#!/usr/bin/env python3
"""Enregistre l'hôte Linux supervisé dans Zabbix 7.0 via l'API JSON-RPC.

Exécuté sur srv-zabbix (127.0.0.1). Le mot de passe du compte Admin est
changé au premier passage puis conservé dans /root/.zabbix-admin.env (600).
Aucun secret n'est affiché sur la sortie standard.
"""
import json
import secrets
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

URL = "http://127.0.0.1/api_jsonrpc.php"
SECRET = Path("/root/.zabbix-admin.env")
HOST_NAME = "hote-zabbix"
HOST_IP = "192.168.56.20"
GROUP_NAME = "Lab Linux"
TEMPLATE_NAME = "Linux by Zabbix agent"


def call(method, params=None, auth=None, rid=1):
    payload = {"jsonrpc": "2.0", "method": method, "params": params or {}, "id": rid}
    headers = {"Content-Type": "application/json-rpc"}
    if auth:
        # Zabbix 7.0 : jeton de session dans l'en-tête Authorization: Bearer.
        headers["Authorization"] = f"Bearer {auth}"
    req = urllib.request.Request(URL, data=json.dumps(payload).encode(), headers=headers)
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = json.loads(resp.read())
    if "error" in data:
        raise RuntimeError(f"{method}: {data['error']}")
    return data["result"]


def login(passwd):
    return call("user.login", {"username": "Admin", "password": passwd})


def save_admin_secret(passwd):
    SECRET.write_text(f"ADMINPASS={passwd}\n")
    SECRET.chmod(0o600)


def load_admin_secret():
    if SECRET.exists():
        for line in SECRET.read_text().splitlines():
            if line.startswith("ADMINPASS="):
                return line.split("=", 1)[1]
    return None


def ensure_admin_session():
    stored = load_admin_secret()
    if stored:
        token = login(stored)
        print("Connexion API : compte Admin (mot de passe local déjà initialisé)")
        return token
    token = login("zabbix")
    newpass = secrets.token_urlsafe(24)
    call("user.update", {"userid": "1", "passwd": newpass, "current_passwd": "zabbix"}, auth=token)
    save_admin_secret(newpass)
    print("Connexion API : compte Admin, mot de passe par défaut remplacé (stocké sur la VM uniquement)")
    try:
        call("user.logout", [], auth=token)
    except Exception:
        pass
    return login(newpass)


def main():
    print(f"== {time.strftime('%Y-%m-%dT%H:%M:%S%z')} — enregistrement de l'hôte Zabbix ==")
    print("Version API :", call("apiinfo.version"))
    auth = ensure_admin_session()

    # Groupe d'hôtes
    groups = call("hostgroup.get", {"output": ["groupid", "name"], "filter": {"name": [GROUP_NAME]}}, auth)
    if groups:
        group = groups[0]
        print(f"Groupe existant : {group['name']} (groupid={group['groupid']})")
    else:
        group = call("hostgroup.create", {"name": GROUP_NAME}, auth)
        print(f"Groupe créé : {GROUP_NAME} (groupid={group['groupids'][0]})")
        group = {"groupid": group["groupids"][0], "name": GROUP_NAME}

    # Modèle officiel Linux par agent Zabbix (passif)
    templates = call(
        "template.get",
        {"output": ["templateid", "host", "name"], "filter": {"host": [TEMPLATE_NAME]}},
        auth,
    )
    if not templates:
        raise SystemExit(f"Modèle introuvable : {TEMPLATE_NAME}")
    template = templates[0]
    print(f"Modèle lié : {template['name']} (templateid={template['templateid']})")

    # Hôte
    hosts = call(
        "host.get",
        {"output": ["hostid", "host", "name", "status"], "filter": {"host": [HOST_NAME]}},
        auth,
    )
    if hosts:
        host = hosts[0]
        print(f"Hôte déjà présent : {host['host']} (hostid={host['hostid']})")
    else:
        created = call(
            "host.create",
            {
                "host": HOST_NAME,
                "name": "hote-zabbix (Debian 13)",
                "description": "Premier hôte Linux supervisé par Zabbix 7.0 — agent passif sur 10050",
                "groups": [{"groupid": group["groupid"]}],
                "interfaces": [
                    {
                        "type": 1,
                        "main": 1,
                        "useip": 1,
                        "ip": HOST_IP,
                        "dns": "",
                        "port": "10050",
                        "details": {},
                    }
                ],
                "templates": [{"templateid": template["templateid"]}],
                "tags": [{"tag": "role", "value": "linux-lab"}],
            },
            auth,
        )
        host = {"hostid": created["hostids"][0], "host": HOST_NAME, "name": "hote-zabbix (Debian 13)"}
        print(f"Hôte créé : {HOST_NAME} / {host['name']} (hostid={host['hostid']})")
        print(f"Interface agent : {HOST_IP}:10050 (type 1, interface principale)")

    # Détail de l'hôte tel que le voit le serveur
    detail = call(
        "host.get",
        {
            "output": ["hostid", "host", "name", "status", "available"],
            "hostids": [host["hostid"]],
            "selectInterfaces": ["interfaceid", "ip", "port", "type", "main", "available", "error"],
            "selectParentTemplates": ["templateid", "name"],
            "selectGroups": ["groupid", "name"],
            "selectTags": ["tag", "value"],
        },
        auth,
    )[0]
    print("Détail serveur :", json.dumps(detail, ensure_ascii=False))
    print("Statut hôte :", "surveillé (status=0)" if detail["status"] == "0" else f"désactivé ({detail['status']})")

    # Attente de la première collecte : au moins 8 items valorisés
    print("Attente des premières valeurs remontées par l'agent...")
    deadline = time.time() + 240
    last_count = -1
    while time.time() < deadline:
        items = call(
            "item.get",
            {
                "output": ["itemid", "key_", "name", "lastvalue", "units", "lastclock", "state", "status"],
                "hostids": [host["hostid"]],
                "filter": {"status": 0},
                "sortfield": ["key_"],
                "limit": 400,
            },
            auth,
        )
        valued = [i for i in items if i.get("lastvalue") not in ("", None) and i.get("lastclock") != "0"]
        if len(valued) != last_count:
            print(f"  items actifs valorisés : {len(valued)} (sur {len(items)})")
            last_count = len(valued)
        if len(valued) >= 8:
            break
        time.sleep(10)
    else:
        print("AVERTISSEMENT : moins de 8 valeurs reçues dans le délai", file=sys.stderr)

    if valued:
        print("Premières métriques reçues :")
        for item in valued[:15]:
            print(f"  {item['key_']:<42} = {item['lastvalue']} {item['units']}".rstrip())
    call("user.logout", [], auth)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (urllib.error.URLError, RuntimeError) as exc:
        print(f"ERREUR : {exc}", file=sys.stderr)
        sys.exit(1)
