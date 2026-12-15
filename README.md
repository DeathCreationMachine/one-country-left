# One Country Left

A native iOS daily elimination game: 196 countries on a flat world map,
everyone votes one country out every day, votes stay secret until the
00:00 UTC reveal, and the most-voted country is blacked out on the map and
moved to the Graveyard. A separate daily guess — "who goes tonight?" —
builds a correct-guess streak. Last country standing wins the season.

- Bundle ID: `com.abdulrahman.onecountryleft` · iOS 17+ · SwiftUI · iPhone + iPad
- Free, no ads, no paywall, no account.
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

## What is simulated (read this before shipping)

There is **no global backend yet**. `GameService` is a protocol; v1 ships
`SimulatedGameService`, a deterministic seeded simulation so every install
sees the same season with no server:

- Season 1 Day 1 = **2026-12-14** (mirrors the reference timeline, so the
  Graveyard and yesterday's reveal are already alive on first launch).
- Each day's elimination, top-5 tallies, vote totals and "% guessed right"
  are derived from a seeded RNG weighted by country prominence.
- Online count, votes-today counter and the live votes feed tick locally.
- Your own vote + guess are real and persisted per day (UserDefaults),
  changeable until the reveal; streak/best/correct counts persist.
- Reveal modal once per day, share sheet, and an opt-in local notification
  at 00:00 UTC (permission requested only when the bell is tapped).

Swapping in a real backend means implementing `GameService` against:
a vote endpoint with one-vote-per-device/account enforcement, a guess
endpoint, a daily reveal job at 00:00 UTC that publishes the top 5, and a
presence/feed channel (websocket or polling). Nothing in the UI needs to
change. See PUBLISHING.md.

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
| `GameService.swift` | `GameService` protocol + deterministic simulation |
| `GameStore.swift` | Observable store: day rollover, picks, streak, counters, feed |
| `WorldMapView.swift` | Canvas map: projection, gestures, hit-testing |
| `HomeView.swift` | Header, stats, guess CTA, map card, country card |
| `Panels.swift` | Your picks, vote bars, live feed, graveyard |
| `Sheets.swift` | Searchable country picker, daily reveal sheet |
| `NotificationManager.swift` | Opt-in 00:00 UTC reveal reminder |
