#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

enum FinanceLayout {
    static let webBreakpoint: CGFloat = 1000
    static let mobileColumn: CGFloat = 640
    static let listColumn: CGFloat = 820
    static let webColumn: CGFloat = 1180
    static let sideColumn: CGFloat = 380
}

private struct FinanceWideKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var financeWide: Bool {
        get { self[FinanceWideKey.self] }
        set { self[FinanceWideKey.self] = newValue }
    }
}

extension View {
    func adaptiveWidth() -> some View {
        modifier(AdaptiveWidth())
    }

    func pageColumn(
        mobile: CGFloat = FinanceLayout.mobileColumn,
        web: CGFloat = FinanceLayout.listColumn
    ) -> some View {
        modifier(PageColumn(mobile: mobile, web: web))
    }
}

private struct AdaptiveWidth: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        let wide = width >= FinanceLayout.webBreakpoint
        return content
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { width = proxy.size.width }
                        .onChange(of: proxy.size.width) { value in width = value }
                }
            )
            .environment(\.financeWide, wide)
            .overlay(alignment: .bottomTrailing) {
                Text("\(Int(width)) pt · \(wide ? "web" : "móvil")")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Palette.textTertiary)
                    .padding(8)
                    .allowsHitTesting(false)
            }
    }
}

private struct PageColumn: ViewModifier {
    @Environment(\.financeWide) private var wide
    let mobile: CGFloat
    let web: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: wide ? web : mobile)
            .frame(maxWidth: .infinity)
    }
}
#endif
