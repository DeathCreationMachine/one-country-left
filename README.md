# One Country Left

A native iOS daily elimination game: 196 countries on a flat world map,
everyone votes one country out every day, votes stay secret until the
00:00 UTC reveal, and the most-voted country is blacked out on the map and
moved to the Graveyard. A separate daily guess — "who goes tonight?" —
builds a correct-guess streak. Last country standing wins the season.

- Bundle ID: `com.abdulrahman.onecountryleft` · iOS 17+ · SwiftUI · iPhone + iPad
- Free with ads (Appodeal), optional Pro / Season Pass / cosmetics.
  Guest play by default; optional account (Apple / Google / email).
- Design matched to the reference: near-black stage (`#0A0A12`), acid lime
  (`#C6F135`) primary actions, orange-red (`#FF5A26`) accents, pale
  lavender-white land with dark borders, heavy condensed type, pill chips,
  flag emojis, light/dark toggle (dark by default).

## The map

Real country polygons, not pins: simplified Natural Earth 50m country
boundaries (via the `world-atlas` package, ISC licence; Natural Earth data
is public domain) bundled as `OneCountryLeft/countries.json` (~0.5 MB,
196 countries, ~34k points). Country names/centroids come from
`world-countries` (ODbL). Rendered in a SwiftUI `Canvas` with an
equirectangular projection: pinch zoom, drag pan, reset button, tap
hit-testing by point-in-polygon (smallest containing country wins, so
enclaves work) with a nearest-centroid fallback for island nations.
Eliminated countries are blacked out; your vote gets a lime outline, your
guess an orange dashed outline, the selected country fills orange-red.
Monaco, Nauru, Tuvalu and Vatican City have no polygon at this resolution
and render as dots, as do other tiny states when zoomed out.

## The real backend

Global voting runs on a Cloudflare Worker + D1 database in `backend/`
(see `backend/README.md` for architecture, API, tests and deploy steps):

- One secret vote + one guess per device per UTC day, changeable until
  the 00:00 UTC reveal; most-voted country is eliminated, top 5 published.
- Live feed ("someone from X voted" — targets are never sent by the
  server and stay secret until the reveal), online count from heartbeats,
  votes-today counter — all real, polled every 20s while the app is open
  plus pull-to-refresh.
- Privacy: guest by default. The app sends an anonymous per-install
  device id; the server stores only a salted hash of it, plus the voter's
  country (from IP geolocation) for the live feed. Raw ids/IPs are never
  stored. An optional account (Sign in with Apple, Google, or
  email+password) links that device identity to a user so picks/streak
  survive reinstall; see `backend/README.md` § Accounts. Google needs
  client IDs filled in (placeholders marked TODO) before it can sign in.
- A zero-vote day eliminates nobody and the season extends a day.

The app talks to `APIConfig.baseURL` in
`OneCountryLeft/RemoteGameService.swift`. Until the backend is deployed
and that URL is set, the app runs on the deterministic simulated world
(`SimulatedGameService`, Season 1 Day 1 = 2026-12-14) and shows an
"Offline — preview world" indicator; simulated numbers are never
presented as live. Once live, the last good server state is cached for
offline launches (marked "Offline — showing the last known world"), and
an offline vote/guess is re-sent when the server is reachable again.

## Run it

Open `OneCountryLeft.xcodeproj` in Xcode 15+, pick a simulator, Run. No
signing setup is needed for the simulator; for TestFlight see
`PUBLISHING.md`.

## Layout

| File | What it holds |
|---|---|
| `Theme.swift` | Design tokens, condensed type styles, number formatting |
| `Models.swift` | Country/reveal/feed models, seeded RNG |
| `CountryData.swift` + `countries.json` | Bundled 196-country polygon data |
| `GameService.swift` | `GameService` protocol + deterministic simulation (offline fallback) |
| `RemoteGameService.swift` | Backend API client, wire models, device identity |
| `backend/` | Cloudflare Worker + D1 API, schema, tests, deploy guide |
| `GameStore.swift` | Observable store: day rollover, picks, streak, counters, feed |
| `WorldMapView.swift` | Canvas map: projection, gestures, hit-testing |
| `HomeView.swift` | Header, stats, guess CTA, map card, country card |
| `Panels.swift` | Your picks, vote bars, live feed, graveyard |
| `Sheets.swift` | Searchable country picker, daily reveal sheet |
| `Monetization.swift` | StoreKit 2 products/entitlements, streak-freeze bank |
| `ShopViews.swift` | Shop: Pro, Season 1 Pass track, cosmetics, Pro history |
| `AdsManager.swift` | Appodeal banner/interstitial/rewarded, ATT prompt |
| `NotificationManager.swift` | Opt-in 00:00 UTC reveal reminder |

## Monetization

Fairness rule: nothing sold gives a gameplay advantage — no extra votes,
no extra guesses, no early information.

| Product | ID | Price |
|---|---|---|
| Pro Monthly | `com.abdulrahman.onecountryleft.pro.monthly` | $2.99/mo |
| Pro Yearly | `com.abdulrahman.onecountryleft.pro.yearly` | $19.99/yr |
| Season 1 Pass | `com.abdulrahman.onecountryleft.seasonpass1` | $4.99 |
| Map Skins Pack | `com.abdulrahman.onecountryleft.cosmetics.maps` | $1.99 |
| Badges Pack | `com.abdulrahman.onecountryleft.cosmetics.badges` | $0.99 |

Pro: no banner/interstitial ads, full reveal history with vote
breakdowns, one streak freeze per month, Midnight Gold map + gold badge.
Season Pass: rewards track as countries fall (badge at 10 out, Ember map
at 50 out). Cosmetics: Arctic/Desert/Ultraviolet maps, profile badges.

Ads (Appodeal, SPM `Appodeal-Swift-Package`, product `AppodealSDK`):
banner at the bottom of Home (space reserved, controls never covered),
one interstitial after the reveal sheet at most every 20 hours, optional
rewarded ad for a streak freeze or a map-skin preview. Pro removes
banner + interstitial. ATT prompt runs before SDK init.
