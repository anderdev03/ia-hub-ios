import Foundation

public struct Patrimony: Equatable, Sendable {
    public let liquid: Double
    public let investment: Double
    public let propertyPaid: Double
    public let propertyRemaining: Double?

    public var total: Double { liquid + investment }

    public var liquidPercent: Double { total > 0 ? liquid / total * 100 : 0 }
    public var investmentPercent: Double { total > 0 ? investment / total * 100 : 0 }

    public func reserve(pendingExpense: Double?) -> Double? {
        pendingExpense.map { liquid - $0 }
    }

    public init(liquid: Double, investment: Double, propertyPaid: Double, propertyRemaining: Double?) {
        self.liquid = liquid
        self.investment = investment
        self.propertyPaid = propertyPaid
        self.propertyRemaining = propertyRemaining
    }

    public init(accounts: [Account], property: PropertyTotals?) {
        let active = accounts.filter { !$0.isArchived }
        self.init(
            liquid: active.filter(\.isLiquid).reduce(0) { $0 + $1.balance },
            investment: active.filter { !$0.isLiquid }.reduce(0) { $0 + $1.balance },
            propertyPaid: property?.paid ?? 0,
            propertyRemaining: property?.remaining
        )
    }
}

public struct HomeSnapshot: Equatable, Sendable {
    public let range: HomeRange
    public let today: Day
    public let accounts: [Account]
    public let categories: [FinanceCategory]
    public let transactions: [FinanceTransaction]
    public let weekTransactions: [FinanceTransaction]
    public let totals: Totals
    public let property: PropertyTotals?
    public let recurring: RecurringResponse?
    public let budgets: [Budget]

    public var patrimony: Patrimony { Patrimony(accounts: accounts, property: property) }

    public var pendingRecurringExpense: Double? {
        recurring.map { response in
            response.items.filter { $0.payment == nil && $0.type == "expense" }.reduce(0) { $0 + $1.amount }
        }
    }

    public var reserve: Double? { patrimony.reserve(pendingExpense: pendingRecurringExpense) }

    public var budgetAlerts: [Budget] { BudgetRules.alerts(budgets) }

    public var recurringSummary: RecurringSummary? {
        recurring.map { RecurringSummary(items: $0.items, month: $0.month, today: today) }
    }

    public var activity: ActivityChartData {
        Activity.build(range: range, transactions: transactions, weekTransactions: weekTransactions, today: today)
    }

    public var recent: [FinanceTransaction] {
        Array(transactions.filter { $0.splitOf == nil }.prefix(8))
    }

    public func categoryName(for id: String?) -> String? {
        guard let id else { return nil }
        return categories.first { $0.id == id }?.name
    }
}

public enum Money {
    public static func editableText(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(format: "%.2f", value)
    }

    public static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value > 0, value.isFinite else { return nil }
        return (value * 100).rounded() / 100
    }

    public static func format(_ value: Double, currency: String = "EUR", hidden: Bool = false) -> String {
        if hidden { return "••••" }
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = currency
        f.locale = Locale(identifier: "es_ES")
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 2
        return f.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

public struct HomeStatic: Equatable, Sendable {
    public let today: Day
    public let accounts: [Account]
    public let categories: [FinanceCategory]
    public let weekTransactions: [FinanceTransaction]
    public let property: PropertyTotals?
    public let recurring: RecurringResponse?
    public let budgets: [Budget]
}

public struct HomeRangeData: Equatable, Sendable {
    public let range: HomeRange
    public let totals: Totals
    public let transactions: [FinanceTransaction]
}

extension HomeSnapshot {
    public init(base: HomeStatic, data: HomeRangeData) {
        self.init(
            range: data.range,
            today: base.today,
            accounts: base.accounts,
            categories: base.categories,
            transactions: data.transactions,
            weekTransactions: base.weekTransactions,
            totals: data.totals,
            property: base.property,
            recurring: base.recurring,
            budgets: base.budgets
        )
    }
}

extension FinanceClient {
    public func loadHome(
        range: HomeRange,
        now: Date = Date(),
        timeZone: TimeZone = TimeZone(identifier: "Europe/Madrid") ?? .current,
        maxPages: Int = 15
    ) async throws -> HomeSnapshot {
        let today = Day.today(now: now, timeZone: timeZone)
        async let base = loadHomeStatic(now: now, timeZone: timeZone)
        async let data = loadHomeRange(range, today: today, maxPages: maxPages)
        return HomeSnapshot(base: try await base, data: try await data)
    }

    public func loadHomeStatic(
        now: Date = Date(),
        timeZone: TimeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
    ) async throws -> HomeStatic {
        let today = Day.today(now: now, timeZone: timeZone)
        let monday = today.adding(days: -today.weekdayMondayFirst)
        let sunday = monday.adding(days: 6)

        async let accounts = self.accounts()
        async let categories = self.categoriesOrEmpty()
        async let property = self.propertyTotalsOrNil()
        async let week = self.transactions(from: monday.key, to: sunday.key, page: 1)
        async let recurring = self.recurringOrNil()
        async let budgets = self.currentBudgetsOrEmpty()

        return HomeStatic(
            today: today,
            accounts: try await accounts,
            categories: await categories,
            weekTransactions: try await week.items,
            property: await property,
            recurring: await recurring,
            budgets: await budgets
        )
    }

    public func loadHomeRange(_ range: HomeRange, today: Day, maxPages: Int = 15) async throws -> HomeRangeData {
        let bounds = range.bounds(today: today)
        let from = bounds.from?.key
        let to = bounds.to?.key

        async let totals = self.cashflow(from: from ?? "2000-01-01", to: to ?? "2100-01-01")
        async let first = self.transactions(from: from, to: to, page: 1)

        let firstPage = try await first
        var all = firstPage.items
        if firstPage.totalPages > 1 {
            let lastPage = min(firstPage.totalPages, maxPages)
            let rest = try await withThrowingTaskGroup(of: (Int, [FinanceTransaction]).self) { group in
                for p in 2...lastPage {
                    group.addTask { (p, try await self.transactions(from: from, to: to, page: p).items) }
                }
                var collected: [(Int, [FinanceTransaction])] = []
                for try await item in group { collected.append(item) }
                return collected.sorted { $0.0 < $1.0 }
            }
            for (_, items) in rest { all.append(contentsOf: items) }
        }

        return HomeRangeData(range: range, totals: try await totals, transactions: all)
    }

    func categoriesOrEmpty() async -> [FinanceCategory] {
        if let first = try? await categories() { return first }
        return (try? await categories()) ?? []
    }

    func recurringOrNil() async -> RecurringResponse? {
        if let first = try? await recurring() { return first }
        return try? await recurring()
    }

    func currentBudgetsOrEmpty() async -> [Budget] {
        if let first = try? await currentBudgets() { return first }
        return (try? await currentBudgets()) ?? []
    }

    func propertyTotalsOrNil() async -> PropertyTotals? {
        if let first = try? await property().totals { return first }
        return try? await property().totals
    }
}
