import Foundation
import SwiftUI

/// In-app localization (next-version work): English + Arabic string table
/// in code, following the same pattern as the other apps. Default is the
/// iPhone language — an Arabic phone gets Arabic + RTL on first launch —
/// with a manual override in the Account sheet. Country names come from
/// `Locale` (localized region names), so all 196 are translated for free.
///
/// Placeholders are `%@` only; callers pass pre-formatted strings.
/// A literal percent sign in a formatted string is written `%%`.
enum AppLanguage: String {
    case en
    case ar

    var layoutDirection: LayoutDirection {
        self == .ar ? .rightToLeft : .leftToRight
    }

    var locale: Locale {
        Locale(identifier: self == .ar ? "ar" : "en")
    }
}

enum LanguagePref: String, CaseIterable, Identifiable {
    case system
    case arabic
    case english

    var id: String { rawValue }

    var resolved: AppLanguage {
        switch self {
        case .arabic: return .ar
        case .english: return .en
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("ar") ? .ar : .en
        }
    }
}

final class LanguageManager: ObservableObject {
    static let defaultsKey = "ocl.languagePref"

    @Published var pref: LanguagePref {
        didSet {
            UserDefaults.standard.set(pref.rawValue, forKey: Self.defaultsKey)
            // Re-schedule the daily reveal alert so its text follows.
            NotificationManager.refreshLanguage()
        }
    }

    init() {
        let raw = UserDefaults.standard.string(forKey: Self.defaultsKey)
        pref = raw.flatMap(LanguagePref.init(rawValue:)) ?? .system
    }

    var lang: AppLanguage { pref.resolved }

    func t(_ key: String, _ args: String...) -> String {
        L10n.string(key, lang: lang, args: args)
    }
}

/// Static lookup for non-view code (auth/shop messages, share text,
/// notifications, cosmetic names). Reads the same preference the
/// LanguageManager persists, so it always agrees with the UI.
enum L10n {
    static var current: AppLanguage {
        let raw = UserDefaults.standard.string(forKey: LanguageManager.defaultsKey)
        let pref = raw.flatMap(LanguagePref.init(rawValue:)) ?? .system
        return pref.resolved
    }

    static func t(_ key: String, _ args: String...) -> String {
        string(key, lang: current, args: args)
    }

    static func string(_ key: String, lang: AppLanguage, args: [String]) -> String {
        let table = lang == .ar ? ar : en
        guard let raw = table[key] ?? en[key] else { return key }
        guard !args.isEmpty else { return raw }
        return String(format: raw, locale: lang.locale, arguments: args)
    }

    // MARK: - English

    static let en: [String: String] = [
        "common.close": "Close",
        "common.cancel": "Cancel",
        "common.ok": "OK",
        "common.shop": "Shop",
        "common.pro": "Pro",
        "common.account": "Account",
        "common.signIn": "Sign in",
        "common.seasonPass": "Season 1 Pass",
        "common.mapSkinsPack": "Map skins pack",
        "common.badgesPack": "Badges pack",
        "language.title": "Language",
        "language.subtitle": "Follows your iPhone language unless you pick one here.",
        "language.system": "System",
        "language.arabic": "العربية",
        "language.english": "English",

        "home.yesterdayReveal": "Yesterday's reveal",
        "home.revealSubtitle": "Day %@ · %@ votes · %@%% guessed right",
        "home.nobodyVoted": "Nobody voted, so nobody went out. All %@ countries are still standing.",
        "home.shareReveal": "Share the reveal",
        "home.loadFailTitle": "Country data could not be loaded",
        "home.loadFailBody": "The map data bundled with the app is missing or damaged. Reinstalling the app should fix it.",
        "home.titleLine1": "ONE COUNTRY",
        "home.titleLine2": "LEFT",
        "home.online": "%@ online",
        "home.tagline": "196 countries. Everyone votes one out every day. Last one standing wins.",
        "home.offlineCached": "Offline — showing the last known world",
        "home.offlinePreview": "Offline — preview world, votes not counted yet",
        "home.statDay": "Day",
        "home.statLeft": "Left",
        "home.statVotesToday": "Votes today",
        "home.statRevealIn": "Reveal in",
        "home.winner": "%@ %@ wins Season 1",
        "home.youCalled": "You called %@ %@",
        "home.tapChangeGuess": "Tap to change tonight's guess · streak %@",
        "home.guessTitle": "Guess who goes tonight",
        "home.guessSubtitle": "Call the elimination, build your streak",
        "home.mapLive": "Live map · tap a country",
        "home.mapTap": "Map · tap a country",
        "home.votedOutOnDay": "Voted out on day %@",
        "home.yourVoteSecret": "Your vote today, secret until reveal",
        "home.stillStanding": "Still standing · %@ left",
        "home.voted": "Voted",
        "home.voteOut": "Vote out",
        "home.guessed": "Guessed",
        "home.guessIt": "Guess it",
        "home.search196": "Search 196 countries",
        "home.alertsOn": "Reveal alerts on",
        "home.alerts": "Reveal alerts",
        "home.footerSeason": "Season 1 · reveal every day at 00:00 UTC",
        "home.footerSecret": "Votes and guesses stay secret until the reveal. One country a day — until one country is left.",

        "panels.out": "Out",
        "panels.picksTitle": "Your picks today",
        "panels.picksSubtitle": "Secret until the 00:00 UTC reveal. Change them any time before then.",
        "panels.votingOut": "Voting out",
        "panels.noVote": "No vote yet — tap a country on the map",
        "panels.guessing": "Guessing goes tonight",
        "panels.noGuess": "No guess yet — call tonight's elimination",
        "panels.streak": "Streak %@",
        "panels.best": "Best %@",
        "panels.called": "%@/%@ called",
        "panels.freeze": "Freeze %@",
        "panels.pick": "Pick",
        "panels.change": "Change",
        "panels.feedTitle": "Live votes",
        "panels.feedSubtitle": "Who they voted for stays secret until the reveal.",
        "panels.feedEmpty": "No votes yet today. Be the first.",
        "panels.someoneFrom": "%@ Someone from %@ voted",
        "panels.someone": "Someone voted",
        "panels.agoSeconds": "%@s",
        "panels.agoMinutes": "%@m",
        "panels.graveyardTitle": "The graveyard",
        "panels.graveyardEmptySub": "Nobody is out yet. The first reveal lands at 00:00 UTC.",
        "panels.graveyardSub": "%@ out · %@ still standing",
        "panels.graveyardAll": "All 196 countries are still on the map.",
        "panels.dayOut": "Day %@ · out",

        "picker.voteTitle": "Vote a country out",
        "picker.guessTitle": "Who goes tonight?",
        "picker.searchTitle": "Find a country",
        "picker.voteSubtitle": "Secret until the 00:00 UTC reveal. One vote a day — change it any time before then.",
        "picker.guessSubtitle": "Call tonight's elimination to build your streak. Change it any time before the reveal.",
        "picker.searchSubtitle": "Jump to any of the 196 countries on the map.",
        "picker.searchPlaceholder": "Search countries",
        "picker.noMatch": "No country matches “%@”.",
        "picker.outOnDay": "Out on day %@",
        "picker.yourGuess": "Your guess",
        "picker.yourVote": "Your vote",

        "reveal.day": "Day %@ reveal",
        "reveal.isOut": "%@ is out",
        "reveal.stats": "%@ secret votes · %@%% guessed right · %@ countries left",
        "reveal.calledStreak": "You called it — streak %@",
        "reveal.top5": "Top 5 voted out",
        "reveal.makePicks": "Make today's picks",
        "reveal.nobodyOut": "Nobody went out",
        "reveal.nobodyBody": "No votes were cast, so every country survives. All %@ are still standing — make today count.",
        "reveal.noneYet": "No reveal yet — the first country goes at 00:00 UTC.",

        "shop.footer": "Purchases are handled by Apple. Subscriptions renew automatically until cancelled in Settings. Nothing here changes voting: one vote and one guess per day for everyone.",
        "shop.proSubtitle": "No banner or interstitial ads, full reveal history with vote breakdowns, one streak freeze each month, and the Midnight Gold map.",
        "shop.proActive": "Pro is active",
        "shop.monthly": "Monthly",
        "shop.yearly": "Yearly",
        "shop.freezeTitle": "Streak freezes: %@",
        "shop.freezeBody": "A freeze saves your streak once when a guess misses. It never adds a vote or a guess.",
        "shop.watchAd": "Watch ad",
        "shop.removeAds": "Remove Ads",
        "shop.removeAdsSubtitle": "One payment, no banner or interstitial ads forever. Rewarded ads stay optional.",
        "shop.adsRemoved": "Ads removed",
        "shop.seasonSubtitle": "Rewards as countries fall. Cosmetic only.",
        "shop.milestoneOut": "%@ out",
        "shop.outSoFar": "%@ countries out so far this season.",
        "shop.seasonOwned": "Season 1 Pass owned",
        "shop.cosmetics": "Cosmetics",
        "shop.cosmeticsSubtitle": "Map skins and profile badges. Looks only.",
        "shop.mapSkin": "Map skin",
        "shop.profileBadge": "Profile badge",
        "shop.unlocked": "Unlocked",
        "shop.inUse": "In use",
        "shop.use": "Use",
        "shop.preview": "Preview",
        "shop.recordTitle": "Your record",
        "shop.recordSubPro": "Every reveal this season, with the vote breakdown.",
        "shop.recordSubFree": "Full reveal history and vote breakdowns are part of Pro.",
        "shop.recordStreak": "Streak",
        "shop.recordBest": "Best",
        "shop.recordCalled": "Called",
        "shop.recordAccuracy": "Accuracy",
        "shop.noReveals": "No reveals yet this season.",
        "shop.proBody": "Pro shows each day's top five, vote shares, and how many players guessed right.",
        "shop.revealTitle": "Day %@ · %@ out · %@ votes",
        "shop.revealNobody": "Day %@ · nobody out",
        "shop.restore": "Restore purchases",
        "shop.msgProductsFailed": "Products could not be loaded. Check your connection and try again.",
        "shop.msgNotAvailable": "This item is not available yet. Try again in a moment.",
        "shop.msgDone": "Done. Thanks for supporting the season.",
        "shop.msgNotVerified": "Purchase could not be verified.",
        "shop.msgPending": "Purchase is pending approval.",
        "shop.msgFailed": "Purchase failed. You have not been charged.",
        "shop.msgNoneToRestore": "No previous purchases found for this Apple Account.",
        "shop.msgRestored": "Purchases restored.",
        "shop.msgRestoreFailed": "Restore failed. Try again in a moment.",
        "shop.priceMonth": "%@/month",
        "shop.priceYear": "%@/year",

        "reward.seasonTitle": "Season 1 title",
        "reward.seasonBadge": "Season 1 profile badge",
        "reward.shareFrame": "Season 1 share card frame",
        "reward.emberSkin": "Ember map skin",
        "reward.halfway": "Halfway title",
        "reward.finalStretch": "Final stretch title",
        "reward.lastCountry": "Last country title",

        "unlock.included": "Included",
        "skin.classic": "Classic",
        "skin.arctic": "Arctic",
        "skin.desert": "Desert",
        "skin.ultraviolet": "Ultraviolet",
        "skin.midnight-gold": "Midnight Gold",
        "skin.ember": "Ember",
        "badge.none": "No badge",
        "badge.survivor": "Survivor",
        "badge.sharpshooter": "Sharpshooter",
        "badge.globetrotter": "Globetrotter",
        "badge.gold": "Gold ring",
        "badge.season-one": "Season 1",

        "account.footer": "An account never changes voting: one vote and one guess per day for everyone, signed in or not.",
        "account.deleteTitle": "Delete your account?",
        "account.delete": "Delete account",
        "account.deleteBody": "This removes your account, its sign-ins, and the votes and guesses linked to it. This cannot be undone. You can keep playing as a guest.",
        "account.deviceLinked": "This device is linked to your account.",
        "account.linkedDeviceOne": "%@ linked device",
        "account.linkedDevices": "%@ linked devices",
        "account.signOut": "Sign out",
        "account.signedInWith": "Signed in with %@",
        "account.providerEmail": "Email",
        "account.signedIn": "Signed in",
        "account.guestTitle": "Playing as a guest",
        "account.guestSubtitle": "No account needed. Sign in only if you want your picks and streak kept when you reinstall or change phones.",
        "account.guestCarry": "Your current picks carry over when you sign in on this device.",
        "account.continueGoogle": "Continue with Google",
        "account.createWithEmail": "Create account with email",
        "account.signInWithEmail": "Sign in with email",
        "account.email": "Email",
        "account.password": "Password",
        "account.working": "Working…",
        "account.create": "Create account",
        "account.alreadyHave": "Already have an account? Sign in",
        "account.newHere": "New here? Create an account",

        "auth.invalidCredentials": "Email or password is incorrect.",
        "auth.emailRegistered": "That email already has an account. Sign in instead.",
        "auth.invalidEmailPassword": "Enter a valid email and a password of at least 8 characters.",
        "auth.rateLimited": "Too many attempts. Wait a minute and try again.",
        "auth.googleNotSetup": "Google sign-in is not set up yet.",
        "auth.sessionExpired": "Your session expired. Sign in again.",
        "auth.failed": "Sign-in failed. Try again in a moment.",
        "auth.network": "Could not reach the server. Check your connection.",
        "auth.appleFailed": "Apple sign-in failed. Try again.",
        "auth.googleFailed": "Google sign-in failed. Try again.",

        "share.noReveal": "One Country Left — one country voted out every day. %@ still standing.",
        "share.nobody": "Day %@ reveal: nobody voted, nobody went out. All %@ countries still standing on One Country Left.",
        "share.out": "Day %@ reveal: %@ %@ is OUT of One Country Left. ",
        "share.standing": "%@ countries still standing. ",
        "share.streak": "My correct-guess streak: %@. ",
        "share.whoGoes": "Who goes tonight?",
        "share.guess": "My Day %@ guess on One Country Left: %@ %@ goes tonight. Reveal at 00:00 UTC — %@ to go.",

        "notif.title": "Tonight's country is out",
        "notif.body": "The daily reveal just landed. See who got voted out — and make today's picks.",

        "home.seasonLive": "Season 1 live",

        "defend.title": "Defend your country",
        "defend.promptBody": "Pick the country you are rooting for. Every day we tell you whether it survived.",
        "defend.pick": "Pick my country",
        "defend.change": "Change",
        "defend.yours": "Your country",
        "defend.survived": "%@ %@ survived Day %@",
        "defend.survivedBody": "%@ countries left. Defend it tonight — vote a rival out.",
        "defend.out": "%@ %@ was voted out on Day %@",
        "defend.outBody": "%@ countries are still standing. Your guess streak can still run.",
        "defend.standing": "%@ %@ is still standing",
        "defend.standingBody": "%@ countries left · reveal in %@. Keep it alive — vote a rival out.",
        "defend.settingTitle": "Your country",
        "defend.settingBody": "The country you are defending. It never changes your vote or guess — it is who you are rooting for.",
        "defend.none": "No country picked yet",

        "onboard.kicker": "ONE COUNTRY LEFT",
        "onboard.step": "Step %@ of 3",
        "onboard.skip": "Skip",
        "onboard.fast": "Three quick picks — under 30 seconds.",
        "onboard.homeTitle": "Which country are you defending?",
        "onboard.homeBody": "196 countries. One voted out every day. Pick yours — then help it be the last one standing.",
        "onboard.defendCountry": "Defend %@ %@",
        "onboard.chooseAnother": "Choose another country",
        "onboard.noHome": "Just watch for now",
        "onboard.voteTitle": "Vote one country out",
        "onboard.voteBody": "Your vote is secret until tonight's reveal. One vote a day — change it any time before then.",
        "onboard.voteButton": "Pick a country to vote out",
        "onboard.guessTitle": "Now guess who goes tonight",
        "onboard.guessBody": "A separate call from your vote. Guess right to build your streak.",
        "onboard.guessButton": "Make my guess",
        "onboard.skipStep": "Skip this step",
        "onboard.doneTitle": "You are in.",
        "onboard.doneBody": "Your vote and guess are set for today. The reveal lands at 00:00 UTC — want a nudge when it drops?",
        "onboard.doneBodyPartial": "Today's picks can be changed any time before the reveal at 00:00 UTC. Want a nudge when it drops?",
        "onboard.alertsButton": "Alert me at the reveal",
        "onboard.noAlerts": "Not now",
        "onboard.startPlaying": "Start playing",

        "share.cardButton": "Share card",
        "share.textButton": "Text",
        "share.previewTitle": "One Country Left",
        "share.survivedKicker": "DAY %@ · SURVIVED",
        "share.survivedHeadline": "%@ survived",
        "share.eliminatedKicker": "DAY %@ · VOTED OUT",
        "share.eliminatedHeadline": "%@ is out",
        "share.guessKicker": "DAY %@ · MY GUESS",
        "share.guessHeadline": "%@ goes tonight",
        "share.standingKicker": "SEASON 1",
        "share.standingHeadline": "%@ countries left",
        "share.nobodyKicker": "DAY %@ · NOBODY OUT",
        "share.nobodyHeadline": "Everyone survived",
        "share.cardSub": "One country voted out every day. Last one standing wins.",
        "share.cardLeft": "LEFT",
        "share.cardStreak": "STREAK",
        "share.cardDay": "DAY",
        "share.cardFooter": "Who goes tonight?",

        "panels.feedEmptyTitle": "Quiet so far today",
        "panels.feedEmptyBody": "No votes yet — the feed starts with the first one. Yours could be it.",
        "panels.feedEmptyCTA": "Cast today's vote",
        "panels.graveyardEmptyTitle": "Everyone is still standing",
        "panels.graveyardEmptyBody": "All %@ countries are on the map. The next country out is decided at the reveal — in %@.",
        "panels.graveyardCTA": "Vote one out",

        "blitz.title": "Next season: Blitz",
        "blitz.body": "Season 1 stays the long game — one country out a day, nothing resets. Blitz is planned for the next season: a shorter season with more countries falling at each reveal, so a winner lands in weeks, not months.",
        "blitz.note": "Planned, not live yet. Your Season 1 picks and streak are untouched.",

        "picker.homeTitle": "Your country",
        "picker.homeSubtitle": "Pick the country you are defending. Change it any time — it never changes your vote or guess.",
        "picker.yourHome": "Your country",
    ]

    // MARK: - العربية

    static let ar: [String: String] = [
        "common.close": "إغلاق",
        "common.cancel": "إلغاء",
        "common.ok": "حسناً",
        "common.shop": "المتجر",
        "common.pro": "Pro",
        "common.account": "الحساب",
        "common.signIn": "تسجيل الدخول",
        "common.seasonPass": "بطاقة الموسم 1",
        "common.mapSkinsPack": "حزمة أشكال الخريطة",
        "common.badgesPack": "حزمة الشارات",
        "language.title": "اللغة",
        "language.subtitle": "تتبع لغة الآيفون ما لم تختر لغة هنا.",
        "language.system": "النظام",
        "language.arabic": "العربية",
        "language.english": "English",

        "home.yesterdayReveal": "نتيجة الأمس",
        "home.revealSubtitle": "اليوم %@ · %@ صوت · %@%% خمّنوا صح",
        "home.nobodyVoted": "لم يصوّت أحد، فلم يخرج أحد. ما زالت الدول الـ%@ كلها صامدة.",
        "home.shareReveal": "شارك النتيجة",
        "home.loadFailTitle": "تعذّر تحميل بيانات الدول",
        "home.loadFailBody": "بيانات الخريطة المدمجة في التطبيق مفقودة أو تالفة. إعادة تثبيت التطبيق يجب أن تصلح المشكلة.",
        "home.titleLine1": "دولة واحدة",
        "home.titleLine2": "فقط",
        "home.online": "%@ متصل الآن",
        "home.tagline": "196 دولة. الجميع يصوّت لإخراج دولة كل يوم. آخر دولة صامدة تفوز.",
        "home.offlineCached": "غير متصل — نعرض آخر عالم معروف",
        "home.offlinePreview": "غير متصل — عالم تجريبي، الأصوات لا تُحسب بعد",
        "home.statDay": "اليوم",
        "home.statLeft": "المتبقية",
        "home.statVotesToday": "أصوات اليوم",
        "home.statRevealIn": "النتيجة بعد",
        "home.winner": "%@ %@ تفوز بالموسم 1",
        "home.youCalled": "خمّنت %@ %@",
        "home.tapChangeGuess": "اضغط لتغيير تخمين الليلة · السلسلة %@",
        "home.guessTitle": "خمّن من يخرج الليلة",
        "home.guessSubtitle": "توقّع الإقصاء وابنِ سلسلتك",
        "home.mapLive": "خريطة مباشرة · اضغط دولة",
        "home.mapTap": "الخريطة · اضغط دولة",
        "home.votedOutOnDay": "أُخرجت بالتصويت في اليوم %@",
        "home.yourVoteSecret": "صوتك اليوم، سري حتى النتيجة",
        "home.stillStanding": "ما زالت صامدة · تبقّى %@",
        "home.voted": "صوّتت",
        "home.voteOut": "صوّت للإخراج",
        "home.guessed": "خمّنت",
        "home.guessIt": "خمّنها",
        "home.search196": "ابحث في 196 دولة",
        "home.alertsOn": "تنبيهات النتيجة مفعّلة",
        "home.alerts": "تنبيهات النتيجة",
        "home.footerSeason": "الموسم 1 · النتيجة كل يوم عند 00:00 UTC",
        "home.footerSecret": "تبقى الأصوات والتخمينات سرية حتى النتيجة. دولة واحدة كل يوم — حتى تبقى دولة واحدة.",

        "panels.out": "خرجت",
        "panels.picksTitle": "اختياراتك اليوم",
        "panels.picksSubtitle": "سرية حتى نتيجة 00:00 UTC. غيّرها في أي وقت قبل ذلك.",
        "panels.votingOut": "تصوّت لإخراج",
        "panels.noVote": "لا صوت بعد — اضغط دولة على الخريطة",
        "panels.guessing": "تخمّن أنها تخرج الليلة",
        "panels.noGuess": "لا تخمين بعد — توقّع إقصاء الليلة",
        "panels.streak": "السلسلة %@",
        "panels.best": "الأفضل %@",
        "panels.called": "%@/%@ صح",
        "panels.freeze": "تجميد %@",
        "panels.pick": "اختر",
        "panels.change": "غيّر",
        "panels.feedTitle": "الأصوات المباشرة",
        "panels.feedSubtitle": "من صوّتوا له يبقى سرياً حتى النتيجة.",
        "panels.feedEmpty": "لا أصوات اليوم بعد. كن الأول.",
        "panels.someoneFrom": "%@ شخص من %@ صوّت",
        "panels.someone": "شخص صوّت",
        "panels.agoSeconds": "%@ ث",
        "panels.agoMinutes": "%@ د",
        "panels.graveyardTitle": "المقبرة",
        "panels.graveyardEmptySub": "لم يخرج أحد بعد. أول نتيجة عند 00:00 UTC.",
        "panels.graveyardSub": "%@ خرجت · %@ ما زالت صامدة",
        "panels.graveyardAll": "الدول الـ196 كلها ما زالت على الخريطة.",
        "panels.dayOut": "اليوم %@ · خرجت",

        "picker.voteTitle": "صوّت لإخراج دولة",
        "picker.guessTitle": "من يخرج الليلة؟",
        "picker.searchTitle": "ابحث عن دولة",
        "picker.voteSubtitle": "سرّي حتى نتيجة 00:00 UTC. صوت واحد في اليوم — غيّره في أي وقت قبل ذلك.",
        "picker.guessSubtitle": "توقّع إقصاء الليلة لبناء سلسلتك. غيّره في أي وقت قبل النتيجة.",
        "picker.searchSubtitle": "انتقل إلى أي من الدول الـ196 على الخريطة.",
        "picker.searchPlaceholder": "ابحث عن دولة",
        "picker.noMatch": "لا دولة تطابق «%@».",
        "picker.outOnDay": "خرجت في اليوم %@",
        "picker.yourGuess": "تخمينك",
        "picker.yourVote": "صوتك",

        "reveal.day": "نتيجة اليوم %@",
        "reveal.isOut": "%@ خرجت",
        "reveal.stats": "%@ صوت سرّي · %@%% خمّنوا صح · تبقّى %@ دولة",
        "reveal.calledStreak": "أصبت — السلسلة %@",
        "reveal.top5": "أعلى 5 بالتصويت للإخراج",
        "reveal.makePicks": "اختر اختيارات اليوم",
        "reveal.nobodyOut": "لم يخرج أحد",
        "reveal.nobodyBody": "لم تُدلَ أي أصوات، فنجت كل دولة. ما زالت الدول الـ%@ كلها صامدة — اجعل اليوم يُحسب.",
        "reveal.noneYet": "لا نتيجة بعد — أول دولة تخرج عند 00:00 UTC.",

        "shop.footer": "المشتريات تتم عبر Apple. تتجدد الاشتراكات تلقائياً حتى تُلغى من الإعدادات. لا شيء هنا يغيّر التصويت: صوت واحد وتخمين واحد في اليوم للجميع.",
        "shop.proSubtitle": "بدون إعلانات بانر أو بينية، سجل النتائج الكامل مع تفاصيل الأصوات، تجميد سلسلة واحد كل شهر، وخريطة ذهب منتصف الليل.",
        "shop.proActive": "Pro مفعّل",
        "shop.monthly": "شهري",
        "shop.yearly": "سنوي",
        "shop.freezeTitle": "تجميدات السلسلة: %@",
        "shop.freezeBody": "التجميد ينقذ سلسلتك مرة واحدة عندما يخطئ تخمين. لا يضيف أبداً صوتاً أو تخميناً.",
        "shop.watchAd": "شاهد إعلاناً",
        "shop.removeAds": "إزالة الإعلانات",
        "shop.removeAdsSubtitle": "دفعة واحدة، بدون إعلانات بانر أو بينية للأبد. الإعلانات بمكافأة تبقى اختيارية.",
        "shop.adsRemoved": "أُزيلت الإعلانات",
        "shop.seasonSubtitle": "مكافآت كلما سقطت دول. شكلية فقط.",
        "shop.milestoneOut": "%@ خرجت",
        "shop.outSoFar": "%@ دولة خرجت حتى الآن هذا الموسم.",
        "shop.seasonOwned": "بطاقة الموسم 1 مملوكة",
        "shop.cosmetics": "المظاهر",
        "shop.cosmeticsSubtitle": "أشكال خريطة وشارات ملف شخصي. مظهر فقط.",
        "shop.mapSkin": "شكل الخريطة",
        "shop.profileBadge": "شارة الملف الشخصي",
        "shop.unlocked": "مفتوح",
        "shop.inUse": "قيد الاستخدام",
        "shop.use": "استخدم",
        "shop.preview": "معاينة",
        "shop.recordTitle": "سجلّك",
        "shop.recordSubPro": "كل نتيجة هذا الموسم، مع تفاصيل الأصوات.",
        "shop.recordSubFree": "سجل النتائج الكامل وتفاصيل الأصوات جزء من Pro.",
        "shop.recordStreak": "السلسلة",
        "shop.recordBest": "الأفضل",
        "shop.recordCalled": "أصبت",
        "shop.recordAccuracy": "الدقة",
        "shop.noReveals": "لا نتائج بعد هذا الموسم.",
        "shop.proBody": "يعرض Pro أعلى خمسة كل يوم، وحصص الأصوات، وكم لاعباً خمّن صح.",
        "shop.revealTitle": "اليوم %@ · %@ خرجت · %@ صوت",
        "shop.revealNobody": "اليوم %@ · لم يخرج أحد",
        "shop.restore": "استعادة المشتريات",
        "shop.msgProductsFailed": "تعذّر تحميل المنتجات. تحقق من اتصالك وحاول مجدداً.",
        "shop.msgNotAvailable": "هذا العنصر غير متاح بعد. حاول بعد لحظة.",
        "shop.msgDone": "تم. شكراً لدعمك الموسم.",
        "shop.msgNotVerified": "تعذّر التحقق من الشراء.",
        "shop.msgPending": "الشراء بانتظار الموافقة.",
        "shop.msgFailed": "فشل الشراء. لم يُخصم منك شيء.",
        "shop.msgNoneToRestore": "لا مشتريات سابقة لهذا الحساب في Apple.",
        "shop.msgRestored": "استُعيدت المشتريات.",
        "shop.msgRestoreFailed": "فشلت الاستعادة. حاول بعد لحظة.",
        "shop.priceMonth": "%@/شهر",
        "shop.priceYear": "%@/سنة",

        "reward.seasonTitle": "لقب الموسم 1",
        "reward.seasonBadge": "شارة الملف الشخصي للموسم 1",
        "reward.shareFrame": "إطار بطاقة مشاركة الموسم 1",
        "reward.emberSkin": "شكل خريطة الجمر",
        "reward.halfway": "لقب منتصف الطريق",
        "reward.finalStretch": "لقب المرحلة الأخيرة",
        "reward.lastCountry": "لقب الدولة الأخيرة",

        "unlock.included": "مضمّن",
        "skin.classic": "كلاسيكي",
        "skin.arctic": "قطبي",
        "skin.desert": "صحراوي",
        "skin.ultraviolet": "بنفسجي",
        "skin.midnight-gold": "ذهب منتصف الليل",
        "skin.ember": "جمر",
        "badge.none": "بدون شارة",
        "badge.survivor": "الناجي",
        "badge.sharpshooter": "القنّاص",
        "badge.globetrotter": "رحّالة العالم",
        "badge.gold": "حلقة ذهبية",
        "badge.season-one": "الموسم 1",

        "account.footer": "الحساب لا يغيّر التصويت أبداً: صوت واحد وتخمين واحد في اليوم للجميع، مسجّلاً أم لا.",
        "account.deleteTitle": "حذف حسابك؟",
        "account.delete": "حذف الحساب",
        "account.deleteBody": "هذا يزيل حسابك وتسجيلات دخوله والأصوات والتخمينات المرتبطة به. لا يمكن التراجع. يمكنك متابعة اللعب كضيف.",
        "account.deviceLinked": "هذا الجهاز مرتبط بحسابك.",
        "account.linkedDeviceOne": "%@ جهاز مرتبط",
        "account.linkedDevices": "%@ أجهزة مرتبطة",
        "account.signOut": "تسجيل الخروج",
        "account.signedInWith": "مسجّل الدخول عبر %@",
        "account.providerEmail": "البريد الإلكتروني",
        "account.signedIn": "مسجّل الدخول",
        "account.guestTitle": "تلعب كضيف",
        "account.guestSubtitle": "لا حاجة لحساب. سجّل الدخول فقط إذا أردت حفظ اختياراتك وسلسلتك عند إعادة التثبيت أو تغيير الهاتف.",
        "account.guestCarry": "اختياراتك الحالية تنتقل معك عند تسجيل الدخول على هذا الجهاز.",
        "account.continueGoogle": "المتابعة عبر Google",
        "account.createWithEmail": "إنشاء حساب بالبريد الإلكتروني",
        "account.signInWithEmail": "تسجيل الدخول بالبريد الإلكتروني",
        "account.email": "البريد الإلكتروني",
        "account.password": "كلمة المرور",
        "account.working": "جارٍ العمل…",
        "account.create": "إنشاء حساب",
        "account.alreadyHave": "لديك حساب؟ سجّل الدخول",
        "account.newHere": "جديد هنا؟ أنشئ حساباً",

        "auth.invalidCredentials": "البريد الإلكتروني أو كلمة المرور غير صحيحة.",
        "auth.emailRegistered": "هذا البريد لديه حساب بالفعل. سجّل الدخول بدلاً من ذلك.",
        "auth.invalidEmailPassword": "أدخل بريداً صحيحاً وكلمة مرور من 8 أحرف على الأقل.",
        "auth.rateLimited": "محاولات كثيرة جداً. انتظر دقيقة وحاول مجدداً.",
        "auth.googleNotSetup": "تسجيل الدخول عبر Google غير مُعدّ بعد.",
        "auth.sessionExpired": "انتهت جلستك. سجّل الدخول مجدداً.",
        "auth.failed": "فشل تسجيل الدخول. حاول بعد لحظة.",
        "auth.network": "تعذّر الوصول إلى الخادم. تحقق من اتصالك.",
        "auth.appleFailed": "فشل تسجيل الدخول عبر Apple. حاول مجدداً.",
        "auth.googleFailed": "فشل تسجيل الدخول عبر Google. حاول مجدداً.",

        "share.noReveal": "دولة واحدة فقط — دولة تُخرج بالتصويت كل يوم. تبقّى %@ صامدة.",
        "share.nobody": "نتيجة اليوم %@: لم يصوّت أحد، ولم يخرج أحد. ما زالت الدول الـ%@ كلها صامدة في دولة واحدة فقط.",
        "share.out": "نتيجة اليوم %@: %@ %@ خرجت من دولة واحدة فقط. ",
        "share.standing": "تبقّى %@ دولة صامدة. ",
        "share.streak": "سلسلة تخميناتي الصحيحة: %@. ",
        "share.whoGoes": "من يخرج الليلة؟",
        "share.guess": "تخميني لليوم %@ في دولة واحدة فقط: %@ %@ تخرج الليلة. النتيجة عند 00:00 UTC — تبقّى %@.",

        "notif.title": "دولة الليلة خرجت",
        "notif.body": "وصلت نتيجة اليوم. انظر من أُخرج بالتصويت — واختر اختيارات اليوم.",

        "home.seasonLive": "الموسم 1 مباشر",

        "defend.title": "دافع عن بلدك",
        "defend.promptBody": "اختر البلد الذي تشجّعه. كل يوم نخبرك هل نجا أم لا.",
        "defend.pick": "اختر بلدي",
        "defend.change": "غيّر",
        "defend.yours": "بلدك",
        "defend.survived": "%@ %@ نجت في اليوم %@",
        "defend.survivedBody": "تبقّى %@ دولة. دافع عنها الليلة — صوّت لإخراج منافس.",
        "defend.out": "%@ %@ أُخرجت بالتصويت في اليوم %@",
        "defend.outBody": "ما زالت %@ دولة صامدة. سلسلة تخميناتك يمكن أن تستمر.",
        "defend.standing": "%@ %@ ما زالت صامدة",
        "defend.standingBody": "تبقّى %@ دولة · النتيجة بعد %@. أبقِها حيّة — صوّت لإخراج منافس.",
        "defend.settingTitle": "بلدك",
        "defend.settingBody": "البلد الذي تدافع عنه. لا يغيّر أبداً صوتك أو تخمينك — هو من تشجّعه.",
        "defend.none": "لم تختر بلداً بعد",

        "onboard.kicker": "دولة واحدة فقط",
        "onboard.step": "الخطوة %@ من 3",
        "onboard.skip": "تخطَّ",
        "onboard.fast": "ثلاثة اختيارات سريعة — أقل من 30 ثانية.",
        "onboard.homeTitle": "عن أي بلد تدافع؟",
        "onboard.homeBody": "196 دولة. واحدة تُخرج بالتصويت كل يوم. اختر بلدك — وساعده ليكون آخر الصامدين.",
        "onboard.defendCountry": "دافع عن %@ %@",
        "onboard.chooseAnother": "اختر بلداً آخر",
        "onboard.noHome": "سأشاهد فقط الآن",
        "onboard.voteTitle": "صوّت لإخراج دولة",
        "onboard.voteBody": "صوتك سرّي حتى نتيجة الليلة. صوت واحد في اليوم — غيّره في أي وقت قبل ذلك.",
        "onboard.voteButton": "اختر دولة للتصويت لإخراجها",
        "onboard.guessTitle": "الآن خمّن من يخرج الليلة",
        "onboard.guessBody": "توقّع منفصل عن صوتك. خمّن صح لبناء سلسلتك.",
        "onboard.guessButton": "خمّن الآن",
        "onboard.skipStep": "تخطَّ هذه الخطوة",
        "onboard.doneTitle": "أنت داخل اللعبة.",
        "onboard.doneBody": "صوتك وتخمينك جاهزان لليوم. النتيجة عند 00:00 UTC — تريد تنبيهاً عند صدورها؟",
        "onboard.doneBodyPartial": "يمكنك تغيير اختيارات اليوم في أي وقت قبل نتيجة 00:00 UTC. تريد تنبيهاً عند صدورها؟",
        "onboard.alertsButton": "نبّهني عند النتيجة",
        "onboard.noAlerts": "ليس الآن",
        "onboard.startPlaying": "ابدأ اللعب",

        "share.cardButton": "شارك البطاقة",
        "share.textButton": "نص",
        "share.previewTitle": "دولة واحدة فقط",
        "share.survivedKicker": "اليوم %@ · نجت",
        "share.survivedHeadline": "%@ نجت",
        "share.eliminatedKicker": "اليوم %@ · أُخرجت",
        "share.eliminatedHeadline": "%@ خرجت",
        "share.guessKicker": "اليوم %@ · تخميني",
        "share.guessHeadline": "%@ تخرج الليلة",
        "share.standingKicker": "الموسم 1",
        "share.standingHeadline": "تبقّى %@ دولة",
        "share.nobodyKicker": "اليوم %@ · لم يخرج أحد",
        "share.nobodyHeadline": "الكل نجا",
        "share.cardSub": "دولة تُخرج بالتصويت كل يوم. آخر دولة صامدة تفوز.",
        "share.cardLeft": "المتبقية",
        "share.cardStreak": "السلسلة",
        "share.cardDay": "اليوم",
        "share.cardFooter": "من يخرج الليلة؟",

        "panels.feedEmptyTitle": "هادئ حتى الآن اليوم",
        "panels.feedEmptyBody": "لا أصوات بعد — تبدأ القائمة بأول صوت. قد يكون صوتك.",
        "panels.feedEmptyCTA": "صوّت اليوم",
        "panels.graveyardEmptyTitle": "الكل ما زال صامداً",
        "panels.graveyardEmptyBody": "الدول الـ%@ كلها على الخريطة. الدولة التالية تُحسم عند النتيجة — بعد %@.",
        "panels.graveyardCTA": "صوّت لإخراج دولة",

        "blitz.title": "الموسم القادم: Blitz",
        "blitz.body": "الموسم 1 يبقى اللعبة الطويلة — دولة تخرج كل يوم، ولا شيء يُصفَّر. Blitz مخطط للموسم القادم: موسم أقصر تسقط فيه دول أكثر عند كل نتيجة، فيظهر فائز خلال أسابيع لا أشهر.",
        "blitz.note": "مخطط له، ليس مباشراً بعد. اختياراتك وسلسلتك في الموسم 1 لا تتأثر.",

        "picker.homeTitle": "بلدك",
        "picker.homeSubtitle": "اختر البلد الذي تدافع عنه. غيّره في أي وقت — لا يغيّر أبداً صوتك أو تخمينك.",
        "picker.yourHome": "بلدك",
    ]
}

extension Country {
    /// Localized country name via Locale region names (Arabic on an
    /// Arabic phone); falls back to the bundled English name.
    var localizedName: String {
        L10n.current.locale.localizedString(forRegionCode: id) ?? name
    }
}
