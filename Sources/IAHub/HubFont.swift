#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign

enum FontSizeSetting {
    static let key = "font-size"
    static let normal = Tokens.FontScale.steps.first { $0.factor == Tokens.FontScale.normal }?.body ?? 15

    static func factor(_ size: Int) -> CGFloat {
        Tokens.FontScale.steps.first { $0.body == size }?.factor ?? Tokens.FontScale.normal
    }
}

struct HubType: Equatable {
    var scale: CGFloat = Tokens.FontScale.normal
    var web = false

    func size(_ key: KeyPath<Tokens.FontSize, CGFloat>) -> CGFloat {
        (web ? Tokens.FontSize.web : Tokens.FontSize.mobile).scaled(by: scale)[keyPath: key]
    }

    func font(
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
    var hubFontScale: CGFloat {
        get { self[HubFontScaleKey.self] }
        set { self[HubFontScaleKey.self] = newValue }
    }

    var hubType: HubType {
        HubType(scale: hubFontScale, web: financeWide)
    }
}

extension View {
    func hubFont(
        _ key: KeyPath<Tokens.FontSize, CGFloat>,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        digits: Bool = false,
        italic: Bool = false
    ) -> some View {
        modifier(HubFontModifier(key: key, weight: weight, design: design, digits: digits, italic: italic))
    }

    func hubFontScale(_ size: Int) -> some View {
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

#if canImport(SwiftUI) && canImport(UIKit)
struct FontSizePicker: View {
    @AppStorage(FontSizeSetting.key) private var size = FontSizeSetting.normal

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tokens.FontScale.steps.map { $0.body }, id: \.self) { value in
                let on = value == size
                let normal = value == FontSizeSetting.normal
                Button {
                    Haptics.selection()
                    size = value
                } label: {
                    Text("\(value)")
                        .hubFont(\.caption2, weight: normal ? .semibold : .medium, digits: true)
                        .foregroundStyle(on ? Palette.accent : normal ? Palette.textSecondary : Palette.textTertiary)
                        .frame(width: 30, height: 26)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: Tokens.Radius.xs, style: .continuous)
                                    .fill(Palette.accent.opacity(0.14))
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(normal ? "\(value) (normal)" : "\(value)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.chip, style: .continuous)
                .fill(Palette.glassFill)
                .overlay(
                    RoundedRectangle(cornerRadius: Tokens.Radius.chip, style: .continuous)
                        .stroke(Palette.glassBorder, lineWidth: 1)
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tamaño de letra")
    }
}
#endif
