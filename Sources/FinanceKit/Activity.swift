import Foundation

public enum HomeRange: String, CaseIterable, Identifiable, Sendable {
    case today
    case week = "7d"
    case month
    case lastMonth = "last"
    case threeMonths = "3m"
    case sixMonths = "6m"
    case year
    case all

    public var id: String { rawValue }

    public static let mobileCases: [HomeRange] = [.today, .week, .month, .threeMonths, .sixMonths, .year, .all]

    public var sidebarLabel: String {
        switch self {
        case .today: return "Hoy"
        case .week: return "7 días"
        case .month: return "Este mes"
        case .lastMonth: return "Mes pasado"
        case .threeMonths: return "3 meses"
        case .sixMonths: return "6 meses"
        case .year: return "Este año"
        case .all: return "Todo"
        }
    }

    public var label: String {
        switch self {
        case .today: return "Día"
        case .week: return "Semana"
        case .month: return "Mes"
        case .lastMonth: return "Mes ant."
        case .threeMonths: return "3m"
        case .sixMonths: return "6m"
        case .year: return "Año"
        case .all: return "Todo"
        }
    }

    public var summaryLabel: String {
        switch self {
        case .today: return "Hoy"
        case .week: return "7 días"
        case .month: return "Este mes"
        case .lastMonth: return "Mes pasado"
        case .threeMonths: return "3 meses"
        case .sixMonths: return "6 meses"
        case .year: return "Este año"
        case .all: return "Todo el histórico"
        }
    }

    public func bounds(today: Day) -> (from: Day?, to: Day?) {
        switch self {
        case .today: return (today, today)
        case .week: return (today.adding(days: -6), today)
        case .month: return (today.firstOfMonth(), today)
        case .lastMonth:
            let first = today.firstOfMonth(offset: -1)
            return (first, Day(year: first.year, month: first.month, day: Day.daysInMonth(year: first.year, month: first.month)))
        case .threeMonths: return (today.firstOfMonth(offset: -2), today)
        case .sixMonths: return (today.firstOfMonth(offset: -5), today)
        case .year: return (Day(year: today.year, month: 1, day: 1), today)
        case .all: return (nil, nil)
        }
    }
}

public struct ActivityBucket: Identifiable, Equatable, Sendable {
    public let key: String
    public let label: String
    public let income: Double
    public let expense: Double

    public var id: String { key }

    public init(key: String, label: String, income: Double, expense: Double) {
        self.key = key
        self.label = label
        self.income = income
        self.expense = expense
    }
}

public struct ActivityChartData: Equatable, Sendable {
    public let title: String
    public let highlightKey: String?
    public let buckets: [ActivityBucket]

    public init(title: String, highlightKey: String?, buckets: [ActivityBucket]) {
        self.title = title
        self.highlightKey = highlightKey
        self.buckets = buckets
    }
}

public enum Activity {
    static let weekLabels = ["L", "M", "X", "J", "V", "S", "D"]
    static let monthLabels = ["E", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]

    static func sum(_ list: [FinanceTransaction], where test: (String) -> Bool) -> (income: Double, expense: Double) {
        var income = 0.0
        var expense = 0.0
        for t in list {
            if t.splitOf != nil { continue }
            let d = t.day
            if d.isEmpty || !test(d) { continue }
            if t.type == "income" { income += t.amount } else if t.type == "expense" { expense += t.amount }
        }
        return (income, expense)
    }

    public static func build(
        range: HomeRange,
        transactions: [FinanceTransaction],
        weekTransactions: [FinanceTransaction],
        today: Day
    ) -> ActivityChartData {
        switch range {
        case .today, .week:
            let monday = today.adding(days: -today.weekdayMondayFirst)
            let buckets = (0..<7).map { i -> ActivityBucket in
                let key = monday.adding(days: i).key
                let s = sum(weekTransactions) { $0 == key }
                return ActivityBucket(key: key, label: weekLabels[i], income: s.income, expense: s.expense)
            }
            return ActivityChartData(title: "Esta semana", highlightKey: today.key, buckets: buckets)

        case .all:
            var years: [String: (income: Double, expense: Double)] = [:]
            for t in transactions where t.splitOf == nil {
                let y = String(t.day.prefix(4))
                if y.isEmpty { continue }
                var e = years[y] ?? (0, 0)
                if t.type == "income" { e.income += t.amount } else if t.type == "expense" { e.expense += t.amount }
                years[y] = e
            }
            let buckets = years.keys.sorted().map { y in
                ActivityBucket(key: y, label: y, income: years[y]!.income, expense: years[y]!.expense)
            }
            return ActivityChartData(title: "Histórico", highlightKey: String(today.year), buckets: buckets)

        case .year:
            let buckets = (1...12).map { m -> ActivityBucket in
                let prefix = String(format: "%04d-%02d", today.year, m)
                let s = sum(transactions) { $0.hasPrefix(prefix) }
                return ActivityBucket(key: prefix, label: monthLabels[m - 1], income: s.income, expense: s.expense)
            }
            return ActivityChartData(title: "Este año", highlightKey: today.monthKey, buckets: buckets)

        case .month, .lastMonth:
            let ref = range == .lastMonth ? today.firstOfMonth(offset: -1) : today
            let dim = Day.daysInMonth(year: ref.year, month: ref.month)
            var buckets: [ActivityBucket] = []
            var start = 1
            while start <= dim {
                let end = min(start + 6, dim)
                let from = String(format: "%04d-%02d-%02d", ref.year, ref.month, start)
                let to = String(format: "%04d-%02d-%02d", ref.year, ref.month, end)
                let s = sum(transactions) { $0 >= from && $0 <= to }
                buckets.append(
                    ActivityBucket(
                        key: from,
                        label: String(format: "%02d..%02d", start, end),
                        income: s.income,
                        expense: s.expense
                    )
                )
                start += 7
            }
            let highlight: String? = range == .lastMonth ? nil : String(
                format: "%04d-%02d-%02d",
                today.year,
                today.month,
                1 + ((today.day - 1) / 7) * 7
            )
            return ActivityChartData(title: range == .lastMonth ? "Mes pasado" : "Este mes", highlightKey: highlight, buckets: buckets)

        case .threeMonths, .sixMonths:
            let from = range.bounds(today: today).from ?? today.firstOfMonth()
            var buckets: [ActivityBucket] = []
            var cursor = from.firstOfMonth()
            let last = today.firstOfMonth()
            while cursor <= last {
                let prefix = cursor.monthKey
                let s = sum(transactions) { $0.hasPrefix(prefix) }
                buckets.append(
                    ActivityBucket(key: prefix, label: monthLabels[cursor.month - 1], income: s.income, expense: s.expense)
                )
                cursor = cursor.firstOfMonth(offset: 1)
            }
            return ActivityChartData(title: "\(buckets.count) meses", highlightKey: today.monthKey, buckets: buckets)
        }
    }
}
