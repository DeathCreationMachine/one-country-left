import SwiftUI

@main
struct OneCountryLeftApp: App {
    @StateObject private var store = GameStore()
    @StateObject private var monetization = MonetizationManager()
    @StateObject private var ads = AdsManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .environmentObject(monetization)
                .environmentObject(ads)
                .preferredColorScheme(store.isDark ? .dark : .light)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        NotificationManager.clearBadge()
                        ads.isPro = monetization.isPro
                        // ATT prompt, then Appodeal init (once).
                        ads.start()
                    }
                }
        }
    }
}
