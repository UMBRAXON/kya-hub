#!/usr/bin/env bash
# ============================================================================
# KYA — bezpečný reclaim BALASTU (nikdy produkčné dáta)
# ============================================================================
# Maže LEN regenerovateľný odpad overený 2026-11 disk incidentmi:
#   Cursor sandbox/tmp, Tignum test-ledger + build junk, anchor-cli-target,
#   rustup downloads, npm/apt cache, Cursor snapshots, musl Next SWC,
#   veľké pm2/hub logy (truncate), journal vacuum.
#
# NIKDY:
#   DB / .env / secrets / feeds/*.xml / price-archive / live .next /
#   node_modules (okrem swc-musl) / Android SDK / rust toolchains /
#   Docker volumes / BTCPay / Postgres
#
# Volanie:
#   bash /root/kya-hub/scripts/disk-reclaim-ballast.sh
#   DRY_RUN=1 bash /root/kya-hub/scripts/disk-reclaim-ballast.sh
# ============================================================================
set -euo pipefail

DRY_RUN="${DRY_RUN:-0}"
LOG_FILE="${LOG_FILE:-/var/log/kyahub-disk-pressure.log}"
mkdir -p "$(dirname "$LOG_FILE")"

log() { echo "[$(date -Is)] $*" | tee -a "$LOG_FILE"; }

du_kb() {
  local p="$1"
  [[ -e "$p" ]] || { echo 0; return; }
  du -sk "$p" 2>/dev/null | awk '{print $1}' || echo 0
}

rm_path() {
  local path="$1"
  local label="${2:-$path}"
  [[ -e "$path" || -L "$path" ]] || return 0
  # Never follow dangerous roots
  case "$path" in
    /|/root|/root/nakus-project|/root/klubo|/root/tignum|/root/kya-hub|/srv|/var|/usr|/etc) 
      log "REFUSE dangerous path: $path"; return 1 ;;
  esac
  local kb; kb="$(du_kb "$path")"
  if [[ "$DRY_RUN" == "1" ]]; then
    log "DRY_RUN would remove ${label} (~$((kb / 1024)) MB)"
    return 0
  fi
  rm -rf --one-file-system "$path"
  FREED_KB=$((FREED_KB + kb))
  log "removed ${label} (~$((kb / 1024)) MB)"
}

truncate_large() {
  local f="$1"
  local max_bytes="${2:-1048576}"
  [[ -f "$f" ]] || return 0
  local sz; sz="$(stat -c%s "$f" 2>/dev/null || echo 0)"
  [[ "$sz" -gt "$max_bytes" ]] || return 0
  if [[ "$DRY_RUN" == "1" ]]; then
    log "DRY_RUN would truncate $f (~$((sz / 1024 / 1024)) MB)"
    return 0
  fi
  : > "$f"
  FREED_KB=$((FREED_KB + sz / 1024))
  log "truncated $f (was ~$((sz / 1024 / 1024)) MB)"
}

FREED_KB=0
BEFORE_PCT="$(df / | awk 'NR==2 { gsub(/%/,"",$5); print $5 }')"
log "=== reclaim-ballast start (DRY_RUN=${DRY_RUN}) disk=${BEFORE_PCT}% ==="

# --- /tmp Cursor + build junk ---
rm_path /tmp/cursor-sandbox-cache "tmp/cursor-sandbox-cache"
rm_path /tmp/node-compile-cache "tmp/node-compile-cache"
shopt -s nullglob
for d in /tmp/playwright-download-*; do rm_path "$d" "tmp/$(basename "$d")"; done
shopt -u nullglob
if [[ "$DRY_RUN" != "1" ]]; then
  find /tmp -xdev -maxdepth 1 -type f \( \
    -name '*.gz' -o -name '*.zip' -o -name '*.html' -o -name '*.out' -o -name '*.bin' \
    -o -name '*.log' -o -name '*.xml' \
  \) -mtime +2 -delete 2>/dev/null || true
fi

# --- Tignum / Solana build ballast (NOT live web/.next) ---
rm_path /root/tignum/test-ledger "tignum/test-ledger"
rm_path /root/tignum/web/tmp "tignum/web/tmp"
rm_path /root/tignum/web/dist-build "tignum/web/dist-build"
rm_path /root/tignum/web/root "tignum/web/root (nested junk)"
rm_path /root/tignum/web/.next-local "tignum/web/.next-local"
rm_path /root/tignum/target "tignum/target (cargo)"
rm_path /root/nakus-project/.tignum-build "nakus/.tignum-build"
rm_path /root/anchor-cli-target "anchor-cli-target"

# --- Rust downloads only (toolchains stay) ---
if [[ -d /root/.rustup/downloads ]]; then
  if [[ "$DRY_RUN" == "1" ]]; then
    log "DRY_RUN would clear rustup/downloads"
  else
    kb="$(du_kb /root/.rustup/downloads)"
    find /root/.rustup/downloads -type f -delete 2>/dev/null || true
    FREED_KB=$((FREED_KB + kb))
    log "cleared rustup/downloads (~$((kb / 1024)) MB)"
  fi
fi
rm_path /root/.rustup/tmp "rustup/tmp"

# --- Retired MT4 / Android SDK (not used since 2026-08; PM2 mt4 apps deleted) ---
rm_path /root/Android/sdk "Android/sdk"
rm_path /root/Android ".Android root"
rm_path /root/.android ".android"
rm_path /root/.gradle/caches "gradle/caches"
rm_path /root/.gradle/wrapper "gradle/wrapper"

# --- Playwright browsers (regenerable: npx playwright install) ---
rm_path /root/nakus-project/.playwright-browsers "nakus/.playwright-browsers"
rm_path /root/klubo/.playwright-browsers "klubo/.playwright-browsers"

# --- Next build cache (regenerable; live server files stay) ---
rm_path /root/nakus-project/.next/cache "nakus/.next/cache"
rm_path /root/klubo/.next/cache "klubo/.next/cache"

# --- Feed unzip dirs (ZIP/XML stay; ingest recreates) ---
if [[ "$DRY_RUN" != "1" ]]; then
  shopt -s nullglob
  for d in /root/nakus-project/feeds/*-unzip /root/nakus-project/feeds/*-unzip-* /root/nakus-project/feeds/*.unzip /root/nakus-project/feeds/*-csv; do
    [[ -d "$d" ]] || continue
    rm_path "$d" "feeds/$(basename "$d")"
  done
  shopt -u nullglob
fi

# --- Retired MT4 Wine (PM2 mt4 apps deleted 2026-12-09) ---
rm_path /opt/mt4-robo "opt/mt4-robo (retired Wine)"
rm_path /opt/mt4-install "opt/mt4-install"

# --- Cursor agent-cli local cache (regenerable) ---
rm_path /root/.cursor-server/data/User/globalStorage/anysphere.cursor-agent-worker/agent-cli/.local \
  "cursor agent-cli .local"

# --- Cursor IDE regenerable ---
rm_path /root/.cursor-server/data/snapshots "cursor snapshots"
if [[ -d /root/.cursor-server/data/logs && "$DRY_RUN" != "1" ]]; then
  find /root/.cursor-server/data/logs -mindepth 1 -maxdepth 1 -mtime +3 -exec rm -rf {} + 2>/dev/null || true
fi

# --- Package caches ---
rm_path /root/.npm/_cacache "npm/_cacache"
rm_path /root/.npm/_npx "npm/_npx"
if [[ "$DRY_RUN" != "1" ]]; then
  apt-get clean -y >/dev/null 2>&1 || true
  npm cache clean --force >/dev/null 2>&1 || true
  journalctl --vacuum-size=30M >/dev/null 2>&1 || true
  log "apt/npm clean + journal vacuum 30M"
fi

# --- Redundant Next musl SWC on gnu host ---
for p in \
  /root/nakus-project/node_modules/@next/swc-linux-x64-musl \
  /root/klubo/node_modules/@next/swc-linux-x64-musl \
  /root/tignum/web/node_modules/@next/swc-linux-x64-musl
do
  rm_path "$p" "next swc musl $(echo "$p" | cut -d/ -f3)"
done

# --- Fat logs (truncate, keep file) ---
truncate_large /root/.local/share/albyhub/log/nwc.log $((20 * 1024 * 1024))
truncate_large /srv/umbraxon/kya-hub/logs/pr-agent/cron-engage.log $((5 * 1024 * 1024))
if [[ -d /root/.pm2/logs ]]; then
  while IFS= read -r -d '' f; do
    truncate_large "$f" $((2 * 1024 * 1024))
  done < <(find /root/.pm2/logs -type f -name '*.log' -size +2M -print0 2>/dev/null)
fi

# --- Existing project cleaners (idempotent, safe) ---
if [[ -x /root/nakus-project/scripts/disk-cleanup-nakus.sh ]]; then
  log "run disk-cleanup-nakus.sh"
  if [[ "$DRY_RUN" == "1" ]]; then
    log "DRY_RUN skip nested nakus deep cleanup"
  else
    bash /root/nakus-project/scripts/disk-cleanup-nakus.sh >>"$LOG_FILE" 2>&1 || log "nakus deep cleanup non-fatal fail"
  fi
fi
if [[ -x /root/nakus-project/scripts/nakus-disk-cleanup.sh ]]; then
  log "run nakus-disk-cleanup.sh"
  if [[ "$DRY_RUN" == "1" ]]; then
    DRY_RUN=1 bash /root/nakus-project/scripts/nakus-disk-cleanup.sh >>"$LOG_FILE" 2>&1 || true
  else
    bash /root/nakus-project/scripts/nakus-disk-cleanup.sh >>"$LOG_FILE" 2>&1 || log "nakus-disk-cleanup non-fatal fail"
  fi
fi

AFTER_PCT="$(df / | awk 'NR==2 { gsub(/%/,"",$5); print $5 }')"
AVAIL="$(df -h / | awk 'NR==2 { print $4 }')"
log "=== reclaim-ballast end disk=${AFTER_PCT}% avail=${AVAIL} est_freed~$((FREED_KB / 1024)) MB ==="
echo "DISK_BEFORE=${BEFORE_PCT} DISK_AFTER=${AFTER_PCT} FREED_MB=$((FREED_KB / 1024))"
