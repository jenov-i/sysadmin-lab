#!/usr/bin/env python3
"""Intégration Wazuh -> n8n (SOAR) : relaie l'alerte JSON au webhook."""
import json
import sys
import urllib.request

DEFAULT_HOOK = "http://192.168.99.12:5678/webhook/soc-alert"
LOG = "/var/ossec/logs/soc-integration.log"


def log(msg: str) -> None:
    try:
        with open(LOG, "a", encoding="utf-8") as fh:
            fh.write(msg + "\n")
    except OSError:
        pass


def main() -> int:
    if len(sys.argv) < 2:
        log("custom-soc: argument alerte manquant")
        return 2
    alert_file = sys.argv[1]
    hook = DEFAULT_HOOK
    for arg in sys.argv[2:]:
        if arg.startswith("http"):
            hook = arg
            break
    try:
        with open(alert_file, encoding="utf-8") as fh:
            alert = json.load(fh)
    except Exception as exc:  # noqa: BLE001
        log(f"custom-soc: lecture alerte impossible: {exc}")
        return 3
    rule = alert.get("rule", {})
    body = json.dumps(alert).encode("utf-8")
    req = urllib.request.Request(
        hook, data=body, headers={"Content-Type": "application/json"}, method="POST"
    )
    try:
        with urllib.request.urlopen(req, timeout=8) as resp:
            log(f"custom-soc: rule={rule.get('id')} level={rule.get('level')} "
                f"agent={alert.get('agent', {}).get('name')} http={resp.status}")
    except Exception as exc:  # noqa: BLE001
        log(f"custom-soc: POST {hook} echec: {exc}")
        return 4
    return 0


if __name__ == "__main__":
    sys.exit(main())
