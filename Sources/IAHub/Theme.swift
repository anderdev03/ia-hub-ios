#if canImport(SwiftUI)
import SwiftUI
import HubDesign

extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}

#if canImport(UIKit)
enum Theme {
    static let bg = Tokens.Hub.bg
    static let fg = Tokens.Hub.fg
    static let dim = Tokens.Hub.dim
    static let muted = Tokens.Hub.muted
    static let tan = Tokens.Colors.tan
    static let sage = Tokens.Colors.sage
    static let error = Tokens.Colors.rose
    static let bg0 = Tokens.Colors.bg0
    static let field = Tokens.Colors.bg1
    static let fieldFocus = Tokens.Colors.bg2

    static let mono = Tokens.Typography.mono(Tokens.FontSize.mobile.callout)
    static let monoSmall = Tokens.Typography.mono(Tokens.FontSize.mobile.caption)
    static let monoDate = Tokens.Typography.mono(13.6)
    static let monoNote = Tokens.Typography.mono(13.6)
    static let monoStatus = Tokens.Typography.mono(Tokens.FontSize.mobile.subhead)
}
#endif
#endif
