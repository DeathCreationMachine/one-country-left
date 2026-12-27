import Foundation
import SwiftUI

@MainActor
final class GameStore: ObservableObject {
    let countries: [Country] = CountryData.all
    private let service: GameService
    private let remote = RemoteGameService()
    private let defaults = UserDefaults.standard

    /// Where the numbers on screen come from. Simulated data is never
    /// presented as live: the UI shows an offline indicator unless .live.
    enum WorldSource { case live, cached, simulated }
    @Published private(set) var source: WorldSource = .simulated
    var isOffline: Bool { source != .live }
    private var remoteRevealAt: Date?
    private var hasCachedState = false

    @Published private(set) var today: Int = 1
    @Published private(set) var graveyard: [RevealResult] = []
    @Published private(set) var now: Date = Date()
    @Published private(set) var onlineCount: Int = 0
    @Published private(set) var votesToday: Int = 0
    @Published private(set) var feed: [FeedItem] = []
    @Published var myVoteID: String?
    @Published var myGuessID: String?
    @Published private(set) var streak: Int = 0
    @Published private(set) var bestStreak: Int = 0
    @Published private(set) var correctGuesses: Int = 0
    @Published private(set) var totalGuesses: Int = 0
    @Published var isDark: Bool = true {
        didSet { defaults.set(isDark, forKey: "ocl.isDark") }
    }
    @Published var notificationsOn: Bool = false {
        didSet { defaults.set(notificationsOn, forKey: "ocl.notificationsOn") }
    }
    @Published var showReveal: Bool = false
    /// The country the player is defending. Framing only: it never
    /// changes votes, guesses, or scoring.
    @Published private(set) var homeCountryID: String?
    /// False only on a genuinely new install; existing players (any
    /// stored pick or streak) are marked onboarded in init.
    @Published private(set) var hasOnboarded: Bool = true

    private var tickCount: Int = 0
    private var counterRNG = SplitMix64(seed: 0xFEEDFACE)

    init() {
        service = SimulatedGameService()
        if defaults.object(forKey: "ocl.isDark") != nil {
            isDark = defaults.bool(forKey: "ocl.isDark")
        }
        notificationsOn = defaults.bool(forKey: "ocl.notificationsOn")
        homeCountryID = defaults.string(forKey: "ocl.homeCountryID")
        let isExistingPlayer = defaults.integer(forKey: "ocl.voteDay") > 0
            || defaults.integer(forKey: "ocl.guessDay") > 0
            || defaults.integer(forKey: "ocl.totalGuesses") > 0
        hasOnboarded = defaults.bool(forKey: "ocl.onboarded.v1") || isExistingPlayer
        if isExistingPlayer {
            defaults.set(true, forKey: "ocl.onboarded.v1")
        }
        streak = defaults.integer(forKey: "ocl.streak")
        bestStreak = defaults.integer(forKey: "ocl.bestStreak")
        correctGuesses = defaults.integer(forKey: "ocl.correctGuesses")
        totalGuesses = defaults.integer(forKey: "ocl.totalGuesses")
        refreshDay(evaluateGuess: false)
        seedFeed()
        updateCounters()
        if let cached = loadCachedState() {
            hasCachedState = true
            applyRemote(cached, fromCache: true)
        }
        if hasOnboarded, yesterdayReveal != nil,
           defaults.integer(forKey: "ocl.revealSeenDay") < today {
            showReveal = true
        }
        Task { await refreshRemote() }
    }

    // MARK: - Derived state

    var eliminatedIDs: Set<String> { Set(graveyard.compactMap { $0.eliminatedID }) }
    var aliveCountries: [Country] { countries.filter { !eliminatedIDs.contains($0.id) } }
    var countriesLeft: Int { aliveCountries.count }
    var yesterdayReveal: RevealResult? { graveyard.last }
    var seasonOver: Bool { countriesLeft <= 1 }
    var winner: Country? { seasonOver ? aliveCountries.first : nil }

    func country(_ id: String?) -> Country? {
        guard let id = id else { return nil }
        return CountryData.byID[id]
    }

    func isEliminated(_ country: Country) -> Bool { eliminatedIDs.contains(country.id) }

    func eliminationDay(of country: Country) -> Int? {
        graveyard.first(where: { $0.eliminatedID == country.id })?.day
    }

    var nextRevealDate: Date {
        // Trust the server only while its reveal is still ahead. A stale
        // or unparseable revealAt must never pin the countdown at zero:
        // reveals happen at 00:00 UTC, so fall back to the next UTC
        // midnight computed from the device clock.
        if source != .simulated, let remoteRevealAt = remoteRevealAt,
           remoteRevealAt > now {
            return remoteRevealAt
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let startOfTodayUTC = calendar.startOfDay(for: now)
        return startOfTodayUTC.addingTimeInterval(86400)
    }

    /// Backend timestamps carry fractional seconds
    /// ("2026-12-19T00:00:00.000Z"), which the default ISO8601
    /// formatter rejects — that nil was the stuck 00:00:00 countdown.
    static func parseISO8601(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }
        return ISO8601DateFormatter().date(from: value)
    }

    var countdownText: String {
        let remaining = max(0, Int(nextRevealDate.timeIntervalSince(now)))
        let hours = remaining / 3600
        let minutes = (remaining % 3600) / 60
        let seconds = remaining % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }

    private var dayFraction: Double {
        let start = service.seasonStart.addingTimeInterval(Double(today - 1) * 86400)
        return min(max(now.timeIntervalSince(start) / 86400, 0), 1)
    }

    // MARK: - Day rollover / persistence

    private func refreshDay(evaluateGuess: Bool = true) {
        today = service.dayNumber(on: Date())
        graveyard = service.history(throughDay: today - 1, countries: countries)
        if evaluateGuess { evaluateStoredGuess() }
        if defaults.integer(forKey: "ocl.voteDay") == today {
            myVoteID = defaults.string(forKey: "ocl.voteID")
        } else {
            myVoteID = nil
        }
        if defaults.integer(forKey: "ocl.guessDay") == today {
            myGuessID = defaults.string(forKey: "ocl.guessID")
        } else {
            myGuessID = nil
        }
    }

    /// Score yesterday's guess once, the first time the app opens after a
    /// reveal. Missing a whole day breaks the streak.
    private func evaluateStoredGuess() {
        // Never score against the simulated world: when live data is
        // expected, wait for the real reveal (live or cached history).
        guard source != .simulated else { return }
        let guessDay = defaults.integer(forKey: "ocl.guessDay")
        let evaluatedDay = defaults.integer(forKey: "ocl.guessEvaluatedDay")
        guard guessDay > 0, guessDay < today, evaluatedDay < guessDay else { return }
        let guessID = defaults.string(forKey: "ocl.guessID")
        defaults.set(guessDay, forKey: "ocl.guessEvaluatedDay")
        totalGuesses += 1
        let eliminatedThatDay = graveyard.first(where: { $0.day == guessDay })?.eliminatedID
        if guessID != nil && guessID == eliminatedThatDay && guessDay == today - 1 {
            streak += 1
            correctGuesses += 1
        } else if guessID == eliminatedThatDay {
            streak = 1
            correctGuesses += 1
        } else if streak > 0 && consumeFreeze() {
            // Freeze saves the streak once; it adds no vote or guess.
        } else {
            streak = 0
        }
        bestStreak = max(bestStreak, streak)
        defaults.set(streak, forKey: "ocl.streak")
        defaults.set(bestStreak, forKey: "ocl.bestStreak")
        defaults.set(correctGuesses, forKey: "ocl.correctGuesses")
        defaults.set(totalGuesses, forKey: "ocl.totalGuesses")
    }

    private func consumeFreeze() -> Bool {
        let count = defaults.integer(forKey: "ocl.freeze.count")
        guard count > 0 else { return false }
        defaults.set(count - 1, forKey: "ocl.freeze.count")
        return true
    }

    func vote(for country: Country) {
        guard !seasonOver, !isEliminated(country) else { return }
        let isFirstVoteToday = myVoteID == nil
        myVoteID = country.id
        defaults.set(today, forKey: "ocl.voteDay")
        defaults.set(country.id, forKey: "ocl.voteID")
        if isFirstVoteToday { votesToday += 1 }
        Task {
            do {
                let response = try await remote.postVote(countryID: country.id)
                if response.day == today { votesToday = response.votesToday }
                if source == .cached { source = .live }
            } catch {
                if source == .live { source = .cached }
            }
        }
    }

    func guess(_ country: Country) {
        guard !seasonOver, !isEliminated(country) else { return }
        myGuessID = country.id
        defaults.set(today, forKey: "ocl.guessDay")
        defaults.set(country.id, forKey: "ocl.guessID")
        Task {
            do {
                _ = try await remote.postGuess(countryID: country.id)
                if source == .cached { source = .live }
            } catch {
                if source == .live { source = .cached }
            }
        }
    }

    var homeCountry: Country? { country(homeCountryID) }

    func setHomeCountry(_ country: Country) {
        homeCountryID = country.id
        defaults.set(country.id, forKey: "ocl.homeCountryID")
    }

    func completeOnboarding() {
        hasOnboarded = true
        defaults.set(true, forKey: "ocl.onboarded.v1")
        // A new player has no yesterday to reveal; don't pop the sheet
        // over their first home screen.
        defaults.set(today, forKey: "ocl.revealSeenDay")
        showReveal = false
    }

    func markRevealSeen() {
        defaults.set(today, forKey: "ocl.revealSeenDay")
        showReveal = false
    }

    // MARK: - Live counters + feed

    func tick() {
        now = Date()
        tickCount += 1
        if tickCount % 20 == 0 {
            Task { await refreshRemote() }
        }
        guard source == .simulated else { return }
        if service.dayNumber(on: now) != today {
            refreshDay()
            if yesterdayReveal != nil { showReveal = true }
        }
        if tickCount % 3 == 0 { updateCounters() }
        if tickCount % 4 == 0, let item = service.randomFeedItem(alive: aliveCountries) {
            feed.insert(item, at: 0)
            if feed.count > 30 { feed.removeLast(feed.count - 30) }
        }
    }

    // MARK: - Remote state

    /// Fetch live state (also the pull-to-refresh action). On failure the
    /// last good state stays on screen marked offline; with no cache at
    /// all the simulated world is shown, also marked offline.
    func refreshRemote() async {
        do {
            try? await remote.postHeartbeat()
            let state = try await remote.fetchState()
            applyRemote(state, fromCache: false)
            saveCachedState(state)
        } catch {
            if source == .live {
                source = .cached
            }
            // No server, no cache: simulated world, honestly labelled.
            // Stored guesses stay unscored until real history arrives.
        }
    }

    private func applyRemote(_ state: RemoteState, fromCache: Bool) {
        let previousDay = today
        today = state.day
        graveyard = state.history.map { $0.asRevealResult }
        votesToday = state.votesToday
        onlineCount = state.onlineNow
        remoteRevealAt = Self.parseISO8601(state.revealAt)
        feed = state.feed.map { item in
            FeedItem(
                id: stableFeedID(item),
                fromCountryID: item.from,
                targetCountryID: item.target ?? "??",
                date: Self.parseISO8601(item.at) ?? Date()
            )
        }
        // Server is authoritative for today's picks. A local pick the
        // server has not seen yet (POST failed earlier) is kept and
        // re-sent, so an offline vote is never silently lost.
        if let serverVote = state.myVote {
            myVoteID = serverVote
            defaults.set(today, forKey: "ocl.voteDay")
            defaults.set(serverVote, forKey: "ocl.voteID")
        } else if defaults.integer(forKey: "ocl.voteDay") == today,
                  let localVote = defaults.string(forKey: "ocl.voteID"),
                  !fromCache, let country = country(localVote), !isEliminated(country) {
            myVoteID = localVote
            vote(for: country)
        } else if previousDay != today || !fromCache {
            myVoteID = nil
        }
        if let serverGuess = state.myGuess {
            myGuessID = serverGuess
            defaults.set(today, forKey: "ocl.guessDay")
            defaults.set(serverGuess, forKey: "ocl.guessID")
        } else if defaults.integer(forKey: "ocl.guessDay") == today,
                  let localGuess = defaults.string(forKey: "ocl.guessID"),
                  !fromCache, let country = country(localGuess), !isEliminated(country) {
            myGuessID = localGuess
            guess(country)
        } else if previousDay != today || !fromCache {
            myGuessID = nil
        }
        source = fromCache ? .cached : .live
        evaluateStoredGuess()
        if hasOnboarded, yesterdayReveal != nil,
           defaults.integer(forKey: "ocl.revealSeenDay") < today {
            showReveal = true
        }
    }

    private func stableFeedID(_ item: RemoteFeedItem) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        var hash = stableHash(item.at + item.from + (item.target ?? ""))
        for index in 0..<8 {
            bytes[index] = UInt8(hash & 0xFF)
            hash >>= 8
        }
        var second = stableHash((item.target ?? "") + item.at)
        for index in 8..<16 {
            bytes[index] = UInt8(second & 0xFF)
            second >>= 8
        }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3],
                           bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11],
                           bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private func loadCachedState() -> RemoteState? {
        guard let data = defaults.data(forKey: "ocl.cachedState") else { return nil }
        return try? JSONDecoder().decode(RemoteState.self, from: data)
    }

    private func saveCachedState(_ state: RemoteState) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: "ocl.cachedState")
            hasCachedState = true
        }
    }

    private func updateCounters() {
        let expected = service.expectedVotes(day: today)
        let progress = pow(dayFraction, 1.12)
        let jitter = Int(counterRNG.nextDouble() * 40)
        votesToday = max(votesToday, Int(Double(expected) * progress) + jitter)
        let baseline = service.onlineBaseline(day: today, dayFraction: dayFraction)
        onlineCount = max(120, baseline + Int(counterRNG.nextDouble() * 90) - 45)
    }

    private func seedFeed() {
        var items: [FeedItem] = []
        for index in 0..<9 {
            if let item = service.randomFeedItem(alive: aliveCountries) {
                items.append(FeedItem(
                    id: item.id,
                    fromCountryID: item.fromCountryID,
                    targetCountryID: item.targetCountryID,
                    date: Date().addingTimeInterval(Double(-index * 37 - 12))
                ))
            }
        }
        feed = items
    }

    // MARK: - Sharing

    var revealShareText: String {
        guard let reveal = yesterdayReveal else {
            return L10n.t("share.noReveal", "\(countriesLeft)")
        }
        guard let out = country(reveal.eliminatedID) else {
            return L10n.t("share.nobody", "\(reveal.day)", "\(countriesLeft)")
        }
        var text = L10n.t("share.out", "\(reveal.day)", out.flag, out.localizedName)
        text += L10n.t("share.standing", "\(countriesLeft)")
        if streak > 0 { text += L10n.t("share.streak", "\(streak)") }
        text += L10n.t("share.whoGoes")
        return text
    }

    var guessShareText: String {
        guard let guess = country(myGuessID) else { return revealShareText }
        return L10n.t("share.guess", "\(today)", guess.flag, guess.localizedName, countdownText)
    }
}
