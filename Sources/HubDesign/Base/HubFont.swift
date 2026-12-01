#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public enum FontSizeSetting {
    public static let key = "font-size"
    public static let normal = Tokens.FontScale.steps.first { $0.factor == Tokens.FontScale.normal }?.body ?? 15

    public static func factor(_ size: Int) -> CGFloat {
        Tokens.FontScale.steps.first { $0.body == size }?.factor ?? Tokens.FontScale.normal
    }
}

public struct HubType: Equatable {
    public var scale: CGFloat = Tokens.FontScale.normal
    public var web = false

    public init(scale: CGFloat = Tokens.FontScale.normal, web: Bool = false) {
        self.scale = scale
        self.web = web
    }

    public func size(_ key: KeyPath<Tokens.FontSize, CGFloat>) -> CGFloat {
        (web ? Tokens.FontSize.web : Tokens.FontSize.mobile).scaled(by: scale)[keyPath: key]
    }

    public func font(
        _ key: KeyPath<Tokens.FontSize, CGFloat>,
        weight: Font.Weight = .regular,
        design: Font.Design = .default
    ) -> Font {
        if design == .default {
            return Tokens.Typography.font(key, scale: scale, web: web).weight(weight)
        }
        return .system(size: size(key), weight: weight, design: design)
    }
}

private struct HubFontScaleKey: EnvironmentKey {
    static let defaultValue = Tokens.FontScale.normal
}

extension EnvironmentValues {
    public var hubFontScale: CGFloat {
        get { self[HubFontScaleKey.self] }
        set { self[HubFontScaleKey.self] = newValue }
    }

    public var hubType: HubType {
        HubType(scale: hubFontScale, web: hubWide)
    }
}

extension View {
    public func hubFont(
        _ key: KeyPath<Tokens.FontSize, CGFloat>,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        digits: Bool = false,
        italic: Bool = false
    ) -> some View {
        modifier(HubFontModifier(key: key, weight: weight, design: design, digits: digits, italic: italic))
    }

    public func hubFontScale(_ size: Int) -> some View {
        environment(\.hubFontScale, FontSizeSetting.factor(size))
    }
}

private struct HubFontModifier: ViewModifier {
    @Environment(\.hubType) private var type
    let key: KeyPath<Tokens.FontSize, CGFloat>
    let weight: Font.Weight
    let design: Font.Design
    let digits: Bool
    let italic: Bool

    func body(content: Content) -> some View {
        let base = type.font(key, weight: weight, design: design)
        let font = italic ? base.italic() : base
        content.font(digits ? font.monospacedDigit() : font)
    }
}
#endif
