import SwiftUI

struct SectionCard<Content: View>: View {
    let theme: Theme
    let title: String
    let subtitle: String?
    @ViewBuilder let content: Content

    init(theme: Theme, title: String, subtitle: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.theme = theme
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(TypeStyle.heading(19))
                    .foregroundColor(theme.text)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(TypeStyle.body(12.5))
                        .foregroundColor(theme.muted)
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
            .stroke(theme.border, lineWidth: 1))
    }
}

struct VoteBars: View {
    @EnvironmentObject private var store: GameStore
    let theme: Theme
    let reveal: RevealResult

    var body: some View {
        let maxVotes = max(reveal.topFive.first?.votes ?? 1, 1)
        VStack(spacing: 9) {
            ForEach(Array(reveal.topFive.enumerated()), id: \.element.id) { index, tally in
                if let country = store.country(tally.countryID) {
                    HStack(spacing: 10) {
                        Text("\(index + 1)")
                            .font(TypeStyle.mono(12))
                            .foregroundColor(index == 0 ? theme.orange : theme.muted)
                            .frame(width: 16)
                        Text(country.flag).font(.system(size: 17))
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(country.name)
                                    .font(TypeStyle.body(14, weight: index == 0 ? .heavy : .semibold))
                                    .foregroundColor(theme.text)
                                    .lineLimit(1)
                                if index == 0 {
                                    Text("Out")
                                        .font(TypeStyle.body(11, weight: .bold))
                                        .foregroundColor(theme.orange)
                                }
                                Spacer()
                                Text("\(groupedNumber(tally.votes)) · \(percent(tally.votes))%")
                                    .font(TypeStyle.mono(11.5, weight: .semibold))
                                    .foregroundColor(theme.muted)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(theme.surface2)
                                    Capsule()
                                        .fill(index == 0 ? theme.orange : theme.lime)
                                        .frame(width: max(10, geo.size.width * CGFloat(tally.votes) / CGFloat(maxVotes)))
                                }
                            }
                            .frame(height: 8)
                        }
                    }
                }
            }
        }
    }

    private func percent(_ votes: Int) -> String {
        let value = Double(votes) / Double(max(reveal.totalVotes, 1)) * 100
        return String(format: "%.1f", value)
    }
}

struct YourPicksPanel: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var monetization: MonetizationManager
    let theme: Theme
    let onPickVote: () -> Void
    let onPickGuess: () -> Void

    var body: some View {
        SectionCard(theme: theme, title: "Your picks today",
                    subtitle: "Secret until the 00:00 UTC reveal. Change them any time before then.") {
            pickRow(
                label: "Voting out",
                country: store.country(store.myVoteID),
                emptyText: "No vote yet — tap a country on the map",
                accent: theme.orange,
                action: onPickVote)
            Divider().background(theme.border)
            pickRow(
                label: "Guessing goes tonight",
                country: store.country(store.myGuessID),
                emptyText: "No guess yet — call tonight's elimination",
                accent: theme.lime,
                action: onPickGuess)
            HStack(spacing: 8) {
                statChip(icon: "flame", text: "Streak \(store.streak)")
                statChip(icon: "trophy", text: "Best \(store.bestStreak)")
                statChip(icon: "target", text: "\(store.correctGuesses)/\(store.totalGuesses) called")
                let badge = monetization.effectiveBadge(
                    eliminatedCount: store.eliminatedIDs.count)
                if badge.id != ProfileBadge.none.id {
                    statChip(icon: badge.symbol, text: badge.name)
                }
                if monetization.freezeCount > 0 {
                    statChip(icon: "snowflake",
                             text: "Freeze \(monetization.freezeCount)")
                }
                Spacer()
            }
        }
    }

    private func pickRow(label: String, country: Country?, emptyText: String,
                         accent: Color, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(TypeStyle.heading(12))
                    .foregroundColor(theme.muted)
                if let country = country {
                    Text("\(country.flag)  \(country.name)")
                        .font(TypeStyle.heading(21))
                        .foregroundColor(theme.text)
                } else {
                    Text(emptyText)
                        .font(TypeStyle.body(13.5))
                        .foregroundColor(theme.muted)
                }
            }
            Spacer()
            Button(action: action) {
                Text(country == nil ? "Pick" : "Change")
                    .font(TypeStyle.heading(14))
                    .foregroundColor(accent == theme.lime ? theme.limeText : .white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(accent)
                    .clipShape(Capsule())
            }
        }
    }

    private func statChip(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            Text(text).font(TypeStyle.body(12, weight: .semibold))
        }
        .foregroundColor(theme.muted)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(theme.surface2)
        .clipShape(Capsule())
    }
}

struct LiveFeedPanel: View {
    @EnvironmentObject private var store: GameStore
    let theme: Theme

    var body: some View {
        SectionCard(theme: theme, title: "Live votes",
                    subtitle: "Who they voted for stays secret until the reveal.") {
            if store.feed.isEmpty {
                Text("No votes yet today. Be the first.")
                    .font(TypeStyle.body(13.5))
                    .foregroundColor(theme.muted)
            }
            VStack(spacing: 0) {
                ForEach(Array(store.feed.prefix(8).enumerated()), id: \.element.id) { index, item in
                    let from = store.country(item.fromCountryID)
                    HStack(spacing: 8) {
                        Circle().fill(theme.orange).frame(width: 6, height: 6)
                        Text(from.map { "\($0.flag) Someone from \($0.name) voted" }
                             ?? "Someone voted")
                            .font(TypeStyle.body(13.5))
                            .foregroundColor(theme.muted)
                            .lineLimit(1)
                        Spacer()
                        Text(agoText(item.date))
                            .font(TypeStyle.mono(10.5, weight: .semibold))
                            .foregroundColor(theme.muted)
                    }
                    .padding(.vertical, 8)
                    if index < min(store.feed.count, 8) - 1 {
                        Divider().background(theme.border)
                    }
                }
            }
        }
    }

    private func agoText(_ date: Date) -> String {
        let seconds = max(0, Int(store.now.timeIntervalSince(date)))
        if seconds < 60 { return "\(seconds)s" }
        return "\(seconds / 60)m"
    }
}

struct GraveyardPanel: View {
    @EnvironmentObject private var store: GameStore
    let theme: Theme
    let onSelect: (Country) -> Void

    var body: some View {
        SectionCard(theme: theme, title: "The graveyard",
                    subtitle: store.eliminatedIDs.isEmpty
                        ? "Nobody is out yet. The first reveal lands at 00:00 UTC."
                        : "\(store.eliminatedIDs.count) out · \(store.countriesLeft) still standing") {
            if store.eliminatedIDs.isEmpty {
                Text("All 196 countries are still on the map.")
                    .font(TypeStyle.body(14, weight: .semibold))
                    .foregroundColor(theme.muted)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                    ForEach(store.graveyard.reversed()) { reveal in
                        if let country = store.country(reveal.eliminatedID) {
                            Button { onSelect(country) } label: {
                                VStack(spacing: 4) {
                                    Text(country.flag)
                                        .font(.system(size: 26))
                                        .grayscale(1)
                                        .opacity(0.55)
                                    Text(country.name)
                                        .font(TypeStyle.body(12, weight: .bold))
                                        .foregroundColor(theme.text)
                                        .lineLimit(1)
                                    Text("Day \(reveal.day) · out")
                                        .font(TypeStyle.heading(10.5))
                                        .foregroundColor(theme.orange)
                                }
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity)
                                .background(theme.surface2)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}
