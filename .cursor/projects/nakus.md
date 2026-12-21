# nakus — karta (token-light)

| | |
|--|--|
| **Repo** | `/root/nakus-project` |
| **Live** | `www.nakus.sk` → Next `:3002` (homepage = porovnávač, nie Vite) |
| **North star** | **Monopol:** €/kus·€/kg·€/pranie + doprava (landed). Heureka = cena balenia. Nie klon. Rule `nakus-unit-monopoly.mdc` |
| **Dáta** | XML first; scraping fallback |
| **Lead Cortex** | **V4** · ROOT GATE · **W_policy 10/10** (`ops:lead-policy`, vrátane `breach_watch_policy`) · `ops:lead-brief` · cron 07:20 · `LEAD-CORTEX.md` |
| **Disk** | Auto mop ≥**85 %** · Playwright KEEP + Chromium opt-in · B2B tar symlink na HC volume · `DISK-RECLAIM.md` |
| **SSH rescue** | fail2ban 1/2 h · lockout z novej IP → `https://www.nakus.sk/ops/ssh-rescue?k=TOKEN` · token `/root/.secrets/ssh-rescue-token` |
| **Breach watch** | cron */1 `kya-hub/.../breach-watch.sh` · cudzie SSH = TG + ban · kľúče/docker/port · session sa nezabíja |
| **Kontext** | Lead brief (+ cases) → `PROJECT-CONTEXT` → `PROJECT-LOG` → `pipeline:health` |
| **Live segmenty** | **23** · +`/vitaminy` (€/kus) · +`/ustna-voda` (€/ml) · SoT `catalog-categories.ts` · `audit:segment-wiring` |
| **Vitamíny** | **LIVE 2026-12-21** `/vitaminy` €/kus · 7 876 / 16 shop / 2 620 cross · rail hneď za vlhčenými utierkami · export `npm run export:vitaminy` · cron 05:28 UTC · Cite hub + Zinok 90 + GS 130 · pack split 4 drží identity |
| **Pairing** | **2026-12-05 C0 H0 WARN 1** · TrueLife `2x náhradná hlavica` pieces fix · kreatín EAN guard · root-fix ledger |
| **Eng. štandard** | `root-cause-engineering.mdc` alwaysApply — žiadne náplasti; root pred editom; 2-step pri veľkom prepise |
| **Deploy UI** | `NAKUS_FORCE_RESTART=1 npm run web:up` (+ auto warmup hubov; `NAKUS_SKIP_WARM=1` skip) |
| **Engine DB lock** | `catalog/.cron-engine-db.lock` · FIFO fronta do **07:00 UTC** (`lib-engine-lock.sh`) · orphan `.holder` cleanup · ensure 180 s / B2B fd9 7200 · `npm run audit:engine-lock` · watchdog 09:00 |
| **Nerobiť** | Full `feedo:sync` / pipeline v chate ak health OK (cron) |
| **Zoohit affiliate** | Dáta Awin CSV; outbound **len** Dognet (`NAKUS_AFFILIATE_TEMPLATE_ZOOHIT`) — sync hard-fail bez template |
| **Affiliate owner IDs** | Dognet `hrELSt0G` · eHUB `cccc4a09` · CJ `101770191` · AffPort `8456` — lock: ingest + `pipeline:health` `affiliate_owner_gap` + cron 05:48 UTC Telegram |
| **Affiliate €** | eHUB API = **CZK** → EUR (`NAKUS_EHUB_CZK_PER_EUR` default 25). Order 190800407 = **31,93 Kč ≈ 1,28 €** (nie 31 €). |
| **Order atribúcia** | `ops:attribute-orders` → jsonl + **TG alert** každých 20 min · eHUB A+B · CJ `/out` + **SKU∩outbound fallback** (`cj_sku_out_match`) · Dognet API + mail |
| **CEO scorecard** | `ops:ceo-scorecard` · channel×segment×€ + /out + GSC + **product funnel** + demand gaps · pondelok pred weekly · `ceo-weekly-scorecard-latest.json` |
| **Ops must-track** | `ops:product-performance` · `merchant-scorecard` · `price-position` · `assortment-coverage` · `demand-ledger` · **`ops:cite-ai-order-gaps`** · **`ops:propose-tight-race-cites`** · `/out?rk&src&ps` |
| **Bing** | Auto denný OK · last **#67** (09.12) 100 URL · IndexNow 200 · cron 13:30 SK · `docs/BING-WEBMASTER-API.md` |
| **Focus** | **krmivo #1** (€/kg + cross-shop) — owner 2026-12-16 lock |
| **GSC** | **#82 11/11 OK** (21.12) · IndexNow 200 · hub `gsc-batch-82-2026-12-20` · confirmed **701** · lock cleared · ďalší batch až po 24 h |
| **Krmivo EAN** | identity = platný GS1 check digit · dummy GTIN nikdy merge/GSC PDP · picker `merchant_count` |
| **IndexNow / Bing** | Po GSC OK: `npm run seo:indexnow:gsc`. Denný Bing API + IndexNow 13:30 SK. Weekly priority cron. Meta desc ≥~150. |
| **Blog AI** | **`/blog/sto-prani-od-persilu-po-euro-za-pranie`** · `/blog/avivaz-4x-balenie-nie-lacnejsie` · `/blog/bella-happy-before-newborn-vs-new-born` · `/blog/masti-kremy-cena-za-gram` |
| **Cite Engine** | **434** defs · cite-map **449** · parser SoT `parse-answer-defs.cjs` · GSC SEG_PRIO **krmivo #1** · vitamíny hub + 2 SKU |
| **AI layer** | MCP **`nakus-mcp@1.3.3`** · Glama connector Healthy · servers Dockerfile `0d9bb0d` (owner Add Server) · Cite **342** · awesome-remote #4258 · `docs/AI-MCP.md` |
| **Trading Advisor live** | `/marketing/downloads/trading-advisor-live/` · `npm run trading-advisor:live` · cron 03/09/15/21:15 UTC |
| **ICVIP Gemini pack** | **v6.14** `/marketing/downloads/icvip-gemini-pack-v6.14/` · ODHAD na knôte · Fib H = range high |
| **Bing last** | **#67** (09.12) 100 URL · IndexNow 200 · hub `bing-batch-67-2026-12-09` · #68 dnes 13:30 SK |
| **JSON-LD** | Product snippets: AggregateOffer (+ Cite nested Offer/UnitPrice); **Merchant listings N/A** (2026-11-18) |
| **Košík** | CJ export **322998** HTTP OK (2026-11-15) · nie 7641542 |
| **Clean /out** | Scorecard len clean human (null-ref wave) · týždeň 36 out / CVR 8,3 % · cron 06:35 UTC tight-race |
| **Dev.to** | **OFF** flagged 21.11 · `catalog/ops/.devto-disabled` · po unflag Creapure+Brit Puppy |
| **PSI home** | Mob **97–100** / Desk **100** · všetko 100 a11y/BP/SEO · Agent **3/3** (17.12) · lock: `PROJECT-CONTEXT` § PSI |
| **Web revive** | light **/api/health** (bez DB; counts=/api/stats) · gate 12s · peer lock exit 0 · NIKDY `/`/`/protein` · ROOT 2026-12-10 |
| **Mem / OOM** | heap **2048** + `oom_adj=-800` · **soft-recycle ≥85%** (mem-pressure */15) · img max 8 · bitcoind 3.5G · swap 4G |
| **Káva kapsule** | grams≠ks + NxM + DG dual + beans/form + multi-ean · **Coffeein house** Italy↔Košík · **GLS/AlzaBox zdarma do 6.12** · pairing kava WARN **70** |
| **HF dataset** | `nakusSK/sk-unit-prices` · **220** rows live (18.11) · cron UTC 07:25 · `seo:hf-push` |
| **PDP trust UX** | 2026-11-19: Prečo toto · share/WA · Balenie klame · freshness (bez retencie alerts). WA CTA 2026-12-21: tmavý text `#052e16` na `#25d366` (biela bola 1,98:1) |
| **Mobile UX** | Search portal + `nk-header__end` · Dr.Max CF: EAN-safe rescue + direct img bypass (2026-12-01) |
| **Winter UI** | Sneh ON · live čiapka = **vianočná** (`CHRISTMAS_HAT_ENABLED`) overlay lock −54/76/1/−19 · `/brand/christmas/hat-beanie-christmas.svg` · pack `christmas-edition/` · zimná beanie ostáva v `winter-edition/` |
| **RajaPack** | **LIVE** CJ **325792** · papier 6 · `/papier` · ship 10/200 € bez DPH · cron 04:26 |
| **WhitePress PR** | **dogee.sk locked** (owner 2026-12-03) · WP id **26512** · ~€30,80 · krmivo €/kg → `/krmivo` · brief `docs/marketing/PR-LINKBUILDING-BRIEF.md` |
| **Nov 2026 review** | 8 ord · €18,90 · AI 6/8 · GSC 2/270 · Bing 1/48 · confirmed 377→613 · Cite 208→257 · canvas `nakus-november-2026-review` |
| **Carnilove** | **LIVE** 2026-12-09 · eHUB `a82b409e` · ship 40€ / Packeta 2€≤15kg / PPL 4€≤31kg · split_over_max · filter brand=carnilove |
| **Demand match** | `lib-demand-cite-match.cjs` — pin/landing/noise; covered≠propose_cite (2026-12-10) |
| **Ďalší krok** | krmivo Cite/index · ďalší GSC až po 24 h · vitamíny live, prášky nie |
| **Pilulka** | **OFF 2026-12-06** — aff zamietnutý; purge secrets/shops/DB/partner/wave1; tombstone `DATA-SOURCES-PILULKA.md` |
| **Tierra Verde** | **OFF 31.12.2026** — affiliate closed (Swimaholic); scheduled `tierraverde:offboard` cron 05:30 UTC 31.12. · live do vtedy |
| **Krmivo null-EAN** | **2026-12-06** — nikdy na `krmivo-ean-*`; infer/detach → `krmivo-fp-…-uNn` · export **28856** |
| **Share short link** | `https://www.nakus.sk/sh` → UTM `hr/mail/k26` (302) |
| **Answer / AI** | `/odpoved/*` (**258**) · Hami 2/3/4 + Kendamil cluster · Splashers 4 / Stop&Protect 3 |
| **chcemplienky** | **OFF 2026-11-09** — crawl bez affiliate; vymazané DB/crawler/export/cron/WAVE1 |
| **Partner contact** | Denný enrich ≥2 hub segmenty, skip affiliate-onboard (`ops:partner-contact-enrich`) → CSV — bez auto-send |
| **Site quality** | `ops:site-quality` · autoheal (`nakus_data_recon` + **`nakus_feed_manifest`**) · **`ops:revive-sites`** · PM2 `kya-web-uptime-watch` |
| **Improvement Bot** | `ops:improvement-bot` · cron **07:10 UTC** · **propose-only** · fronta `improvement-bot-queue.json` + sessionStart · pamäť stuck · **TG len critical** |
| **Knowledge Hat** | `ops:knowledge-hat` · cron **každých 4 h** · AI/marketing/SEO allowlist → `catalog/ops/knowledge-hat/` · propose-only |
| **Outreach krmivo** | **143** unikátnych SK mailov · hub `/marketing/downloads/outreach-krmivo-orgs-sk-v1/` · text neskôr |
| **Data recon ack** | Potvrdený feed shrink → `catalog/ops/data-recon-ack.json` (bez 2. Telegramu) · ingest shrink-guard `<60%` |
| **Feed RAW shrink** | `snapshot:feed-manifest` · skip `NaKus rebuild` · autoheal `nakus_feed_manifest` (nie unknown) |
| **Free-ship filler** | PDP (+ hub offer table) same-merchant tip · **nie** `/odpoved/*` / blog · analytics → denný Telegram |
| **Outbound × sort** | Cookie `nk_cat_ctx` (last catalog sort) → `outbound-clicks.jsonl` · `npm run report:analytics` |
| **„Bez CSS“ za Siemens** | Nie deploy — **Zscaler** 403 na `/_next/static/*` + assety (HTML prejde). Over hotspot / allowlist `www.nakus.sk`. Proof: `/marketing/downloads/homepage-styled-proof-20260921/` |
| **UI šípky** | Kanon `NkCircleChevron` — plná brand oranžová **`#e88a2e`** + biely kotúč (späť/pager/expand/breadcrumb/select) |
| **GSC (ops)** | last OK **#71+#71b** · `ops:gsc-demand-adapt` |
| **Geo analytics** | page_view → **DB-IP** city MMDB + geoip-lite fallback (bez IP) · `geo:update-db` · TG Otvorili (Cite/utm_term) |
| **Order metriky** | time_to_buy · cheapest · landing · returning · search · device · segment · geo · CJ/Dognet · `affiliate-orders.jsonl` |
| **SEO URL pick** | **Povinné** `audit:seo-index-fresh` · `seo:gsc-fresh` (Cite-first z `gsc-priority-queue.json`) · `seo:gsc-queue:build` · `seo:bing-fresh` |
| **Brit feed** | **Mergado LIVE** 2026-12-09 · 512 offers / 465 SKU · 98 % GTIN · eHUB `208b76df` · EN product_type filter ROOT FIX |
| **Session** | 2026-10-27 · sync OK · `pipeline:health` healthy |
| **Košík feed** | Owner ZIP 2026-10-26 OK (15635) · CJ advertiser **7641542** ZIP ešte 404 · local fallback · `docs/DATA-SOURCES-KOSIK.md` |
| **Ďalšia session** | GSC #57 reveal · SERP snippet live (plienky/protein/krmivo/Cite) · Meta #004 · Košík ZIP |

**Kde čo:** segmenty/filtre → PROJECT-CONTEXT §2–3; onboard merchant → `docs/engine/MERCHANT-ONBOARDING.md`; discovery → `docs/DISCOVERY-WORKFLOW.md`.
