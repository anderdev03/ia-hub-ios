#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import FinanceKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Color {
    init(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) {
        self.init(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .light
                ? UIColor(hex: light, alpha: lightAlpha)
                : UIColor(hex: dark, alpha: darkAlpha)
        })
    }
}

enum Palette {
    static let bg0 = Color(light: 0xF3F0E7, dark: 0x202021)
    static let bg1 = Color(light: 0xEAE6DA, dark: 0x252526)
    static let bg2 = Color(light: 0xDFDACD, dark: 0x2C2C2D)
    static let bg3 = Color(light: 0xCDC7B8, dark: 0x3C3836)
    static let bg4 = Color(light: 0xA89984, dark: 0x504945)

    static let textPrimary = Color(light: 0x3C3836, dark: 0xFBF1C7)
    static let textSecondary = Color(light: 0x665C54, dark: 0xBDAE93)
    static let textTertiary = Color(light: 0x756A5F, dark: 0xA89984)

    static let accent = Color(light: 0x76674C, dark: 0xCFC3AB)
    static let onAccent = Color(light: 0xF3F0E7, dark: 0x202021)
    static let accentFill = Color(light: 0xCFC4AD, dark: 0xCFC3AB)
    static let onAccentFill = Color(light: 0x3C3836, dark: 0x202021)

    static let sage = Color(light: 0x4F7355, dark: 0x87AF87)
    static let rose = Color(light: 0xA0544F, dark: 0xC58882)
    static let orange = Color(light: 0x9A5F3C, dark: 0xD79369)
    static let purple = Color(light: 0x8F4F63, dark: 0xD3869B)
    static let aqua = Color(light: 0x4F7A62, dark: 0x8EC07C)

    static let liquid = Color(light: 0x7C6F64, dark: 0xA89984)
    static let investment = Color(light: 0x665C54, dark: 0xBDAE93)

    static let glassFill = Color(light: 0xFAF8F3, dark: 0x252526, lightAlpha: 0.92, darkAlpha: 0.94)
    static let glassBorder = Color(light: 0x3C3836, dark: 0xA89984, lightAlpha: 0.14, darkAlpha: 0.14)
    static let divider = Color(light: 0x756A5F, dark: 0xA89984, lightAlpha: 0.30, darkAlpha: 0.26)
    static let soft = Color(light: 0x756A5F, dark: 0xA89984, lightAlpha: 0.14, darkAlpha: 0.14)
    static let softStrong = Color(light: 0x756A5F, dark: 0xA89984, lightAlpha: 0.20, darkAlpha: 0.20)
}

extension Palette {
    static func configureChrome() {
        let tertiary = UIColor { trait in
            UIColor(hex: trait.userInterfaceStyle == .light ? 0x756A5F : 0xA89984)
        }
        let accent = UIColor { trait in
            UIColor(hex: trait.userInterfaceStyle == .light ? 0x76674C : 0xCFC3AB)
        }
        let item = UITabBarItemAppearance()
        item.normal.iconColor = tertiary
        item.normal.titleTextAttributes = [.foregroundColor: tertiary]
        item.selected.iconColor = accent
        item.selected.titleTextAttributes = [.foregroundColor: accent]
        let bar = UITabBarAppearance()
        bar.configureWithDefaultBackground()
        bar.stackedLayoutAppearance = item
        bar.inlineLayoutAppearance = item
        bar.compactInlineLayoutAppearance = item
        UITabBar.appearance().standardAppearance = bar
        UITabBar.appearance().scrollEdgeAppearance = bar
        UITabBar.appearance().unselectedItemTintColor = tertiary
        UITabBar.appearance().tintColor = accent
    }
}

extension Color {
    init?(hexString: String?) {
        guard var raw = hexString?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        if raw.hasPrefix("#") { raw.removeFirst() }
        guard raw.count == 6, let value = UInt32(raw, radix: 16) else { return nil }
        self.init(hex: value)
    }
}

enum AccountPalettes {
    static let earth = ["#7c6f64", "#b07a72", "#928374", "#665c54", "#a89984", "#8f9f84", "#a58a94", "#5f5850"]
    static let sand = ["#cfc3ab", "#bdae93", "#a89984", "#928374", "#7c6f64", "#d9cfba", "#aa9f8b", "#c3b8a2"]
    static let groups: [(name: String, colors: [String])] = [("Tierra", earth), ("Arena", sand)]
}

enum AccountTint {
    static func color(_ account: Account) -> Color {
        if let custom = Color(hexString: account.color) { return custom }
        return account.isLiquid ? FinanceStyle.liquid : FinanceStyle.investment
    }
}

enum ThinSymbol {
    static func image(_ name: String) -> UIImage {
        let config = UIImage.SymbolConfiguration(weight: .thin)
        return (UIImage(systemName: name, withConfiguration: config) ?? UIImage()).withRenderingMode(.alwaysTemplate)
    }
}

extension Label where Title == Text, Icon == Image {
    init(thin title: String, symbol: String) {
        self.init {
            Text(title)
        } icon: {
            Image(uiImage: ThinSymbol.image(symbol))
        }
    }
}

enum Typeface {
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func serifItalic(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .regular, design: .serif).italic()
    }
}

struct BrandMark: View {
    var size: CGFloat = 17
    var app = "Finance App"

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("I&A")
                .font(Typeface.serif(size * 1.1, weight: .bold))
                .foregroundStyle(Palette.accent)
            Text(" " + app)
                .font(Typeface.serifItalic(size))
                .foregroundStyle(Palette.textPrimary.opacity(0.52))
        }
        .lineLimit(1)
    }
}

struct Hairline: View {
    var body: some View {
        Divider().overlay(Palette.divider)
    }
}

extension View {
    func pageTitleStyle(size: CGFloat = 26) -> some View {
        self.font(Typeface.serifItalic(size)).foregroundStyle(Palette.sage)
    }

    func softFill(radius: CGFloat = 14) -> some View {
        self.background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Palette.soft))
    }

    @ViewBuilder
    func sheetSurface() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else if #available(iOS 16.4, *) {
            self
                .background(Palette.bg1.ignoresSafeArea())
                .presentationBackground(Palette.bg1)
                .presentationCornerRadius(30)
        } else {
            self.background(Palette.bg1.ignoresSafeArea())
        }
    }
}
#endif
