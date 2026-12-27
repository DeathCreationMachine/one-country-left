import SwiftUI

enum PickerMode: Identifiable {
    case vote
    case guess
    case search
    case home

    var id: String {
        switch self {
        case .vote: return "vote"
        case .guess: return "guess"
        case .search: return "search"
        case .home: return "home"
        }
    }

    var title: String {
        switch self {
        case .vote: return L10n.t("picker.voteTitle")
        case .guess: return L10n.t("picker.guessTitle")
        case .search: return L10n.t("picker.searchTitle")
        case .home: return L10n.t("picker.homeTitle")
        }
    }

    var subtitle: String {
        switch self {
        case .vote: return L10n.t("picker.voteSubtitle")
        case .guess: return L10n.t("picker.guessSubtitle")
        case .search: return L10n.t("picker.searchSubtitle")
        case .home: return L10n.t("picker.homeSubtitle")
        }
    }
}

struct CountryPickerSheet: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss
    let theme: Theme
    let mode: PickerMode
    let onSelect: (Country) -> Void

    @State private var query: String = ""

    private var results: [Country] {
        let base: [Country]
        switch mode {
        case .vote, .guess: base = store.aliveCountries
        case .search, .home: base = store.countries
        }
        let trimmed = query.trimmingCharacters(in: .whitespaces).lowercased()
        if trimmed.isEmpty { return base }
        return base.filter {
            $0.name.lowercased().contains(trimmed)
                || $0.localizedName.lowercased().contains(trimmed)
                || $0.id.lowercased() == trimmed
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(mode.subtitle)
                        .font(TypeStyle.body(13))
                        .foregroundColor(theme.muted)
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(theme.muted)
                        TextField(language.t("picker.searchPlaceholder"), text: $query)
                            .font(TypeStyle.body(15))
                            .foregroundColor(theme.text)
                            .autocorrectionDisabled(true)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                        .stroke(theme.border, lineWidth: 1))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(results) { country in
                            row(country)
                            Divider().background(theme.border).padding(.leading, 58)
                        }
                        if results.isEmpty {
                            Text(language.t("picker.noMatch", query))
                                .font(TypeStyle.body(14))
                                .foregroundColor(theme.muted)
                                .padding(.top, 32)
                        }
                    }
                }
            }
            .background(theme.bg)
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.t("common.close")) { dismiss() }
                        .foregroundColor(theme.orange)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func row(_ country: Country) -> some View {
        let isOut = store.isEliminated(country)
        let isCurrent: Bool
        switch mode {
        case .vote: isCurrent = store.myVoteID == country.id
        case .guess: isCurrent = store.myGuessID == country.id
        case .search: isCurrent = false
        case .home: isCurrent = store.homeCountryID == country.id
        }
        return Button {
            onSelect(country)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Text(country.flag)
                    .font(.system(size: 24))
                    .grayscale(isOut ? 1 : 0)
                    .opacity(isOut ? 0.5 : 1)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(country.localizedName)
                            .font(TypeStyle.body(15.5, weight: .semibold))
                            .foregroundColor(isOut ? theme.muted : theme.text)
                        if store.homeCountryID == country.id && mode != .home {
                            Image(systemName: "shield.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(theme.lime)
                                .accessibilityLabel(language.t("defend.yours"))
                        }
                    }
                    if isOut, let day = store.eliminationDay(of: country) {
                        Text(language.t("picker.outOnDay", "\(day)"))
                            .font(TypeStyle.heading(10.5))
                            .foregroundColor(theme.orange)
                    }
                }
                Spacer()
                if isCurrent {
                    Text(language.t(mode == .guess ? "picker.yourGuess"
                                    : mode == .home ? "picker.yourHome" : "picker.yourVote"))
                        .font(TypeStyle.heading(11))
                        .foregroundColor(theme.limeText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(theme.lime)
                        .clipShape(Capsule())
                } else if !isOut {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(theme.muted)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isOut && mode != .search && mode != .home)
    }
}

struct RevealSheet: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var language: LanguageManager
    let theme: Theme

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let reveal = store.yesterdayReveal,
                   let out = store.country(reveal.eliminatedID) {
                    VStack(spacing: 6) {
                        Text(language.t("reveal.day", "\(reveal.day)"))
                            .font(TypeStyle.heading(14))
                            .foregroundColor(theme.orange)
                        Text(out.flag).font(.system(size: 76))
                        Text(language.t("reveal.isOut", out.localizedName))
                            .font(TypeStyle.display(38))
                            .foregroundColor(theme.text)
                            .multilineTextAlignment(.center)
                        Text(language.t("reveal.stats", groupedNumber(reveal.totalVotes), "\(reveal.guessCorrectPercent)", "\(store.countriesLeft)"))
                            .font(TypeStyle.body(13))
                            .foregroundColor(theme.muted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 24)

                    if store.streak > 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "flame.fill")
                            Text(language.t("reveal.calledStreak", "\(store.streak)"))
                                .font(TypeStyle.body(14, weight: .heavy))
                        }
                        .foregroundColor(theme.orange)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(theme.surface)
                        .clipShape(Capsule())
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text(language.t("reveal.top5"))
                            .font(TypeStyle.heading(15))
                            .foregroundColor(theme.text)
                        VoteBars(theme: theme, reveal: reveal)
                    }
                    .padding(16)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .stroke(theme.border, lineWidth: 1))

                    ShareCardButton(
                        theme: theme,
                        data: store.revealShareCard,
                        text: store.revealShareText,
                        prominent: true)

                    Button {
                        store.markRevealSeen()
                    } label: {
                        Text(language.t("reveal.makePicks"))
                            .font(TypeStyle.heading(16))
                            .foregroundColor(theme.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(theme.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    }
                } else if let reveal = store.yesterdayReveal {
                    VStack(spacing: 10) {
                        Text(language.t("reveal.day", "\(reveal.day)"))
                            .font(TypeStyle.heading(14))
                            .foregroundColor(theme.orange)
                        Image(systemName: "globe").font(.system(size: 56, weight: .light)).foregroundColor(theme.muted)
                        Text(language.t("reveal.nobodyOut"))
                            .font(TypeStyle.display(34))
                            .foregroundColor(theme.text)
                            .multilineTextAlignment(.center)
                        Text(language.t("reveal.nobodyBody", "\(store.countriesLeft)"))
                            .font(TypeStyle.body(14))
                            .foregroundColor(theme.muted)
                            .multilineTextAlignment(.center)
                        ShareCardButton(
                            theme: theme,
                            data: store.revealShareCard,
                            text: store.revealShareText,
                            prominent: true)
                        .padding(.top, 8)
                        Button {
                            store.markRevealSeen()
                        } label: {
                            Text(language.t("reveal.makePicks"))
                                .font(TypeStyle.heading(16))
                                .foregroundColor(theme.limeText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(theme.lime)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                        }
                        .padding(.top, 8)
                    }
                    .padding(.top, 24)
                } else {
                    Text(language.t("reveal.noneYet"))
                        .font(TypeStyle.body(15))
                        .foregroundColor(theme.muted)
                        .padding(.top, 40)
                    Button(language.t("common.close")) { store.markRevealSeen() }
                        .foregroundColor(theme.orange)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 28)
        }
        .background(theme.bg)
        .presentationDetents([.large])
        .interactiveDismissDisabled(false)
        .onDisappear { store.markRevealSeen() }
    }
}
