import SwiftUI

/// Shop: Pro, Season 1 Pass, cosmetics, and Pro stats/history.
/// Everything here is cosmetic or informational. Nothing sold gives an
/// extra vote, an extra guess, or early information.
struct ShopSheet: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var monetization: MonetizationManager
    @EnvironmentObject private var ads: AdsManager
    @Environment(\.dismiss) private var dismiss
    let theme: Theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    proCard
                    removeAdsCard
                    seasonPassCard
                    cosmeticsCard
                    statsCard
                    restoreRow
                    Text("Purchases are handled by Apple. Subscriptions renew automatically until cancelled in Settings. Nothing here changes voting: one vote and one guess per day for everyone.")
                        .font(TypeStyle.body(12))
                        .foregroundColor(theme.muted)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
            }
            .background(theme.bg)
            .navigationTitle("Shop")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundColor(theme.orange)
                }
            }
            .alert("Shop", isPresented: Binding(
                get: { monetization.purchaseMessage != nil },
                set: { if !$0 { monetization.purchaseMessage = nil } }
            )) {
                Button("OK", role: .cancel) { monetization.purchaseMessage = nil }
            } message: {
                Text(monetization.purchaseMessage ?? "")
            }
        }
        .presentationDetents([.large])
    }

    // MARK: - Pro

    private var proCard: some View {
        SectionCard(theme: theme, title: "Pro",
                    subtitle: "No banner or interstitial ads, full reveal history with vote breakdowns, one streak freeze each month, and the Midnight Gold map.") {
            if monetization.isPro {
                ownedRow("Pro is active")
            } else {
                buyRow(productID: ProductID.proMonthly, title: "Monthly")
                buyRow(productID: ProductID.proYearly, title: "Yearly")
            }
            freezeRow
        }
    }

    private var freezeRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "snowflake")
                .foregroundColor(theme.muted)
            VStack(alignment: .leading, spacing: 2) {
                Text("Streak freezes: \(monetization.freezeCount)")
                    .font(TypeStyle.body(14, weight: .semibold))
                    .foregroundColor(theme.text)
                Text("A freeze saves your streak once when a guess misses. It never adds a vote or a guess.")
                    .font(TypeStyle.body(12))
                    .foregroundColor(theme.muted)
            }
            Spacer()
            Button("Watch ad") {
                ads.showRewarded { monetization.grantFreeze() }
            }
            .font(TypeStyle.body(13, weight: .bold))
            .foregroundColor(theme.orange)
            .disabled(!ads.rewardedReady)
            .opacity(ads.rewardedReady ? 1 : 0.4)
        }
    }

    // MARK: - Remove Ads

    private var removeAdsCard: some View {
        SectionCard(theme: theme, title: "Remove Ads",
                    subtitle: "One payment, no banner or interstitial ads forever. Rewarded ads stay optional.") {
            if monetization.adsRemoved {
                ownedRow("Ads removed")
            } else {
                buyRow(productID: ProductID.removeAds, title: "Remove Ads")
            }
        }
    }

    // MARK: - Season Pass

    private var seasonPassCard: some View {
        let eliminated = store.eliminatedIDs.count
        return SectionCard(theme: theme, title: "Season 1 Pass",
                           subtitle: "Rewards as countries fall. Cosmetic only.") {
            ForEach(Self.milestones, id: \.count) { milestone in
                HStack(spacing: 10) {
                    Image(systemName: eliminated >= milestone.count
                          ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(eliminated >= milestone.count
                                         ? theme.lime : theme.muted)
                    Text("\(milestone.count) out")
                        .font(TypeStyle.mono(12))
                        .foregroundColor(theme.muted)
                        .frame(width: 56, alignment: .leading)
                    Text(milestone.reward)
                        .font(TypeStyle.body(14, weight: .semibold))
                        .foregroundColor(theme.text)
                    Spacer()
                    if !monetization.hasSeasonPass {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11))
                            .foregroundColor(theme.muted)
                    }
                }
            }
            Text("\(eliminated) countries out so far this season.")
                .font(TypeStyle.body(12))
                .foregroundColor(theme.muted)
            if monetization.hasSeasonPass {
                ownedRow("Season 1 Pass owned")
            } else {
                buyRow(productID: ProductID.seasonPass1, title: "Season 1 Pass")
            }
        }
    }

    private struct Milestone { let count: Int; let reward: String }
    private static let milestones: [Milestone] = [
        Milestone(count: 1, reward: "Season 1 title"),
        Milestone(count: MonetizationManager.seasonBadgeMilestone,
                  reward: "Season 1 profile badge"),
        Milestone(count: 25, reward: "Season 1 share card frame"),
        Milestone(count: MonetizationManager.seasonSkinMilestone,
                  reward: "Ember map skin"),
        Milestone(count: 100, reward: "Halfway title"),
        Milestone(count: 150, reward: "Final stretch title"),
        Milestone(count: 194, reward: "Last country title")
    ]

    // MARK: - Cosmetics

    private var cosmeticsCard: some View {
        let eliminated = store.eliminatedIDs.count
        return SectionCard(theme: theme, title: "Cosmetics",
                           subtitle: "Map skins and profile badges. Looks only.") {
            Text("Map skin")
                .font(TypeStyle.body(13, weight: .bold))
                .foregroundColor(theme.muted)
            ForEach(MapSkin.all) { skin in
                skinRow(skin, eliminated: eliminated)
            }
            if !monetization.hasMapsPack && !monetization.isPro {
                buyRow(productID: ProductID.cosmeticsMaps, title: "Map skins pack")
            }
            Divider().background(theme.border)
            Text("Profile badge")
                .font(TypeStyle.body(13, weight: .bold))
                .foregroundColor(theme.muted)
            ForEach(ProfileBadge.all) { badge in
                badgeRow(badge, eliminated: eliminated)
            }
            if !monetization.hasBadgesPack && !monetization.isPro {
                buyRow(productID: ProductID.cosmeticsBadges, title: "Badges pack")
            }
        }
    }

    private func skinRow(_ skin: MapSkin, eliminated: Int) -> some View {
        let unlocked = monetization.isUnlocked(skin: skin, eliminatedCount: eliminated)
        let selected = monetization.effectiveSkin(eliminatedCount: eliminated).id == skin.id
        return HStack(spacing: 12) {
            HStack(spacing: 0) {
                Color(hex: skin.oceanHex).frame(width: 18, height: 28)
                Color(hex: skin.landHex).frame(width: 18, height: 28)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(theme.border, lineWidth: 1))
            VStack(alignment: .leading, spacing: 1) {
                Text(skin.name)
                    .font(TypeStyle.body(14, weight: .semibold))
                    .foregroundColor(theme.text)
                Text(unlocked ? "Unlocked" : skin.unlock.label)
                    .font(TypeStyle.body(12))
                    .foregroundColor(theme.muted)
            }
            Spacer()
            if selected {
                Text("In use")
                    .font(TypeStyle.body(13, weight: .bold))
                    .foregroundColor(theme.lime)
            } else if unlocked {
                Button("Use") {
                    monetization.previewSkinID = nil
                    monetization.selectedSkinID = skin.id
                }
                .font(TypeStyle.body(13, weight: .bold))
                .foregroundColor(theme.orange)
            } else {
                Button("Preview") {
                    ads.showRewarded { monetization.previewSkinID = skin.id }
                }
                .font(TypeStyle.body(13, weight: .bold))
                .foregroundColor(theme.orange)
                .disabled(!ads.rewardedReady)
                .opacity(ads.rewardedReady ? 1 : 0.4)
            }
        }
    }

    private func badgeRow(_ badge: ProfileBadge, eliminated: Int) -> some View {
        let unlocked = monetization.isUnlocked(badge: badge, eliminatedCount: eliminated)
        let selected = monetization.effectiveBadge(eliminatedCount: eliminated).id == badge.id
        return HStack(spacing: 12) {
            Image(systemName: badge.symbol)
                .frame(width: 36)
                .foregroundColor(theme.muted)
            VStack(alignment: .leading, spacing: 1) {
                Text(badge.name)
                    .font(TypeStyle.body(14, weight: .semibold))
                    .foregroundColor(theme.text)
                Text(unlocked ? "Unlocked" : badge.unlock.label)
                    .font(TypeStyle.body(12))
                    .foregroundColor(theme.muted)
            }
            Spacer()
            if selected {
                Text("In use")
                    .font(TypeStyle.body(13, weight: .bold))
                    .foregroundColor(theme.lime)
            } else if unlocked {
                Button("Use") { monetization.selectedBadgeID = badge.id }
                    .font(TypeStyle.body(13, weight: .bold))
                    .foregroundColor(theme.orange)
            } else {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11))
                    .foregroundColor(theme.muted)
            }
        }
    }

    // MARK: - Stats / history (Pro)

    private var statsCard: some View {
        SectionCard(theme: theme, title: "Your record",
                    subtitle: monetization.isPro
                        ? "Every reveal this season, with the vote breakdown."
                        : "Full reveal history and vote breakdowns are part of Pro.") {
            HStack(spacing: 10) {
                recordStat(label: "Streak", value: "\(store.streak)")
                recordStat(label: "Best", value: "\(store.bestStreak)")
                recordStat(label: "Called",
                           value: "\(store.correctGuesses)/\(store.totalGuesses)")
                recordStat(label: "Accuracy", value: accuracyText)
            }
            if monetization.isPro {
                if store.graveyard.isEmpty {
                    Text("No reveals yet this season.")
                        .font(TypeStyle.body(13))
                        .foregroundColor(theme.muted)
                }
                ForEach(store.graveyard.reversed()) { reveal in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(revealTitle(reveal))
                            .font(TypeStyle.body(14, weight: .bold))
                            .foregroundColor(theme.text)
                        if reveal.eliminatedID != nil {
                            VoteBars(theme: theme, reveal: reveal)
                        }
                    }
                    .padding(.vertical, 4)
                }
            } else {
                Text("Pro shows each day's top five, vote shares, and how many players guessed right.")
                    .font(TypeStyle.body(13))
                    .foregroundColor(theme.muted)
            }
        }
    }

    private var accuracyText: String {
        guard store.totalGuesses > 0 else { return "—" }
        return "\(Int((Double(store.correctGuesses) / Double(store.totalGuesses) * 100).rounded()))%"
    }

    private func revealTitle(_ reveal: RevealResult) -> String {
        if let out = store.country(reveal.eliminatedID) {
            return "Day \(reveal.day) · \(out.name) out · \(groupedNumber(reveal.totalVotes)) votes"
        }
        return "Day \(reveal.day) · nobody out"
    }

    private func recordStat(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(TypeStyle.display(19))
                .foregroundColor(theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(TypeStyle.body(11, weight: .semibold))
                .foregroundColor(theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(theme.surface2)
        .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
    }

    // MARK: - Shared rows

    private func buyRow(productID: String, title: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(TypeStyle.body(15, weight: .semibold))
                .foregroundColor(theme.text)
            Spacer()
            Button(monetization.priceText(for: productID)) {
                Task { await monetization.purchase(productID) }
            }
            .font(TypeStyle.body(14, weight: .bold))
            .foregroundColor(theme.limeText)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(theme.lime)
            .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        }
    }

    private func ownedRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(theme.lime)
            Text(text)
                .font(TypeStyle.body(14, weight: .semibold))
                .foregroundColor(theme.text)
            Spacer()
        }
    }

    private var restoreRow: some View {
        Button("Restore purchases") {
            Task { await monetization.restore() }
        }
        .font(TypeStyle.body(14, weight: .semibold))
        .foregroundColor(theme.orange)
    }
}
