#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import FinanceKit
import HubDesign

enum Palette {
    static let bg0 = Tokens.Colors.bg0
    static let bg1 = Tokens.Colors.bg1
    static let bg2 = Tokens.Colors.bg2
    static let bg3 = Tokens.Colors.bg3
    static let bg4 = Tokens.Colors.bg4

    static let textPrimary = Tokens.Colors.textPrimary
    static let textSecondary = Tokens.Colors.textSecondary
    static let textTertiary = Tokens.Colors.textTertiary

    static let accent = Tokens.Colors.accent
    static let onAccent = Tokens.Colors.onAccent
    static let accentFill = Tokens.Colors.accentBg
    static let onAccentFill = Tokens.Colors.onAccentBg

    static let sage = Tokens.Colors.sage
    static let rose = Tokens.Colors.rose
    static let orange = Tokens.Colors.orange
    static let purple = Tokens.Colors.purple
    static let aqua = Tokens.Colors.aqua

    static let liquid = Tokens.Colors.liquid
    static let investment = Tokens.Colors.investment

    static let glassFill = Tokens.Colors.glassBg
    static let glassBorder = Tokens.Colors.glassBorder
    static let divider = Tokens.Colors.divider
    static let soft = Tokens.Colors.softBg
    static let softStrong = Tokens.Colors.softBgHover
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
