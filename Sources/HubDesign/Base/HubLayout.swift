#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public enum HubLayout {
    public static let webBreakpoint = Tokens.Breakpoint.lg
    public static let mobileColumn: CGFloat = 640
    public static let listColumn: CGFloat = 820
    public static let webColumn: CGFloat = 1180
    public static let sideColumn: CGFloat = 380
}

private struct HubWideKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    public var hubWide: Bool {
        get { self[HubWideKey.self] }
        set { self[HubWideKey.self] = newValue }
    }
}

extension View {
    public func pageColumn(
        mobile: CGFloat = HubLayout.mobileColumn,
        web: CGFloat = HubLayout.listColumn
    ) -> some View {
        modifier(PageColumn(mobile: mobile, web: web))
    }
}

private struct PageColumn: ViewModifier {
    @Environment(\.hubWide) private var wide
    let mobile: CGFloat
    let web: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: wide ? web : mobile)
            .frame(maxWidth: .infinity)
    }
}

public struct HubBackground: View {
    public init() {}

    public var body: some View {
        Palette.bg0.ignoresSafeArea()
    }
}
#endif
