#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public struct FontSizePicker: View {
    @AppStorage(FontSizeSetting.key) private var size = FontSizeSetting.normal

    public init() {}

    public var body: some View {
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
