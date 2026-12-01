#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import HubDesign

enum AccountPalettes {
    static let earth = ["#7c6f64", "#b07a72", "#928374", "#665c54", "#a89984", "#8f9f84", "#a58a94", "#5f5850"]
    static let sand = ["#cfc3ab", "#bdae93", "#a89984", "#928374", "#7c6f64", "#d9cfba", "#aa9f8b", "#c3b8a2"]
    static let groups: [(name: String, colors: [String])] = [("Tierra", earth), ("Arena", sand)]
}

enum AccountTint {
    static func color(_ account: Account) -> Color {
        if let custom = Color(hexString: account.color) { return custom }
        return account.isLiquid ? FinanceStyle.liquid : FinanceStyle.investment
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
