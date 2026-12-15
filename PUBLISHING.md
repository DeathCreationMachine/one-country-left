# Publishing One Country Left — next steps

Nothing below has been done yet; each step needs Abdulrahman's go-ahead.
The sequence mirrors the working KDramaStans/DramaBite setup.

**Name:** One Country Left. If the name is taken in App Store Connect,
fallbacks in order: **Last Country Left**, then **Vote the World Out**
(display name + listing only; bundle ID can stay).

1. **GitHub repo** — create private repo (e.g. `one-country-left`), upload
   this folder. Add the repo to the Codemagic GitHub App selection.
2. **Compile check** — connect the repo in Codemagic and run the manual
   `ios-simulator-check` workflow. Fix any Swift errors from the log; this
   build was written without Xcode on the authoring machine and verified
   structurally only. Workflows are manual-only to protect free minutes.
3. **Apple Developer** — register App ID `com.abdulrahman.onecountryleft`,
   create an App Store provisioning profile (codemagic.yaml expects the
   Codemagic reference `one_country_left_app_store`; rename there if the
   fetched profile differs). Reuse the team distribution certificate
   `cube_sprinkle_distribution`.
4. **App Store Connect** — create the app record (name One Country Left,
   SKU `onecountry001`), set `APPLE_ID` in Codemagic's `app_store` env
   group, fill Beta App test info (incl. phone) for external beta.
5. **TestFlight** — run the manual `ios-testflight` Codemagic workflow,
   assign the build to the internal group, playtest.

## Placeholders / honesty list

- **Global voting is simulated in v1.** `SimulatedGameService` produces a
  deterministic seeded season (Day 1 = 2026-12-14): eliminations, top-5
  tallies, online/votes counters and the live feed are generated on-device,
  identically on every install. The user's own vote/guess/streak are real
  and persisted locally. Do not market v1 as real worldwide voting.
- **Before public launch, build the backend** behind the `GameService`
  protocol: vote + guess endpoints with one-vote enforcement
  (device/account), a reveal job at 00:00 UTC publishing the top 5,
  presence + live-feed channel, and abuse/rate-limit handling. Then update
  the store listing and privacy policy to match.
- **Season length:** 196 countries = 195 eliminations; Season 1 ends around
  2027-06-27, after which the app shows the winner. A backend (or an app
  update) should roll into Season 2 before then.
- Host PRIVACY.md + a support URL; capture screenshots from a device build;
  final icon check (current icon is generated from the bundled map data).
- No ads, no in-app purchases, no account in v1. If monetization is added
  later it needs its own review/privacy pass.
