import SwiftUI

@main
struct OneCountryLeftApp: App {
    @StateObject private var store = GameStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .preferredColorScheme(store.isDark ? .dark : .light)
        }
    }
}
