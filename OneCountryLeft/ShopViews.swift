import SwiftUI

/// Shop: Pro, Season 1 Pass, cosmetics, and Pro stats/history.
/// Everything here is cosmetic or informational. Nothing sold gives an
/// extra vote, an extra guess, or early information.
struct ShopSheet: View {
    @EnvironmentObject private var store: GameStore
    @EnvironmentObject private var monetization: MonetizationManager
    @EnvironmentObject private var ads: AdsManager
    @EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss
    let theme: Theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    fairnessBanner
                    proCard
                    removeAdsCard
                    seasonPassCard
                    cosmeticsCard
                    statsCard
                    restoreRow
                    Text(language.t("shop.footer"))
                        .font(TypeStyle.body(12))
                        .foregroundColor(theme.muted)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
            }
            .background(theme.bg)
            .navigationTitle(language.t("common.shop"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.t("common.close")) { dismiss() }
                        .foregroundColor(theme.orange)
                }
            }
            .alert(language.t("common.shop"), isPresented: Binding(
                get: { monetization.purchaseMessage != nil },
                set: { if !$0 { monetization.purchaseMessage = nil } }
            )) {
                Button(language.t("common.ok"), role: .cancel) { monetization.purchaseMessage = nil }
            } message: {
                Text(monetization.purchaseMessage ?? "")
            }
        }
        .presentationDetents([.large])
    }

    private var fairnessBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "scale.3d").foregroundColor(theme.lime)
            VStack(alignment: .leading, spacing: 3) {
                Text(language.t("shop.fairTitle"))
                    .font(TypeStyle.heading(16)).foregroundColor(theme.text)
                Text(language.t("shop.fairBody"))
                    .font(TypeStyle.body(12.5)).foregroundColor(theme.muted)
            }
            Spacer()
        }
        .padding(16)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
            .stroke(theme.lime.opacity(0.5), lineWidth: 1))
    }

    // MARK: - Pro

    private var proCard: some View {
        SectionCard(theme: theme, title: language.t("common.pro"),
                    subtitle: language.t("shop.proSubtitle")) {
            ForEach(["shop.proBenefit1", "shop.proBenefit2", "shop.proBenefit3"], id: \.self) { key in
                HStack(spacing: 9) {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(theme.lime)
                    Text(language.t(key))
                        .font(TypeStyle.body(13.5, weight: .semibold))
                        .foregroundColor(theme.text)
                    Spacer()
                }
            }
            if monetization.isPro {
                ownedRow(language.t("shop.proActive"))
            } else {
                buyRow(productID: ProductID.proMonthly, title: language.t("shop.monthly"))
                buyRow(productID: ProductID.proYearly, title: language.t("shop.yearly"))
                Text(language.t("shop.bestValue"))
                    .font(TypeStyle.body(12.5, weight: .bold))
                    .foregroundColor(theme.lime)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            freezeRow
        }
    }

    private var freezeRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "snowflake")
                .foregroundColor(theme.muted)
            VStack(alignment: .leading, spacing: 2) {
                Text(language.t("shop.freezeTitle", "\(monetization.freezeCount)"))
                    .font(TypeStyle.body(14, weight: .semibold))
                    .foregroundColor(theme.text)
                Text(language.t("shop.freezeBody"))
                    .font(TypeStyle.body(12))
                    .foregroundColor(theme.muted)
            }
            Spacer()
            Button(language.t("shop.watchAd")) {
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
        SectionCard(theme: theme, title: language.t("shop.removeAds"),
                    subtitle: language.t("shop.removeAdsSubtitle")) {
            if monetization.adsRemoved {
                ownedRow(language.t("shop.adsRemoved"))
            } else {
                buyRow(productID: ProductID.removeAds, title: language.t("shop.removeAds"))
            }
        }
    }

    // MARK: - Season Pass

    private var seasonPassCard: some View {
        let eliminated = store.eliminatedIDs.count
        return SectionCard(theme: theme, title: language.t("common.seasonPass"),
                           subtitle: language.t("shop.seasonSubtitle")) {
            ForEach(Self.milestones, id: \.count) { milestone in
                HStack(spacing: 10) {
                    Image(systemName: eliminated >= milestone.count
                          ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(eliminated >= milestone.count
                                         ? theme.lime : theme.muted)
                    Text(language.t("shop.milestoneOut", "\(milestone.count)"))
                        .font(TypeStyle.mono(12))
                        .foregroundColor(theme.muted)
                        .frame(width: 56, alignment: .leading)
                    Text(language.t(milestone.reward))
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
            Text(language.t("shop.outSoFar", "\(eliminated)"))
                .font(TypeStyle.body(12))
                .foregroundColor(theme.muted)
            if monetization.hasSeasonPass {
                ownedRow(language.t("shop.seasonOwned"))
            } else {
                buyRow(productID: ProductID.seasonPass1, title: language.t("common.seasonPass"))
            }
        }
    }

    private struct Milestone { let count: Int; let reward: String }
    private static let milestones: [Milestone] = [
        Milestone(count: 1, reward: "reward.seasonTitle"),
        Milestone(count: MonetizationManager.seasonBadgeMilestone,
                  reward: "reward.seasonBadge"),
        Milestone(count: 25, reward: "reward.shareFrame"),
        Milestone(count: MonetizationManager.seasonSkinMilestone,
                  reward: "reward.emberSkin"),
        Milestone(count: 100, reward: "reward.halfway"),
        Milestone(count: 150, reward: "reward.finalStretch"),
        Milestone(count: 194, reward: "reward.lastCountry")
    ]

    // MARK: - Cosmetics

    private var cosmeticsCard: some View {
        let eliminated = store.eliminatedIDs.count
        return SectionCard(theme: theme, title: language.t("shop.cosmetics"),
                           subtitle: language.t("shop.cosmeticsSubtitle")) {
            Text(language.t("shop.mapSkin"))
                .font(TypeStyle.body(13, weight: .bold))
                .foregroundColor(theme.muted)
            ForEach(MapSkin.all) { skin in
                skinRow(skin, eliminated: eliminated)
            }
            if !monetization.hasMapsPack && !monetization.isPro {
                buyRow(productID: ProductID.cosmeticsMaps, title: language.t("common.mapSkinsPack"))
            }
            Divider().background(theme.border)
            Text(language.t("shop.profileBadge"))
                .font(TypeStyle.body(13, weight: .bold))
                .foregroundColor(theme.muted)
            ForEach(ProfileBadge.all) { badge in
                badgeRow(badge, eliminated: eliminated)
            }
            if !monetization.hasBadgesPack && !monetization.isPro {
                buyRow(productID: ProductID.cosmeticsBadges, title: language.t("common.badgesPack"))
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
                Text(skin.localizedName)
                    .font(TypeStyle.body(14, weight: .semibold))
                    .foregroundColor(theme.text)
                Text(unlocked ? language.t("shop.unlocked") : skin.unlock.label)
                    .font(TypeStyle.body(12))
                    .foregroundColor(theme.muted)
            }
            Spacer()
            if selected {
                Text(language.t("shop.inUse"))
                    .font(TypeStyle.body(13, weight: .bold))
                    .foregroundColor(theme.lime)
            } else if unlocked {
                Button(language.t("shop.use")) {
                    monetization.previewSkinID = nil
                    monetization.selectedSkinID = skin.id
                }
                .font(TypeStyle.body(13, weight: .bold))
                .foregroundColor(theme.orange)
            } else {
                Button(language.t("shop.preview")) {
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
                Text(badge.localizedName)
                    .font(TypeStyle.body(14, weight: .semibold))
                    .foregroundColor(theme.text)
                Text(unlocked ? language.t("shop.unlocked") : badge.unlock.label)
                    .font(TypeStyle.body(12))
                    .foregroundColor(theme.muted)
            }
            Spacer()
            if selected {
                Text(language.t("shop.inUse"))
                    .font(TypeStyle.body(13, weight: .bold))
                    .foregroundColor(theme.lime)
            } else if unlocked {
                Button(language.t("shop.use")) { monetization.selectedBadgeID = badge.id }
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
        SectionCard(theme: theme, title: language.t("shop.recordTitle"),
                    subtitle: language.t(monetization.isPro
                        ? "shop.recordSubPro"
                        : "shop.recordSubFree")) {
            HStack(spacing: 10) {
                recordStat(label: language.t("shop.recordStreak"), value: "\(store.streak)")
                recordStat(label: language.t("shop.recordBest"), value: "\(store.bestStreak)")
                recordStat(label: language.t("shop.recordCalled"),
                           value: "\(store.correctGuesses)/\(store.totalGuesses)")
                recordStat(label: language.t("shop.recordAccuracy"), value: accuracyText)
            }
            if monetization.isPro {
                if store.graveyard.isEmpty {
                    Text(language.t("shop.noReveals"))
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
                Text(language.t("shop.proBody"))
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
            return language.t("shop.revealTitle", "\(reveal.day)", out.localizedName, groupedNumber(reveal.totalVotes))
        }
        return language.t("shop.revealNobody", "\(reveal.day)")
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
        Button(language.t("shop.restore")) {
            Task { await monetization.restore() }
        }
        .font(TypeStyle.body(14, weight: .semibold))
        .foregroundColor(theme.orange)
    }
}
