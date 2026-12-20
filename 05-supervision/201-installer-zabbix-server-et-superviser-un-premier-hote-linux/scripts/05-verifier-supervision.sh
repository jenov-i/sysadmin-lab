#!/bin/bash
# Vérifie la supervision de bout en bout depuis srv-zabbix :
# services, écouteurs, réponses de l'agent (zabbix_get) et données en base via API.
set -euo pipefail
echo "== $(date -Is) — vérification finale de la supervision =="
echo "Serveur : $(hostname) ($(hostname -I | awk '{print $2}'))"

echo "== Services =="
for svc in mariadb zabbix-server zabbix-agent apache2; do
    printf '  %-14s %s\n' "$svc" "$(systemctl is-active "$svc")"
done
echo "== Ports en écoute =="
ss -ltn | awk 'NR==1 || /:(80|3306|10050|10051) / {print "  " $0}'

echo "== Interrogation directe de l'agent supervisé (192.168.56.20:10050) =="
for key in agent.ping agent.version system.hostname system.uname system.uptime \
           system.cpu.load[all,avg1] system.cpu.util vm.memory.size[available] \
           vfs.fs.size[/,free]; do
    val=$(zabbix_get -s 192.168.56.20 -p 10050 -k "$key" 2>&1 | head -1)
    printf '  %-34s %s\n' "$key" "$val"
done

echo "== Contrôle API Zabbix =="
python3 -u - <<'PY'
import json, pathlib, urllib.request
URL = "http://127.0.0.1/api_jsonrpc.php"
def call(method, params=None, token=None):
    payload = {"jsonrpc": "2.0", "method": method, "params": params or {}, "id": 1}
    headers = {"Content-Type": "application/json-rpc"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(URL, data=json.dumps(payload).encode(), headers=headers)
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = json.loads(resp.read())
    if "error" in data:
        raise SystemExit(f"API {method}: {data['error']}")
    return data["result"]
secret = dict(l.split("=", 1) for l in pathlib.Path("/root/.zabbix-admin.env").read_text().splitlines() if "=" in l)
tok = call("user.login", {"username": "Admin", "password": secret["ADMINPASS"]})
print("  Version API :", call("apiinfo.version"))
host = call("host.get", {
    "output": ["hostid", "host", "name", "status"],
    "filter": {"host": ["hote-zabbix"]},
    "selectInterfaces": ["ip", "port", "type", "main", "available", "error"],
    "selectParentTemplates": ["name"],
    "selectGroups": ["name"],
}, tok)[0]
print("  Hôte        :", host["host"], "/", host["name"])
print("  Groupe      :", ", ".join(g["name"] for g in host["groups"]))
print("  Modèle      :", ", ".join(t["name"] for t in host["parentTemplates"]))
iface = host["interfaces"][0]
print(f"  Interface   : {iface['ip']}:{iface['port']} (agent passif) — disponible={iface['available']} erreur='{iface['error']}'")
items = call("item.get", {
    "output": ["key_", "name", "lastvalue", "units", "lastclock", "state", "status"],
    "hostids": [host["hostid"]],
    "filter": {"status": 0},
    "sortfield": ["key_"],
    "limit": 400,
}, tok)
valued = [i for i in items if i.get("lastvalue") not in ("", None) and i.get("lastclock") != "0"]
print(f"  Items actifs: {len(items)} — avec valeur: {len(valued)} — non supportés: {sum(1 for i in items if i['state'] != '0')}")
selected = [
    "agent.ping", "agent.version", "system.hostname", "system.uname",
    "system.uptime", "system.cpu.load[all,avg1]", "system.cpu.util",
    "vm.memory.size[available]", "vm.memory.utilization",
    "vfs.fs.size[/,pused]", "vfs.fs.size[/,free]", "net.if.in[ens4]",
]
byname = {i["key_"]: i for i in items}
print("  Métriques choisies (dernière valeur en base) :")
shown = 0
for key in selected:
    it = byname.get(key)
    if not it:
        continue
    if key == "system.hostname" and it["lastvalue"] in ("", None):
        it = byname.get("system.hostname") or it
    val = it["lastvalue"] if it["lastvalue"] not in ("", None) else "(non encore remontée)"
    when = it["lastclock"] if it["lastclock"] != "0" else "—"
    print(f"    {key:<32} = {val} {it['units']}".rstrip() + f"  [epoch {when}]")
    if it["lastclock"] != "0" and it["lastvalue"] not in ("", None):
        shown += 1
print(f"  Total métriques valorisées retenues : {shown}")
# Triggers en problème
trigs = call("trigger.get", {
    "output": ["triggerid", "description", "priority", "value"],
    "hostids": [host["hostid"]],
    "filter": {"value": 1},
    "skipDependent": 1,
}, tok)
print("  Problèmes en cours :", len(trigs), "—", "; ".join(t["description"] for t in trigs) or "aucun")
call("user.logout", [], tok)
PY
