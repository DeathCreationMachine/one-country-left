import SwiftUI

extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

enum CosmeticUnlock {
    case free, mapsPack, badgesPack, pro, seasonPass

    var label: String {
        switch self {
        case .free: return L10n.t("unlock.included")
        case .mapsPack: return L10n.t("common.mapSkinsPack")
        case .badgesPack: return L10n.t("common.badgesPack")
        case .pro: return L10n.t("common.pro")
        case .seasonPass: return L10n.t("common.seasonPass")
        }
    }
}

/// Selectable map skins. Purely cosmetic: land/ocean colours only.
struct MapSkin: Identifiable, Hashable {
    let id: String
    let name: String
    let unlock: CosmeticUnlock
    let landHex: UInt32
    let oceanHex: UInt32
    let oceanDotHex: UInt32
    let eliminatedHex: UInt32

    static let classic = MapSkin(
        id: "classic", name: "Classic", unlock: .free,
        landHex: 0xE8E6F5, oceanHex: 0x0D0D18,
        oceanDotHex: 0x23233A, eliminatedHex: 0x050508)
    static let arctic = MapSkin(
        id: "arctic", name: "Arctic", unlock: .mapsPack,
        landHex: 0xD9EEF7, oceanHex: 0x0A1E33,
        oceanDotHex: 0x1D3A57, eliminatedHex: 0x071220)
    static let desert = MapSkin(
        id: "desert", name: "Desert", unlock: .mapsPack,
        landHex: 0xEAD9AE, oceanHex: 0x211408,
        oceanDotHex: 0x3D2A12, eliminatedHex: 0x140B04)
    static let ultraviolet = MapSkin(
        id: "ultraviolet", name: "Ultraviolet", unlock: .mapsPack,
        landHex: 0xCDBCF7, oceanHex: 0x170B33,
        oceanDotHex: 0x2E1B5E, eliminatedHex: 0x0C051F)
    static let midnightGold = MapSkin(
        id: "midnight-gold", name: "Midnight Gold", unlock: .pro,
        landHex: 0xE3C878, oceanHex: 0x0B0B0D,
        oceanDotHex: 0x26241C, eliminatedHex: 0x050505)
    static let ember = MapSkin(
        id: "ember", name: "Ember", unlock: .seasonPass,
        landHex: 0xF2C49B, oceanHex: 0x1E0D06,
        oceanDotHex: 0x3A1E0E, eliminatedHex: 0x120702)

    static let all: [MapSkin] = [
        .classic, .arctic, .desert, .ultraviolet, .midnightGold, .ember
    ]

    static func byID(_ id: String) -> MapSkin? {
        all.first { $0.id == id }
    }

    var localizedName: String {
        let key = "skin.\(id)"
        let value = L10n.t(key)
        return value == key ? name : value
    }
}

/// Profile badges shown next to your picks. Cosmetic only.
struct ProfileBadge: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let unlock: CosmeticUnlock

    static let none = ProfileBadge(
        id: "none", name: "No badge", symbol: "circle", unlock: .free)
    static let survivor = ProfileBadge(
        id: "survivor", name: "Survivor", symbol: "shield", unlock: .badgesPack)
    static let sharpshooter = ProfileBadge(
        id: "sharpshooter", name: "Sharpshooter", symbol: "target", unlock: .badgesPack)
    static let globetrotter = ProfileBadge(
        id: "globetrotter", name: "Globetrotter", symbol: "globe", unlock: .badgesPack)
    static let gold = ProfileBadge(
        id: "gold", name: "Gold ring", symbol: "crown", unlock: .pro)
    static let seasonOne = ProfileBadge(
        id: "season-one", name: "Season 1", symbol: "flag", unlock: .seasonPass)

    static let all: [ProfileBadge] = [
        .none, .survivor, .sharpshooter, .globetrotter, .gold, .seasonOne
    ]

    static func byID(_ id: String) -> ProfileBadge? {
        all.first { $0.id == id }
    }

    var localizedName: String {
        let key = "badge.\(id)"
        let value = L10n.t(key)
        return value == key ? name : value
    }
}

/// Design tokens matched to the reference: near-black stage, acid lime CTA,
/// orange-red accent, pale lavender-white land. Map skins recolour the map
/// only; chrome stays quiet so the map carries the colour.
struct Theme {
    let dark: Bool
    var skin: MapSkin = .classic

    var bg: Color { dark ? Color(hex: 0x0A0A12) : Color.white }
    var surface: Color { dark ? Color(hex: 0x14141F) : Color(hex: 0xF4F4F8) }
    var surface2: Color { dark ? Color(hex: 0x1C1C2A) : Color(hex: 0xE9E9F1) }
    var text: Color { dark ? Color(hex: 0xF2F1FA) : Color(hex: 0x10101A) }
    var muted: Color { dark ? Color(hex: 0x9A97B0) : Color(hex: 0x5C5A70) }
    var border: Color { dark ? Color(hex: 0x2A2A3D) : Color(hex: 0xDDDCE8) }
    var land: Color {
        skin.id == MapSkin.classic.id && !dark
            ? Color(hex: 0xD8D8E4) : Color(hex: skin.landHex)
    }
    var landBorder: Color { dark ? Color(hex: 0x0A0A12) : Color(hex: 0xFFFFFF) }
    var ocean: Color {
        skin.id == MapSkin.classic.id && !dark
            ? Color(hex: 0xEFF1F8) : Color(hex: skin.oceanHex)
    }
    var oceanDot: Color {
        skin.id == MapSkin.classic.id && !dark
            ? Color(hex: 0xD5D9EA) : Color(hex: skin.oceanDotHex)
    }
    var eliminated: Color {
        skin.id == MapSkin.classic.id && !dark
            ? Color(hex: 0x2A2A35) : Color(hex: skin.eliminatedHex)
    }
    var eliminatedBorder: Color { dark ? Color(hex: 0x3A3A52) : Color(hex: 0x2A2A35) }

    let lime = Color(hex: 0xC6F135)
    let limeText = Color(hex: 0x141A05)
    let orange = Color(hex: 0xFF5A26)

    /// One corner radius for cards, one for controls. Nothing else.
    static let cardRadius: CGFloat = 16
    static let controlRadius: CGFloat = 12
}

enum TypeStyle {
    static func display(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .heavy).width(.condensed)
    }
    static func heading(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .bold).width(.condensed)
    }
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font.system(size: size, weight: weight)
    }
    static func mono(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        Font.system(size: size, weight: weight, design: .monospaced)
    }
}

func groupedNumber(_ value: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.groupingSeparator = ","
    return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
}
