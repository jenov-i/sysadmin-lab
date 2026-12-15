#!/bin/bash
# Capture 02 — journal de la simulation de force brute (console lab-linux-01).
set -uo pipefail
echo
echo "=== 11-503 · Simulation de force brute SSH (lab-linux-01 -> lab-linux-04) ==="
echo
sed 's/^/  /' /tmp/02-simulation-bruteforce.txt | head -30 | cut -c1-94
