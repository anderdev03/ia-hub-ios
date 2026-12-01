#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign

struct HubLoader: View {
    let name: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var sliding = false

    var body: some View {
        ZStack {
            FinanceBackground()
            VStack(spacing: 12) {
                Text(name)
                    .hubFont(\.body, design: .monospaced)
                    .foregroundStyle(Palette.sage)
                Capsule()
                    .fill(Palette.textTertiary.opacity(0.25))
                    .frame(width: 96, height: 2)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Palette.accent)
                            .frame(width: 38.4, height: 2)
                            .offset(x: sliding ? 96 : -38.4)
                    }
                    .clipShape(Capsule())
            }
            .opacity(shown ? 1 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Abriendo \(name)")
        }
        .onAppear {
            withAnimation(.easeIn(duration: 0.3).delay(0.15)) { shown = true }
            withAnimation(.easeInOut(duration: reduceMotion ? 2.4 : 1.1).repeatForever(autoreverses: false)) {
                sliding = true
            }
        }
    }
}
struct FinanceBackground: View {
    var body: some View {
        Palette.bg0.ignoresSafeArea()
    }
}
#endif
