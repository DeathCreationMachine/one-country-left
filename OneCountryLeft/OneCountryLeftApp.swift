import SwiftUI
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

@main
struct OneCountryLeftApp: App {
    @StateObject private var store = GameStore()
    @StateObject private var monetization = MonetizationManager()
    @StateObject private var ads = AdsManager()
    @StateObject private var auth = AuthManager()
    @StateObject private var language = LanguageManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(language)
                .environment(\.layoutDirection, language.lang.layoutDirection)
                .environmentObject(store)
                .environmentObject(monetization)
                .environmentObject(ads)
                .environmentObject(auth)
                .onOpenURL { url in
                    #if canImport(GoogleSignIn)
                    _ = GIDSignIn.sharedInstance.handle(url)
                    #endif
                }
                .preferredColorScheme(store.isDark ? .dark : .light)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        NotificationManager.clearBadge()
                        ads.isPro = monetization.adsRemoved
                        // ATT prompt, then Appodeal init (once) — but
                        // never over first-run onboarding; HomeView
                        // starts ads the moment onboarding finishes.
                        if store.hasOnboarded { ads.start() }
                    }
                }
        }
    }
}
