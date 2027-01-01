#!/bin/bash
# 04-convertir-evenements.sh — transforme les journaux réels extraits de
# lab-linux-04 (auth.log, syslog, audit.log) en événements JSONL normalisés
# pour `sigma match` :
#   builtin-*.jsonl  : événements syslog/auth (champ message, process.name…)
#   process-*.jsonl  : execve auditd mappés Image/CommandLine/User
#   file-*.jsonl     : watches auditd (PATH) mappés TargetFilename/audit.key
# Aucune donnée n'est inventée : tout vient de /var/tmp/512/preuves/.
set -euo pipefail
OUT=/var/tmp/512/preuves
EV="$OUT/events"
mkdir -p "$EV"

echo "== Conversion des journaux réels en événements JSONL · $(date -Is) =="
echo "  source : $OUT"
echo

python3 - "$OUT" "$EV" <<'PY'
import json
import pwd
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

OUT = Path(sys.argv[1])
EV = Path(sys.argv[2])
HOST = "lab-linux-04"
YEAR = 2027
MOIS = {m: i for i, m in enumerate(
    ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"], 1)}

SYSLOG_RE = re.compile(
    r"^(?P<mois>[A-Z][a-z]{2})\s+(?P<jour>\d+)\s+(?P<heure>\d\d:\d\d:\d\d)\s+"
    r"(?P<hote>\S+)\s+(?P<prog>[^:\[\s]+)(?:\[(?P<pid>\d+)\])?:\s?(?P<msg>.*)$")
AUDIT_RE = re.compile(r"^type=(?P<type>[A-Z0-9_]+) msg=audit\((?P<ts>[0-9.]+):(?P<serial>\d+)\):\s?(?P<rest>.*)$")
ATTR_RE = re.compile(r'([A-Za-z0-9_]+)=("([^"]*)"|\'([^\']*)\'|([^\s]+))')


def iso(ts: float) -> str:
    return datetime.fromtimestamp(ts, tz=timezone.utc).isoformat(timespec="seconds")


def attrs(rest: str) -> dict:
    out = {}
    for m in ATTR_RE.finditer(rest):
        val = m.group(3) if m.group(3) is not None else (m.group(4) if m.group(4) is not None else m.group(5))
        out.setdefault(m.group(1), val)
    return out


def username(uid: str) -> str:
    try:
        return pwd.getpwuid(int(uid)).pw_name
    except Exception:
        return str(uid)


def parse_syslog(path: Path, dataset: str) -> list[dict]:
    events = []
    if not path.exists():
        return events
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        m = SYSLOG_RE.match(raw)
        if not m:
            continue
        d = m.groupdict()
        ts = datetime(YEAR, MOIS[d["mois"]], int(d["jour"]), *map(int, d["heure"].split(":")),
                      tzinfo=timezone.utc).isoformat(timespec="seconds")
        ev = {
            "timestamp": ts,
            "host": {"name": d["hote"] or HOST},
            "process": {"name": d["prog"]},
            "message": raw,
            "event": {"dataset": dataset, "kind": "event"},
        }
        if d["pid"]:
            ev["process"]["pid"] = int(d["pid"])
        events.append(ev)
    return events


def parse_audit(path: Path):
    groups: dict[str, dict] = {}
    if not path.exists():
        return [], []
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        m = AUDIT_RE.match(raw)
        if not m:
            continue
        serial = m.group("serial")
        g = groups.setdefault(serial, {"ts": float(m.group("ts")), "records": [], "raw": []})
        g["records"].append((m.group("type"), m.group("rest"), raw))
        g["raw"].append(raw)

    process_events, file_events = [], []
    for serial, g in sorted(groups.items(), key=lambda kv: kv[1]["ts"]):
        ts = iso(g["ts"])
        syscalls = [r for r in g["records"] if r[0] == "SYSCALL"]
        if not syscalls:
            continue
        srest = syscalls[0][1]
        sa = attrs(srest)
        key = sa.get("key", "")
        if key == "soc_exec" and sa.get("syscall") == "59" and sa.get("success", "yes") == "yes":
            # Image + arguments : PROCTITLE (hexadécimal, séparé par NUL) sinon EXECVE
            image = sa.get("exe", "") or sa.get("comm", "")
            cmdline = ""
            proctitles = [r for r in g["records"] if r[0] == "PROCTITLE"]
            if proctitles:
                hexval = proctitles[0][1].split("proctitle=", 1)[-1].strip().split()[0]
                try:
                    cmdline = " ".join(p.decode("utf-8", "replace") for p in bytes.fromhex(hexval).split(b"\x00") if p)
                except ValueError:
                    cmdline = ""
            if not cmdline:
                args = []
                for typ, rest, _ in g["records"]:
                    if typ == "EXECVE":
                        for m in re.finditer(r'a(\d+)=("([^"]*)"|([0-9A-Fa-f]+)|(\S+))', rest):
                            val = m.group(3)
                            if val is None:
                                token = m.group(4) or m.group(5)
                                try:
                                    val = bytes.fromhex(token).decode("utf-8", "replace")
                                except ValueError:
                                    val = token
                            args.append((int(m.group(1)), val))
                cmdline = " ".join(v for _, v in sorted(args))
            uid = sa.get("uid", "")
            events = {
                "timestamp": ts,
                "host": {"name": HOST},
                "Image": image,
                "CommandLine": cmdline or image,
                "User": username(uid),
                "ParentProcessId": sa.get("ppid"),
                "ProcessId": sa.get("pid"),
                "event": {"dataset": "auditd", "category": "process", "action": "execve"},
            }
            process_events.append(events)
        elif key.startswith("soc_") and key != "soc_exec":
            uid = sa.get("uid", "")
            image = sa.get("exe", "") or sa.get("comm", "")
            for typ, rest, _ in g["records"]:
                if typ != "PATH":
                    continue
                pa = attrs(rest)
                name = pa.get("name", "")
                nametype = pa.get("nametype", "")
                if not name or nametype == "PARENT" or name.endswith("/"):
                    continue
                file_events.append({
                    "timestamp": ts,
                    "host": {"name": HOST},
                    "TargetFilename": name,
                    "event": {
                        "dataset": "auditd",
                        "category": "file",
                        "action": nametype.lower(),
                        "type": nametype,
                    },
                    "Image": image,
                    "User": username(uid),
                    "audit": {"key": key},
                })
    return process_events, file_events


def write_jsonl(path: Path, events: list[dict]) -> None:
    events.sort(key=lambda e: e.get("timestamp", ""))
    with path.open("w", encoding="utf-8") as fh:
        for ev in events:
            fh.write(json.dumps(ev, ensure_ascii=False) + "\n")


sources = {}
for phase, suffix in (("scenario", "scenario"), ("controle", "controle")):
    auth = parse_syslog(OUT / f"auth-{suffix}.log", "linux.auth")
    syslog = parse_syslog(OUT / f"syslog-{suffix}.log", "linux.syslog")
    proc, file_ev = parse_audit(OUT / f"audit-{suffix}.log")
    builtin = sorted(auth + syslog, key=lambda e: e["timestamp"])
    write_jsonl(EV / f"builtin-{suffix}.jsonl", builtin)
    write_jsonl(EV / f"process-{suffix}.jsonl", proc)
    write_jsonl(EV / f"file-{suffix}.jsonl", file_ev)
    sources[phase] = {"builtin": builtin, "process": proc, "file": file_ev}

print("  événements JSONL produits :")
for phase in ("scenario", "controle"):
    d = sources[phase]
    print(f"    {phase:8s} · builtin={len(d['builtin']):3d}  process={len(d['process']):3d}  file={len(d['file']):2d}")
print()
print("  détail des événements fichiers (scénario) :")
for ev in sources["scenario"]["file"]:
    print(f"    {ev['timestamp']}  {ev['audit']['key']:12s} {ev['event']['action']:8s} {ev['TargetFilename']}")
print()
print("  exemples de processus capturés (scénario, extrait) :")
for ev in sources["scenario"]["process"]:
    if "tee" in ev["Image"] or "useradd" in ev["Image"] or "usermod" in ev["Image"] or "/dev/tcp/" in ev["CommandLine"]:
        print(f"    Image={ev['Image']} · User={ev['User']} · CommandLine={ev['CommandLine'][:110]}")
PY

echo
echo "  fichiers produits dans $EV :"
ls -l "$EV" | sed 's/^/    /'
echo
echo "== Fin de la conversion · $(date -Is) =="
