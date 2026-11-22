import XCTest
@testable import FinanceKit

final class DashboardTests: XCTestCase {
    private func tx(_ id: String, _ type: String, _ amount: Double, _ date: String, category: String? = nil) -> FinanceTransaction {
        FinanceTransaction(id: id, accountId: "a", type: type, amount: amount, date: date, categoryId: category)
    }

    func testNetWorthWalksBackwardsFromTotal() {
        let today = Day(year: 2026, month: 11, day: 3)
        let points = Dashboard.netWorth(
            transactions: [tx("1", "expense", 10, "2026-11-02T00:00:00"), tx("2", "income", 50, "2026-11-03T00:00:00")],
            total: 200,
            from: Day(year: 2026, month: 11, day: 1),
            to: today
        )
        XCTAssertEqual(points.map(\.value), [160, 150, 200])
    }

    func testNetWorthIgnoresTransfersAndSplits() {
        let points = Dashboard.netWorth(
            transactions: [tx("1", "transfer", 99, "2026-11-02T00:00:00")],
            total: 100,
            from: Day(year: 2026, month: 11, day: 1),
            to: Day(year: 2026, month: 11, day: 3)
        )
        XCTAssertEqual(points.map(\.value), [100, 100, 100])
    }

    func testNetWorthDownsamplesLongRanges() {
        let points = Dashboard.netWorth(
            transactions: [],
            total: 1,
            from: Day(year: 2024, month: 1, day: 1),
            to: Day(year: 2026, month: 11, day: 3),
            maxPoints: 100
        )
        XCTAssertLessThanOrEqual(points.count, 101)
        XCTAssertEqual(points.last?.day, Day(year: 2026, month: 11, day: 3))
    }

    func testCategoryTotalsSortedAndLimited() {
        let items = [
            tx("1", "expense", 10, "2026-11-01", category: "c1"),
            tx("2", "expense", 30, "2026-11-01", category: "c2"),
            tx("3", "expense", 5, "2026-11-01", category: "c1"),
            tx("4", "income", 999, "2026-11-01", category: "c2"),
        ]
        let totals = Dashboard.categoryTotals(transactions: items, name: { $0 == "c1" ? "Casa" : "Ocio" }, limit: 1)
        XCTAssertEqual(totals, [CategoryTotal(name: "Ocio", amount: 30)])
    }

    func testCumulativeSumsPositiveAndNegativeDays() {
        let points = Dashboard.cumulative(
            transactions: [tx("1", "expense", 10, "2026-11-01T00:00:00"), tx("2", "income", 40, "2026-11-02T00:00:00")],
            from: Day(year: 2026, month: 11, day: 1),
            to: Day(year: 2026, month: 11, day: 3)
        )
        XCTAssertEqual(points.map(\.expense), [10, 10, 10])
        XCTAssertEqual(points.map(\.income), [0, 40, 40])
    }

    func testAccountSeriesHandlesTransfers() {
        let accounts = [
            Account(id: "a", name: "A", type: "bank", balance: 70),
            Account(id: "b", name: "B", type: "bank", balance: 130),
        ]
        let transfer = FinanceTransaction(id: "t", accountId: "a", type: "transfer", amount: 30, date: "2026-11-02T00:00:00", transferToAccountId: "b")
        let points = Dashboard.accountSeries(
            transactions: [transfer],
            accounts: accounts,
            from: Day(year: 2026, month: 11, day: 1),
            to: Day(year: 2026, month: 11, day: 2)
        )
        let a = points.filter { $0.accountId == "a" }.map(\.value)
        let b = points.filter { $0.accountId == "b" }.map(\.value)
        XCTAssertEqual(a, [100, 70])
        XCTAssertEqual(b, [100, 130])
    }

    func testTopExpensesOrdered() {
        let items = [tx("1", "expense", 5, "2026-11-01"), tx("2", "expense", 50, "2026-11-01"), tx("3", "income", 500, "2026-11-01")]
        XCTAssertEqual(Dashboard.topExpenses(transactions: items, limit: 2).map(\.id), ["2", "1"])
    }

    func testMonthlyGroupsIncomeAndExpense() {
        let items = [
            tx("1", "income", 100, "2026-10-03"), tx("2", "expense", 40, "2026-10-04"),
            tx("3", "expense", 10, "2026-11-01"), tx("4", "transfer", 999, "2026-11-01"),
        ]
        let months = Dashboard.monthly(transactions: items)
        XCTAssertEqual(months.map(\.key), ["2026-10", "2026-11"])
        XCTAssertEqual(months[0].income, 100)
        XCTAssertEqual(months[1].expense, 10)
    }
}
