import SwiftUI
import Combine

struct HomeView: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var monetization: MonetizationManager
    @EnvironmentObject private var ads: AdsManager
    @EnvironmentObject private var auth: AuthManager
    @EnvironmentObject private var language: LanguageManager
    @State private var selected: Country?
    @State private var picker: PickerMode?
    @State private var showShop = false
    @State private var showAccount = false

    private var theme: Theme {
        Theme(dark: store.isDark,
              skin: monetization.effectiveSkin(
                eliminatedCount: store.eliminatedIDs.count))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                if CountryData.loadFailed {
                    loadFailureCard
                }
                statsRow
                DefendBanner(theme: theme) { picker = .home }
                RevealPromptCard(theme: theme)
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
                        title: language.t("home.yesterdayReveal"),
                        subtitle: language.t("home.revealSubtitle", "\(reveal.day)", groupedNumber(reveal.totalVotes), "\(reveal.guessCorrectPercent)")) {
                        if reveal.eliminatedID == nil {
                            Text(language.t("home.nobodyVoted", "\(store.countriesLeft)"))
                                .font(TypeStyle.body(14, weight: .semibold))
                                .foregroundColor(theme.muted)
                        } else {
                            VoteBars(theme: theme, reveal: reveal)
                        }
                        ShareCardButton(
                            theme: theme,
                            data: store.revealShareCard,
                            text: store.revealShareText)
                    }
                }
                LiveFeedPanel(theme: theme) { picker = .vote }
                GraveyardPanel(theme: theme, onSelect: { country in
                    selected = country
                }, onVote: { picker = .vote })
                BlitzInfoCard(theme: theme)
                footer
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(theme.bg)
        .safeAreaInset(edge: .bottom) {
            // Reserve banner height so ads never cover controls.
            if !monetization.adsRemoved {
                Color.clear.frame(height: 50)
            }
        }
        .onAppear {
            NotificationManager.clearBadge()
            ads.isPro = monetization.adsRemoved
            ads.showBannerIfNeeded()
        }
        .onChange(of: monetization.adsRemoved) { _, isPro in
            ads.isPro = isPro
            if !isPro { ads.showBannerIfNeeded() }
        }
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
                case .home:
                    store.setHomeCountry(country)
                }
            }
            .environmentObject(store)
            .environmentObject(language)
            .environment(\.layoutDirection, language.lang.layoutDirection)
        }
        .sheet(isPresented: $store.showReveal, onDismiss: {
            ads.maybeShowInterstitialAfterReveal()
        }) {
            RevealSheet(theme: theme)
                .environmentObject(store)
                .environmentObject(language)
                .environment(\.layoutDirection, language.lang.layoutDirection)
        }
        .sheet(isPresented: $showShop) {
            ShopSheet(theme: theme)
                .environmentObject(language)
                .environment(\.layoutDirection, language.lang.layoutDirection)
                .environmentObject(store)
                .environmentObject(monetization)
                .environmentObject(ads)
        }
        .fullScreenCover(isPresented: Binding(
            get: { !store.hasOnboarded },
            set: { _ in }
        )) {
            OnboardingView(theme: theme)
                .environmentObject(store)
                .environmentObject(language)
                .environment(\.layoutDirection, language.lang.layoutDirection)
        }
        .onChange(of: store.hasOnboarded) { _, onboarded in
            if onboarded { ads.start() }
        }
        .sheet(isPresented: $showAccount) {
            AccountSheet(theme: theme)
                .environmentObject(store)
                .environmentObject(auth)
                .environmentObject(language)
                .environment(\.layoutDirection, language.lang.layoutDirection)
        }
    }

    private var loadFailureCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundColor(theme.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(language.t("home.loadFailTitle"))
                    .font(TypeStyle.body(14, weight: .bold))
                    .foregroundColor(theme.text)
                Text(language.t("home.loadFailBody"))
                    .font(TypeStyle.body(12.5))
                    .foregroundColor(theme.muted)
            }
            Spacer()
        }
        .padding(16)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
            .stroke(theme.orange, lineWidth: 1))
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(language.t("home.titleLine1"))
                        .font(TypeStyle.display(40))
                        .foregroundColor(theme.text)
                    Text(language.t("home.titleLine2"))
                        .font(TypeStyle.display(40))
                        .foregroundColor(theme.lime)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle().fill(theme.lime).frame(width: 8, height: 8)
                        Text(store.source == .live && store.onlineCount > 2
                             ? language.t("home.online", groupedNumber(store.onlineCount))
                             : language.t("home.seasonLive"))
                            .font(TypeStyle.body(12.5, weight: .bold))
                            .foregroundColor(theme.text)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(theme.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(theme.border, lineWidth: 1))

                    HStack(spacing: 8) {
                        Button {
                            showShop = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "bag")
                                Text(language.t(monetization.isPro ? "common.pro" : "common.shop"))
                                    .font(TypeStyle.body(13, weight: .bold))
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            .foregroundColor(theme.text)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(theme.surface)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                        }
                        Button {
                            showAccount = true
                        } label: {
                            Image(systemName: auth.isSignedIn
                                  ? "person.crop.circle.fill"
                                  : "person.crop.circle")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(auth.isSignedIn ? theme.lime : theme.text)
                            .padding(9)
                            .background(theme.surface)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(theme.border, lineWidth: 1))
                        }
                        .accessibilityLabel(language.t(auth.isSignedIn ? "common.account" : "common.signIn"))
                        Button {
                            store.isDark.toggle()
                        } label: {
                            Image(systemName: store.isDark ? "sun.max" : "moon")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(theme.text)
                            .padding(9)
                            .background(theme.surface)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(theme.border, lineWidth: 1))
                        }
                    }
                }
            }
            Text(language.t("home.tagline"))
                .font(TypeStyle.body(14.5, weight: .medium))
                .foregroundColor(theme.muted)
            if store.isOffline {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.slash").font(.system(size: 11, weight: .bold))
                    Text(language.t(store.source == .cached
                         ? "home.offlineCached"
                         : "home.offlinePreview"))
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
            statCard(label: language.t("home.statDay"), value: "\(store.today)", color: theme.text)
            statCard(label: language.t("home.statLeft"), value: "\(store.countriesLeft)", color: theme.text)
            statCard(label: language.t("home.statVotesToday"), value: groupedNumber(store.votesToday), color: theme.text)
            statCard(label: language.t("home.statRevealIn"), value: store.countdownText, color: theme.orange)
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
        .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
            .stroke(theme.border, lineWidth: 1))
    }

    private var guessCTA: some View {
        Button {
            if !store.seasonOver { picker = .guess }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "target").font(.system(size: 22, weight: .semibold))
                VStack(alignment: .leading, spacing: 1) {
                    if let winner = store.winner {
                        Text(language.t("home.winner", winner.flag, winner.localizedName))
                            .font(TypeStyle.display(21))
                    } else if let guess = store.country(store.myGuessID) {
                        Text(language.t("home.youCalled", guess.flag, guess.localizedName))
                            .font(TypeStyle.display(21))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(language.t("home.tapChangeGuess", "\(store.streak)"))
                            .font(TypeStyle.body(12.5, weight: .semibold))
                    } else {
                        Text(language.t("home.guessTitle"))
                            .font(TypeStyle.display(21))
                        Text(language.t("home.guessSubtitle"))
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
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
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
                        Text(language.t(store.source == .live ? "home.mapLive" : "home.mapTap"))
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
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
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
                Text(country.localizedName)
                    .font(TypeStyle.heading(22))
                    .foregroundColor(theme.text)
                    .lineLimit(1)
                if store.homeCountryID == country.id && !isOut {
                    Text(language.t("defend.yours"))
                        .font(TypeStyle.body(12.5, weight: .bold))
                        .foregroundColor(theme.lime)
                } else if isOut, let day = store.eliminationDay(of: country) {
                    Text(language.t("home.votedOutOnDay", "\(day)"))
                        .font(TypeStyle.body(12.5, weight: .semibold))
                        .foregroundColor(theme.orange)
                } else if store.myVoteID == country.id {
                    Text(language.t("home.yourVoteSecret"))
                        .font(TypeStyle.body(12.5, weight: .semibold))
                        .foregroundColor(theme.muted)
                } else {
                    Text(language.t("home.stillStanding", "\(store.countriesLeft)"))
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
                        Text(language.t(store.myVoteID == country.id ? "home.voted" : "home.voteOut"))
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
                        Text(language.t(store.myGuessID == country.id ? "home.guessed" : "home.guessIt"))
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
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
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
                    Text(language.t("home.search196"))
                        .font(TypeStyle.body(14, weight: .bold))
                    Spacer()
                }
                .foregroundColor(theme.muted)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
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
                    Text(language.t(store.notificationsOn ? "home.alertsOn" : "home.alerts"))
                        .font(TypeStyle.body(14, weight: .bold))
                }
                .foregroundColor(store.notificationsOn ? theme.limeText : theme.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(store.notificationsOn ? theme.lime : theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .stroke(theme.border, lineWidth: 1))
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text(language.t("home.footerSeason"))
                .font(TypeStyle.heading(12))
                .foregroundColor(theme.muted)
            Text(language.t("home.footerSecret"))
                .font(TypeStyle.body(12))
                .foregroundColor(theme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 6)
    }
}
