#!/bin/bash
# ============================================================================
# KYA — revive all public sites (nakus + klubo + umbraxon)
# ============================================================================
# One-shot self-heal when Cloudflare/Host Error / 521 / apps dead.
# Safe to run often (idempotent). Designed for:
#   - PM2 kya-web-uptime-watch (automatic, owner offline)
#   - manual: bash /root/kya-hub/scripts/prod/revive-public-sites.sh
#   - nakus: npm run ops:revive-sites
#
# Steps: public :443 edge → proxies → NaKus Next → Klubo PM2 → probe → exit
# Never runs feed sync / full pipeline.
# ============================================================================
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NAKUS="${NAKUS_ROOT:-/root/nakus-project}"
KLUBO="${KLUBO_ROOT:-/root/klubo}"
LOG="${LOG:-/var/log/kyahub-revive-public-sites.log}"
ENSURE_EDGE="${ROOT}/scripts/prod/ensure-public-edge.sh"
PROBE_TIMEOUT="${PROBE_TIMEOUT:-12}"

mkdir -p "$(dirname "$LOG")"
log() { echo "[$(date -Is)] $*" | tee -a "$LOG"; }

ok=0
fail=0
note() { log "$*"; }

step_edge() {
  if [[ -x "$ENSURE_EDGE" ]]; then
    if bash "$ENSURE_EDGE" >>"$LOG" 2>&1; then
      note "OK edge (:443 / nginx)"
      ok=$((ok + 1))
    else
      note "FAIL edge"
      fail=$((fail + 1))
    fi
  else
    note "SKIP edge (missing ensure-public-edge.sh)"
  fi
}

step_proxies() {
  local c
  for c in kya-hub-proxy klubo-proxy nginx; do
    if docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx "$c"; then
      if docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "$c"; then
        note "OK proxy already up: $c"
        ok=$((ok + 1))
      else
        if docker start "$c" >>"$LOG" 2>&1; then
          note "OK started proxy: $c"
          ok=$((ok + 1))
        else
          note "FAIL start proxy: $c"
          fail=$((fail + 1))
        fi
      fi
    fi
  done
  # nginx-gen / companion — soft
  for c in nginx-gen letsencrypt-nginx-proxy-companion; do
    if docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx "$c"; then
      docker start "$c" >>"$LOG" 2>&1 || true
    fi
  done
}

step_nakus() {
  if [[ ! -d "$NAKUS" ]]; then
    note "SKIP nakus (no dir)"
    return
  fi
  # Rovnako ako Klubo: zdravý :3002 = NEreštartovať.
  # 2026-11-17: unconditional restart + pkill ALL next-server zabíjal
  # tignum/portal/klubo → flaky umbraxon spúšťal revive → smyčka.
  #
  # ROOT 2026-12-10 (denný „web padol“): health NIKDY nie je `/` ani `/protein`.
  # Homepage po cold start / pod loadom >12 s → false HTTP 000 → zbytočný
  # lifecycle restart → ešte dlhší cold compile → owner vidí DOWN každý deň.
  # SoT = /api/health (ľahké JSON), rovnako ako singleton 2026-12-09.
  local code
  # 12 s: light /api/health musí stihnúť aj pri event-loop tlaku; 5 s = false 000.
  code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 12 \
    "http://127.0.0.1:3002/api/health" 2>/dev/null || echo 000)
  if [[ "$code" =~ ^2 ]]; then
    note "OK nakus already healthy (api/health HTTP $code) — no restart"
    ok=$((ok + 1))
    # soft warm homepage (nesmie rozhodovať o reštarte)
    curl -sS -o /dev/null --max-time 25 "http://127.0.0.1:3002/" >>"$LOG" 2>&1 || true
    return
  fi
  local life="$NAKUS/scripts/nakus-web-lifecycle.sh"
  if [[ -x "$life" ]]; then
    # Root 2026-12-06: lifecycle lock serializuje build+start (nie mid-wipe `.next`).
    # Deti nesmú dediť revive flock fd 9.
    # Root 2026-12-09: po failed restart NAJPRV re-check origin — false-negative
    # health (starý /protein probe) spúšťal zbytočný build-restart → wipe .next.
    # Build-restart LEN keď chýba BUILD_ID alebo 2. soft restart stále DOWN.
    if (exec 9>&-; bash "$life" restart) >>"$LOG" 2>&1; then
      note "OK nakus lifecycle restart (was api/health HTTP $code)"
      ok=$((ok + 1))
    elif origin_health_ok; then
      note "OK nakus origin healthy after soft-restart noise — skip build"
      ok=$((ok + 1))
    elif [[ ! -s "$NAKUS/.next/BUILD_ID" ]]; then
      note "WARN missing BUILD_ID — build-restart"
      if (exec 9>&-; bash "$life" build-restart) >>"$LOG" 2>&1; then
        note "OK nakus lifecycle build-restart"
        ok=$((ok + 1))
      else
        note "FAIL nakus lifecycle build-restart"
        fail=$((fail + 1))
      fi
    else
      note "WARN soft-restart failed — retry restart (no build yet)"
      if (exec 9>&-; bash "$life" restart) >>"$LOG" 2>&1; then
        note "OK nakus lifecycle restart (retry)"
        ok=$((ok + 1))
      elif origin_health_ok; then
        note "OK nakus origin healthy after retry — skip build"
        ok=$((ok + 1))
      else
        note "WARN still DOWN — last-resort build-restart"
        if (exec 9>&-; bash "$life" build-restart) >>"$LOG" 2>&1; then
          note "OK nakus lifecycle build-restart"
          ok=$((ok + 1))
        else
          note "FAIL nakus lifecycle build-restart"
          fail=$((fail + 1))
        fi
      fi
    fi
  elif [[ -x "$NAKUS/scripts/nakus-next-singleton.sh" ]]; then
    note "WARN lifecycle missing — fallback singleton"
    if (exec 9>&-; NAKUS_FORCE_RESTART=1 bash "$NAKUS/scripts/nakus-next-singleton.sh" restart) >>"$LOG" 2>&1; then
      note "OK nakus singleton restart (was api/health HTTP $code)"
      ok=$((ok + 1))
    else
      note "FAIL nakus singleton"
      fail=$((fail + 1))
    fi
  else
    note "SKIP nakus singleton missing"
  fi
  # Warm: najprv ľahký health, potom homepage s dlhším timeoutom (nie gate)
  curl -sS -o /dev/null --max-time 8 "http://127.0.0.1:3002/api/health" >>"$LOG" 2>&1 || true
  curl -sS -o /dev/null --max-time 25 "http://127.0.0.1:3002/" >>"$LOG" 2>&1 || true
}

step_klubo() {
  if ! command -v pm2 >/dev/null 2>&1; then
    return
  fi
  if ! pm2 describe klubo >/dev/null 2>&1; then
    note "SKIP pm2 klubo not registered"
    return
  fi
  # Only bounce if unhealthy — unconditional restart every revive (= every 2 min
  # via web-uptime-watch) re-opens :3010 and spams Cursor port-forward toasts.
  local code
  code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time "$PROBE_TIMEOUT" \
    "http://127.0.0.1:3010/login" 2>/dev/null || echo 000)
  if [[ "$code" =~ ^2|^3 ]]; then
    note "OK klubo already healthy (HTTP $code) — no restart"
    ok=$((ok + 1))
    return
  fi
  if pm2 restart klubo --update-env >>"$LOG" 2>&1; then
    note "OK pm2 restart klubo (was HTTP $code)"
    ok=$((ok + 1))
  else
    note "FAIL pm2 restart klubo"
    fail=$((fail + 1))
  fi
}

probe_url() {
  local url="$1"
  local code ec
  # Root 2026-12-02: `$(curl … || echo 000)` pri timeout po HTTP 200 → "200000" (false OK).
  code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time "$PROBE_TIMEOUT" -L "$url" 2>/dev/null)
  ec=$?
  if [[ "$ec" -ne 0 || -z "$code" ]]; then
    code="000"
  fi
  if [[ "$code" =~ ^[23][0-9][0-9]$ ]]; then
    note "PROBE OK $url → HTTP $code"
    ok=$((ok + 1))
    return 0
  fi
  note "PROBE FAIL $url → HTTP $code (curl_exit=$ec)"
  fail=$((fail + 1))
  return 1
}

step_probe() {
  sleep 3
  # ROOT 2026-12-10: NaKus post-restart — najprv ľahký health (nie `/` s 12s).
  # Public `/` timeout pri healthy origin = edge/cold, nie fail counter.
  if probe_url "https://www.nakus.sk/api/health"; then
    curl -sS -o /dev/null --max-time 25 -L "https://www.nakus.sk/" >>"$LOG" 2>&1 || true
  elif origin_health_ok; then
    note "OK nakus origin api/health (public edge soft)"
    ok=$((ok + 1))
    curl -sS -o /dev/null --max-time 25 -L "https://www.nakus.sk/" >>"$LOG" 2>&1 || true
  else
    probe_url "http://127.0.0.1:3002/api/health" || true
  fi
  probe_url "https://www.klubo.sk/" || true
  probe_url "https://www.umbraxon.xyz/" || true
}

# Root 2026-12-01: overlapping autoheal+uptime → EADDRINUSE + mid-build wipe .next → HTTP 000.
# Jeden flock = max 1 revive naraz.
# Root 2026-12-06: SKIP pri origin DOWN ≠ exit 0 (autoheal myslel OK) → exit 75 TEMPFAIL.
LOCK="${REVIVE_LOCK:-/tmp/kyahub-revive-public-sites.lock}"
LOCK_META="${REVIVE_LOCK_META:-/tmp/kyahub-revive-public-sites.meta}"
REVIVE_STALE_SEC="${REVIVE_STALE_SEC:-900}"

write_revive_meta() {
  printf 'pid=%s\nstarted_at=%s\n' "$$" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"$LOCK_META"
}
clear_revive_meta() {
  rm -f "$LOCK_META"
}
break_stale_revive_lock() {
  [[ -f "$LOCK_META" ]] || return 1
  local pid started now started_s age
  pid=$(awk -F= '/^pid=/{print $2}' "$LOCK_META" 2>/dev/null || true)
  started=$(awk -F= '/^started_at=/{print $2}' "$LOCK_META" 2>/dev/null || true)
  if [[ -n "${pid:-}" ]] && kill -0 "$pid" 2>/dev/null; then
    now=$(date -u +%s)
    started_s=$(date -u -d "${started:-}" +%s 2>/dev/null || echo 0)
    age=$((now - started_s))
    if [[ "$age" -gt "$REVIVE_STALE_SEC" ]]; then
      log "STALE revive lock pid=$pid age=${age}s — kill holder"
      kill "$pid" 2>/dev/null || true
      sleep 1
      kill -9 "$pid" 2>/dev/null || true
      clear_revive_meta
      return 0
    fi
    return 1
  fi
  log "STALE revive lock — holder dead — clear meta"
  clear_revive_meta
  return 0
}
origin_health_ok() {
  local code
  code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 12 \
    "http://127.0.0.1:3002/api/health" 2>/dev/null || echo 000)
  [[ "$code" =~ ^2 ]]
}

exec 9>"$LOCK"
if ! flock -n 9; then
  if break_stale_revive_lock && flock -n 9; then
    log "OK took revive lock after stale break"
  else
    # ROOT 2026-12-10: peer drží lock = peer vlastní heal. Exit 75 pri
    # mid-restart (health krátko 000) → autoheal busy_origin_down hluk.
    # Stale lock rieši break_stale_revive_lock vyššie.
    log "SKIP revive — another instance holds $LOCK (peer owns heal)"
    if origin_health_ok; then
      log "SKIP ok — origin :3002 healthy under peer lock"
    else
      log "SKIP wait — origin soft-down under peer lock (no parallel revive)"
    fi
    exit 0
  fi
fi
write_revive_meta
trap 'clear_revive_meta' EXIT

log "======== revive-public-sites START ========"
step_edge
step_proxies
step_nakus
step_klubo
step_probe
log "======== revive-public-sites END ok=$ok fail=$fail ========"

if [[ "$fail" -gt 0 && "$ok" -eq 0 ]]; then
  exit 1
fi
# Partial success still exit 0 if edge or any site recovered
exit 0
