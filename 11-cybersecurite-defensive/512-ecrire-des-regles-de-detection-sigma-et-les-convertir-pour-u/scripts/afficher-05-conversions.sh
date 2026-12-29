#!/bin/bash
# Capture 05 — conversions SIEM produites par sigma-cli (Splunk SPL, Elasticsearch Lucene).
printf '\033[?25l'
echo
echo "=== 11-512 · Conversions SIEM des 10 regles (sigma-cli 4.2.0) ==="
python3 - <<'PY'
import hashlib
import textwrap
from pathlib import Path

base = Path("/opt/512-sigma/conversions")
for name in ("splunk.spl", "elasticsearch.lucene"):
    p = base / name
    data = p.read_bytes()
    n = sum(1 for l in data.decode().splitlines() if l.strip() and not l.startswith("#"))
    print("  %-20s : %2d requetes · %4d octets · sha256 %s" % (
        name, n, len(data), hashlib.sha256(data).hexdigest()[:16]))
print()
print("-- Splunk SPL (une requete par regle) --")
out = ""
for line in (base / "splunk.spl").read_text().splitlines():
    if line.startswith("### "):
        out = line[4:10]
    elif line.strip():
        wrapped = textwrap.wrap(line, width=68) or [""]
        print("  %-3s %s" % (out, wrapped[0]))
        for extra in wrapped[1:]:
            print("      %s" % extra)
PY
echo
echo "-- Elasticsearch Lucene (2 exemples) --"
python3 - <<'PY'
import textwrap
from pathlib import Path
lines = Path("/opt/512-sigma/conversions/elasticsearch.lucene").read_text().splitlines()
for i, l in enumerate(lines):
    if l.startswith("### 512-04") or l.startswith("### 512-09"):
        wrapped = textwrap.wrap(lines[i + 1], width=68)
        print("  %-3s %s" % (l[4:10], wrapped[0]))
        for extra in wrapped[1:]:
            print("      %s" % extra)
PY
echo
echo "  Conversion sans pipeline (--without-pipeline) : champs bruts"
echo "  normalises par le parseur ; pipeline ECS/CIM a ajouter en production."
