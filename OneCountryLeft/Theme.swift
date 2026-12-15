import SwiftUI

extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

/// Design tokens matched to the reference: near-black stage, acid lime CTA,
/// orange-red accent, pale lavender-white land.
struct Theme {
    let dark: Bool

    var bg: Color { dark ? Color(hex: 0x0A0A12) : Color.white }
    var surface: Color { dark ? Color(hex: 0x14141F) : Color(hex: 0xF4F4F8) }
    var surface2: Color { dark ? Color(hex: 0x1C1C2A) : Color(hex: 0xE9E9F1) }
    var text: Color { dark ? Color(hex: 0xF2F1FA) : Color(hex: 0x10101A) }
    var muted: Color { dark ? Color(hex: 0x9A97B0) : Color(hex: 0x5C5A70) }
    var border: Color { dark ? Color(hex: 0x2A2A3D) : Color(hex: 0xDDDCE8) }
    var land: Color { dark ? Color(hex: 0xE8E6F5) : Color(hex: 0xD8D8E4) }
    var landBorder: Color { dark ? Color(hex: 0x0A0A12) : Color(hex: 0xFFFFFF) }
    var ocean: Color { dark ? Color(hex: 0x0D0D18) : Color(hex: 0xEFF1F8) }
    var oceanDot: Color { dark ? Color(hex: 0x23233A) : Color(hex: 0xD5D9EA) }
    var eliminated: Color { dark ? Color(hex: 0x050508) : Color(hex: 0x2A2A35) }
    var eliminatedBorder: Color { dark ? Color(hex: 0x3A3A52) : Color(hex: 0x2A2A35) }

    let lime = Color(hex: 0xC6F135)
    let limeText = Color(hex: 0x141A05)
    let orange = Color(hex: 0xFF5A26)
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
