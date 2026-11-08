import Foundation

public struct ReportCategory: Decodable, Identifiable, Equatable, Sendable {
    public let categoryId: String?
    public let name: String
    public let amount: Double
    public let prevAmount: Double
    public let delta: Double

    public var id: String { categoryId ?? "none:\(name)" }

    public init(categoryId: String?, name: String, amount: Double, prevAmount: Double, delta: Double) {
        self.categoryId = categoryId
        self.name = name
        self.amount = amount
        self.prevAmount = prevAmount
        self.delta = delta
    }
}

public struct ReportDaily: Decodable, Equatable, Sendable {
    public let cur: [Double?]
    public let prev: [Double?]

    public init(cur: [Double?], prev: [Double?]) {
        self.cur = cur
        self.prev = prev
    }
}

public struct MonthlyReport: Decodable, Equatable, Sendable {
    public let month: String
    public let prevMonth: String
    public let income: Double
    public let expense: Double
    public let net: Double
    public let prev: Totals
    public let daily: ReportDaily
    public let categories: [ReportCategory]

    public var risers: [ReportCategory] {
        Array(
            categories
                .filter { $0.delta > 0 && $0.prevAmount > 0 }
                .sorted { $0.delta > $1.delta }
                .prefix(3)
        )
    }

    public var spent: [ReportCategory] { categories.filter { $0.amount > 0 } }

    public var maxAmount: Double { max(categories.map(\.amount).max() ?? 0, 1) }

    public var pace: ReportPace {
        let day = daily.cur.compactMap { $0 }.count
        let lastCur = daily.cur.reversed().compactMap { $0 }.first ?? 0
        let prevAtDay: Double = (day >= 1 && day <= daily.prev.count) ? (daily.prev[day - 1] ?? 0) : 0
        return ReportPace(day: day, prevAtDay: prevAtDay, diff: MonthKey.jsRound(lastCur - prevAtDay))
    }

    public var days: [ReportDay] {
        let length = max(daily.cur.count, daily.prev.count)
        return (0..<length).map { index in
            ReportDay(
                day: index + 1,
                cur: index < daily.cur.count ? daily.cur[index] : nil,
                prev: index < daily.prev.count ? daily.prev[index] : nil
            )
        }
    }
}

public struct ReportPace: Equatable, Sendable {
    public let day: Int
    public let prevAtDay: Double
    public let diff: Int
}

public struct ReportDay: Identifiable, Equatable, Sendable {
    public let day: Int
    public let cur: Double?
    public let prev: Double?

    public var id: Int { day }
}

public enum MonthKey {
    public static func current(today: Day) -> String {
        today.monthKey
    }

    public static func shift(_ key: String, by delta: Int) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]) else { return key }
        return Day(year: year, month: month, day: 1).firstOfMonth(offset: delta).monthKey
    }

    public static func label(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]), (1...12).contains(month) else { return key }
        return "\(Day.monthNames[month - 1]) \(year)"
    }

    public static func parts(_ key: String) -> (year: Int, month: Int)? {
        let pieces = key.split(separator: "-")
        guard pieces.count == 2, let year = Int(pieces[0]), let month = Int(pieces[1]), (1...12).contains(month) else { return nil }
        return (year, month)
    }

    public static func monthName(_ key: String) -> String {
        label(key).split(separator: " ").first.map(String.init) ?? key
    }

    public static func shortLabel(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]), (1...12).contains(month) else { return key }
        return "\(Day.shortMonthNames[month - 1]) \(String(format: "%02d", year % 100))"
    }

    public static func jsRound(_ value: Double) -> Int {
        Int((value + 0.5).rounded(.down))
    }

    public static func deltaPercent(current: Double, previous: Double) -> Int? {
        guard previous != 0 else { return nil }
        return jsRound(((current - previous) / previous) * 100)
    }
}
