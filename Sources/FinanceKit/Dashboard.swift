import Foundation

public struct NetWorthPoint: Identifiable, Equatable, Sendable {
    public let day: Day
    public let value: Double

    public var id: Int { day.ordinal }
}

public struct CategoryTotal: Identifiable, Equatable, Sendable {
    public let name: String
    public let amount: Double

    public var id: String { name }
}

public enum Dashboard {
    public static func netWorth(
        transactions: [FinanceTransaction],
        total: Double,
        from: Day?,
        to: Day,
        maxPoints: Int = 240
    ) -> [NetWorthPoint] {
        var net: [String: Double] = [:]
        var earliest: Day?
        for tx in transactions where tx.splitOf == nil && tx.type != "transfer" {
            let effect = tx.type == "expense" ? -tx.amount : tx.amount
            net[tx.day, default: 0] += effect
            if let d = Day(key: tx.day), earliest.map({ d < $0 }) ?? true { earliest = d }
        }
        let start = from ?? earliest ?? to.adding(days: -29)
        guard start <= to else { return [] }

        var values: [Day: Double] = [:]
        var running = total
        var cursor = to
        while cursor >= start {
            values[cursor] = running
            running -= net[cursor.key] ?? 0
            cursor = cursor.adding(days: -1)
        }

        let span = to.ordinal - start.ordinal + 1
        let step = max(1, Int((Double(span) / Double(max(maxPoints, 1))).rounded(.up)))
        var points: [NetWorthPoint] = []
        var index = 0
        var day = start
        while day <= to {
            if index % step == 0 || day == to {
                points.append(NetWorthPoint(day: day, value: values[day] ?? total))
            }
            index += 1
            day = day.adding(days: 1)
        }
        return points
    }

    public static func categoryTotals(
        transactions: [FinanceTransaction],
        name: (String?) -> String?,
        limit: Int = 8
    ) -> [CategoryTotal] {
        var totals: [String: Double] = [:]
        for tx in transactions where tx.type == "expense" && tx.splitOf == nil {
            totals[name(tx.categoryId) ?? "Sin categoría", default: 0] += tx.amount
        }
        return totals
            .map { CategoryTotal(name: $0.key, amount: $0.value) }
            .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.name < $1.name }
            .prefix(limit)
            .map { $0 }
    }
}
