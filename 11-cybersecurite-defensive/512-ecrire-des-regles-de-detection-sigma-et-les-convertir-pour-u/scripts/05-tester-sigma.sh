#!/bin/bash
# 05-tester-sigma.sh — valide les 10 règles Sigma, les convertit pour Splunk
# (SPL) et Elasticsearch (Lucene), puis les teste sur les événements réels
# du scénario et sur les événements bénins de contrôle avec `sigma match`.
set -uo pipefail
SIG=/home/test/sigma-venv/bin/sigma
R=/opt/512-sigma/rules
E=/var/tmp/512/preuves/events
M=/var/tmp/512/preuves/matches
C=/opt/512-sigma/conversions
mkdir -p "$M" "$C"

echo "== Validation, conversion SIEM et test des règles Sigma · $(date -Is) =="
echo "  sigma-cli : $("$SIG" version 2>&1 | head -1)"
echo "  règles     : $(find "$R" -maxdepth 1 -name '*.yml' | wc -l) fichiers dans $R"
echo

echo "-- 1. Conversion des 10 règles pour SIEM --"
: > "$C/splunk.spl"
: > "$C/elasticsearch.lucene"
i=0
for f in "$R"/*.yml; do
  i=$((i + 1))
  name=$(basename "$f")
  title=$(grep -m1 '^title:' "$f" | sed 's/^title:[[:space:]]*//')
  {
    echo "### $name — $title"
    "$SIG" convert -t splunk --without-pipeline "$f" 2>/dev/null
    echo
  } >> "$C/splunk.spl"
  {
    echo "### $name — $title"
    "$SIG" convert -t lucene --without-pipeline "$f" 2>/dev/null
    echo
  } >> "$C/elasticsearch.lucene"
done
NSPL=$(grep -cvE '^(#|$)' "$C/splunk.spl" || true)
NLUC=$(grep -cvE '^(#|$)' "$C/elasticsearch.lucene" || true)
echo "  requêtes SPL produites    : $NSPL / 10"
echo "  requêtes Lucene produites : $NLUC / 10"
echo "  sha256 splunk.spl         : $(sha256sum "$C/splunk.spl" | cut -d' ' -f1)"
echo "  sha256 elasticsearch.lucene : $(sha256sum "$C/elasticsearch.lucene" | cut -d' ' -f1)"
echo
echo "  Conversion Splunk (SPL) :"
grep -vE '^$' "$C/splunk.spl" | sed 's/^/    /'
echo
echo "  Conversion Elasticsearch (Lucene) — aperçu :"
grep -vE '^(#|$)' "$C/elasticsearch.lucene" | head -5 | cut -c1-140 | sed 's/^/    /'
echo "    ... (fichier complet : $C/elasticsearch.lucene)"
echo

echo "-- 2. Test sur les événements réels du scénario (sigma match) --"
echo "  [2a] règles syslog/auth (product: linux) — $(wc -l < "$E/builtin-scenario.jsonl") événements"
"$SIG" match "$R"/512-01*.yml "$R"/512-02*.yml "$R"/512-03*.yml "$R"/512-05*.yml \
  --events "$E/builtin-scenario.jsonl" --product linux --timestamp-field timestamp \
  -F jsonl -o "$M/scenario-builtin.jsonl" 2>&1
echo "  code retour : $?"
echo
echo "  [2b] règles process_creation — $(wc -l < "$E/process-scenario.jsonl") événements"
"$SIG" match "$R"/512-04*.yml "$R"/512-09*.yml \
  --events "$E/process-scenario.jsonl" --product linux --category process_creation --timestamp-field timestamp \
  -F jsonl -o "$M/scenario-process.jsonl" 2>&1
echo "  code retour : $?"
echo
echo "  [2c] règles file_event — $(wc -l < "$E/file-scenario.jsonl") événements"
"$SIG" match "$R"/512-06*.yml "$R"/512-07*.yml "$R"/512-08*.yml "$R"/512-10*.yml \
  --events "$E/file-scenario.jsonl" --product linux --category file_event --timestamp-field timestamp \
  -F jsonl -o "$M/scenario-file.jsonl" 2>&1
echo "  code retour : $?"
echo

echo "-- 3. Test sur les événements réels de contrôle (doivent être à zéro) --"
echo "  [3a] syslog/auth — $(wc -l < "$E/builtin-controle.jsonl") événements bénins"
"$SIG" match "$R"/512-01*.yml "$R"/512-02*.yml "$R"/512-03*.yml "$R"/512-05*.yml \
  --events "$E/builtin-controle.jsonl" --product linux --timestamp-field timestamp \
  -F jsonl -o "$M/controle-builtin.jsonl" 2>&1
echo "  code retour : $?"
echo "  [3b] process_creation — $(wc -l < "$E/process-controle.jsonl") événements bénins"
"$SIG" match "$R"/512-04*.yml "$R"/512-09*.yml \
  --events "$E/process-controle.jsonl" --product linux --category process_creation --timestamp-field timestamp \
  -F jsonl -o "$M/controle-process.jsonl" 2>&1
echo "  code retour : $?"
echo "  [3c] file_event — $(wc -l < "$E/file-controle.jsonl") événement(s) pendant le contrôle"
"$SIG" match "$R"/512-06*.yml "$R"/512-07*.yml "$R"/512-08*.yml "$R"/512-10*.yml \
  --events "$E/file-controle.jsonl" --product linux --category file_event --timestamp-field timestamp \
  -F jsonl -o "$M/controle-file.jsonl" 2>&1
echo "  code retour : $?"
echo

echo "-- 4. Synthèse par règle (10 règles × scénario / contrôle) --"
python3 - "$R" "$M" <<'PY'
import json, re, sys
from pathlib import Path

rules_dir, matches_dir = Path(sys.argv[1]), Path(sys.argv[2])
rules = {}
for p in sorted(rules_dir.glob("*.yml")):
    text = p.read_text(encoding="utf-8")
    rid = re.search(r"^id:\s*(\S+)", text, re.M).group(1)
    title = re.search(r"^title:\s*(.+)$", text, re.M).group(1).strip()
    level = re.search(r"^level:\s*(\S+)", text, re.M).group(1)
    rules[rid] = {"file": p.name, "title": title, "level": level, "scenario": 0, "controle": 0, "example": ""}

def load(prefix, key):
    for p in sorted(matches_dir.glob(f"{prefix}-*.jsonl")):
        for line in p.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            obj = json.loads(line)
            rid = obj["rule"]["id"]
            if rid not in rules:
                continue
            rules[rid][key] += 1
            if key == "scenario" and not rules[rid]["example"]:
                ev = obj["events"][0]
                d = ev["data"]
                if d.get("message"):
                    ex = f"{ev.get('timestamp','')} « {d['message'][:110]} »"
                elif d.get("TargetFilename"):
                    action = d.get("event.action") or d.get("event", {}).get("action", "")
                    audit_key = d.get("audit.key") or d.get("audit", {}).get("key", "")
                    ex = f"{ev.get('timestamp','')} {action} {d['TargetFilename']} (clé {audit_key})"
                else:
                    ex = f"{ev.get('timestamp','')} Image={d.get('Image','')} CommandLine={d.get('CommandLine','')[:90]}"
                rules[rid]["example"] = ex

load("scenario", "scenario")
load("controle", "controle")

print(f"  {'#':<2} {'Fichier':<46} {'Niv.':<7} {'Scén.':>5} {'Ctrl':>5}  Verdict")
print(f"  {'-'*2} {'-'*46} {'-'*7} {'-'*5} {'-'*5}  {'-'*7}")
ok = True
for i, r in enumerate(sorted(rules.values(), key=lambda x: x["file"]), 1):
    verdict = "OK" if r["scenario"] > 0 and r["controle"] == 0 else "ÉCHEC"
    if verdict == "ÉCHEC":
        ok = False
    print(f"  {i:<2} {r['file']:<46} {r['level']:<7} {r['scenario']:>5} {r['controle']:>5}  {verdict}")
total_sc = sum(r["scenario"] for r in rules.values())
total_ct = sum(r["controle"] for r in rules.values())
print()
print(f"  Total : {len(rules)} règles · {total_sc} correspondances scénario · {total_ct} correspondance(s) contrôle")
print(f"  Règles déclenchées sur le scénario : {sum(1 for r in rules.values() if r['scenario'] > 0)} / {len(rules)}")
print(f"  Règles déclenchées sur le contrôle : {sum(1 for r in rules.values() if r['controle'] > 0)} / {len(rules)}")
print()
print("  Exemple de correspondance réelle par règle :")
for r in sorted(rules.values(), key=lambda x: x["file"]):
    print(f"    {r['file'][:7]} · {r['title']} → {r['example']}")
sys.exit(0 if ok else 1)
PY
RC=$?
echo
if [ "$RC" -eq 0 ]; then
  echo "== Résultat : 10/10 règles détectées sur les logs réels, 0 sur le contrôle · $(date -Is) =="
else
  echo "== Résultat : ÉCHEC de la validation (code $RC) · $(date -Is) =="
fi
exit "$RC"
