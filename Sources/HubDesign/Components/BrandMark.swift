#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public struct BrandMark: View {
    var size: KeyPath<Tokens.FontSize, CGFloat>
    var app: String

    @Environment(\.hubType) private var type

    public init(size: KeyPath<Tokens.FontSize, CGFloat> = \.headline, app: String) {
        self.size = size
        self.app = app
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("I&A")
                .font(.system(size: type.size(size) * 1.1, weight: .bold, design: .serif))
                .foregroundStyle(Palette.accent)
            Text(" " + app)
                .font(type.font(size, design: .serif).italic())
                .foregroundStyle(Palette.textPrimary.opacity(0.52))
        }
        .lineLimit(1)
    }
}
#endif
