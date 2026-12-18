import SwiftUI

enum PickerMode: Identifiable {
    case vote
    case guess
    case search

    var id: String {
        switch self {
        case .vote: return "vote"
        case .guess: return "guess"
        case .search: return "search"
        }
    }

    var title: String {
        switch self {
        case .vote: return "Vote a country out"
        case .guess: return "Who goes tonight?"
        case .search: return "Find a country"
        }
    }

    var subtitle: String {
        switch self {
        case .vote: return "Secret until the 00:00 UTC reveal. One vote a day — change it any time before then."
        case .guess: return "Call tonight's elimination to build your streak. Change it any time before the reveal."
        case .search: return "Jump to any of the 196 countries on the map."
        }
    }
}

struct CountryPickerSheet: View {
    @EnvironmentObject private var store: GameStore
    @Environment(\.dismiss) private var dismiss
    let theme: Theme
    let mode: PickerMode
    let onSelect: (Country) -> Void

    @State private var query: String = ""

    private var results: [Country] {
        let base: [Country]
        switch mode {
        case .vote, .guess: base = store.aliveCountries
        case .search: base = store.countries
        }
        let trimmed = query.trimmingCharacters(in: .whitespaces).lowercased()
        if trimmed.isEmpty { return base }
        return base.filter {
            $0.name.lowercased().contains(trimmed) || $0.id.lowercased() == trimmed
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
                        TextField("Search countries", text: $query)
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
                            Text("No country matches “\(query)”.")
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
                    Button("Close") { dismiss() }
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
                    Text(country.name)
                        .font(TypeStyle.body(15.5, weight: .semibold))
                        .foregroundColor(isOut ? theme.muted : theme.text)
                    if isOut, let day = store.eliminationDay(of: country) {
                        Text("Out on day \(day)")
                            .font(TypeStyle.heading(10.5))
                            .foregroundColor(theme.orange)
                    }
                }
                Spacer()
                if isCurrent {
                    Text(mode == .guess ? "Your guess" : "Your vote")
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
        .disabled(isOut && mode != .search)
    }
}

struct RevealSheet: View {
    @EnvironmentObject private var store: GameStore
    let theme: Theme

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let reveal = store.yesterdayReveal,
                   let out = store.country(reveal.eliminatedID) {
                    VStack(spacing: 6) {
                        Text("Day \(reveal.day) reveal")
                            .font(TypeStyle.heading(14))
                            .foregroundColor(theme.orange)
                        Text(out.flag).font(.system(size: 76))
                        Text("\(out.name) is out")
                            .font(TypeStyle.display(38))
                            .foregroundColor(theme.text)
                            .multilineTextAlignment(.center)
                        Text("\(groupedNumber(reveal.totalVotes)) secret votes · \(reveal.guessCorrectPercent)% guessed right · \(store.countriesLeft) countries left")
                            .font(TypeStyle.body(13))
                            .foregroundColor(theme.muted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 24)

                    if store.streak > 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "flame.fill")
                            Text("You called it — streak \(store.streak)")
                                .font(TypeStyle.body(14, weight: .heavy))
                        }
                        .foregroundColor(theme.orange)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(theme.surface)
                        .clipShape(Capsule())
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Top 5 voted out")
                            .font(TypeStyle.heading(15))
                            .foregroundColor(theme.text)
                        VoteBars(theme: theme, reveal: reveal)
                    }
                    .padding(16)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .stroke(theme.border, lineWidth: 1))

                    ShareLink(item: store.revealShareText) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                            Text("Share the reveal")
                                .font(TypeStyle.heading(16))
                        }
                        .foregroundColor(theme.limeText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(theme.lime)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    }

                    Button {
                        store.markRevealSeen()
                    } label: {
                        Text("Make today's picks")
                            .font(TypeStyle.heading(16))
                            .foregroundColor(theme.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(theme.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    }
                } else if let reveal = store.yesterdayReveal {
                    VStack(spacing: 10) {
                        Text("Day \(reveal.day) reveal")
                            .font(TypeStyle.heading(14))
                            .foregroundColor(theme.orange)
                        Image(systemName: "globe").font(.system(size: 56, weight: .light)).foregroundColor(theme.muted)
                        Text("Nobody went out")
                            .font(TypeStyle.display(34))
                            .foregroundColor(theme.text)
                            .multilineTextAlignment(.center)
                        Text("No votes were cast, so every country survives. All \(store.countriesLeft) are still standing — make today count.")
                            .font(TypeStyle.body(14))
                            .foregroundColor(theme.muted)
                            .multilineTextAlignment(.center)
                        Button {
                            store.markRevealSeen()
                        } label: {
                            Text("Make today's picks")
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
                    Text("No reveal yet — the first country goes at 00:00 UTC.")
                        .font(TypeStyle.body(15))
                        .foregroundColor(theme.muted)
                        .padding(.top, 40)
                    Button("Close") { store.markRevealSeen() }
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
