#!/usr/bin/env bash
# tableau-bord.sh — collecte l'état système et produit un fragment HTML.
#
# Usage :
#   ./tableau-bord.sh              # fragment HTML sur stdout
#   ./tableau-bord.sh --json       # état au format JSON
#
# Lecture seule : aucune valeur n'est écrite sur le système.

set -euo pipefail

# --- Lecture des métriques -------------------------------------------------

# Charge CPU (1 / 5 / 15 min) depuis /proc/loadavg
read -r load1 load5 load15 _ < /proc/loadavg

# Nombre de cœurs
cores=$(nproc)

# Uptime lisible
uptime_sec=$(cut -d. -f1 /proc/uptime)
days=$((uptime_sec / 86400))
hours=$(((uptime_sec % 86400) / 3600))
mins=$(((uptime_sec % 3600) / 60))
uptime_human="${days}j ${hours}h ${mins}m"

# Mémoire (Mo) depuis /proc/meminfo
mem_total_kb=$(awk '/MemTotal/ {print $2}' /proc/meminfo)
mem_avail_kb=$(awk '/MemAvailable/ {print $2}' /proc/meminfo)
mem_used_kb=$((mem_total_kb - mem_avail_kb))
mem_pct=$((mem_used_kb * 100 / mem_total_kb))
mem_total_mo=$((mem_total_kb / 1024))
mem_used_mo=$((mem_used_kb / 1024))

# Disque racine
disk_line=$(df -P / | awk 'NR==2 {print $2, $3, $5}')
disk_total=$(echo "$disk_line" | cut -d' ' -f1)
disk_used=$(echo "$disk_line" | cut -d' ' -f2)
disk_pct=$(echo "$disk_line" | cut -d' ' -f3 | tr -d '%')
disk_total_g=$((disk_total / 1024 / 1024))
disk_used_g=$((disk_used / 1024 / 1024))

# Top 5 processus par CPU
top_procs=$(ps -eo pcpu,pmem,comm --sort=-pcpu | awk 'NR>1 && NR<=6 {printf "%s|%s|%s\n", $1, $2, $3}')

# Horodatage
now=$(date '+%Y-%m-%d %H:%M:%S')
host=$(hostname)

# --- Sortie JSON -----------------------------------------------------------

if [[ "${1:-}" == "--json" ]]; then
    cat <<EOF
{
  "host": "$host",
  "time": "$now",
  "uptime": "$uptime_human",
  "cores": $cores,
  "load": {"1m": $load1, "5m": $load5, "15m": $load15},
  "memory": {"total_mo": $mem_total_mo, "used_mo": $mem_used_mo, "pct": $mem_pct},
  "disk": {"total_g": $disk_total_g, "used_g": $disk_used_g, "pct": $disk_pct}
}
EOF
    exit 0
fi

# --- Fragment HTML ---------------------------------------------------------

bar() {
    # bar <pourcentage> <couleur>
    local pct=$1 color=$2
    printf '<div class="bar"><span style="width:%s%%;background:%s"></span></div>' "$pct" "$color"
}

color_for() {
    local pct=$1
    if ((pct >= 85)); then echo "#e53e3e";
    elif ((pct >= 65)); then echo "#dd6b20";
    else echo "#38a169"; fi
}

mem_color=$(color_for "$mem_pct")
disk_color=$(color_for "$disk_pct")

cat <<EOF
<div class="card">
  <h2>${host}</h2>
  <p class="muted">Mis à jour : ${now} · Uptime : ${uptime_human} · ${cores} vCPU</p>
</div>

<div class="card">
  <h3>Charge CPU</h3>
  <p><strong>${load1}</strong> (1 min) · ${load5} (5 min) · ${load15} (15 min)</p>
</div>

<div class="card">
  <h3>Mémoire</h3>
  <p>${mem_used_mo} Mo / ${mem_total_mo} Mo — <strong>${mem_pct}%</strong></p>
  $(bar "$mem_pct" "$mem_color")
</div>

<div class="card">
  <h3>Disque racine</h3>
  <p>${disk_used_g} Go / ${disk_total_g} Go — <strong>${disk_pct}%</strong></p>
  $(bar "$disk_pct" "$disk_color")
</div>

<div class="card">
  <h3>Top processus (CPU)</h3>
  <table>
    <tr><th>CPU %</th><th>MEM %</th><th>Processus</th></tr>
$(echo "$top_procs" | while IFS='|' read -r cpu mem comm; do
    printf '    <tr><td>%s</td><td>%s</td><td>%s</td></tr>\n' "$cpu" "$mem" "$comm"
done)
  </table>
</div>
EOF
