# One Country Left — backend

Real global voting for the iOS app: a Cloudflare Worker + D1 database.
Free tier is plenty to launch. Optional accounts, no crypto, no ads — just the
daily game, for real this time.

## Architecture

```
iOS app ──HTTPS/JSON──▶ Worker (src/index.js) ──▶ D1 (SQLite)
                            │
                            └─ cron 00:05 UTC ─▶ daily reveal
```

- **Day cycle:** Season Day 1 starts at `SEASON_START` 00:00 UTC. Each UTC
  day, every device gets one secret vote (changeable until 00:00 UTC) and
  one guess. At 00:00 UTC the most-voted country is eliminated.
- **Reveal job:** cron trigger at 00:05 UTC runs `ensureReveals()`, which
  creates a reveal row for every completed day that lacks one. `GET /state`
  runs the same function lazily, so a missed cron self-heals on the next
  app open. Idempotent (primary key on `reveals.day`).
- **Tie-break:** most votes → earliest first-vote timestamp among that
  country's current votes → country code A–Z.
- **Zero-vote day:** nobody is eliminated (`eliminated = NULL`), the
  season extends by a day. The app renders this as "nobody went out".
- **Season end:** at 1 country left, `/state` reports `winner`,
  `votingOpen: false`, and vote/guess return `409 season_over`.
- **Country list:** `src/countries.json` (+ generated JS twin
  `src/countries.js`, because wrangler's bundler can't parse JSON import
  attributes) is generated from the app's bundled list so both sides
  validate the same 196 ISO codes. Regenerate after any app data change:
  `npm run generate-countries`.

## API

All JSON. No CORS headers on purpose — the only client is the native app,
so browsers can't read responses cross-origin.

| Route | Body / params | Returns |
|---|---|---|
| `GET /health` | — | `{ok:true}` |
| `GET /state?device=<uuid>` | — | full game state (below) |
| `POST /vote` | `{device, country}` | `{ok, day, myVote, votesToday}` |
| `POST /guess` | `{device, country}` | `{ok, day, myGuess}` |
| `POST /heartbeat` | `{device}` | `{ok, onlineNow}` |

`GET /state` returns: `seasonStart, day, countriesLeft,
eliminated:[{day,country}], votesToday, onlineNow` (heartbeats in the
last 120s), `revealAt` (ISO, next 00:00 UTC), `yesterday` (reveal or
null), `history` (all reveals), `myVote, myGuess`,
`feed` (latest 30 `{from, at}` — targets are secret until reveal and never sent), `votingOpen, winner`.
A reveal is `{day, eliminated|null, topFive:[{country,votes}],
totalVotes, guessCorrectPercent}`.

Errors are `{error: "<code>"}`: `invalid_device` 400, `invalid_country`
400, `invalid_json` 400, `payload_too_large` 413 (2 KB cap),
`country_eliminated` 422, `season_over` 409, `ip_device_cap` 429,
`rate_limited` 429, `not_found` 404.

## Privacy & anti-abuse (v1)

- Device ids and IPs are stored **only** as salted SHA-256 hashes
  (`DEVICE_SALT` secret). Raw values never touch the database.
- The only location stored is the voter's **country**
  (`request.cf.country`, shown in the live feed as "someone from X").
- One vote + one guess per device per day (database primary key).
- Per-IP cap: max 20 distinct devices voting per IP-hash per day
  (`IP_DEVICE_CAP`) — households/NAT fine, vote farms not.
- POST rate limit 60/min per IP-hash (in-memory, per isolate — a speed
  bump, not a guarantee), 2 KB payload cap, strict validation.
- **v2 hardening:** Apple App Attest to prove requests come from the real
  app, Cloudflare rate-limiting rules, device id in Keychain. Do App
  Attest before any big marketing push; v1 is fine for launch.

## Tests

```sh
npm test          # 7 tests, no Cloudflare account needed
```

Tests run the real `migrations/schema.sql` in `node:sqlite` behind a
D1-shaped shim, with time injected via the `x-test-now` header (honoured
only when `ALLOW_TEST_CLOCK=1` — never set that in production). Covered:
fresh state, vote/change/duplicate, tie-break reveal, guess %, dead
country rejection, validation, zero-vote day, heartbeat window, IP cap,
multi-day catch-up, hash-only storage.

Also verified locally with real wrangler: `wrangler deploy --dry-run`
bundles clean (14.3 KiB), and `wrangler dev --local` + local D1 served
vote → guess → next-day reveal end to end.

## Deploy status — LIVE since 2026-12-15

- Worker: https://one-country-left-api.abdulrahman-apps.workers.dev
  (account subdomain `abdulrahman-apps`; `abdulrahman` was unavailable)
- D1: `one-country-left` (id in wrangler.toml), schema applied, 5 tables.
- Season Day 1 = 2026-12-16 UTC, all 196 countries alive at launch.
- Cron `5 0 * * *` UTC set; DEVICE_SALT set as a Worker secret
  (recoverable copy in backend/.prod-salt.local, gitignored, chmod 600 —
  never commit or share it).
- Deployed via the Cloudflare API (connector), not wrangler OAuth.
- Still pending at deploy time: push app + backend to GitHub, Codemagic
  build, TestFlight update so players reach the live backend.

## Deploy (original wrangler route, for reference)

```sh
cd backend
npm install
npx wrangler login                       # his Cloudflare account
npx wrangler d1 create one-country-left  # paste database_id into wrangler.toml
npx wrangler d1 execute one-country-left --remote --file=migrations/schema.sql
npx wrangler secret put DEVICE_SALT      # long random string, keep it safe
# Edit wrangler.toml: SEASON_START = launch date (Day 1, UTC)
npx wrangler deploy                      # prints https://one-country-left-api.abdulrahman-apps.workers.dev
curl https://one-country-left-api.abdulrahman-apps.workers.dev/health
```

Then set that URL as `APIConfig.baseURL` in
`OneCountryLeft/RemoteGameService.swift`, push to GitHub, run the
Codemagic simulator check, then the TestFlight workflow. The season clock
starts at `SEASON_START` whether or not anyone has voted — pick the date
the TestFlight/App Store build actually reaches players, all 196 alive.

## Free-tier limits & what breaks first

Cloudflare free tier (as of writing): Workers 100k requests/day, D1
5M rows read/day, 100k rows written/day, 5 GB storage; cron included.

Per daily player the app makes roughly: `/state` on launch + every 20s
while open (say ~15 polls in a 5-minute session), 1–3 heartbeats/min
while open, 1 vote, 1 guess. So ~25 requests and ~8 D1 writes per DAU
per day (vote + feed + guess + heartbeats).

| DAU | Requests/day | D1 writes/day | Verdict |
|---|---|---|---|
| 1k | ~25k | ~8k | Free, comfortable |
| 4k | ~100k | ~32k | Hits free Workers request cap → Workers Paid $5/mo |
| 10k | ~250k | ~80k | Paid plan; D1 writes nearing free cap |
| 100k | ~2.5M | ~800k | Paid plan (~$5–15/mo); add /state edge caching (5–10s) + slower polling |
| 1M | ~25M | ~8M | ~$50–150/mo; cache /state aggressively, batch heartbeats, consider Durable Objects for presence/feed |

What breaks first, in order: (1) free Workers request cap, (2) D1 daily
write cap — heartbeats are the biggest write source, so lengthen the
heartbeat interval or move presence to a Durable Object before scaling
ads, (3) `/state` read cost as history grows (one row per day, trivial).
Feed polling is the request multiplier; a 10-second edge cache on the
public parts of `/state` (everything except `myVote/myGuess`) cuts it
by an order of magnitude when needed. None of this needs doing at
launch — the $5/mo Workers Paid plan is the only step that matters
until well past 100k DAU.


## Accounts (optional)

Guest play needs no account and every game endpoint works exactly as
before. Signing in links the device identity to a user (`user_devices`)
so picks/streak identity survive reinstall. Providers:

| Route | Body | Notes |
|---|---|---|
| `POST /auth/apple` | `{identityToken, device?, displayName?}` | JWT verified vs Apple JWKS, `aud` = bundle id |
| `POST /auth/google` | `{idToken, device?, displayName?}` | JWT verified vs Google JWKS, `aud` must be in `GOOGLE_CLIENT_IDS` var; 503 until filled |
| `POST /auth/email/register` | `{email, password, device?}` | PBKDF2-HMAC-SHA256, 100k iterations, per-user salt |
| `POST /auth/email/login` | `{email, password, device?}` | generic 401, constant-cost for unknown emails |
| `POST /auth/link-device` | `{device}` + Bearer | link another device to the account |
| `GET /auth/me` | Bearer | current user |
| `POST /auth/logout` | Bearer | revoke this session |
| `DELETE /auth/me` (or `POST /auth/delete`) | Bearer | delete account + linked votes/guesses |

Sessions are random bearer tokens (90 days), stored only as salted
SHA-256 hashes. Auth endpoints are rate-limited to 15/min/IP. A valid
session sent with `/vote` or `/guess` links that device automatically.
Same verified email across providers attaches to one account.

**Deploy:** run `migrations/0002_accounts.sql` against remote D1 (the
worker also creates the tables lazily, so order is not critical), set
`GOOGLE_CLIENT_IDS` in `wrangler.toml` to the real iOS + web client IDs,
then `npm run deploy`. No password-reset email flow yet — email users
who forget a password need manual help until that is built.
