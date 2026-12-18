#!/bin/bash
# Capture 03 — extrait reel du journal fige /var/log/auth.log.scenario-503.
set -uo pipefail
J=/var/log/auth.log.scenario-503
echo
echo "=== 11-503 · Extrait du journal fige auth.log.scenario-503 (lab-linux-04) ==="
echo "Lignes : $(wc -l < $J)  |  octets : $(stat -c %s $J)  |  sha256 : $(sha256sum $J | cut -c1-24)..."
echo
echo "-- Compteurs (lignes sshd uniquement) --"
echo "  Failed password (utilisateur inexistant) : $(grep -cE 'sshd\[[0-9]+\]: Failed password for invalid user' $J)"
echo "  Failed password (compte existant)        : $(grep -cE 'sshd\[[0-9]+\]: Failed password for [^i]' $J)"
echo "  Accepted password                        : $(grep -cE 'sshd\[[0-9]+\]: Accepted password' $J)"
echo "  Accepted publickey (admin test)          : $(grep -cE 'sshd\[[0-9]+\]: Accepted publickey' $J)"
echo "  Marqueur MARQUEUR-DEBUT-503              : $(grep -c 'MARQUEUR-DEBUT-503' $J)"
echo
echo "-- Premiers echecs de la rafale (192.168.99.11) --"
grep -E 'sshd\[[0-9]+\]: Failed password' $J | head -6 | sed -E 's/^Jan +1 ([0-9:]+) lab-linux-04 sshd\[[0-9]+\]: /\1 /; s/Failed password for invalid user /FAIL invalid /; s/Failed password for /FAIL /; s/ port [0-9]+//; s/ from / @ /; s/ ssh2//' | sed 's/^/  /'
echo "  ..."
echo "-- Derniers echecs puis succes --"
grep -E 'sshd\[[0-9]+\]: (Accepted password|Failed password)' $J | tail -4 | sed -E 's/^Jan +1 ([0-9:]+) lab-linux-04 sshd\[[0-9]+\]: /\1 /; s/Failed password for invalid user /FAIL invalid /; s/Failed password for /FAIL /; s/Accepted password for /OK password /; s/ port [0-9]+//; s/ from / @ /; s/ ssh2//' | sed 's/^/  /'
echo
echo "-- Lignes Accepted password --"
grep -E 'sshd\[[0-9]+\]: Accepted password' $J | sed -E 's/^Jan +1 ([0-9:]+) lab-linux-04 sshd\[[0-9]+\]: /\1 /; s/Accepted password for /OK password /; s/ port [0-9]+//; s/ from / @ /; s/ ssh2//' | sed 's/^/  /'
