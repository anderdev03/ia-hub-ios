import XCTest
@testable import FinanceKit

final class ActivityTests: XCTestCase {
    private func tx(_ id: String, _ type: String, _ amount: Double, _ date: String, split: String? = nil) -> FinanceTransaction {
        FinanceTransaction(id: id, accountId: "a", type: type, amount: amount, date: date, splitOf: split)
    }

    func testWeekBucketsMondayToSunday() {
        let today = Day(key: "2026-11-08")!
        let week = [tx("1", "expense", 10, "2026-11-02T00:00:00"), tx("2", "income", 50, "2026-11-08T00:00:00")]
        let data = Activity.build(range: .week, transactions: [], weekTransactions: week, today: today)
        XCTAssertEqual(data.buckets.map(\.label), ["L", "M", "X", "J", "V", "S", "D"])
        XCTAssertEqual(data.buckets[0].expense, 10)
        XCTAssertEqual(data.buckets[6].income, 50)
        XCTAssertEqual(data.highlightKey, "2026-11-08")
    }

    func testMonthBucketsWeeklyChunks() {
        let today = Day(key: "2026-11-10")!
        let list = [tx("1", "expense", 5, "2026-11-03"), tx("2", "expense", 7, "2026-11-09"), tx("3", "expense", 99, "2026-11-09", split: "x")]
        let data = Activity.build(range: .month, transactions: list, weekTransactions: [], today: today)
        XCTAssertEqual(data.buckets.map(\.label), ["01..07", "08..14", "15..21", "22..28", "29..30"])
        XCTAssertEqual(data.buckets[0].expense, 5)
        XCTAssertEqual(data.buckets[1].expense, 7)
        XCTAssertEqual(data.highlightKey, "2026-11-08")
    }

    func testYearBucketsTwelveMonths() {
        let today = Day(key: "2026-11-08")!
        let list = [tx("1", "income", 100, "2026-02-14")]
        let data = Activity.build(range: .year, transactions: list, weekTransactions: [], today: today)
        XCTAssertEqual(data.buckets.count, 12)
        XCTAssertEqual(data.buckets[1].income, 100)
        XCTAssertEqual(data.highlightKey, "2026-11")
    }

    func testThreeMonthsBuckets() {
        let today = Day(key: "2026-11-08")!
        let data = Activity.build(range: .threeMonths, transactions: [], weekTransactions: [], today: today)
        XCTAssertEqual(data.buckets.map(\.key), ["2026-09", "2026-10", "2026-11"])
        XCTAssertEqual(data.title, "3 meses")
    }

    func testAllGroupsByYear() {
        let today = Day(key: "2026-11-08")!
        let list = [tx("1", "expense", 1, "2024-05-01"), tx("2", "expense", 2, "2026-05-01")]
        let data = Activity.build(range: .all, transactions: list, weekTransactions: [], today: today)
        XCTAssertEqual(data.buckets.map(\.key), ["2024", "2026"])
    }

    func testPatrimonySplitsLiquidAndInvestment() {
        let accounts = [
            Account(id: "1", name: "Banco", type: "bank", balance: 1000),
            Account(id: "2", name: "Efectivo", type: "cash", balance: 50),
            Account(id: "3", name: "Fondo", type: "investment", balance: 2000),
            Account(id: "4", name: "Viejo", type: "bank", balance: 999, isArchived: true),
        ]
        let p = Patrimony(accounts: accounts, property: PropertyTotals(paid: 30000, remaining: 120000))
        XCTAssertEqual(p.liquid, 1050)
        XCTAssertEqual(p.investment, 2000)
        XCTAssertEqual(p.total, 3050)
        XCTAssertEqual(p.propertyRemaining, 120000)
    }

    func testMoneyHidden() {
        XCTAssertEqual(Money.format(12.5, hidden: true), "••••")
    }

    func testLastMonthBoundsCoverThePreviousMonth() {
        let bounds = HomeRange.lastMonth.bounds(today: Day(year: 2026, month: 3, day: 15))
        XCTAssertEqual(bounds.from, Day(year: 2026, month: 2, day: 1))
        XCTAssertEqual(bounds.to, Day(year: 2026, month: 2, day: 28))
    }

    func testLastMonthAcrossYearBoundary() {
        let bounds = HomeRange.lastMonth.bounds(today: Day(year: 2026, month: 1, day: 5))
        XCTAssertEqual(bounds.from, Day(year: 2025, month: 12, day: 1))
        XCTAssertEqual(bounds.to, Day(year: 2025, month: 12, day: 31))
    }
}
