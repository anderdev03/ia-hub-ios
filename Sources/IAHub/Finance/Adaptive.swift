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

private struct WidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

extension View {
    func trackingWidth(_ width: Binding<CGFloat>) -> some View {
        self
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: WidthKey.self, value: proxy.size.width)
                }
            )
            .onPreferenceChange(WidthKey.self) { value in
                if abs(width.wrappedValue - value) > 0.5 { width.wrappedValue = value }
            }
    }

    func pageColumn(
        mobile: CGFloat = FinanceLayout.mobileColumn,
        web: CGFloat = FinanceLayout.listColumn
    ) -> some View {
        modifier(PageColumn(mobile: mobile, web: web))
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
