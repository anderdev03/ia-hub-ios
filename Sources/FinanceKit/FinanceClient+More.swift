import Foundation

extension FinanceClient {
    public func recurring(month: String? = nil) async throws -> RecurringResponse {
        let query = month.map { [URLQueryItem(name: "month", value: $0)] } ?? []
        return try await get("/transactions/recurring", query: query)
    }

    public func monthlyReport(month: String?) async throws -> MonthlyReport {
        let query = month.map { [URLQueryItem(name: "month", value: $0)] } ?? []
        return try await get("/reports/monthly", query: query)
    }

    public func currentBudgets() async throws -> [Budget] {
        try await get("/budgets")
    }

    public func budgetHistory(months: Int) async throws -> [BudgetHistoryRow] {
        try await get("/budgets/history", query: [URLQueryItem(name: "months", value: String(months))])
    }

    public func upsertBudget(_ budget: BudgetUpsert) async throws {
        try await sendVoid("PUT", "/budgets/upsert", body: Self.encode(budget))
    }

    public func deleteBudget(id: String) async throws {
        try await sendVoid("DELETE", "/budgets/\(id)")
    }

    public func createCategory(_ new: NewCategory) async throws {
        try await sendVoid("POST", "/categories", body: Self.encode(new))
    }

    public func updateCategory(id: String, changes: CategoryChanges) async throws {
        try await sendVoid("PUT", "/categories/\(id)", body: Self.encode(changes))
    }

    public func deleteCategory(id: String) async throws {
        try await sendVoid("DELETE", "/categories/\(id)")
    }

    public func propertyOverview() async throws -> PropertyOverview {
        try await get("/property")
    }

    public func updateProperty(_ update: PropertyUpdate) async throws {
        try await sendVoid("PUT", "/property", body: Self.encode(update))
    }

    public func setPaymentExcluded(id: String, excluded: Bool) async throws {
        try await sendVoid("PUT", "/transactions/\(id)", body: Self.encode(PaymentExclusion(excluded: excluded)))
    }

    public func adjustPayment(id: String, _ adjustment: PaymentAdjustment) async throws {
        try await sendVoid("PUT", "/transactions/\(id)", body: Self.encode(adjustment))
    }

    public func updateRecurringTemplate(id: String, _ changes: RecurringTemplateChanges) async throws {
        try await sendVoid("PUT", "/transactions/\(id)", body: Self.encode(changes))
    }

    public func registerPayment(_ request: RecurringPaymentRequest) async throws {
        try await sendVoid("POST", "/transactions", body: Self.encode(request.newTransaction))
    }
}
