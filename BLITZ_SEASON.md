# Blitz season — design note (next season only)

Status: **planned, not live.** Client preview shipped in 1.3: BlitzInfoCard shows the stage schedule + fairness rules as planned-only copy; no client rule change, server config still required before any Blitz season. Nothing in this document changes the current
backend season. Season 1 keeps running exactly as-is — one country out per
day, no wipe, no rule change mid-season. The 1.2 client only shows an
honest info card ("Next season: Blitz — planned, not live yet").

## Why

At one elimination per day, a 196-country season lasts ~6.5 months. With a
small player base that reads as "nothing ever happens": the map barely
changes week to week, there is no near-term winner to root for, and a new
player joining on day 90 has missed half the story. Blitz compresses the
same game into a season a new player can join, follow, and see finish.

## Proposed Blitz rules

- **Length:** ~4 weeks. Multiple countries fall at each daily reveal,
  scaling down as the field shrinks, e.g.:
  - 196 → 100 alive: top 8 voted out per reveal (~12 days)
  - 100 → 32 alive: top 4 per reveal (~17 days) — tune to land near 4 weeks
  - 32 → 8 alive: top 2 per reveal
  - Final 8: 1 per reveal, so the endgame keeps the current daily drama
  Exact numbers are a tuning decision at season setup, not client code.
- **Vote and guess unchanged:** one secret vote, one guess, changeable
  until 00:00 UTC. A guess is correct if the guessed country is among
  that reveal's eliminated set (streak rules otherwise identical).
- **Ties / low turnout:** if fewer distinct countries receive votes than
  the day's elimination quota, only voted countries can fall — never
  eliminate a country with zero votes to fill a quota. A zero-vote day
  still eliminates nobody. Tie at the cut line: eliminate all tied
  countries that day (simpler and fairer than a hidden tiebreak), and let
  the schedule absorb it.
- **Defend framing carries over:** home-country survived/out banner and
  share card work unchanged; "survived Day N" just gets tenser faster.
- **Fairness unchanged:** nothing purchasable adds votes, guesses, or
  early information. Season Pass rewards re-map to Blitz milestones
  (e.g. 100/50/25/10/1 alive) instead of raw elimination counts.

## Backend work required (do not start mid-Season-1)

Current backend (`backend/src/index.js`) assumes a single season derived
from `seasonStart` env, one elimination per day, history keyed by day.
Blitz needs, at minimum:

1. A seasons table/config: season id, mode (`classic` | `blitz`), start,
   elimination schedule, status — served to the client in `/state` so the
   app renders rules from the server instead of hardcoding "Season 1".
2. Reveal job: eliminate top-N by votes with the tie/zero-vote rules
   above; history rows record the full eliminated set per day.
3. Guess scoring against the eliminated set; streak/freeze logic reused.
4. Season rollover: archive Season 1 (winner, graveyard, records stay
   viewable), then open Blitz with a fresh map. Never wipe live data to
   start Blitz — rollover is an explicit, announced event.
5. Client: read season mode/schedule from `/state`; reveal sheet and
   vote bars handle multiple eliminated countries; copy switches from
   "one country out a day" only when the server says Blitz is live.

## Rollout sketch

1. Announce in-app during Season 1's final stretch (info card already in
   1.2; update its copy only when a start is actually scheduled).
2. Finish Season 1 to a winner — do not truncate it to start Blitz early.
3. Ship backend season support + client handling behind the server config,
   verify on a test season, then flip the config at rollover.
4. Keep classic as a possible future mode; Blitz is a season format, not
   a replacement of the game's identity.

## Risks

- **Small electorate:** with very few daily votes, top-8 elimination means
  a single vote can knock a country out. That is arguably good drama at
  this scale, but the quota should scale to turnout if votes stay tiny
  (e.g. eliminations = min(schedule, distinct voted countries)).
- **Guess difficulty:** guessing any of 8 falling countries is much
  easier; streaks inflate. Acceptable, or score Blitz streaks separately.
- **Copy drift:** store listing and in-app text say "one country out every
  day" — both must be updated in the same release that enables Blitz,
  driven by server season mode, not a hardcoded client flip.
