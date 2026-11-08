import Foundation

public enum BudgetLevel: Equatable, Sendable {
    case ok
    case warn
    case over
}

public enum BudgetRules {
    public static let warnAt = 0.8

    public static func level(progress: Double, over: Bool) -> BudgetLevel {
        if over { return .over }
        return progress >= warnAt ? .warn : .ok
    }

    public static func alerts(_ budgets: [Budget]) -> [Budget] {
        budgets.filter { $0.level != .ok }.sorted { $0.progress > $1.progress }
    }

    public static func percent(_ progress: Double) -> Int {
        MonthKey.jsRound(progress * 100)
    }
}

extension Budget {
    public var level: BudgetLevel { BudgetRules.level(progress: progress, over: over) }
}

public struct BudgetHistoryPoint: Decodable, Identifiable, Equatable, Sendable {
    public let month: String
    public let spent: Double
    public let amount: Double
    public let progress: Double
    public let over: Bool

    public var id: String { month }

    public var percent: Int { BudgetRules.percent(progress) }

    public var level: BudgetLevel {
        if over { return .over }
        return percent >= 90 ? .warn : .ok
    }
}

public struct BudgetHistoryRow: Decodable, Identifiable, Equatable, Sendable {
    public let categoryId: String
    public let categoryName: String
    public let series: [BudgetHistoryPoint]

    public var id: String { categoryId }
}

public struct BudgetUpsert: Encodable, Equatable, Sendable {
    public let categoryId: String
    public let periodKey: String
    public let amount: Double
    public let alias: String?

    public init(categoryId: String, periodKey: String, amount: Double, alias: String?) {
        self.categoryId = categoryId
        self.periodKey = periodKey
        self.amount = amount
        self.alias = alias
    }

    enum CodingKeys: String, CodingKey {
        case categoryId, periodKey, amount, alias
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(categoryId, forKey: .categoryId)
        try c.encode(periodKey, forKey: .periodKey)
        try c.encode(amount, forKey: .amount)
        try c.encode(alias, forKey: .alias)
    }
}
