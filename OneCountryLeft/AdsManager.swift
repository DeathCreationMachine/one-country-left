import AppTrackingTransparency
import Foundation
import SwiftUI
import UIKit

#if canImport(Appodeal)
import Appodeal
#endif

/// Appodeal ads: banner on Home, one interstitial after the reveal sheet
/// (frequency-capped), and an optional rewarded ad for a streak freeze or
/// a cosmetic preview. Rewarded ads never grant votes or guesses.
/// Pro removes banner + interstitial; rewarded stays opt-in for everyone.
@MainActor
final class AdsManager: NSObject, ObservableObject {
    static let appKey = "333f88e656bb88504fa78dd8225826679793afd284554510"

    @Published private(set) var isStarted = false
    @Published private(set) var isInitialized = false
    @Published var isPro = false {
        didSet { if isPro { hideBanner() } }
    }

    private let defaults = UserDefaults.standard
    private var bannerVisible = false
    /// Called when a rewarded ad finishes. Set before showing.
    var onRewardEarned: (() -> Void)?

    /// ATT first, then initialize. Called once the app is active so the
    /// system prompt can actually appear.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        Task {
            _ = await ATTrackingManager.requestTrackingAuthorization()
            initializeSDK()
        }
    }

    private func initializeSDK() {
        #if canImport(Appodeal)
        Appodeal.setRewardedVideoDelegate(self)
        Appodeal.initialize(
            withApiKey: Self.appKey,
            types: [.banner, .interstitial, .rewardedVideo])
        #endif
        isInitialized = true
        showBannerIfNeeded()
    }

    private var rootViewController: UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .rootViewController
    }

    // MARK: - Banner (Home, bottom; Home reserves 50pt so nothing is covered)

    func showBannerIfNeeded() {
        guard isInitialized, !isPro, !bannerVisible,
              let root = rootViewController else { return }
        #if canImport(Appodeal)
        Appodeal.showAd(.bannerBottom, rootViewController: root)
        bannerVisible = true
        #endif
    }

    func hideBanner() {
        guard bannerVisible else { return }
        #if canImport(Appodeal)
        Appodeal.hideBanner()
        #endif
        bannerVisible = false
    }

    // MARK: - Interstitial (after reveal dismissal, capped)

    /// At most one interstitial per 20 hours, never for Pro.
    func maybeShowInterstitialAfterReveal() {
        guard isInitialized, !isPro else { return }
        let last = defaults.double(forKey: "ocl.ads.lastInterstitial")
        let now = Date().timeIntervalSince1970
        guard now - last >= 20 * 3600 else { return }
        #if canImport(Appodeal)
        guard Appodeal.isReadyForShow(with: .interstitial),
              let root = rootViewController else { return }
        defaults.set(now, forKey: "ocl.ads.lastInterstitial")
        // Let the reveal sheet finish dismissing before presenting.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            Appodeal.showAd(.interstitial, rootViewController: root)
        }
        #endif
    }

    // MARK: - Rewarded (opt-in only)

    var rewardedReady: Bool {
        #if canImport(Appodeal)
        return isInitialized && Appodeal.isReadyForShow(with: .rewardedVideo)
        #else
        return false
        #endif
    }

    func showRewarded(onEarned: @escaping () -> Void) {
        guard rewardedReady, let root = rootViewController else { return }
        onRewardEarned = onEarned
        #if canImport(Appodeal)
        Appodeal.showAd(.rewardedVideo, rootViewController: root)
        #endif
    }
}

#if canImport(Appodeal)
extension AdsManager: AppodealRewardedVideoDelegate {
    nonisolated func rewardedVideoDidFinish(_ rewardAmount: Float, name rewardName: String?) {
        Task { @MainActor in
            let callback = onRewardEarned
            onRewardEarned = nil
            callback?()
        }
    }
}
#endif
