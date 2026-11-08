import Foundation

public struct AccountSeriesPoint: Identifiable, Equatable, Sendable {
    public let date: String
    public let balance: Double
    public let income: Double
    public let expense: Double

    public var id: String { date }
}

public enum AccountSeries {
    static func round2(_ value: Double) -> Double {
        Double(MonthKey.jsRound(value * 100)) / 100
    }

    public static func build(transactions: [FinanceTransaction], balance: Double, from: Day) -> [AccountSeriesPoint] {
        let net = transactions.reduce(0.0) { $0 + ($1.type == "income" ? $1.amount : -$1.amount) }
        var running = balance - net
        var order: [String] = [from.key]
        var entries: [String: (balance: Double, income: Double, expense: Double)] = [
            from.key: (round2(running), 0, 0),
        ]
        for tx in transactions {
            running += tx.type == "income" ? tx.amount : -tx.amount
            let key = tx.day
            var entry = entries[key] ?? (0, 0, 0)
            if tx.type == "income" { entry.income += tx.amount } else { entry.expense += tx.amount }
            entry.balance = round2(running)
            if entries[key] == nil { order.append(key) }
            entries[key] = entry
        }
        return order.map { key in
            let entry = entries[key] ?? (0, 0, 0)
            return AccountSeriesPoint(date: key, balance: entry.balance, income: round2(entry.income), expense: round2(entry.expense))
        }
    }

    public static func oneYearBack(from today: Day) -> Day {
        let first = Day(year: today.year - 1, month: today.month, day: 1)
        let last = Day.daysInMonth(year: first.year, month: first.month)
        return Day(year: first.year, month: first.month, day: min(today.day, last))
    }
}
