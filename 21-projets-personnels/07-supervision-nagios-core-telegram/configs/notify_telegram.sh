#!/bin/bash
# ============================================================
# Nagios -> Telegram Notification Script
# Fichier : /usr/local/nagios/libexec/notify_telegram.sh
# Usage   : TYPE NOTIFTYPE HOST STATE ADDRESS OUTPUT DATE [SERVICE]
# ============================================================
set -u

# Configuration
CONF="/usr/local/nagios/etc/telegram.conf"
LOG="/usr/local/nagios/var/telegram.log"
API_URL="https://api.telegram.org"

# Journalisation
log() {
    printf '[%s] %s\n' "$(date '+%F %T')" "$*" >> "$LOG"
}

# Vérification de la configuration
if [[ ! -r "$CONF" ]]; then
    log "ERROR: Fichier de configuration inaccessible : $CONF"
    exit 2
fi

# Chargement du token et du chat ID
# Le fichier doit appartenir à Nagios et être protégé.
source "$CONF"
if [[ -z "${BOT_TOKEN:-}" || -z "${CHAT_ID:-}" ]]; then
    log "ERROR: BOT_TOKEN ou CHAT_ID manquant."
    exit 2
fi

# Arguments Nagios
TYPE="${1:-UNKNOWN}"
NTYPE="${2:-UNKNOWN}"
HOST="${3:-UNKNOWN}"
STATE="${4:-UNKNOWN}"
ADDR="${5:-N/A}"
OUTPUT="${6:-Aucun détail disponible}"
DATE="${7:-$(date '+%F %T')}"
SVC="${8:-}"

# Apparence selon l'état
case "$STATE" in
    OK|UP)
        ICON="🟢"
        STATUS="NORMAL"
        ;;
    WARNING)
        ICON="🟡"
        STATUS="AVERTISSEMENT"
        ;;
    CRITICAL|DOWN)
        ICON="🔴"
        STATUS="CRITIQUE"
        ;;
    UNKNOWN|UNREACHABLE)
        ICON="⚪"
        STATUS="INCONNU / INJOIGNABLE"
        ;;
    *)
        ICON="🔔"
        STATUS="$STATE"
        ;;
esac

# Titre de la notification
if [[ "$TYPE" == "SERVICE" ]]; then
    TITLE="ALERTE SERVICE"
else
    TITLE="ALERTE HÔTE"
fi

# Construction du message
MSG="${ICON} <b>${TITLE}</b>
━━━━━━━━━━━━━━━━━━
<b>État :</b> ${STATUS}
<b>Événement :</b> ${NTYPE}
<b>Hôte :</b> ${HOST}
<b>Adresse IP :</b> ${ADDR}"

if [[ "$TYPE" == "SERVICE" ]]; then
    MSG+=$'\n'"<b>Service :</b> ${SVC}"
fi

MSG+=$'\n\n'"<b>Détails :</b>
<pre>${OUTPUT}</pre>

<b>Date :</b> ${DATE}
━━━━━━━━━━━━━━━━━━
<i>Supervision Nagios</i>"

# Envoi Telegram
RESPONSE=$(curl -sS --connect-timeout 5 --max-time 15 \
    -X POST "${API_URL}/bot${BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${CHAT_ID}" \
    --data-urlencode "text=${MSG}" \
    --data-urlencode "parse_mode=HTML" \
    -w $'\n%{http_code}' 2>> "$LOG")
CURL_STATUS=$?

if [[ "$CURL_STATUS" -ne 0 ]]; then
    log "ERROR: Échec réseau pour ${TYPE} ${HOST} ${SVC:+[$SVC] }${STATE}"
    exit 2
fi

HTTP_CODE="${RESPONSE##*$'\n'}"
BODY="${RESPONSE%$'\n'*}"

# Vérification du résultat Telegram
if [[ "$HTTP_CODE" == "200" ]] && \
   grep -q '"ok"[[:space:]]*:[[:space:]]*true' <<< "$BODY"; then
    log "SUCCESS: ${TYPE} ${HOST} ${SVC:+[$SVC] }${STATE} ${NTYPE} -> HTTP ${HTTP_CODE}"
    exit 0
else
    log "ERROR: ${TYPE} ${HOST} ${SVC:+[$SVC] }${STATE} ${NTYPE} -> HTTP ${HTTP_CODE} | ${BODY}"
    exit 2
fi
