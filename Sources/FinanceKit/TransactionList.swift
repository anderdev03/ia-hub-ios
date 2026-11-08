import Foundation

public struct DaySection: Identifiable, Equatable, Sendable {
    public let day: Day
    public let items: [FinanceTransaction]
    public let net: Double

    public var id: String { day.key }
}

public enum TransactionList {
    static let weekdayShort = ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"]
    static let monthShort = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]

    public static func sections(_ items: [FinanceTransaction]) -> [DaySection] {
        var order: [Day] = []
        var grouped: [Day: [FinanceTransaction]] = [:]
        for tx in items where tx.splitOf == nil {
            guard let day = Day(key: tx.day) else { continue }
            if grouped[day] == nil { order.append(day) }
            grouped[day, default: []].append(tx)
        }
        return order.sorted(by: >).map { day in
            let list = grouped[day] ?? []
            let net = list.reduce(0.0) { acc, tx in
                switch tx.type {
                case "income": return acc + tx.amount
                case "expense": return acc - tx.amount
                default: return acc
                }
            }
            return DaySection(day: day, items: list, net: net)
        }
    }

    public static func dayTitle(_ day: Day, today: Day) -> String {
        if day == today { return "Hoy" }
        if day == today.adding(days: -1) { return "Ayer" }
        return "\(weekdayShort[day.weekdayMondayFirst]) \(day.day) \(monthShort[day.month - 1])"
    }

    public static func monthBounds(_ month: Day) -> (from: String, to: String) {
        let first = month.firstOfMonth()
        let last = Day(year: first.year, month: first.month, day: Day.daysInMonth(year: first.year, month: first.month))
        return (first.key, last.key)
    }
}
