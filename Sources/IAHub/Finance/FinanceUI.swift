#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import FinanceKit

enum BudgetStyle {
    static func color(_ level: BudgetLevel) -> Color {
        switch level {
        case .over: return FinanceStyle.expense
        case .warn: return FinanceStyle.property
        case .ok: return FinanceStyle.liquid
        }
    }
}

extension Binding where Value == Day {
    var asDate: Binding<Date> {
        Binding<Date>(get: { wrappedValue.date() }, set: { wrappedValue = Day(date: $0) })
    }
}
#endif
