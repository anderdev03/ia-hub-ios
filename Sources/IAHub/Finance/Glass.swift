#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

extension View {
    @ViewBuilder
    func glassCard(radius: CGFloat = 26) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.06)))
        }
        #else
        self.background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.06)))
        #endif
    }

    @ViewBuilder
    func glassCapsule() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
        #else
        self.background(.ultraThinMaterial, in: Capsule())
        #endif
    }
}

enum FinanceStyle {
    static let income = Color(red: 0.20, green: 0.70, blue: 0.45)
    static let expense = Color(red: 0.92, green: 0.34, blue: 0.34)
    static let liquid = Color(red: 0.25, green: 0.55, blue: 0.95)
    static let investment = Color(red: 0.62, green: 0.40, blue: 0.90)
    static let property = Color(red: 0.95, green: 0.62, blue: 0.20)
}
#endif
