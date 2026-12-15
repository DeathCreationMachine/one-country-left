import Foundation

/// The seam between the app and the game world.
///
/// v1 ships `SimulatedGameService`: a deterministic, seeded local season so
/// every install sees the same eliminations, reveals and counters with no
/// server. A real backend implementation only has to conform to this
/// protocol — see PUBLISHING.md for the endpoints it needs (daily vote with
/// one-vote enforcement, guess, reveal job at 00:00 UTC, presence + feed).
protocol GameService: AnyObject {
    /// UTC midnight of Season 1, Day 1.
    var seasonStart: Date { get }
    /// 1-based season day containing `date` (clamped to >= 1).
    func dayNumber(on date: Date) -> Int
    /// Reveals for days 1...lastDay (one elimination per day, in order).
    func history(throughDay lastDay: Int, countries: [Country]) -> [RevealResult]
    /// Expected total secret votes for a full day.
    func expectedVotes(day: Int) -> Int
    /// Baseline "online now" for a moment in the day.
    func onlineBaseline(day: Int, dayFraction: Double) -> Int
    /// One live-feed row: someone from one alive country voting out another.
    func randomFeedItem(alive: [Country]) -> FeedItem?
}

final class SimulatedGameService: GameService {
    let seasonStart: Date
    private var feedRNG: SplitMix64

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 14
        seasonStart = calendar.date(from: components) ?? Date(timeIntervalSince1970: 1797206400)
        feedRNG = SplitMix64(seed: UInt64(Date().timeIntervalSince1970) ^ 0x0C0FFEE)
    }

    func dayNumber(on date: Date) -> Int {
        let elapsed = date.timeIntervalSince(seasonStart)
        if elapsed < 0 { return 1 }
        return Int(elapsed / 86400) + 1
    }

    func expectedVotes(day: Int) -> Int {
        var rng = SplitMix64(seed: 0xB07E5 &+ UInt64(max(day, 1)) &* 0x2545F491)
        let growth = min(Double(day) * 420.0, 90000.0)
        return Int(24000.0 + growth + rng.nextDouble() * 9000.0)
    }

    func onlineBaseline(day: Int, dayFraction: Double) -> Int {
        // Two humps (Europe evening, Americas evening), quieter overnight UTC.
        let wave = 0.62 + 0.38 * sin((dayFraction - 0.18) * 2.0 * Double.pi)
        let growth = min(Double(day) * 14.0, 2600.0)
        return Int((950.0 + growth) * wave)
    }

    /// How much of a target a country is: big, famous or controversial
    /// countries draw votes; small islands mostly survive by being forgotten.
    private func popularityWeight(_ country: Country) -> Double {
        let tiers: [String: Double] = [
            "US": 100, "RU": 92, "CN": 88, "GB": 72, "FR": 68, "IN": 66,
            "BR": 58, "DE": 55, "JP": 52, "AU": 50, "CA": 48, "IT": 47,
            "ES": 45, "MX": 44, "KR": 43, "TR": 42, "IR": 41, "KP": 40,
            "IL": 39, "SA": 38, "EG": 36, "NG": 35, "PK": 34, "ID": 33,
            "AR": 32, "ZA": 31, "UA": 30, "PL": 29, "NL": 28, "SE": 27,
            "CH": 26, "NO": 25, "DK": 24, "FI": 23, "IE": 22, "PT": 22,
            "GR": 21, "CZ": 20, "AT": 20, "BE": 19, "NZ": 19, "SG": 18,
            "TH": 18, "VN": 17, "PH": 17, "MY": 16, "CO": 16, "CL": 15,
            "PE": 15, "VE": 15, "DZ": 14, "MA": 14, "KE": 13, "ET": 13,
            "GH": 12, "IQ": 12, "AF": 12, "SY": 11, "YE": 11, "MM": 11,
            "KH": 10, "NP": 10, "LK": 10, "BD": 10
        ]
        if let tier = tiers[country.id] { return tier }
        var rng = SplitMix64(seed: stableHash(country.id))
        return 2.0 + rng.nextDouble() * 7.0
    }

    func history(throughDay lastDay: Int, countries: [Country]) -> [RevealResult] {
        if lastDay < 1 || countries.count < 2 { return [] }
        var alive = countries
        var results: [RevealResult] = []
        let cappedDay = min(lastDay, countries.count - 1)
        for day in 1...cappedDay {
            var scored: [(country: Country, score: Double)] = []
            for country in alive {
                var rng = SplitMix64(seed: stableHash(country.id) ^ (UInt64(day) &* 0x9E3779B97F4A7C15))
                let noise = 0.35 + rng.nextDouble() * 1.9
                let score = pow(popularityWeight(country), 0.72) * noise
                scored.append((country, score))
            }
            scored.sort { $0.score > $1.score }
            let top = Array(scored.prefix(5))
            let total = expectedVotes(day: day)
            let topScoreSum = top.reduce(0.0) { $0 + $1.score }
            // Top five together take roughly 55-70% of the day's votes.
            var shareRNG = SplitMix64(seed: 0x5A17E &+ UInt64(day) &* 7919)
            let topShare = 0.55 + shareRNG.nextDouble() * 0.15
            var tallies: [VoteTally] = []
            var previousVotes = Int.max
            for entry in top {
                var votes = Int(Double(total) * topShare * entry.score / max(topScoreSum, 0.001))
                if votes >= previousVotes { votes = max(previousVotes - 1, 1) }
                previousVotes = votes
                tallies.append(VoteTally(countryID: entry.country.id, votes: votes))
            }
            let winnerShare = Double(tallies.first?.votes ?? 0) / Double(max(total, 1))
            let guessPercent = min(48, max(4, Int(winnerShare * 95.0 + shareRNG.nextDouble() * 6.0)))
            guard let eliminated = top.first?.country else { break }
            results.append(RevealResult(
                day: day,
                eliminatedID: eliminated.id,
                topFive: tallies,
                totalVotes: total,
                guessCorrectPercent: guessPercent
            ))
            alive.removeAll { $0.id == eliminated.id }
            if alive.count <= 1 { break }
        }
        return results
    }

    func randomFeedItem(alive: [Country]) -> FeedItem? {
        if alive.count < 2 { return nil }
        // Voters come from everywhere; targets skew popular.
        let from = alive[feedRNG.nextInt(alive.count)]
        var target = alive[feedRNG.nextInt(alive.count)]
        for _ in 0..<6 {
            let candidate = alive[feedRNG.nextInt(alive.count)]
            if popularityWeight(candidate) > popularityWeight(target) {
                target = candidate
            }
        }
        if target.id == from.id {
            target = alive[(alive.firstIndex(of: target).map { $0 + 1 } ?? 1) % alive.count]
        }
        return FeedItem(id: UUID(), fromCountryID: from.id, targetCountryID: target.id, date: Date())
    }
}
