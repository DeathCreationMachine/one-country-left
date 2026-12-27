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
    @EnvironmentObject private var language: LanguageManager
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
                                Text(country.localizedName)
                                    .font(TypeStyle.body(14, weight: index == 0 ? .heavy : .semibold))
                                    .foregroundColor(theme.text)
                                    .lineLimit(1)
                                if index == 0 {
                                    Text(language.t("panels.out"))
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
    @EnvironmentObject private var language: LanguageManager
    @EnvironmentObject private var monetization: MonetizationManager
    let theme: Theme
    let onPickVote: () -> Void
    let onPickGuess: () -> Void

    var body: some View {
        SectionCard(theme: theme, title: language.t("panels.picksTitle"),
                    subtitle: language.t("panels.picksSubtitle")) {
            pickRow(
                label: language.t("panels.votingOut"),
                country: store.country(store.myVoteID),
                emptyText: language.t("panels.noVote"),
                accent: theme.orange,
                action: onPickVote)
            Divider().background(theme.border)
            pickRow(
                label: language.t("panels.guessing"),
                country: store.country(store.myGuessID),
                emptyText: language.t("panels.noGuess"),
                accent: theme.lime,
                action: onPickGuess)
            HStack(spacing: 8) {
                statChip(icon: "flame", text: language.t("panels.streak", "\(store.streak)"))
                statChip(icon: "trophy", text: language.t("panels.best", "\(store.bestStreak)"))
                statChip(icon: "target", text: language.t("panels.called", "\(store.correctGuesses)", "\(store.totalGuesses)"))
                let badge = monetization.effectiveBadge(
                    eliminatedCount: store.eliminatedIDs.count)
                if badge.id != ProfileBadge.none.id {
                    statChip(icon: badge.symbol, text: badge.localizedName)
                }
                if monetization.freezeCount > 0 {
                    statChip(icon: "snowflake",
                             text: language.t("panels.freeze", "\(monetization.freezeCount)"))
                }
                Spacer()
            }
            if store.myGuessID != nil {
                ShareCardButton(
                    theme: theme,
                    data: store.guessShareCard,
                    text: store.guessShareText)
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
                    Text("\(country.flag)  \(country.localizedName)")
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
                Text(language.t(country == nil ? "panels.pick" : "panels.change"))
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
    @EnvironmentObject private var language: LanguageManager
    let theme: Theme
    var onVote: (() -> Void)? = nil

    var body: some View {
        SectionCard(theme: theme, title: language.t("panels.feedTitle"),
                    subtitle: language.t("panels.feedSubtitle")) {
            if store.feed.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.raised")
                            .foregroundColor(theme.orange)
                        Text(language.t("panels.feedEmptyTitle"))
                            .font(TypeStyle.heading(15))
                            .foregroundColor(theme.text)
                    }
                    Text(language.t("panels.feedEmptyBody"))
                        .font(TypeStyle.body(13.5))
                        .foregroundColor(theme.muted)
                    if store.myVoteID == nil, let onVote {
                        Button(action: onVote) {
                            Text(language.t("panels.feedEmptyCTA"))
                                .font(TypeStyle.heading(14))
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(theme.orange)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(store.feed.prefix(8).enumerated()), id: \.element.id) { index, item in
                    let from = store.country(item.fromCountryID)
                    HStack(spacing: 8) {
                        Circle().fill(theme.orange).frame(width: 6, height: 6)
                        Text(from.map { language.t("panels.someoneFrom", $0.flag, $0.localizedName) }
                             ?? language.t("panels.someone"))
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
        if seconds < 60 { return language.t("panels.agoSeconds", "\(seconds)") }
        return language.t("panels.agoMinutes", "\(seconds / 60)")
    }
}

struct GraveyardPanel: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var language: LanguageManager
    let theme: Theme
    let onSelect: (Country) -> Void
    var onVote: (() -> Void)? = nil

    var body: some View {
        SectionCard(theme: theme, title: language.t("panels.graveyardTitle"),
                    subtitle: store.eliminatedIDs.isEmpty
                        ? language.t("panels.graveyardEmptySub")
                        : language.t("panels.graveyardSub", "\(store.eliminatedIDs.count)", "\(store.countriesLeft)")) {
            if store.eliminatedIDs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "globe")
                            .foregroundColor(theme.lime)
                        Text(language.t("panels.graveyardEmptyTitle"))
                            .font(TypeStyle.heading(15))
                            .foregroundColor(theme.text)
                    }
                    Text(language.t("panels.graveyardEmptyBody",
                                    "\(store.countriesLeft)", store.countdownText))
                        .font(TypeStyle.body(13.5))
                        .foregroundColor(theme.muted)
                    if store.myVoteID == nil, let onVote {
                        Button(action: onVote) {
                            Text(language.t("panels.graveyardCTA"))
                                .font(TypeStyle.heading(14))
                                .foregroundColor(theme.limeText)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(theme.lime)
                                .clipShape(Capsule())
                        }
                    }
                }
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
                                    Text(country.localizedName)
                                        .font(TypeStyle.body(12, weight: .bold))
                                        .foregroundColor(theme.text)
                                        .lineLimit(1)
                                    Text(language.t("panels.dayOut", "\(reveal.day)"))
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
