#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign

extension View {
    @ViewBuilder
    func glassCard(radius: CGFloat = Tokens.Radius.surface) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(Glass.regular, in: shape)
                .overlay(shape.strokeBorder(Palette.glassBorder, lineWidth: 1))
        } else {
            self.gruvboxSurface(shape)
        }
        #else
        self.gruvboxSurface(shape)
        #endif
    }

    @ViewBuilder
    func glassCapsule(interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let glass: Glass = interactive ? Glass.regular.interactive() : Glass.regular
            self.glassEffect(glass, in: Capsule())
        } else {
            self.gruvboxSurface(Capsule())
        }
        #else
        self.gruvboxSurface(Capsule())
        #endif
    }

    @ViewBuilder
    func glassCircle(tint: Color, interactive: Bool = true) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let glass: Glass = interactive ? Glass.regular.tint(tint).interactive() : Glass.regular.tint(tint)
            self.glassEffect(glass, in: Circle())
        } else {
            self.background(Circle().fill(tint))
                .shadow(color: Color.black.opacity(0.18), radius: 7, x: 0, y: 4)
        }
        #else
        self.background(Circle().fill(tint))
            .shadow(color: Color.black.opacity(0.18), radius: 7, x: 0, y: 4)
        #endif
    }

    func gruvboxSurface<S: InsettableShape>(_ shape: S) -> some View {
        self
            .background(shape.fill(Palette.glassFill))
            .overlay(shape.strokeBorder(Palette.glassBorder, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.18), radius: 9, x: 0, y: 3)
    }

    @ViewBuilder
    func nativeTabBar() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

enum FinanceStyle {
    static let income = Palette.sage
    static let expense = Palette.rose
    static let liquid = Palette.liquid
    static let investment = Palette.investment
    static let property = Palette.accent
}
#endif
