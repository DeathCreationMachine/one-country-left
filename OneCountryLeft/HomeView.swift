import SwiftUI
import Combine

struct HomeView: View {
    @EnvironmentObject private var store: GameStore
    @State private var selected: Country?
    @State private var picker: PickerMode?

    private var theme: Theme { Theme(dark: store.isDark) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                statsRow
                guessCTA
                mapCard
                actionRow
                YourPicksPanel(
                    theme: theme,
                    onPickVote: { picker = .vote },
                    onPickGuess: { picker = .guess })
                if let reveal = store.yesterdayReveal {
                    SectionCard(
                        theme: theme,
                        title: "Yesterday's reveal",
                        subtitle: "Day \(reveal.day) · \(groupedNumber(reveal.totalVotes)) votes · \(reveal.guessCorrectPercent)% guessed right") {
                        if reveal.eliminatedID == nil {
                            Text("Nobody voted, so nobody went out. All \(store.countriesLeft) countries are still standing — today counts double.")
                                .font(TypeStyle.body(14, weight: .semibold))
                                .foregroundColor(theme.muted)
                        } else {
                            VoteBars(theme: theme, reveal: reveal)
                        }
                        ShareLink(item: store.revealShareText) {
                            HStack(spacing: 6) {
                                Image(systemName: "square.and.arrow.up")
                                Text("Share the reveal")
                                    .font(TypeStyle.body(13.5, weight: .bold))
                            }
                            .foregroundColor(theme.orange)
                        }
                    }
                }
                LiveFeedPanel(theme: theme)
                GraveyardPanel(theme: theme) { country in
                    selected = country
                }
                footer
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(theme.bg)
        .refreshable { await store.refreshRemote() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            store.tick()
        }
        .sheet(item: $picker) { mode in
            CountryPickerSheet(theme: theme, mode: mode) { country in
                switch mode {
                case .vote:
                    store.vote(for: country)
                    selected = country
                case .guess:
                    store.guess(country)
                    selected = country
                case .search:
                    selected = country
                }
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $store.showReveal) {
            RevealSheet(theme: theme)
                .environmentObject(store)
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("ONE COUNTRY")
                        .font(TypeStyle.display(40))
                        .foregroundColor(theme.text)
                    HStack(spacing: 8) {
                        Text("LEFT")
                            .font(TypeStyle.display(40))
                            .foregroundColor(theme.lime)
                        Text("🌍")
                            .font(.system(size: 30))
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle().fill(theme.lime).frame(width: 8, height: 8)
                        Text("\(groupedNumber(store.onlineCount)) online")
                            .font(TypeStyle.body(12.5, weight: .bold))
                            .foregroundColor(theme.text)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(theme.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(theme.border, lineWidth: 1))

                    Button {
                        store.isDark.toggle()
                    } label: {
                        Image(systemName: store.isDark ? "sun.max.fill" : "moon.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(theme.text)
                            .padding(9)
                            .background(theme.surface)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(theme.border, lineWidth: 1))
                    }
                }
            }
            Text("196 countries. Everyone votes one out every day. Last one standing wins.")
                .font(TypeStyle.body(14.5, weight: .medium))
                .foregroundColor(theme.muted)
            if store.isOffline {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.slash").font(.system(size: 11, weight: .bold))
                    Text(store.source == .cached
                         ? "Offline — showing the last known world"
                         : "Offline — preview world, votes not counted yet")
                        .font(TypeStyle.body(12, weight: .bold))
                }
                .foregroundColor(theme.orange)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(theme.surface)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(theme.border, lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            statCard(label: "DAY", value: "\(store.today)", color: theme.text)
            statCard(label: "LEFT", value: "\(store.countriesLeft)", color: theme.text)
            statCard(label: "VOTES TODAY", value: groupedNumber(store.votesToday), color: theme.text)
            statCard(label: "REVEAL IN", value: store.countdownText, color: theme.orange)
        }
    }

    private func statCard(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(TypeStyle.display(21))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(TypeStyle.heading(10.5))
                .foregroundColor(theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(theme.border, lineWidth: 1))
    }

    private var guessCTA: some View {
        Button {
            if !store.seasonOver { picker = .guess }
        } label: {
            HStack(spacing: 10) {
                Text("🎯").font(.system(size: 22))
                VStack(alignment: .leading, spacing: 1) {
                    if let winner = store.winner {
                        Text("\(winner.flag) \(winner.name.uppercased()) WINS SEASON 1")
                            .font(TypeStyle.display(21))
                    } else if let guess = store.country(store.myGuessID) {
                        Text("YOU CALLED \(guess.flag) \(guess.name.uppercased())")
                            .font(TypeStyle.display(21))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("Tap to change tonight's guess · streak \(store.streak) 🔥")
                            .font(TypeStyle.body(12.5, weight: .semibold))
                    } else {
                        Text("GUESS WHO GOES TONIGHT")
                            .font(TypeStyle.display(21))
                        Text("Call the elimination, build your streak")
                            .font(TypeStyle.body(12.5, weight: .semibold))
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .heavy))
            }
            .foregroundColor(theme.limeText)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.lime)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Map

    private var mapCard: some View {
        ZStack(alignment: .bottom) {
            WorldMapView(selected: $selected, theme: theme)
                .frame(height: 310)
            VStack {
                HStack {
                    HStack(spacing: 6) {
                        Circle().fill(theme.orange).frame(width: 7, height: 7)
                        Text(store.source == .live ? "LIVE MAP · TAP A COUNTRY" : "MAP · TAP A COUNTRY")
                            .font(TypeStyle.heading(11))
                            .foregroundColor(theme.text)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.surface.opacity(0.92))
                    .clipShape(Capsule())
                    Spacer()
                }
                Spacer()
            }
            .padding(10)

            if let country = selected {
                countryCard(country)
                    .padding(10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(theme.border, lineWidth: 1))
        .animation(.easeInOut(duration: 0.2), value: selected?.id)
    }

    private func countryCard(_ country: Country) -> some View {
        let isOut = store.isEliminated(country)
        return HStack(spacing: 12) {
            Text(country.flag)
                .font(.system(size: 38))
                .grayscale(isOut ? 1 : 0)
                .opacity(isOut ? 0.55 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(country.name)
                    .font(TypeStyle.heading(22))
                    .foregroundColor(theme.text)
                    .lineLimit(1)
                if isOut, let day = store.eliminationDay(of: country) {
                    Text("Voted out on Day \(day) 🪦")
                        .font(TypeStyle.body(12.5, weight: .semibold))
                        .foregroundColor(theme.orange)
                } else if store.myVoteID == country.id {
                    Text("Your vote today — secret until reveal 🤫")
                        .font(TypeStyle.body(12.5, weight: .semibold))
                        .foregroundColor(theme.muted)
                } else {
                    Text("Still standing · \(store.countriesLeft) left")
                        .font(TypeStyle.body(12.5, weight: .semibold))
                        .foregroundColor(theme.muted)
                }
            }
            Spacer()
            if !isOut && !store.seasonOver {
                VStack(spacing: 7) {
                    Button {
                        store.vote(for: country)
                    } label: {
                        Text(store.myVoteID == country.id ? "VOTED ✓" : "VOTE OUT")
                            .font(TypeStyle.heading(14))
                            .foregroundColor(.white)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(theme.orange)
                            .clipShape(Capsule())
                    }
                    Button {
                        store.guess(country)
                    } label: {
                        Text(store.myGuessID == country.id ? "GUESSED ✓" : "GUESS IT")
                            .font(TypeStyle.heading(14))
                            .foregroundColor(theme.limeText)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(theme.lime)
                            .clipShape(Capsule())
                    }
                }
            }
            Button {
                selected = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundColor(theme.muted)
                    .padding(7)
                    .background(theme.surface2)
                    .clipShape(Circle())
            }
        }
        .padding(14)
        .background(theme.surface.opacity(0.97))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(theme.border, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.25), radius: 14, y: 6)
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                picker = .search
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                    Text("Search 196 countries")
                        .font(TypeStyle.body(14, weight: .bold))
                    Spacer()
                }
                .foregroundColor(theme.muted)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(theme.border, lineWidth: 1))
            }
            Button {
                let turningOn = !store.notificationsOn
                NotificationManager.setEnabled(turningOn) { granted in
                    store.notificationsOn = granted
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: store.notificationsOn ? "bell.fill" : "bell")
                    Text(store.notificationsOn ? "Reveal alerts on" : "Reveal alerts")
                        .font(TypeStyle.body(14, weight: .bold))
                }
                .foregroundColor(store.notificationsOn ? theme.limeText : theme.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(store.notificationsOn ? theme.lime : theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(theme.border, lineWidth: 1))
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("SEASON 1 · REVEAL EVERY DAY AT 00:00 UTC")
                .font(TypeStyle.heading(12))
                .foregroundColor(theme.muted)
            Text("Votes and guesses stay secret until the reveal. One country a day — until one country is left.")
                .font(TypeStyle.body(12))
                .foregroundColor(theme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 6)
    }
}
