#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

public enum Palette {
    public static let bg0 = Tokens.Colors.bg0
    public static let bg1 = Tokens.Colors.bg1
    public static let bg2 = Tokens.Colors.bg2
    public static let bg3 = Tokens.Colors.bg3
    public static let bg4 = Tokens.Colors.bg4

    public static let textPrimary = Tokens.Colors.textPrimary
    public static let textSecondary = Tokens.Colors.textSecondary
    public static let textTertiary = Tokens.Colors.textTertiary

    public static let accent = Tokens.Colors.accent
    public static let onAccent = Tokens.Colors.onAccent
    public static let accentFill = Tokens.Colors.accentBg
    public static let onAccentFill = Tokens.Colors.onAccentBg

    public static let sage = Tokens.Colors.sage
    public static let rose = Tokens.Colors.rose
    public static let orange = Tokens.Colors.orange
    public static let purple = Tokens.Colors.purple
    public static let aqua = Tokens.Colors.aqua

    public static let liquid = Tokens.Colors.liquid
    public static let investment = Tokens.Colors.investment

    public static let glassFill = Tokens.Colors.glassBg
    public static let glassBorder = Tokens.Colors.glassBorder
    public static let divider = Tokens.Colors.divider
    public static let soft = Tokens.Colors.softBg
    public static let softStrong = Tokens.Colors.softBgHover
}

extension Palette {
    public static func configureChrome() {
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
    public init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }

    public init?(hexString: String?) {
        guard var raw = hexString?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        if raw.hasPrefix("#") { raw.removeFirst() }
        guard raw.count == 6, let value = UInt32(raw, radix: 16) else { return nil }
        self.init(hex: value)
    }
}

public enum ThinSymbol {
    public static func image(_ name: String) -> UIImage {
        let config = UIImage.SymbolConfiguration(weight: .thin)
        return (UIImage(systemName: name, withConfiguration: config) ?? UIImage()).withRenderingMode(.alwaysTemplate)
    }
}

extension Label where Title == Text, Icon == Image {
    public init(thin title: String, symbol: String) {
        self.init {
            Text(title)
        } icon: {
            Image(uiImage: ThinSymbol.image(symbol))
        }
    }
}

public struct Hairline: View {
    public init() {}

    public var body: some View {
        Divider().overlay(Palette.divider)
    }
}

extension View {
    public func pageTitleStyle(_ size: KeyPath<Tokens.FontSize, CGFloat> = \.title) -> some View {
        self.hubFont(size, design: .serif, italic: true).foregroundStyle(Palette.sage)
    }

    public func softFill(radius: CGFloat = Tokens.Radius.md) -> some View {
        self.background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Palette.soft))
    }

    @ViewBuilder
    public func sheetSurface() -> some View {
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
