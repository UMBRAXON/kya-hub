#!/usr/bin/env bash
# ============================================================================
# KYA — memory / swap pressure watch (prevádzkovateľné + bezpečné)
# ============================================================================
# Cieľ: NaKus :3002 prežije OOM skôr než Bitcoin/hub; swap sa compactne
# keď je RAM headroom; bitcoind má mäkký strop. Nikdy auto-kill procesov.
#
# Cron: */15 * * * *  (denne; reclaim-swap má vlastný night skip)
# Install: bash scripts/ops/install-mem-pressure-cron.sh
# Manual:  bash scripts/ops/mem-pressure-watch.sh
# Dry:     DRY=1 bash …
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LOG="${LOG:-/var/log/kya-mem-pressure.log}"
LOCK="${LOCK:-/tmp/kya-mem-pressure.lock}"
RECLAIM="$ROOT/scripts/ops/reclaim-swap.sh"
ENV_FILE="${ENV_FILE:-/root/kya-hub/.env}"
NOTIFY_STATE="/tmp/kya-mem-pressure-last-notify"
NOTIFY_COOLDOWN_SEC="${MEM_NOTIFY_COOLDOWN_SEC:-7200}"
DRY="${DRY:-0}"

# Thresholds (KiB unless noted)
SWAP_WARN_PCT="${SWAP_WARN_PCT:-75}"          # % used of swapfile
AVAIL_WARN_MB="${AVAIL_WARN_MB:-1536}"        # MemAvailable below → warn
AVAIL_CRIT_MB="${AVAIL_CRIT_MB:-768}"         # critical
BITCOIND_MEM_BYTES="${BITCOIND_MEM_BYTES:-3758096384}"  # 3.5 GiB soft cap
BITCOIND_SWAP_BYTES="${BITCOIND_SWAP_BYTES:-4294967296}" # 4 GiB mem+swap
NAKUS_OOM_ADJ="${NAKUS_OOM_ADJ:--800}"
HUB_OOM_ADJ="${HUB_OOM_ADJ:-100}"
BTC_OOM_ADJ="${BTC_OOM_ADJ:-200}"
# ROOT 2026-12-16: V8 heap FATAL ≠ kernel OOM — soft-recycle Next pred stropom
NAKUS_HEAP_SOFT_PCT="${NAKUS_HEAP_SOFT_PCT:-85}"
NAKUS_HEAP_RECYCLE_COOLDOWN_SEC="${NAKUS_HEAP_RECYCLE_COOLDOWN_SEC:-21600}" # 6 h
NAKUS_HEAP_RECYCLE_STATE="${NAKUS_HEAP_RECYCLE_STATE:-/tmp/nakus-heap-recycle-last}"
NAKUS_HEALTH_URL="${NAKUS_HEALTH_URL:-http://127.0.0.1:3002/api/health}"
NAKUS_LIFECYCLE="${NAKUS_LIFECYCLE:-/root/nakus-project/scripts/nakus-web-lifecycle.sh}"

mkdir -p "$(dirname "$LOG")"
exec 9>"$LOCK"
if ! flock -n 9; then
  echo "$(date -u +%FT%TZ) SKIP flock" >>"$LOG"
  exit 0
fi

log() { echo "$(date -u +%FT%TZ) $*" | tee -a "$LOG"; }

read_env() {
  local key="$1"
  [[ -f "$ENV_FILE" ]] || { echo ""; return; }
  grep -E "^${key}=" "$ENV_FILE" 2>/dev/null | head -n1 | cut -d= -f2- | tr -d '"' || true
}

notify_tg() {
  local msg="$1"
  local now last
  now=$(date +%s)
  last=0
  [[ -f "$NOTIFY_STATE" ]] && last=$(cat "$NOTIFY_STATE" 2>/dev/null || echo 0)
  if [[ $((now - last)) -lt $NOTIFY_COOLDOWN_SEC ]]; then
    log "NOTIFY skipped cooldown"
    return 0
  fi
  local token chat
  token="$(read_env TELEGRAM_BOT_TOKEN)"
  chat="$(read_env TELEGRAM_CHAT_ID)"
  if [[ -z "$token" || -z "$chat" ]]; then
    log "NOTIFY no telegram creds"
    return 0
  fi
  if [[ "$DRY" = "1" ]]; then
    log "DRY notify: $msg"
    return 0
  fi
  curl -sS --max-time 8 -X POST "https://api.telegram.org/bot${token}/sendMessage" \
    --data-urlencode "chat_id=${chat}" \
    --data-urlencode "text=${msg}" \
    --data-urlencode "parse_mode=HTML" >/dev/null 2>&1 \
    && echo "$now" >"$NOTIFY_STATE" \
    && log "NOTIFY sent" \
    || log "NOTIFY fail"
}

set_oom_adj() {
  local pid="$1" adj="$2" label="$3"
  [[ -n "$pid" && -d "/proc/$pid" ]] || return 0
  if [[ "$DRY" = "1" ]]; then
    log "DRY oom_score_adj pid=$pid adj=$adj ($label)"
    return 0
  fi
  if echo "$adj" >"/proc/$pid/oom_score_adj" 2>/dev/null; then
    log "oom_score_adj=$adj pid=$pid ($label)"
  else
    log "WARN cannot set oom_score_adj pid=$pid ($label)"
  fi
}

# --- metrics ---
AVAIL_KB=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
SWAP_TOTAL_KB=$(awk '/^SwapTotal:/ {print $2}' /proc/meminfo)
SWAP_FREE_KB=$(awk '/^SwapFree:/ {print $2}' /proc/meminfo)
SWAP_USED_KB=$((SWAP_TOTAL_KB - SWAP_FREE_KB))
AVAIL_MB=$((AVAIL_KB / 1024))
SWAP_USED_MB=$((SWAP_USED_KB / 1024))
SWAP_PCT=0
if [[ "$SWAP_TOTAL_KB" -gt 0 ]]; then
  SWAP_PCT=$((SWAP_USED_KB * 100 / SWAP_TOTAL_KB))
fi

LEVEL=ok
if [[ "$AVAIL_MB" -lt "$AVAIL_CRIT_MB" || "$SWAP_PCT" -ge 95 ]]; then
  LEVEL=critical
elif [[ "$AVAIL_MB" -lt "$AVAIL_WARN_MB" || "$SWAP_PCT" -ge "$SWAP_WARN_PCT" ]]; then
  LEVEL=warn
fi

log "status=$LEVEL MemAvailable=${AVAIL_MB}MiB swap_used=${SWAP_USED_MB}MiB (${SWAP_PCT}%)"

# --- 1) OOM shield: NaKus protected, BTC/hub sacrifice first ---
NAKUS_PID=$(ss -tlnp 2>/dev/null | sed -n 's/.*:3002 .*pid=\([0-9]*\).*/\1/p' | head -1 || true)
if [[ -n "${NAKUS_PID:-}" ]]; then
  set_oom_adj "$NAKUS_PID" "$NAKUS_OOM_ADJ" "nakus-next:3002"
fi
HUB_PID=$(pgrep -f 'node /root/kya-hub/server.js' 2>/dev/null | head -1 || true)
if [[ -n "${HUB_PID:-}" ]]; then
  set_oom_adj "$HUB_PID" "$HUB_OOM_ADJ" "kya-hub"
fi
BTC_PID=$(pgrep -x bitcoind 2>/dev/null | head -1 || true)
if [[ -n "${BTC_PID:-}" ]]; then
  set_oom_adj "$BTC_PID" "$BTC_OOM_ADJ" "bitcoind"
fi

# --- 1b) NaKus V8 heap soft-recycle (pred FATAL / HTTP 000) ---
# Kernel oom_adj nechráni pred `Reached heap limit` — to zabije Node samo.
maybe_nakus_heap_recycle() {
  local body pct used limit now last age
  body=$(curl -sS --max-time 3 "$NAKUS_HEALTH_URL" 2>/dev/null || true)
  [[ -n "$body" ]] || { log "heap skip — health empty"; return 0; }
  # Prefer jq-less parse via node (always on box)
  eval "$(
    printf '%s' "$body" | node -e '
let s=""; process.stdin.on("data",d=>s+=d); process.stdin.on("end",()=>{
  try {
    const j=JSON.parse(s);
    const m=j.mem||{};
    const pct=Number(m.heap_pct)||0;
    const used=Number(m.heap_used_mb)||0;
    const limit=Number(m.heap_limit_mb)||0;
    console.log("HEAP_PCT="+pct);
    console.log("HEAP_USED_MB="+used);
    console.log("HEAP_LIMIT_MB="+limit);
  } catch {
    console.log("HEAP_PCT=0");
    console.log("HEAP_USED_MB=0");
    console.log("HEAP_LIMIT_MB=0");
  }
});'
  )"
  pct="${HEAP_PCT:-0}"
  used="${HEAP_USED_MB:-0}"
  limit="${HEAP_LIMIT_MB:-0}"
  log "nakus_heap used=${used}MiB limit=${limit}MiB pct=${pct}% soft=${NAKUS_HEAP_SOFT_PCT}%"
  # No mem fields yet (old deploy) — skip, don't false-recycle
  if [[ "${limit}" -le 0 ]]; then
    log "heap skip — no mem in /api/health (deploy pending?)"
    return 0
  fi
  # bash numeric compare: pct may be float (85.3) — use awk
  local over
  over=$(awk -v p="$pct" -v t="$NAKUS_HEAP_SOFT_PCT" 'BEGIN{print (p+0>=t+0)?1:0}')
  if [[ "$over" != "1" ]]; then
    return 0
  fi
  now=$(date +%s)
  last=0
  [[ -f "$NAKUS_HEAP_RECYCLE_STATE" ]] && last=$(cat "$NAKUS_HEAP_RECYCLE_STATE" 2>/dev/null || echo 0)
  age=$((now - last))
  if [[ "$age" -lt "$NAKUS_HEAP_RECYCLE_COOLDOWN_SEC" ]]; then
    log "heap soft-recycle SKIP cooldown age=${age}s < ${NAKUS_HEAP_RECYCLE_COOLDOWN_SEC}s (pct=${pct}%)"
    return 0
  fi
  if [[ ! -x "$NAKUS_LIFECYCLE" ]]; then
    log "WARN heap soft-recycle — missing lifecycle $NAKUS_LIFECYCLE"
    return 0
  fi
  if [[ "$DRY" = "1" ]]; then
    log "DRY heap soft-recycle pct=${pct}% (would lifecycle restart)"
    return 0
  fi
  log "heap soft-recycle START pct=${pct}% used=${used}/${limit} MiB"
  if bash "$NAKUS_LIFECYCLE" restart >>"$LOG" 2>&1; then
    echo "$now" >"$NAKUS_HEAP_RECYCLE_STATE"
    log "heap soft-recycle OK"
    notify_tg "♻️ <b>NaKus heap soft-recycle</b>
heap <b>${pct}%</b> (≥${NAKUS_HEAP_SOFT_PCT}%) · ${used}/${limit} MiB
lifecycle restart — pred V8 FATAL (root 2026-12-16)"
  else
    log "WARN heap soft-recycle lifecycle failed exit=$?"
  fi
}
maybe_nakus_heap_recycle

# --- 2) Soft memory cap on BTCPay bitcoind (idempotent; re-apply if drifted) ---
if docker inspect btcpayserver_bitcoind >/dev/null 2>&1; then
  CUR_MEM=$(docker inspect btcpayserver_bitcoind --format '{{.HostConfig.Memory}}' 2>/dev/null || echo 0)
  CUR_SWAP=$(docker inspect btcpayserver_bitcoind --format '{{.HostConfig.MemorySwap}}' 2>/dev/null || echo 0)
  if [[ "${CUR_MEM:-0}" != "$BITCOIND_MEM_BYTES" || "${CUR_SWAP:-0}" != "$BITCOIND_SWAP_BYTES" ]]; then
    if [[ "$DRY" = "1" ]]; then
      log "DRY docker update bitcoind memory=${BITCOIND_MEM_BYTES} (was ${CUR_MEM})"
    else
      if docker update --memory="$BITCOIND_MEM_BYTES" --memory-swap="$BITCOIND_SWAP_BYTES" \
        btcpayserver_bitcoind >/dev/null 2>&1; then
        log "bitcoind soft cap memory=3.5G swap=4G (was ${CUR_MEM})"
      else
        log "WARN docker update bitcoind failed"
      fi
    fi
  else
    log "bitcoind memory already capped (${CUR_MEM} B)"
  fi
fi

# --- 3) Reclaim swap when safe (reclaim-swap has own night/headroom guards) ---
if [[ "$SWAP_PCT" -ge 40 && -x "$RECLAIM" ]]; then
  if [[ "$DRY" = "1" ]]; then
    log "DRY would run reclaim-swap"
  else
    # Outside night: normal. Inside night only if critical (FORCE).
    hour_utc=$((10#$(date -u +%H)))
    if [[ "$LEVEL" = "critical" ]]; then
      FORCE=1 bash "$RECLAIM" >>"$LOG" 2>&1 || log "WARN reclaim failed"
    elif [[ "$hour_utc" -ge 8 ]]; then
      bash "$RECLAIM" >>"$LOG" 2>&1 || log "WARN reclaim failed"
    else
      log "SKIP reclaim night (non-critical)"
    fi
  fi
fi

# --- 4) Telegram on warn/critical (cooldown 2 h) ---
if [[ "$LEVEL" != "ok" ]]; then
  notify_tg "⚠️ <b>KYA mem pressure</b> · ${LEVEL}
MemAvailable: <b>${AVAIL_MB} MiB</b>
Swap: <b>${SWAP_USED_MB} MiB</b> (${SWAP_PCT}%)
NaKus oom_adj=${NAKUS_OOM_ADJ} · bitcoind soft-cap on
(auto: reclaim ak headroom; bez killov)"
fi

exit 0
