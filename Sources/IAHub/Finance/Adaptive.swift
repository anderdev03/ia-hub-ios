#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign

enum FinanceLayout {
    static let webBreakpoint = Tokens.Breakpoint.lg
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
