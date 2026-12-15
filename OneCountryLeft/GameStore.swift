import Foundation
import SwiftUI

@MainActor
final class GameStore: ObservableObject {
    let countries: [Country] = CountryData.all
    private let service: GameService
    private let defaults = UserDefaults.standard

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

    private var tickCount: Int = 0
    private var counterRNG = SplitMix64(seed: 0xFEEDFACE)

    init() {
        service = SimulatedGameService()
        if defaults.object(forKey: "ocl.isDark") != nil {
            isDark = defaults.bool(forKey: "ocl.isDark")
        }
        notificationsOn = defaults.bool(forKey: "ocl.notificationsOn")
        streak = defaults.integer(forKey: "ocl.streak")
        bestStreak = defaults.integer(forKey: "ocl.bestStreak")
        correctGuesses = defaults.integer(forKey: "ocl.correctGuesses")
        totalGuesses = defaults.integer(forKey: "ocl.totalGuesses")
        refreshDay()
        seedFeed()
        updateCounters()
        if yesterdayReveal != nil && defaults.integer(forKey: "ocl.revealSeenDay") < today {
            showReveal = true
        }
    }

    // MARK: - Derived state

    var eliminatedIDs: Set<String> { Set(graveyard.map { $0.eliminatedID }) }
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
        service.seasonStart.addingTimeInterval(Double(today) * 86400)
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

    private func refreshDay() {
        today = service.dayNumber(on: Date())
        graveyard = service.history(throughDay: today - 1, countries: countries)
        evaluateStoredGuess()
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
        } else {
            streak = 0
        }
        bestStreak = max(bestStreak, streak)
        defaults.set(streak, forKey: "ocl.streak")
        defaults.set(bestStreak, forKey: "ocl.bestStreak")
        defaults.set(correctGuesses, forKey: "ocl.correctGuesses")
        defaults.set(totalGuesses, forKey: "ocl.totalGuesses")
    }

    func vote(for country: Country) {
        guard !seasonOver, !isEliminated(country) else { return }
        myVoteID = country.id
        defaults.set(today, forKey: "ocl.voteDay")
        defaults.set(country.id, forKey: "ocl.voteID")
        votesToday += 1
    }

    func guess(_ country: Country) {
        guard !seasonOver, !isEliminated(country) else { return }
        myGuessID = country.id
        defaults.set(today, forKey: "ocl.guessDay")
        defaults.set(country.id, forKey: "ocl.guessID")
    }

    func markRevealSeen() {
        defaults.set(today, forKey: "ocl.revealSeenDay")
        showReveal = false
    }

    // MARK: - Live counters + feed

    func tick() {
        now = Date()
        tickCount += 1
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
        guard let reveal = yesterdayReveal, let out = country(reveal.eliminatedID) else {
            return "One Country Left — one country voted out every day. \(countriesLeft) still standing."
        }
        var text = "Day \(reveal.day) reveal: \(out.flag) \(out.name) is OUT of One Country Left. "
        text += "\(countriesLeft) countries still standing. "
        if streak > 0 { text += "My correct-guess streak: \(streak) 🔥 " }
        text += "Who goes tonight?"
        return text
    }

    var guessShareText: String {
        guard let guess = country(myGuessID) else { return revealShareText }
        return "My Day \(today) guess on One Country Left: \(guess.flag) \(guess.name) goes tonight. Reveal at 00:00 UTC — \(countdownText) to go."
    }
}
