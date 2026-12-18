import Foundation
import StoreKit
import SwiftUI

/// StoreKit 2 monetization for One Country Left.
///
/// Fairness rule (owner's decision): nothing sold here gives a gameplay
/// advantage. No extra votes, no extra guesses, no early information.
/// Pro / Season Pass / cosmetics are stats, history, a monthly streak
/// freeze, map skins and profile badges only.
enum ProductID {
    static let proMonthly = "com.abdulrahman.onecountryleft.pro.monthly"
    static let proYearly = "com.abdulrahman.onecountryleft.pro.yearly"
    static let seasonPass1 = "com.abdulrahman.onecountryleft.seasonpass1"
    static let cosmeticsMaps = "com.abdulrahman.onecountryleft.cosmetics.maps"
    static let cosmeticsBadges = "com.abdulrahman.onecountryleft.cosmetics.badges"
    static let removeAds = "com.abdulrahman.onecountryleft.removeads"

    static let all: [String] = [
        proMonthly, proYearly, seasonPass1, cosmeticsMaps, cosmeticsBadges, removeAds
    ]

    /// Shown until App Store Connect products load (also the configured
    /// prices there). Real purchase buttons use the loaded product price.
    static let fallbackPrice: [String: String] = [
        proMonthly: "$2.99/month",
        proYearly: "$19.99/year",
        seasonPass1: "$4.99",
        cosmeticsMaps: "$1.99",
        cosmeticsBadges: "$0.99",
        removeAds: "$2.99"
    ]
}

@MainActor
final class MonetizationManager: ObservableObject {
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var purchasedIDs: Set<String> = []
    @Published private(set) var isLoadingProducts = false
    @Published var purchaseMessage: String?

    @Published var selectedSkinID: String {
        didSet { defaults.set(selectedSkinID, forKey: "ocl.skin") }
    }
    @Published var selectedBadgeID: String {
        didSet { defaults.set(selectedBadgeID, forKey: "ocl.badge") }
    }
    /// Session-only skin preview earned by watching a rewarded ad.
    @Published var previewSkinID: String?

    private let defaults = UserDefaults.standard
    private var transactionTask: Task<Void, Never>?

    init() {
        selectedSkinID = defaults.string(forKey: "ocl.skin") ?? MapSkin.classic.id
        selectedBadgeID = defaults.string(forKey: "ocl.badge") ?? ProfileBadge.none.id
        transactionTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }
        Task {
            await loadProducts()
            await refreshEntitlements()
        }
    }

    // MARK: - Entitlements

    var isPro: Bool {
        purchasedIDs.contains(ProductID.proMonthly)
            || purchasedIDs.contains(ProductID.proYearly)
    }
    var hasRemoveAds: Bool { purchasedIDs.contains(ProductID.removeAds) }
    /// Banner + interstitial off: Pro or the one-time Remove Ads.
    var adsRemoved: Bool { isPro || hasRemoveAds }
    var hasSeasonPass: Bool { purchasedIDs.contains(ProductID.seasonPass1) }
    var hasMapsPack: Bool { purchasedIDs.contains(ProductID.cosmeticsMaps) }
    var hasBadgesPack: Bool { purchasedIDs.contains(ProductID.cosmeticsBadges) }

    func owns(_ productID: String) -> Bool { purchasedIDs.contains(productID) }

    func refreshEntitlements() async {
        var owned: Set<String> = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.revocationDate == nil {
                owned.insert(transaction.productID)
            }
        }
        purchasedIDs = owned
        grantMonthlyFreezeIfNeeded()
    }

    // MARK: - Products / purchase

    func loadProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let loaded = try await Product.products(for: ProductID.all)
            products = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
        } catch {
            purchaseMessage = "Products could not be loaded. Check your connection and try again."
        }
    }

    func priceText(for productID: String) -> String {
        if let product = products[productID] {
            switch productID {
            case ProductID.proMonthly: return "\(product.displayPrice)/month"
            case ProductID.proYearly: return "\(product.displayPrice)/year"
            default: return product.displayPrice
            }
        }
        return ProductID.fallbackPrice[productID] ?? ""
    }

    func purchase(_ productID: String) async {
        guard let product = products[productID] else {
            purchaseMessage = "This item is not available yet. Try again in a moment."
            await loadProducts()
            return
        }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                    purchaseMessage = "Done. Thanks for supporting the season."
                } else {
                    purchaseMessage = "Purchase could not be verified."
                }
            case .userCancelled:
                break
            case .pending:
                purchaseMessage = "Purchase is pending approval."
            @unknown default:
                break
            }
        } catch {
            purchaseMessage = "Purchase failed. You have not been charged."
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            purchaseMessage = purchasedIDs.isEmpty
                ? "No previous purchases found for this Apple Account."
                : "Purchases restored."
        } catch {
            purchaseMessage = "Restore failed. Try again in a moment."
        }
    }

    // MARK: - Cosmetics

    /// Season Pass rewards unlock as the season progresses.
    static let seasonBadgeMilestone = 10   // countries eliminated
    static let seasonSkinMilestone = 50

    func isUnlocked(skin: MapSkin, eliminatedCount: Int) -> Bool {
        switch skin.unlock {
        case .free: return true
        case .mapsPack: return hasMapsPack || isPro
        case .badgesPack: return hasBadgesPack || isPro
        case .pro: return isPro
        case .seasonPass:
            return hasSeasonPass && eliminatedCount >= Self.seasonSkinMilestone
        }
    }

    func isUnlocked(badge: ProfileBadge, eliminatedCount: Int) -> Bool {
        switch badge.unlock {
        case .free: return true
        case .mapsPack: return hasMapsPack || isPro
        case .badgesPack: return hasBadgesPack || isPro
        case .pro: return isPro
        case .seasonPass:
            return hasSeasonPass && eliminatedCount >= Self.seasonBadgeMilestone
        }
    }

    func effectiveSkin(eliminatedCount: Int) -> MapSkin {
        if let previewSkinID, let preview = MapSkin.byID(previewSkinID) {
            return preview
        }
        let selected = MapSkin.byID(selectedSkinID) ?? .classic
        return isUnlocked(skin: selected, eliminatedCount: eliminatedCount)
            ? selected : .classic
    }

    func effectiveBadge(eliminatedCount: Int) -> ProfileBadge {
        let selected = ProfileBadge.byID(selectedBadgeID) ?? .none
        return isUnlocked(badge: selected, eliminatedCount: eliminatedCount)
            ? selected : .none
    }

    // MARK: - Streak freeze bank
    // Shared UserDefaults keys: GameStore consumes a freeze when a streak
    // would otherwise break. Pro grants one per calendar month; a rewarded
    // ad can add one. A freeze never adds a vote or a guess.

    var freezeCount: Int { defaults.integer(forKey: "ocl.freeze.count") }

    func grantFreeze() {
        let next = min(freezeCount + 1, 3)
        defaults.set(next, forKey: "ocl.freeze.count")
        objectWillChange.send()
    }

    private func grantMonthlyFreezeIfNeeded() {
        guard isPro else { return }
        let now = Date()
        let stamp = Calendar.current.component(.year, from: now) * 100
            + Calendar.current.component(.month, from: now)
        guard defaults.integer(forKey: "ocl.freeze.monthGrant") != stamp else { return }
        defaults.set(stamp, forKey: "ocl.freeze.monthGrant")
        grantFreeze()
    }
}
