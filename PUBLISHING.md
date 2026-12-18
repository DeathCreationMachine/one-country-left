# Publishing One Country Left — next steps

Status 2026-12-15: private GitHub repo lolfallahlol-arch/one-country-left,
Codemagic compile-check passed, App Store Connect app "One Country Left"
(Apple ID 6847604536), build 1.0 (1) in internal TestFlight. The real
backend is built and locally tested (backend/); deploying it is the next
step and needs Abdulrahman's Cloudflare connection + go-ahead.

**Name:** One Country Left. If the name is taken in App Store Connect,
fallbacks in order: **Last Country Left**, then **Vote the World Out**
(display name + listing only; bundle ID can stay).

## Backend deploy checklist (next step)

1. Connect/create Abdulrahman's Cloudflare account (free tier is enough).
2. `cd backend && npm install && npx wrangler login`
3. `npx wrangler d1 create one-country-left` → paste `database_id` into
   `backend/wrangler.toml`.
4. `npx wrangler d1 execute one-country-left --remote --file=migrations/schema.sql`
5. `npx wrangler secret put DEVICE_SALT` (long random string).
6. Set `SEASON_START` in `backend/wrangler.toml` to the launch date
   (Day 1, UTC — fresh season, all 196 alive; the clock starts then
   whether or not anyone votes, so align it with the build reaching
   players).
7. `npx wrangler deploy` → set the printed workers.dev URL as
   `APIConfig.baseURL` in `OneCountryLeft/RemoteGameService.swift`.
8. Push app + backend to GitHub, Codemagic simulator check, then
   TestFlight build. Verify in the app: no offline chip, vote appears in
   the live feed, reveal lands next UTC midnight.

## Privacy / App Store labels (backend version)

- **Device ID** (anonymous per-install UUID, stored server-side only as a
  salted hash), not linked, not tracking, app functionality.
- **Coarse location — country only** (from IP), app functionality + ads.
- **Advertising data / device ID (IDFA) / product interaction** via
  Appodeal and mediated networks, used for tracking (third-party
  advertising + analytics) after ATT consent.
- **Purchase history**, app functionality (entitlements).
- **Email address, name, user ID** (optional account: Apple / Google /
  email), linked to the user, not tracking, app functionality.
  PrivacyInfo.xcprivacy declares the above;
  refresh SKAdNetworkItems + tracking domains from Appodeal's current
  privacy docs at submission.
- Retention: votes/guesses/reveals kept for the season (they are the game
  record); feed rows pruned after 7 days; heartbeats after 1 day.
- Update PRIVACY.md hosting + App Store privacy answers to match before
  submitting the backend build. PrivacyInfo.xcprivacy may need the
  device-id declaration added at submission time.

## Placeholders / honesty list

- **Backend is built + locally tested but NOT deployed.** Until the
  checklist above is done and `APIConfig.baseURL` points at the real
  Worker, the app shows the simulated world with an offline indicator.
  Do not market the current TestFlight build as real worldwide voting.
- **Anti-abuse v1** is per-device + per-IP caps and rate limiting.
  App Attest is the v2 hardening step before a big marketing push
  (see backend/README.md).
- **Season length:** 196 countries = 195 eliminations (plus any
  zero-vote days). A Season 2 rollover (new SEASON_START + data reset)
  is a manual backend operation for now.
- Host PRIVACY.md + a support URL; capture screenshots from a device
  build; final icon check.
- Ads (Appodeal) + IAPs are in: create the 5 products in App Store
  Connect with the IDs/prices in README, add review screenshots, and
  confirm the Appodeal app key + mediated-network adapter packages
  (core SDK alone may not fill; use Appodeal's Configure Mediated
  Networks generator for the adapter SPM list) before submitting.
- Age rating: ads + unrestricted web content in ad creatives may push
  the rating above 4+; answer the questionnaire honestly.
