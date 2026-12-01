import XCTest
@testable import FinanceKit

final class ManagementTests: XCTestCase {
    private func encoded<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try FinanceClient.encode(value)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testBudgetLevelsAndAlerts() {
        func budget(_ id: String, progress: Double, over: Bool) -> Budget {
            Budget(id: id, categoryId: id, categoryName: id, amount: 100, spent: progress * 100, remaining: 100 - progress * 100, progress: progress, over: over)
        }
        XCTAssertEqual(budget("a", progress: 0.79, over: false).level, .ok)
        XCTAssertEqual(budget("a", progress: 0.8, over: false).level, .warn)
        XCTAssertEqual(budget("a", progress: 1.2, over: true).level, .over)
        let alerts = BudgetRules.alerts([budget("a", progress: 0.1, over: false), budget("b", progress: 0.85, over: false), budget("c", progress: 1.3, over: true)])
        XCTAssertEqual(alerts.map(\.id), ["c", "b"])
        XCTAssertEqual(BudgetRules.percent(0.855), 86)
    }

    func testBudgetUpsertSendsNullAliasToClearIt() throws {
        let json = try encoded(BudgetUpsert(categoryId: "c1", periodKey: "2026-11", amount: 250, alias: nil))
        XCTAssertEqual(json["category_id"] as? String, "c1")
        XCTAssertEqual(json["period_key"] as? String, "2026-11")
        XCTAssertTrue(json["alias"] is NSNull)
        let named = try encoded(BudgetUpsert(categoryId: "c1", periodKey: "2026-11", amount: 250, alias: "Súper"))
        XCTAssertEqual(named["alias"] as? String, "Súper")
    }

    func testBudgetHistoryDecodesAndLevels() throws {
        let text = """
        [{"category_id":"c1","category_name":"Comida","series":[
        {"month":"2026-10","spent":90,"amount":100,"progress":0.9,"over":false},
        {"month":"2026-11","spent":130,"amount":100,"progress":1.3,"over":true},
        {"month":"2026-09","spent":10,"amount":100,"progress":0.1,"over":false}]}]
        """
        let rows: [BudgetHistoryRow] = try FinanceClient.decode(Data(text.utf8))
        let series = try XCTUnwrap(rows.first).series
        XCTAssertEqual(series.map(\.level), [.warn, .over, .ok])
        XCTAssertEqual(series[0].percent, 90)
    }

    func testCategoryUpdateKeepsExplicitNullsForParentAndIcon() throws {
        let json = try encoded(CategoryChanges(name: "Comida", parentCategoryId: nil, icon: nil, type: "expense"))
        XCTAssertTrue(json["parent_category_id"] is NSNull)
        XCTAssertTrue(json["icon"] is NSNull)
        XCTAssertEqual(json["name"] as? String, "Comida")
        let json2 = try encoded(CategoryChanges(name: nil, parentCategoryId: "p", icon: "Car", type: "income"))
        XCTAssertNil(json2["name"])
        XCTAssertEqual(json2["parent_category_id"] as? String, "p")
    }

    func testCategoryTreeParentOptionsExcludeDescendantsAndOtherKinds() {
        let grandchild = FinanceCategory(id: "g", name: "g", parentCategoryId: "c", type: "expense")
        let child = FinanceCategory(id: "c", name: "c", parentCategoryId: "r", type: "expense", children: [grandchild])
        let root = FinanceCategory(id: "r", name: "r", type: "expense", children: [child])
        let other = FinanceCategory(id: "i", name: "i", type: "income")
        let tree = [root, other]
        XCTAssertEqual(CategoryTree.descendantIds(of: "r", in: tree), ["r", "c", "g"])
        XCTAssertEqual(CategoryTree.parentOptions(for: child, kind: .expense, in: tree).map(\.id), ["r"])
        XCTAssertEqual(CategoryTree.parentOptions(for: nil, kind: .income, in: tree).map(\.id), ["i"])
        XCTAssertEqual(CategoryTree.roots(tree, kind: .expense).map(\.id), ["r"])
    }

    func testSameNameCategoryInExpenseAndIncomeStaysInItsKind() throws {
        let income = FinanceCategory(id: "inv-in", name: "Inversiones", type: "income")
        let expense = FinanceCategory(id: "inv-out", name: "Inversiones", type: "expense")
        let tree = [income, expense]
        XCTAssertEqual(CategoryTree.roots(tree, kind: .expense).map(\.id), ["inv-out"])
        XCTAssertEqual(CategoryTree.roots(tree, kind: .income).map(\.id), ["inv-in"])
        let body = try encoded(NewCategory(name: "Inversiones", parentCategoryId: nil, icon: "TrendingUp", type: "expense"))
        XCTAssertEqual(body["type"] as? String, "expense")
        XCTAssertEqual(body["name"] as? String, "Inversiones")
        XCTAssertTrue(body["parent_category_id"] is NSNull)
    }

    func testPropertyOverviewDecodes() throws {
        let text = """
        {"property":{"id":"p1","user_id":"u","name":"Piso","target_price":200000,"initial_paid":5000,"initial_paid_date":null},
        "totals":{"paid":30000,"initial_paid":5000,"target":200000,"remaining":170000,"progress":0.15,"by_phase":{"down_payment":30000}},
        "sections":[{"key":"entrada","label":"Entrada","paid":30000,"target":null,"remaining":null,
        "items":[{"key":"i1","label":"Arras","counts_toward_totals":true,"amount":5000,"target_amount":null,"date":null,"note":null,"source":"manual","category_name":null}]}],
        "payments":[{"id":"t1","date":"2026-10-01T00:00:00","amount":900,"note":null,"account_id":"a1","account_name":"BBVA","category_id":null,"property_phase":"mortgage","excluded":true}]}
        """
        let overview: PropertyOverview = try FinanceClient.decode(Data(text.utf8))
        XCTAssertEqual(overview.property?.name, "Piso")
        XCTAssertEqual(overview.target, 200000)
        XCTAssertEqual(overview.totals.progress, 0.15)
        XCTAssertEqual(overview.sections.first?.items.first?.label, "Arras")
        XCTAssertEqual(overview.payments.first?.excluded, true)
        XCTAssertEqual(PropertyPhases.label(overview.payments.first?.propertyPhase), "Hipoteca")
        XCTAssertEqual(PropertyPhases.label("installment"), "Entrada")
        XCTAssertEqual(PropertyPhases.label(nil), "Piso")
    }

    func testPropertyOverviewWithoutPropertyStillDecodes() throws {
        let text = #"{"property":null,"totals":{"paid":0,"initial_paid":0,"target":null,"remaining":null,"progress":null},"sections":[],"payments":[]}"#
        let overview: PropertyOverview = try FinanceClient.decode(Data(text.utf8))
        XCTAssertNil(overview.property)
        XCTAssertNil(overview.target)
    }

    func testPropertyUpdateSendsNullTargetToClearIt() throws {
        let json = try encoded(PropertyUpdate(name: "Piso", targetPrice: nil))
        XCTAssertTrue(json["target_price"] is NSNull)
        XCTAssertEqual(try encoded(PaymentExclusion(excluded: true))["property_excluded"] as? Bool, true)
    }

    func testMonthlyReportDecodesAndComputesPace() throws {
        let text = """
        {"month":"2026-11","prev_month":"2026-10","income":2000,"expense":500,"net":1500,
        "prev":{"income":1800,"expense":400,"net":1400},
        "daily":{"cur":[10,25,null,null],"prev":[5,20,40,60]},
        "categories":[
        {"category_id":"c1","name":"Comida","amount":300,"prev_amount":200,"delta":100},
        {"category_id":null,"name":"Otros","amount":0,"prev_amount":50,"delta":-50},
        {"category_id":"c2","name":"Ocio","amount":200,"prev_amount":0,"delta":200}]}
        """
        let report: MonthlyReport = try FinanceClient.decode(Data(text.utf8))
        XCTAssertEqual(report.prev.expense, 400)
        XCTAssertEqual(report.risers.map(\.name), ["Comida"])
        XCTAssertEqual(report.spent.map(\.name), ["Comida", "Ocio"])
        XCTAssertEqual(report.maxAmount, 300)
        XCTAssertEqual(report.pace, ReportPace(day: 2, prevAtDay: 20, diff: 5))
        XCTAssertEqual(report.days.count, 4)
        XCTAssertNil(report.days[2].cur)
        XCTAssertEqual(report.categories[1].id, "none:Otros")
    }

    func testMonthKeyHelpers() {
        XCTAssertEqual(MonthKey.shift("2026-01", by: -1), "2025-12")
        XCTAssertEqual(MonthKey.shift("2026-11", by: 2), "2027-01")
        XCTAssertEqual(MonthKey.label("2026-11"), "Noviembre 2026")
        XCTAssertEqual(MonthKey.monthName("2026-11"), "Noviembre")
        XCTAssertEqual(MonthKey.parts("2026-11")?.month, 11)
        XCTAssertNil(MonthKey.parts("2026-13"))
        XCTAssertEqual(MonthKey.shortLabel("2026-09"), "sept 26")
        XCTAssertEqual(MonthKey.deltaPercent(current: 150, previous: 100), 50)
        XCTAssertEqual(MonthKey.deltaPercent(current: 100, previous: 0), nil)
        XCTAssertEqual(MonthKey.jsRound(-2.5), -2)
        XCTAssertEqual(MonthKey.jsRound(2.5), 3)
    }

    func testPatrimonyPercentsAndReserve() {
        let p = Patrimony(liquid: 750, investment: 250, propertyPaid: 0, propertyRemaining: nil)
        XCTAssertEqual(p.liquidPercent, 75)
        XCTAssertEqual(p.investmentPercent, 25)
        XCTAssertEqual(p.reserve(pendingExpense: 100), 650)
        XCTAssertNil(p.reserve(pendingExpense: nil))
    }
}

final class HistoryTests: XCTestCase {
    private let today = Day(key: "2026-11-08")!

    func testDefaultFilterIsMonthToDateNewestFirst() {
        let filter = HistoryFilters().apiFilter(today: today)
        XCTAssertEqual(filter.from, "2026-11-01")
        XCTAssertEqual(filter.to, "2026-11-08")
        XCTAssertEqual(filter.sortBy, "date")
        XCTAssertEqual(filter.sortOrder, "desc")
        XCTAssertNil(filter.accountId)
    }

    func testAllRangeHasNoDatesAndCustomUsesChosenDays() {
        var f = HistoryFilters()
        f.range = .all
        XCTAssertNil(f.apiFilter(today: today).from)
        f.range = .custom
        f.customFrom = Day(key: "2026-10-01")
        f.customTo = Day(key: "2026-10-31")
        XCTAssertEqual(f.apiFilter(today: today).from, "2026-10-01")
        XCTAssertEqual(f.apiFilter(today: today).to, "2026-10-31")
    }

    func testAmountAndSortGoToTheQuery() async throws {
        var f = HistoryFilters()
        f.amountMin = "10,5"
        f.amountMax = "200"
        f.sort = .highest
        f.type = "adjustment"
        XCTAssertEqual(f.activeFilterCount, 3)
        let mock = MockTransport([HTTPResponse(status: 200, data: Data(#"{"items":[],"total":0,"totals":{"income":0,"expense":0,"net":0},"page":1,"page_size":200,"total_pages":1}"#.utf8))])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        _ = try await client.transactionPage(filter: f.apiFilter(today: today), page: 1)
        let url = mock.requests[0].url.absoluteString
        XCTAssertTrue(url.contains("amount_min=10.5"))
        XCTAssertTrue(url.contains("amount_max=200"))
        XCTAssertTrue(url.contains("sort_by=amount"))
        XCTAssertTrue(url.contains("sort_order=desc"))
        XCTAssertTrue(url.contains("type=adjustment"))
    }

    func testClearFiltersKeepsRangeAndSearch() {
        var f = HistoryFilters()
        f.range = .year
        f.search = "luz"
        f.accountId = "a"
        f.sort = .oldest
        f.clearFilters()
        XCTAssertEqual(f.activeFilterCount, 0)
        XCTAssertEqual(f.range, .year)
        XCTAssertEqual(f.search, "luz")
    }

    func testSummaryLabelsMatchTheWeb() {
        XCTAssertEqual(HomeRange.month.summaryLabel, "Este mes")
        XCTAssertEqual(HomeRange.all.summaryLabel, "Todo el histórico")
        XCTAssertEqual(HomeRange.week.summaryLabel, "7 días")
    }

    func testMoneyParse() {
        XCTAssertEqual(Money.parse("12,345"), 12.35)
        XCTAssertNil(Money.parse("0"))
        XCTAssertNil(Money.parse("abc"))
        XCTAssertNil(Money.parse("-3"))
    }
}

final class AccountSeriesTests: XCTestCase {
    private func tx(_ date: String, _ type: String, _ amount: Double) -> FinanceTransaction {
        FinanceTransaction(id: UUID().uuidString, accountId: "a", type: type, amount: amount, date: date + "T00:00:00")
    }

    func testSeriesReplaysBalanceFromTheOpeningPoint() {
        let from = Day(key: "2025-11-08")!
        let txs = [tx("2026-01-01", "income", 100), tx("2026-01-01", "expense", 30), tx("2026-02-01", "expense", 20)]
        let series = AccountSeries.build(transactions: txs, balance: 150, from: from)
        XCTAssertEqual(series.map(\.date), ["2025-11-08", "2026-01-01", "2026-02-01"])
        XCTAssertEqual(series.map(\.balance), [100, 170, 150])
        XCTAssertEqual(series[1].income, 100)
        XCTAssertEqual(series[1].expense, 30)
    }

    func testNonIncomeTypesCountAsOutflowLikeTheWeb() {
        let series = AccountSeries.build(transactions: [tx("2026-01-01", "transfer", 50)], balance: 50, from: Day(key: "2025-11-08")!)
        XCTAssertEqual(series.map(\.balance), [100, 50])
    }

    func testOneYearBackClampsLeapDay() {
        XCTAssertEqual(AccountSeries.oneYearBack(from: Day(key: "2028-02-29")!).key, "2027-02-28")
        XCTAssertEqual(AccountSeries.oneYearBack(from: Day(key: "2026-11-08")!).key, "2025-11-08")
    }
}
