#if canImport(SwiftUI)
import SwiftUI
import HubDesign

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
