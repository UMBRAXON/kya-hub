#!/usr/bin/env bash
# ============================================================================
# KYA — disk pressure watch (auto balast cleanup)
# ============================================================================
# Cron každých 15 min:
#   */15 * * * * /root/kya-hub/scripts/disk-pressure-watch.sh >> /var/log/kyahub-disk-pressure.log 2>&1
#
# Ak / ≥ THRESHOLD_PCT (default **85**): spustí disk-reclaim-ballast.sh (len allowlist).
# Root 2026-12-10: 93 % bolo príliš neskoro. 2026-12-20 owner: prah **80→85** —
# disk sedí 80–83 % ako baseline → mop+TG každých ~2 h (noise). Cortex watch ostáva ≥80 %.
# Cortex `disk_watch`/`disk_high` = senzor; **tento watch = výkonný auto-clean**.
# Cooldown: default 2 h (nech nebeží každých 15 min). FORCE=1 alebo CRITICAL (≥90) prepíše.
# Telegram: rovnaké TELEGRAM_* z /root/kya-hub/.env ako health-alert.
#
# Manuálne:
#   bash /root/kya-hub/scripts/disk-pressure-watch.sh
#   FORCE=1 bash /root/kya-hub/scripts/disk-pressure-watch.sh
#   DRY_RUN=1 THRESHOLD_PCT=0 bash /root/kya-hub/scripts/disk-pressure-watch.sh  # dry reclaim
# ============================================================================
set -euo pipefail

THRESHOLD_PCT="${THRESHOLD_PCT:-85}"
CRITICAL_PCT="${CRITICAL_PCT:-90}"
COOLDOWN_SEC="${COOLDOWN_SEC:-7200}"
FORCE="${FORCE:-0}"
DRY_RUN="${DRY_RUN:-0}"
STATE_DIR="/var/lib/kyahub"
COOLDOWN_FILE="${STATE_DIR}/disk-pressure-last-run"
LOCK="/tmp/kyahub-disk-pressure.lock"
LOG_FILE="${LOG_FILE:-/var/log/kyahub-disk-pressure.log}"
ENV_FILE="${ENV_FILE:-/root/kya-hub/.env}"
RECLAIM="/root/kya-hub/scripts/disk-reclaim-ballast.sh"

mkdir -p "$STATE_DIR" "$(dirname "$LOG_FILE")"

log() { echo "[$(date -Is)] $*" | tee -a "$LOG_FILE"; }

readEnv() {
  local key="$1"
  [[ -f "$ENV_FILE" ]] || { echo ""; return; }
  grep -E "^${key}=" "$ENV_FILE" | head -n1 | cut -d= -f2- | tr -d '"' || true
}

notify() {
  local message="$1"
  local token chat
  token="$(readEnv TELEGRAM_BOT_TOKEN)"
  chat="$(readEnv TELEGRAM_CHAT_ID)"
  [[ -n "$token" && -n "$chat" ]] || return 0
  curl -sS --max-time 8 -X POST \
    "https://api.telegram.org/bot${token}/sendMessage" \
    --data-urlencode "chat_id=${chat}" \
    --data-urlencode "text=${message}" \
    --data-urlencode "parse_mode=HTML" \
    >/dev/null 2>&1 || log "telegram notify FAIL"
}

# flock — jeden beh naraz
exec 9>"$LOCK"
if ! flock -n 9; then
  log "SKIP: reclaim už beží"
  exit 0
fi

DISK_PCT="$(df / | awk 'NR==2 { gsub(/%/,"",$5); print $5 }')"
AVAIL="$(df -h / | awk 'NR==2 { print $4 }')"

if ! [[ "$DISK_PCT" =~ ^[0-9]+$ ]]; then
  log "ERROR: cannot parse disk pct ($DISK_PCT)"
  exit 1
fi

if [[ "$FORCE" != "1" && "$DISK_PCT" -lt "$THRESHOLD_PCT" ]]; then
  # Quiet OK — don't spam log every 15 min; write tiny heartbeat only if DEBUG=1
  if [[ "${DEBUG:-0}" == "1" ]]; then
    log "OK disk=${DISK_PCT}% < ${THRESHOLD_PCT}% (avail ${AVAIL})"
  fi
  exit 0
fi

# Cooldown (skip unless FORCE or critical)
now="$(date +%s)"
last=0
[[ -f "$COOLDOWN_FILE" ]] && last="$(cat "$COOLDOWN_FILE" 2>/dev/null || echo 0)"
elapsed=$((now - last))
if [[ "$FORCE" != "1" && "$DISK_PCT" -lt "$CRITICAL_PCT" && "$elapsed" -lt "$COOLDOWN_SEC" ]]; then
  log "SKIP cooldown: disk=${DISK_PCT}% but last run ${elapsed}s ago (<${COOLDOWN_SEC}s)"
  exit 0
fi

log "PRESSURE disk=${DISK_PCT}% ≥ ${THRESHOLD_PCT}% (avail ${AVAIL}) — reclaim ballast"
notify "🧹 <b>Disk pressure</b> ${DISK_PCT}% (≥${THRESHOLD_PCT}%)
avail: ${AVAIL}
spúšťam bezpečný balast cleanup…"

if [[ ! -x "$RECLAIM" ]]; then
  chmod +x "$RECLAIM" 2>/dev/null || true
fi

set +e
OUT="$(DRY_RUN="$DRY_RUN" LOG_FILE="$LOG_FILE" bash "$RECLAIM" 2>&1)"
RC=$?
set -e
echo "$OUT" | tee -a "$LOG_FILE" >/dev/null

AFTER_PCT="$(df / | awk 'NR==2 { gsub(/%/,"",$5); print $5 }')"
AFTER_AVAIL="$(df -h / | awk 'NR==2 { print $4 }')"
echo "$now" >"$COOLDOWN_FILE"

SUMMARY="$(echo "$OUT" | grep -E '^DISK_BEFORE=|^=== reclaim' | tail -5 | tr '\n' ' ')"
if [[ "$RC" -eq 0 ]]; then
  log "DONE disk ${DISK_PCT}% → ${AFTER_PCT}% (avail ${AFTER_AVAIL})"
  notify "✅ <b>Disk cleanup OK</b>
${DISK_PCT}% → <b>${AFTER_PCT}%</b> (avail ${AFTER_AVAIL})
${SUMMARY}"
else
  log "FAIL reclaim rc=${RC} disk now ${AFTER_PCT}%"
  notify "⚠️ <b>Disk cleanup FAIL</b> rc=${RC}
before ${DISK_PCT}% → now ${AFTER_PCT}% (avail ${AFTER_AVAIL})
Skontroluj /var/log/kyahub-disk-pressure.log"
  exit "$RC"
fi
