import Foundation

public struct NetWorthPoint: Identifiable, Equatable, Sendable {
    public let day: Day
    public let value: Double

    public var id: Int { day.ordinal }
}

public struct AccountPoint: Identifiable, Equatable, Sendable {
    public let accountId: String
    public let day: Day
    public let value: Double

    public var id: String { accountId + "|" + day.key }
}

public struct CumulativePoint: Identifiable, Equatable, Sendable {
    public let day: Day
    public let income: Double
    public let expense: Double

    public var id: Int { day.ordinal }
}

public struct MonthTotal: Identifiable, Equatable, Sendable {
    public let key: String
    public let income: Double
    public let expense: Double

    public var id: String { key }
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

    public static func accountSeries(
        transactions: [FinanceTransaction],
        accounts: [Account],
        from: Day?,
        to: Day,
        maxPoints: Int = 120
    ) -> [AccountPoint] {
        let active = accounts.filter { !$0.isArchived }
        var deltas: [String: [String: Double]] = [:]
        var earliest: Day?
        for tx in transactions where tx.splitOf == nil {
            var day = deltas[tx.day] ?? [:]
            switch tx.type {
            case "transfer":
                day[tx.accountId, default: 0] -= tx.amount
                if let target = tx.transferToAccountId { day[target, default: 0] += tx.amount }
            case "income", "adjustment":
                day[tx.accountId, default: 0] += tx.amount
            case "expense":
                day[tx.accountId, default: 0] -= tx.amount
            default:
                break
            }
            deltas[tx.day] = day
            if let d = Day(key: tx.day), earliest.map({ d < $0 }) ?? true { earliest = d }
        }
        let start = from ?? earliest ?? to.adding(days: -29)
        guard start <= to else { return [] }

        var balances = Dictionary(uniqueKeysWithValues: active.map { ($0.id, $0.balance) })
        var snapshots: [Day: [String: Double]] = [:]
        var cursor = to
        while cursor >= start {
            snapshots[cursor] = balances
            for (id, delta) in deltas[cursor.key] ?? [:] { balances[id, default: 0] -= delta }
            cursor = cursor.adding(days: -1)
        }

        let step = sampleStep(from: start, to: to, maxPoints: maxPoints)
        var points: [AccountPoint] = []
        var index = 0
        var day = start
        while day <= to {
            if index % step == 0 || day == to {
                let snapshot = snapshots[day] ?? [:]
                for account in active {
                    points.append(AccountPoint(accountId: account.id, day: day, value: snapshot[account.id] ?? account.balance))
                }
            }
            index += 1
            day = day.adding(days: 1)
        }
        return points
    }

    public static func cumulative(
        transactions: [FinanceTransaction],
        from: Day?,
        to: Day,
        maxPoints: Int = 120
    ) -> [CumulativePoint] {
        var net: [String: Double] = [:]
        var earliest: Day?
        for tx in transactions where tx.splitOf == nil && tx.type != "transfer" {
            net[tx.day, default: 0] += tx.type == "expense" ? -tx.amount : tx.amount
            if let d = Day(key: tx.day), earliest.map({ d < $0 }) ?? true { earliest = d }
        }
        let start = from ?? earliest ?? to.adding(days: -29)
        guard start <= to else { return [] }

        let step = sampleStep(from: start, to: to, maxPoints: maxPoints)
        var points: [CumulativePoint] = []
        var income = 0.0
        var expense = 0.0
        var index = 0
        var day = start
        while day <= to {
            let value = net[day.key] ?? 0
            income += max(0, value)
            expense += max(0, -value)
            if index % step == 0 || day == to {
                points.append(CumulativePoint(day: day, income: income, expense: expense))
            }
            index += 1
            day = day.adding(days: 1)
        }
        return points
    }

    public static func topExpenses(transactions: [FinanceTransaction], limit: Int = 3) -> [FinanceTransaction] {
        transactions
            .filter { $0.type == "expense" && $0.splitOf == nil }
            .sorted { $0.amount > $1.amount }
            .prefix(limit)
            .map { $0 }
    }

    private static func sampleStep(from: Day, to: Day, maxPoints: Int) -> Int {
        let span = to.ordinal - from.ordinal + 1
        return max(1, Int((Double(span) / Double(max(maxPoints, 1))).rounded(.up)))
    }

    public static func monthly(transactions: [FinanceTransaction]) -> [MonthTotal] {
        var map: [String: (income: Double, expense: Double)] = [:]
        for tx in transactions where tx.splitOf == nil {
            let key = String(tx.day.prefix(7))
            guard key.count == 7 else { continue }
            var entry = map[key] ?? (0, 0)
            if tx.type == "income" { entry.income += tx.amount }
            if tx.type == "expense" { entry.expense += tx.amount }
            map[key] = entry
        }
        return map.keys.sorted().map { MonthTotal(key: $0, income: map[$0]!.income, expense: map[$0]!.expense) }
    }
}
