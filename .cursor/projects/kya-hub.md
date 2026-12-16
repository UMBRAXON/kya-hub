# kya-hub — karta (token-light)

| | |
|--|--|
| **Repo** | `/root/kya-hub` |
| **Čo** | Nginx conf, multi-site edge, session handoff, uptime |
| **Session** | `/root/kya-hub/.cursor/session/STATE.md` |
| **Index projektov** | `/root/kya-hub/.cursor/PROJECT-INDEX.md` |
| **Operator daily TG** | **OFF** 2026-12-10 — `kya-operator-daily-report` vymazaný z PM2/ecosystem; priorita **nakus.sk** visitors |
| **Uptime** | PM2 `kya-web-uptime-watch` */2 min · DOWN → **`revive-public-sites.sh`** (edge+proxy+nakus+klubo) · state `logs/growth/web-uptime.json` |
| **Revive (ručne)** | `bash scripts/prod/revive-public-sites.sh` · z NaKus: `npm run ops:revive-sites` |
| **Klubo static downloads** | mount `klubo/public/marketing/downloads` → nginx |
| **NaKus downloads** | `kya-hub/nakus/dist/marketing/downloads` (ak platí) |
| **jasnelabs.eu** | Live = **static** `jasnelabs/dist` → docker `jasnelabs-proxy` (`/var/www/jasnelabs`) · Next mirror `jasnelabs-web` PM2 `jasnelabs` `:3011` · Klubo badge **Produkcia** · impressum FO za `<details>` (2026-11-21) |
| **PR agent** | `agents/umbraxon-pr-agent` · Moltbook `umbraxon-pr-ambassador` · **Umbraxon/KYA only** (ban nakus.sk) · UTM `moltbook`/`pr-agent` · captcha `pr/moltbook_verify.py` |
| **Nginx site logs** | Host `/var/log/kya-hub-nginx` (bind mount do proxy kontajnerov) · logrotate `kya-hub-nginx` · **nie** v container overlay |
| **Swap** | `/swapfile` **4G** (2026-12-09; bolo 2G) · reclaim cron `35 8,12,16,20` · `vm.swappiness=1` |
| **Mem pressure** | Cron `*/15` + `@reboot` → `mem-pressure-watch.sh` · NaKus `oom_adj=-800` · **V8 heap soft-recycle ≥85%** (lifecycle, cooldown 6h) · hub +100 · bitcoind +200 · soft cap 3.5G/4G · reclaim + TG · log `/var/log/kya-mem-pressure.log` |
| **Hub mem ceiling** | PM2 `kya-hub` `max_memory_restart=2800M` + `node --max-old-space-size=2560` (`ecosystem.config.js`) |
| **BTCPay memcap** | Fragment `opt-kya-memcap` (nie `opt-more-memory`) · `/etc/profile.d/btcpay-env.sh` · Generated `mem_limit: 3584m` |
| **Inventory** | `docs/SERVER-INVENTORY.md` · cleanup 2026-12-09: PM2 mt4/news/wolfx/tignum deleted · Android/rust1.79/playwright gone · disk **75 %** · `tignum-proxy` restart=no |
| **Ballast** | `scripts/disk-reclaim-ballast.sh` (aj Android + playwright) |
| **Disk Telegram** | `system-health` disk critical **≥95 %** (`server.js`) · `health-alert.sh` Telegram len pri `critical` · owner 2026-10-06 (predtým warn 80 / crit 90) |
| **Disk pressure auto** | Cron `*/15` → `scripts/disk-pressure-watch.sh` · pri `/` ≥**93 %** → `disk-reclaim-ballast.sh` (len balast) · cooldown 2 h (≥97 % hneď) · log `/var/log/kyahub-disk-pressure.log` · denný `disk-cleanup.sh` 03:30 |
| **Load Telegram** | critical **≥3× CPU** (1m) · warn ≥1.5× · load-only: Telegram až po **3×** critical check (15 min) + **silent recover** · owner 2026-10-08 (2× spamoval NaKus/B2B cron ~load 8/4) |
| **Hetzner abuse-watch** | Cron **každú minútu** (`flock`) → `scripts/ops/hcloud-abuse-watch.sh` · allowlist `config/hcloud-allowlist.json` (len `kya-node-01` + jeho IP/disky/snapshoty) · cudzí server/IP/disk/snapshot/SSH kľúč/LB → **DELETE** (poweroff sa ďalej účtuje) · hardcoded zákaz zmazať `129372406` · log `/var/log/kyahub-hcloud-abuse.log` · install `scripts/ops/install-hcloud-abuse-watch-cron.sh` · po AbuseID 1257479 (2026-11-16, scan-worker flotila na projekte UMBRAXON, nie na kya-node-01) |
| **Hetzner cena (NESCALE)** | `kya-node-01` = **CCX23** id `129372406`, vznik **2026-05-06**, disk stále **38 GB** (nový CCX23 má 160 GB). Locked cena **€31,49** + IPv4 €0,50 + volume 35 GB €2,00 + 2 snapshoty €0,66 ≈ **€35 netto / ~€42–47 s DPH**. Cenník od 15. 6. 2026 pre nové objednávky a **rescale** je **€85,99** (~€107–110 s DPH). Rescale hore aj dole cenu zamkne na novú. API ukazuje len katalóg, nie locked cenu. |
| **Nightly CI** | `.github/workflows/nightly.yml` → `ci:audit` (**root + mcp + portal**, high+) + `ci:smoke` · security floors v overrides · Dependabot **daily** `/` `/mcp` `/portal` · portal: Next 15.5.27 + vendored `styles/shadcn-tailwind.css` (bez CLI `shadcn` v prod deps) |
