import XCTest
@testable import FinanceKit

final class RecurringTests: XCTestCase {
    private let today = Day(key: "2026-11-08")!

    private func item(
        _ id: String, due: String, type: String = "expense", amount: Double = 10, day: Int = 1,
        recurrence: String = "monthly", paid: Double? = nil, note: String? = nil
    ) -> RecurringItem {
        RecurringItem(
            id: id, recurrence: recurrence, accountId: "a1", type: type, amount: amount, note: note, day: day, dueDate: due,
            payment: paid.map { RecurringPayment(id: "p-\(id)", accountId: "a1", amount: $0, date: due) }
        )
    }

    func testDueInfoLabelsAndTones() {
        XCTAssertEqual(RecurringDue.info(item("a", due: "2026-11-08"), today: today), DueInfo(label: "Hoy", tone: .today, days: 0))
        XCTAssertEqual(RecurringDue.info(item("a", due: "2026-11-09"), today: today).label, "Mañana")
        XCTAssertEqual(RecurringDue.info(item("a", due: "2026-11-11"), today: today), DueInfo(label: "En 3 días", tone: .soon, days: 3))
        XCTAssertEqual(RecurringDue.info(item("a", due: "2026-11-12"), today: today).tone, .upcoming)
        XCTAssertEqual(RecurringDue.info(item("a", due: "2026-11-07"), today: today).label, "Vencido ayer")
        XCTAssertEqual(RecurringDue.info(item("a", due: "2026-11-01"), today: today), DueInfo(label: "Vencido hace 7 días", tone: .overdue, days: -7))
        XCTAssertEqual(RecurringDue.info(item("a", due: "2026-11-01", paid: 9), today: today).tone, .paid)
    }

    func testNextDateRollsPaidItemsForwardByInterval() {
        XCTAssertEqual(RecurringDue.nextDate(item("a", due: "2026-11-20"), today: today)?.key, "2026-11-20")
        XCTAssertNil(RecurringDue.nextDate(item("a", due: "2026-11-01"), today: today))
        XCTAssertEqual(RecurringDue.nextDate(item("a", due: "2026-11-01", paid: 5), today: today)?.key, "2026-12-01")
        XCTAssertEqual(RecurringDue.nextDate(item("a", due: "2026-08-31", recurrence: "quarterly", paid: 5), today: today)?.key, "2026-11-30")
    }

    func testAddingMonthsClampsToEndOfMonth() {
        XCTAssertEqual(Day(key: "2026-01-31")!.addingMonths(1).key, "2026-02-28")
        XCTAssertEqual(Day(key: "2026-11-15")!.addingMonths(12).key, "2027-11-15")
        XCTAssertEqual(Day(key: "2026-11-15")!.addingMonths(-11).key, "2025-12-15")
    }

    func testNextLabel() {
        XCTAssertEqual(RecurringDue.nextLabel(nil, today: today), "")
        XCTAssertEqual(RecurringDue.nextLabel(today, today: today), "hoy")
        XCTAssertEqual(RecurringDue.nextLabel(Day(key: "2026-11-09"), today: today), "mañana")
        XCTAssertEqual(RecurringDue.nextLabel(Day(key: "2026-12-01"), today: today), "1 dic")
        XCTAssertEqual(RecurringDue.nextLabel(Day(key: "2027-09-01"), today: today), "1 sept 2027")
    }

    func testSummarySplitsPendingPaidAndLater() {
        let items = [
            item("rent", due: "2026-11-20", amount: 800, day: 20),
            item("gym", due: "2026-11-10", amount: 30, day: 10),
            item("pay", due: "2026-11-05", type: "income", amount: 1500, day: 5, paid: 1490),
            item("tax", due: "2026-12-15", amount: 200, day: 15),
        ]
        let summary = RecurringSummary(items: items, month: "2026-11", today: today)
        XCTAssertEqual(summary.pending.map(\.id), ["gym", "rent"])
        XCTAssertEqual(summary.paid.map(\.id), ["pay"])
        XCTAssertEqual(summary.later.map(\.id), ["tax"])
        XCTAssertEqual(summary.totalExpense, 830)
        XCTAssertEqual(summary.totalIncome, 1490)
        XCTAssertEqual(summary.pendingExpense, 830)
        XCTAssertEqual(summary.pendingIncome, 0)
        XCTAssertEqual(summary.nextDue?.key, "2026-11-10")
        XCTAssertTrue(summary.hasTotals)
    }

    func testDecodingAcceptsNullsAndSnakeCase() throws {
        let text = """
        {"month":"2026-11","items":[{"id":"r1","recurrence":"yearly","account_id":"a1","account_name":"BBVA","type":"expense",
        "amount":50.5,"estimated":true,"sort_order":null,"note":null,"category_id":"c1","category_name":"Seguros","day":3,
        "due_date":"2026-11-03","property_id":null,"property_phase":null,"payment":{"id":"p1","account_id":"a1","amount":50,"date":"2026-11-03T00:00:00","note":null}}]}
        """
        let response: RecurringResponse = try FinanceClient.decode(Data(text.utf8))
        let first = try XCTUnwrap(response.items.first)
        XCTAssertEqual(first.accountName, "BBVA")
        XCTAssertTrue(first.estimated)
        XCTAssertEqual(first.title, "Seguros")
        XCTAssertEqual(first.shownAmount, 50)
        XCTAssertTrue(first.isPaid)
    }

    func testGroupingByCadenceOrdersPendingFirst() {
        let items = [
            item("y", due: "2026-11-02", recurrence: "yearly"),
            item("m2", due: "2026-11-02", day: 2, paid: 1),
            item("m1", due: "2026-11-09", day: 9),
        ]
        let groups = RecurringGrouping.byCadence(items)
        XCTAssertEqual(groups.map(\.id), ["monthly", "yearly"])
        XCTAssertEqual(groups[0].items.map(\.id), ["m1", "m2"])
        XCTAssertEqual(groups[0].title, "Cada mes")
    }

    func testPaymentRequestFallsBackToCategoryNameAndLinksParent() throws {
        let base = RecurringItem(id: "r1", accountId: "a1", amount: 12, note: nil, categoryId: "c1", categoryName: "Seguros", day: 3, dueDate: "2026-11-03")
        let request = RecurringPaymentRequest(item: base, type: "expense", accountId: "a2", amount: 12, date: "2026-11-08", note: "  ")
        let new = request.newTransaction
        XCTAssertEqual(new.note, "Seguros")
        XCTAssertEqual(new.parentId, "r1")
        XCTAssertEqual(new.isRecurring, false)
        let data = try FinanceClient.encode(new)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["parent_id"] as? String, "r1")
        XCTAssertEqual(json["is_recurring"] as? Bool, false)
        XCTAssertEqual(json["category_id"] as? String, "c1")
    }

    func testQuickPaymentUsesTodayAndItemData() {
        let base = RecurringItem(id: "r1", accountId: "a1", amount: 12, note: "Netflix", day: 3, dueDate: "2026-11-03")
        let request = RecurringPaymentRequest.quick(item: base, today: today)
        XCTAssertEqual(request.date, "2026-11-08")
        XCTAssertEqual(request.newTransaction.note, "Netflix")
        XCTAssertEqual(request.newTransaction.amount, 12)
    }

    func testTemplateChangesSendExplicitNullsAndOmitUnchangedDate() throws {
        let changes = RecurringTemplateChanges(
            type: "expense", accountId: "a1", amount: 9, note: nil, date: nil, recurrence: "yearly",
            estimated: false, categoryId: nil, propertyId: nil, propertyPhase: nil
        )
        let data = try FinanceClient.encode(changes)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertTrue(json["category_id"] is NSNull)
        XCTAssertTrue(json["property_id"] is NSNull)
        XCTAssertTrue(json["note"] is NSNull)
        XCTAssertNil(json["date"])
        XCTAssertEqual(json["is_recurring"] as? Bool, true)
        XCTAssertEqual(json["recurrence"] as? String, "yearly")
    }

    func testRecurringDraftSendsRecurrenceOnlyWhenEnabled() throws {
        var d = TransactionDraft(day: today)
        d.amountText = "20"
        d.accountId = "a1"
        d.categoryId = "c1"
        XCTAssertEqual(d.makeNew()?.isRecurring, false)
        XCTAssertNil(d.makeNew()?.recurrence)
        d.isRecurring = true
        d.recurrence = "quarterly"
        d.estimated = true
        let new = try XCTUnwrap(d.makeNew())
        XCTAssertEqual(new.recurrence, "quarterly")
        XCTAssertEqual(new.estimated, true)
    }
}

final class RecurringGroupingTwoLevelTests: XCTestCase {
    private func item(_ id: String, _ recurrence: String, _ category: String?, day: Int = 1) -> RecurringItem {
        RecurringItem(id: id, recurrence: recurrence, accountId: "a", amount: 10, categoryName: category, day: day, dueDate: "2026-11-0\(day)")
    }

    func testCadenceModeGroupsByCadenceThenCategory() {
        let groups = RecurringGrouping.twoLevel(
            [item("1", "yearly", "Seguros"), item("2", "monthly", "Casa"), item("3", "monthly", "Casa"), item("4", "monthly", nil)],
            mode: .cadence
        )
        XCTAssertEqual(groups.map(\.title), ["Cada mes", "Cada año"])
        XCTAssertEqual(groups[0].groups.map(\.title), ["Casa", "Sin categoría"])
        XCTAssertEqual(groups[0].groups[0].items.count, 2)
    }

    func testCategoryModeGroupsByCategoryThenCadence() {
        let groups = RecurringGrouping.twoLevel(
            [item("1", "yearly", "Casa"), item("2", "monthly", "Casa"), item("3", "monthly", "Ocio")],
            mode: .category
        )
        XCTAssertEqual(groups.map(\.title), ["Casa", "Ocio"])
        XCTAssertEqual(groups[0].groups.map(\.title), ["Cada mes", "Cada año"])
    }

    func testCalendarGridPadsToFullWeeks() {
        let cells = CalendarGrid.cells(year: 2026, month: 11)
        XCTAssertEqual(cells.count % 7, 0)
        XCTAssertEqual(cells.compactMap { $0 }.count, 30)
        XCTAssertEqual(cells.firstIndex { $0 != nil }, Day(year: 2026, month: 11, day: 1).weekdayMondayFirst)
    }

    func testByDueDayIndexesItems() {
        let map = RecurringGrouping.byDueDay([item("1", "monthly", "A", day: 2), item("2", "monthly", "B", day: 2)])
        XCTAssertEqual(map["2026-11-02"]?.count, 2)
    }
}
