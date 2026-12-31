import SwiftUI
import UIKit

// MARK: - Share card
//
// A rendered image card (dark stage, lime/orange — the app's look) so a
// reveal travels as a picture, not just a line of text. Rendered locally
// with ImageRenderer; nothing leaves the device until the user shares it.

struct ShareCardData: Equatable {
    let kicker: String
    let flag: String
    let headline: String
    let subline: String
    let countriesLeft: Int
    let streak: Int
    let day: Int
    /// Lime for survived/guess, orange for eliminated.
    let isPositive: Bool
    let grayscaleFlag: Bool

    var signature: String {
        "\(kicker)|\(flag)|\(headline)|\(countriesLeft)|\(streak)|\(day)|\(isPositive)"
    }
}

extension GameStore {
    /// Card for yesterday's reveal: the eliminated country, or everyone
    /// surviving a zero-vote day.
    var revealShareCard: ShareCardData {
        if let reveal = yesterdayReveal, let out = country(reveal.eliminatedID) {
            return ShareCardData(
                kicker: L10n.t("share.eliminatedKicker", "\(reveal.day)"),
                flag: out.flag,
                headline: L10n.t("share.eliminatedHeadline", out.localizedName),
                subline: L10n.t("share.cardSub"),
                countriesLeft: countriesLeft, streak: streak, day: today,
                isPositive: false, grayscaleFlag: true)
        }
        if let reveal = yesterdayReveal {
            return ShareCardData(
                kicker: L10n.t("share.nobodyKicker", "\(reveal.day)"),
                flag: "🌍",
                headline: L10n.t("share.nobodyHeadline"),
                subline: L10n.t("share.cardSub"),
                countriesLeft: countriesLeft, streak: streak, day: today,
                isPositive: true, grayscaleFlag: false)
        }
        return standingShareCard
    }

    /// Card for the player's home country: survived the last reveal, or
    /// was voted out. Falls back to the standing card with no home pick.
    var defendShareCard: ShareCardData {
        guard let home = homeCountry else { return standingShareCard }
        if let outDay = eliminationDay(of: home) {
            return ShareCardData(
                kicker: L10n.t("share.eliminatedKicker", "\(outDay)"),
                flag: home.flag,
                headline: L10n.t("share.eliminatedHeadline", home.localizedName),
                subline: L10n.t("share.cardSub"),
                countriesLeft: countriesLeft, streak: streak, day: today,
                isPositive: false, grayscaleFlag: true)
        }
        let survivedDay = yesterdayReveal?.day ?? today
        return ShareCardData(
            kicker: L10n.t("share.survivedKicker", "\(survivedDay)"),
            flag: home.flag,
            headline: L10n.t("share.survivedHeadline", home.localizedName),
            subline: L10n.t("share.cardSub"),
            countriesLeft: countriesLeft, streak: streak, day: today,
            isPositive: true, grayscaleFlag: false)
    }

    var guessShareCard: ShareCardData {
        guard let guess = country(myGuessID) else { return revealShareCard }
        return ShareCardData(
            kicker: L10n.t("share.guessKicker", "\(today)"),
            flag: guess.flag,
            headline: L10n.t("share.guessHeadline", guess.localizedName),
            subline: L10n.t("share.cardSub"),
            countriesLeft: countriesLeft, streak: streak, day: today,
            isPositive: true, grayscaleFlag: false)
    }

    var standingShareCard: ShareCardData {
        ShareCardData(
            kicker: L10n.t("share.standingKicker"),
            flag: homeCountry?.flag ?? "🌍",
            headline: L10n.t("share.standingHeadline", "\(countriesLeft)"),
            subline: L10n.t("share.cardSub"),
            countriesLeft: countriesLeft, streak: streak, day: today,
            isPositive: true, grayscaleFlag: false)
    }
}

struct ShareCardView: View {
    let data: ShareCardData

    private let bg = Color(hex: 0x0A0A12)
    private let surface = Color(hex: 0x14141F)
    private let text = Color(hex: 0xF2F1FA)
    private let muted = Color(hex: 0x9A97B0)
    private let lime = Color(hex: 0xC6F135)
    private let orange = Color(hex: 0xFF5A26)

    var body: some View {
        let accent = data.isPositive ? lime : orange
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(accent).frame(width: 10, height: 10)
                Text(data.kicker)
                    .font(TypeStyle.heading(19))
                    .foregroundColor(accent)
                Spacer()
                Text("ONE COUNTRY LEFT")
                    .font(TypeStyle.heading(17))
                    .foregroundColor(muted)
            }
            Spacer(minLength: 24)
            Text(data.flag)
                .font(.system(size: 150))
                .grayscale(data.grayscaleFlag ? 1 : 0)
                .opacity(data.grayscaleFlag ? 0.6 : 1)
            Text(data.headline)
                .font(TypeStyle.display(58))
                .foregroundColor(text)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(.top, 10)
            Text(data.subline)
                .font(TypeStyle.body(21, weight: .medium))
                .foregroundColor(muted)
                .padding(.top, 10)
            Spacer(minLength: 24)
            HStack(spacing: 12) {
                stat(value: "\(data.countriesLeft)", label: L10n.t("share.cardLeft"))
                stat(value: "\(data.streak)", label: L10n.t("share.cardStreak"))
                stat(value: "\(data.day)", label: L10n.t("share.cardDay"))
            }
            HStack(spacing: 8) {
                Image(systemName: "target")
                    .font(.system(size: 18, weight: .bold))
                Text(L10n.t("share.cardFooter"))
                    .font(TypeStyle.heading(21))
            }
            .foregroundColor(Color(hex: 0x141A05))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(lime)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .padding(.top, 18)
        }
        .padding(44)
        .frame(width: 540, height: 675, alignment: .leading)
        .background(bg)
    }

    private func stat(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(TypeStyle.display(34))
                .foregroundColor(text)
            Text(label)
                .font(TypeStyle.heading(15))
                .foregroundColor(muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
    }
}

/// Primary share action: the rendered card image, with the plain-text
/// share kept beside it. Falls back to text until the render lands.
struct ShareCardButton: View {
    @EnvironmentObject private var language: LanguageManager
    let theme: Theme
    let data: ShareCardData
    let text: String
    var prominent: Bool = false

    @State private var rendered: UIImage?

    var body: some View {
        HStack(spacing: 10) {
            if let rendered {
                ShareLink(
                    item: Image(uiImage: rendered),
                    preview: SharePreview(
                        L10n.t("share.previewTitle"),
                        image: Image(uiImage: rendered))
                ) { label }
            } else {
                ShareLink(item: text) { label }
            }
            ShareLink(item: text) {
                Text(language.t("share.textButton"))
                    .font(TypeStyle.body(13.5, weight: .bold))
                    .foregroundColor(theme.muted)
                    .padding(.horizontal, 12)
                    .padding(.vertical, prominent ? 15 : 8)
                    .background(theme.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            }
        }
        .task(id: data.signature) {
            rendered = await renderCard()
        }
    }

    private var label: some View {
        HStack(spacing: 8) {
            Image(systemName: "square.and.arrow.up")
            Text(language.t("share.cardButton"))
                .font(prominent ? TypeStyle.heading(16)
                      : TypeStyle.body(13.5, weight: .bold))
        }
        .foregroundColor(prominent ? theme.limeText : theme.orange)
        .frame(maxWidth: prominent ? .infinity : nil)
        .padding(.horizontal, prominent ? 0 : 2)
        .padding(.vertical, prominent ? 15 : 8)
        .background(prominent ? theme.lime : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    @MainActor
    private func renderCard() -> UIImage? {
        let renderer = ImageRenderer(
            content: ShareCardView(data: data)
                .environment(\.layoutDirection, L10n.current.layoutDirection))
        renderer.scale = 2 // 540x675 pt -> 1080x1350 px
        return renderer.uiImage
    }
}

// MARK: - Defend your country banner

struct DefendBanner: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var language: LanguageManager
    let theme: Theme
    let onPickHome: () -> Void

    var body: some View {
        if let home = store.homeCountry {
            let outDay = store.eliminationDay(of: home)
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: outDay == nil ? "shield.fill" : "shield.slash.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(outDay == nil ? theme.lime : theme.orange)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(headline(home: home, outDay: outDay))
                        .font(TypeStyle.heading(18))
                        .foregroundColor(theme.text)
                    Text(bodyText(outDay: outDay))
                        .font(TypeStyle.body(13))
                        .foregroundColor(theme.muted)
                    ShareCardButton(
                        theme: theme,
                        data: store.defendShareCard,
                        text: store.revealShareText)
                        .padding(.top, 4)
                }
                Spacer()
                Button(language.t("defend.change"), action: onPickHome)
                    .font(TypeStyle.body(12.5, weight: .bold))
                    .foregroundColor(theme.muted)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .stroke(outDay == nil ? theme.lime.opacity(0.55) : theme.border, lineWidth: 1))
        } else {
            HStack(spacing: 12) {
                Image(systemName: "shield")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(theme.lime)
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.t("defend.title"))
                        .font(TypeStyle.heading(17))
                        .foregroundColor(theme.text)
                    Text(language.t("defend.promptBody"))
                        .font(TypeStyle.body(12.5))
                        .foregroundColor(theme.muted)
                }
                Spacer()
                Button(action: onPickHome) {
                    Text(language.t("defend.pick"))
                        .font(TypeStyle.heading(14))
                        .foregroundColor(theme.limeText)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(theme.lime)
                        .clipShape(Capsule())
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .stroke(theme.border, lineWidth: 1))
        }
    }

    private func headline(home: Country, outDay: Int?) -> String {
        if let outDay {
            return language.t("defend.out", home.flag, home.localizedName, "\(outDay)")
        }
        if let reveal = store.yesterdayReveal {
            return language.t("defend.survived", home.flag, home.localizedName, "\(reveal.day)")
        }
        return language.t("defend.standing", home.flag, home.localizedName)
    }

    private func bodyText(outDay: Int?) -> String {
        if outDay != nil {
            return language.t("defend.outBody", "\(store.countriesLeft)")
        }
        if store.yesterdayReveal != nil {
            return language.t("defend.survivedBody", "\(store.countriesLeft)")
        }
        return language.t("defend.standingBody", "\(store.countriesLeft)", store.countdownText)
    }
}

// MARK: - Blitz (next season, info only)

/// Honest placeholder: Blitz is planned for the next season. The current
/// season is untouched — this card promises no date and changes no rules.
struct BlitzInfoCard: View {
    @EnvironmentObject private var language: LanguageManager
    let theme: Theme

    var body: some View {
        SectionCard(theme: theme, title: language.t("blitz.title")) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(theme.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Text(language.t("blitz.body"))
                        .font(TypeStyle.body(13.5))
                        .foregroundColor(theme.muted)
                    ForEach(["blitz.stage1", "blitz.stage2", "blitz.stage3"], id: \.self) { key in
                        HStack(spacing: 7) {
                            Image(systemName: "bolt.fill").font(.system(size: 10))
                                .foregroundColor(theme.orange)
                            Text(language.t(key))
                                .font(TypeStyle.body(12.5, weight: .semibold))
                                .foregroundColor(theme.text)
                        }
                    }
                    Text(language.t("blitz.fair"))
                        .font(TypeStyle.body(12))
                        .foregroundColor(theme.muted)
                    Text(language.t("blitz.note"))
                        .font(TypeStyle.body(12.5, weight: .semibold))
                        .foregroundColor(theme.text)
                }
                Spacer()
            }
        }
    }
}

// MARK: - Fast onboarding
//
// First open only: defend a country, vote, guess — three picks, then the
// notification ask (after the guess, when the reveal means something).
// Every step is skippable; nothing here blocks guest play.

struct OnboardingView: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var language: LanguageManager
    let theme: Theme

    @State private var step = 0 // 0 home, 1 vote, 2 guess, 3 done
    @State private var picker: PickerMode?

    private var suggestedHome: Country? {
        guard let region = Locale.current.region?.identifier else { return nil }
        return store.country(region)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.t("onboard.kicker"))
                    .font(TypeStyle.heading(13))
                    .foregroundColor(theme.lime)
                Spacer()
                if step < 3 {
                    Text(language.t("onboard.step", "\(step + 1)"))
                        .font(TypeStyle.body(12.5, weight: .bold))
                        .foregroundColor(theme.muted)
                    Button(language.t("onboard.skip")) { finish() }
                        .font(TypeStyle.body(12.5, weight: .bold))
                        .foregroundColor(theme.muted)
                        .padding(.leading, 14)
                }
            }
            progressDots.padding(.top, 14)

            Group {
                switch step {
                case 0: homeStep
                case 1: voteStep
                case 2: guessStep
                default: doneStep
                }
            }
            .padding(.top, 28)

            Spacer()
            if step < 3 {
                Text(language.t("onboard.fast"))
                    .font(TypeStyle.body(12.5, weight: .semibold))
                    .foregroundColor(theme.muted)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(22)
        .frame(maxWidth: 560, maxHeight: .infinity, alignment: .leading)
        .frame(maxWidth: .infinity)
        .background(theme.bg)
        .sheet(item: $picker) { mode in
            CountryPickerSheet(theme: theme, mode: mode) { country in
                switch mode {
                case .home:
                    store.setHomeCountry(country)
                    step = 1
                case .vote:
                    store.vote(for: country)
                    step = 2
                case .guess:
                    store.guess(country)
                    step = 3
                case .search:
                    break
                }
            }
            .environmentObject(store)
            .environmentObject(language)
            .environment(\.layoutDirection, language.lang.layoutDirection)
        }
    }

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(index <= min(step, 2) ? theme.lime : theme.surface2)
                    .frame(width: index == min(step, 2) ? 26 : 12, height: 6)
            }
        }
    }

    // MARK: Steps

    private var homeStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "shield.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundColor(theme.lime)
            Text(language.t("onboard.homeTitle"))
                .font(TypeStyle.display(34))
                .foregroundColor(theme.text)
            Text(language.t("onboard.homeBody"))
                .font(TypeStyle.body(15))
                .foregroundColor(theme.muted)
            if let suggested = suggestedHome, !store.isEliminated(suggested) {
                primaryButton(
                    title: language.t("onboard.defendCountry",
                                      suggested.flag, suggested.localizedName),
                    color: theme.lime, textColor: theme.limeText
                ) {
                    store.setHomeCountry(suggested)
                    step = 1
                }
                .padding(.top, 8)
            }
            secondaryButton(title: language.t("onboard.chooseAnother")) {
                picker = .home
            }
            quietButton(title: language.t("onboard.noHome")) { step = 1 }
        }
    }

    private var voteStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundColor(theme.orange)
            Text(language.t("onboard.voteTitle"))
                .font(TypeStyle.display(34))
                .foregroundColor(theme.text)
            Text(language.t("onboard.voteBody"))
                .font(TypeStyle.body(15))
                .foregroundColor(theme.muted)
            if let home = store.homeCountry {
                Text(language.t("defend.yours") + ": \(home.flag) \(home.localizedName)")
                    .font(TypeStyle.body(13.5, weight: .bold))
                    .foregroundColor(theme.lime)
            }
            primaryButton(
                title: language.t("onboard.voteButton"),
                color: theme.orange, textColor: .white
            ) { picker = .vote }
                .padding(.top, 8)
            quietButton(title: language.t("onboard.skipStep")) { step = 2 }
        }
    }

    private var guessStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "target")
                .font(.system(size: 40, weight: .semibold))
                .foregroundColor(theme.lime)
            Text(language.t("onboard.guessTitle"))
                .font(TypeStyle.display(34))
                .foregroundColor(theme.text)
            Text(language.t("onboard.guessBody"))
                .font(TypeStyle.body(15))
                .foregroundColor(theme.muted)
            primaryButton(
                title: language.t("onboard.guessButton"),
                color: theme.lime, textColor: theme.limeText
            ) { picker = .guess }
                .padding(.top, 8)
            quietButton(title: language.t("onboard.skipStep")) { step = 3 }
        }
    }

    private var doneStep: some View {
        let picksDone = store.myVoteID != nil && store.myGuessID != nil
        return VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundColor(theme.lime)
            Text(language.t("onboard.doneTitle"))
                .font(TypeStyle.display(34))
                .foregroundColor(theme.text)
            if let vote = store.country(store.myVoteID) {
                pickLine(label: language.t("panels.votingOut"), country: vote)
            }
            if let guess = store.country(store.myGuessID) {
                pickLine(label: language.t("panels.guessing"), country: guess)
            }
            Text(language.t(picksDone ? "onboard.doneBody" : "onboard.doneBodyPartial"))
                .font(TypeStyle.body(15))
                .foregroundColor(theme.muted)
            if !store.notificationsOn {
                primaryButton(
                    title: language.t("onboard.alertsButton"),
                    color: theme.lime, textColor: theme.limeText
                ) {
                    NotificationManager.setEnabled(true) { granted in
                        store.notificationsOn = granted
                        finish()
                    }
                }
                .padding(.top, 8)
                quietButton(title: language.t("onboard.noAlerts")) { finish() }
            } else {
                primaryButton(
                    title: language.t("onboard.startPlaying"),
                    color: theme.lime, textColor: theme.limeText
                ) { finish() }
                    .padding(.top, 8)
            }
        }
    }

    private func pickLine(label: String, country: Country) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(TypeStyle.heading(12))
                .foregroundColor(theme.muted)
            Text("\(country.flag) \(country.localizedName)")
                .font(TypeStyle.heading(17))
                .foregroundColor(theme.text)
        }
    }

    // MARK: Buttons

    private func primaryButton(title: String, color: Color, textColor: Color,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(TypeStyle.heading(17))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundColor(textColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(color)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func secondaryButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(TypeStyle.heading(16))
                .foregroundColor(theme.text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .stroke(theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func quietButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(TypeStyle.body(14, weight: .semibold))
                .foregroundColor(theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    private func finish() {
        store.completeOnboarding()
    }
}

// MARK: - Reveal share / notification prompt
/// Shown once per reveal day on Home: share the result card while it is
/// fresh, and opt into reveal alerts in context. Dismissal is per-day
/// and local; it never blocks play and invents no activity.
struct RevealPromptCard: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var language: LanguageManager
    let theme: Theme
    @AppStorage("ocl.revealPromptDismissedDay") private var dismissedDay = -1

    var body: some View {
        if let reveal = store.yesterdayReveal, dismissedDay != reveal.day {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "megaphone.fill")
                        .foregroundColor(theme.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(language.t("revealPrompt.title"))
                            .font(TypeStyle.heading(17)).foregroundColor(theme.text)
                        Text(language.t("revealPrompt.body"))
                            .font(TypeStyle.body(12.5)).foregroundColor(theme.muted)
                    }
                    Spacer()
                    Button { dismissedDay = reveal.day } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundColor(theme.muted).padding(7)
                            .background(theme.surface2).clipShape(Circle())
                    }
                    .accessibilityLabel(language.t("revealPrompt.dismiss"))
                }
                ShareCardButton(theme: theme, data: store.revealShareCard,
                                text: store.revealShareText, prominent: true)
                if !store.notificationsOn {
                    Button {
                        NotificationManager.setEnabled(true) { granted in
                            store.notificationsOn = granted
                            if granted { dismissedDay = reveal.day }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "bell.fill")
                            Text(language.t("revealPrompt.alerts"))
                                .font(TypeStyle.heading(15))
                        }
                        .foregroundColor(theme.text)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(theme.surface2)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                            .stroke(theme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .stroke(theme.orange.opacity(0.55), lineWidth: 1))
        }
    }
}
