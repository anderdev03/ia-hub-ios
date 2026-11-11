import XCTest
@testable import FinanceKit

final class WriteTests: XCTestCase {
    private let today = Day(key: "2026-11-08")!

    func testDraftRejectsEmptyAndNegativeAmounts() {
        var d = TransactionDraft(day: today)
        d.accountId = "a1"
        XCTAssertNotNil(d.problem)
        d.amountText = "-5"
        XCTAssertNil(d.amount)
        d.amountText = "12,5"
        XCTAssertEqual(d.amount, 12.5)
        XCTAssertEqual(d.problem, "Elige una categoría.")
        d.categoryId = "c1"
        XCTAssertNil(d.problem)
    }

    func testCategoryIsRequiredForExpenseAndIncomeButNotTransfer() {
        var d = TransactionDraft(day: today)
        d.amountText = "5"
        d.accountId = "a1"
        XCTAssertNil(d.makeNew())
        d.kind = .income
        XCTAssertEqual(d.problem, "Elige una categoría.")
        d.categoryId = "c1"
        XCTAssertEqual(d.makeNew()?.categoryId, "c1")
        d.kind = .transfer
        d.transferToAccountId = "a2"
        d.categoryId = ""
        XCTAssertNil(d.problem)
        d.hasTransferCategories = true
        XCTAssertEqual(d.problem, "Elige una categoría.")
        d.categoryId = "t1"
        XCTAssertNil(d.problem)
        XCTAssertEqual(d.makeNew()?.categoryId, "t1")
    }

    func testAdjustmentNeedsNoCategoryAndKeepsSign() {
        var d = TransactionDraft(day: today)
        d.kind = .adjustment
        d.amountText = "12,5"
        d.accountId = "a1"
        d.categoryId = "stale"
        XCTAssertNil(d.problem)
        XCTAssertEqual(d.makeNew()?.amount, 12.5)
        XCTAssertNil(d.makeNew()?.categoryId)
        d.adjustmentNegative = true
        XCTAssertEqual(d.makeNew()?.amount, -12.5)
        XCTAssertEqual(d.makeChanges()?.amount, -12.5)
        XCTAssertNil(d.makeChanges()?.categoryId)
    }

    func testEditingNegativeAdjustmentRestoresSignAndMagnitude() {
        let tx = FinanceTransaction(id: "t", accountId: "a1", type: "adjustment", amount: -40, date: "2026-11-01T00:00:00")
        let d = TransactionDraft(editing: tx)
        XCTAssertEqual(d.kind, .adjustment)
        XCTAssertTrue(d.adjustmentNegative)
        XCTAssertEqual(d.amountText, "40")
        XCTAssertEqual(d.makeChanges()?.amount, -40)
    }

    func testEmptyNoteFallsBackToCategoryName() {
        var d = TransactionDraft(day: today)
        d.amountText = "5"
        d.accountId = "a1"
        d.categoryId = "c1"
        XCTAssertEqual(d.makeNew(defaultNote: "Comida")?.note, "Comida")
        XCTAssertNil(d.makeNew()?.note)
        XCTAssertNil(d.makeNew(defaultNote: "")?.note)
        d.note = "  Pizza "
        XCTAssertEqual(d.makeNew(defaultNote: "Comida")?.note, "Pizza")
    }

    func testKeepCategoryDropsOnesFromOtherKind() {
        var d = TransactionDraft(day: today)
        d.categoryId = "gasto"
        d.keepCategory(in: ["gasto", "comida"])
        XCTAssertEqual(d.categoryId, "gasto")
        d.kind = .income
        d.keepCategory(in: ["nomina"])
        XCTAssertEqual(d.categoryId, "")
        d.categoryId = "nomina"
        d.kind = .transfer
        d.keepCategory(in: ["traspaso"])
        XCTAssertEqual(d.categoryId, "")
        d.categoryId = "traspaso"
        d.keepCategory(in: ["traspaso"])
        XCTAssertEqual(d.categoryId, "traspaso")
    }

    func testTransferNeedsDifferentDestination() {
        var d = TransactionDraft(day: today)
        d.kind = .transfer
        d.amountText = "10"
        d.accountId = "a1"
        XCTAssertEqual(d.problem, "Elige la cuenta de destino.")
        d.transferToAccountId = "a1"
        XCTAssertEqual(d.problem, "El origen y el destino deben ser distintos.")
        d.transferToAccountId = "a2"
        XCTAssertNil(d.problem)
        let new = d.makeNew()
        XCTAssertEqual(new?.transferToAccountId, "a2")
        XCTAssertNil(new?.categoryId)
    }

    func testNewTransactionEncodesSnakeCaseAndOmitsNils() throws {
        var d = TransactionDraft(day: today)
        d.amountText = "9.99"
        d.accountId = "a1"
        d.categoryId = "c1"
        let data = try FinanceClient.encode(d.makeNew()!)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["account_id"] as? String, "a1")
        XCTAssertEqual(json["category_id"] as? String, "c1")
        XCTAssertEqual(json["date"] as? String, "2026-11-08")
        XCTAssertNil(json["note"])
        XCTAssertNil(json["transfer_to_account_id"])
    }

    func testEditingDraftRoundTrip() {
        let tx = FinanceTransaction(id: "t", accountId: "a1", type: "income", amount: 120, date: "2026-10-30T00:00:00", categoryId: "c2", note: "Nómina")
        let d = TransactionDraft(editing: tx)
        XCTAssertEqual(d.kind, .income)
        XCTAssertEqual(d.amountText, "120")
        XCTAssertEqual(d.day.key, "2026-10-30")
        XCTAssertEqual(d.makeChanges()?.note, "Nómina")
    }

    func testSectionsGroupByDayAndSkipSplits() {
        let items = [
            FinanceTransaction(id: "1", accountId: "a", type: "expense", amount: 10, date: "2026-11-08"),
            FinanceTransaction(id: "2", accountId: "a", type: "income", amount: 50, date: "2026-11-08T09:00:00"),
            FinanceTransaction(id: "3", accountId: "a", type: "expense", amount: 5, date: "2026-11-07"),
            FinanceTransaction(id: "4", accountId: "a", type: "expense", amount: 99, date: "2026-11-07", splitOf: "1"),
        ]
        let sections = TransactionList.sections(items)
        XCTAssertEqual(sections.map(\.day.key), ["2026-11-08", "2026-11-07"])
        XCTAssertEqual(sections[0].net, 40)
        XCTAssertEqual(sections[1].items.count, 1)
        XCTAssertEqual(TransactionList.dayTitle(sections[0].day, today: today), "Hoy")
        XCTAssertEqual(TransactionList.dayTitle(sections[1].day, today: today), "Ayer")
        XCTAssertEqual(TransactionList.dayTitle(Day(key: "2026-11-02")!, today: today), "lun 2 nov")
    }

    func testMonthBounds() {
        XCTAssertEqual(TransactionList.monthBounds(Day(key: "2026-02-10")!).to, "2026-02-28")
        XCTAssertEqual(TransactionList.monthBounds(Day(key: "2026-11-10")!).from, "2026-11-01")
    }

    func testCategoryTreeFlatten() throws {
        let json = """
        [{"id":"p","name":"Casa","parent_category_id":null,"type":"expense","children":[{"id":"c","name":"Luz","parent_category_id":"p","type":"expense","children":[]}]}]
        """
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let tree = try decoder.decode([FinanceCategory].self, from: Data(json.utf8))
        XCTAssertEqual(FinanceCategory.flatten(tree).map(\.id), ["p", "c"])
    }

    func testBudgetDecodes() throws {
        let json = #"{"id":null,"category_id":"c","category_name":"Comida","alias":null,"amount":300,"period":"monthly","period_key":"2026-11","inherited":true,"spent":120.5,"remaining":179.5,"progress":0.402,"over":false}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let b = try decoder.decode(Budget.self, from: Data(json.utf8))
        XCTAssertEqual(b.title, "Comida")
        XCTAssertEqual(b.identity, "c:2026-11")
        XCTAssertTrue(b.inherited)
    }

    func testUpdateSendsPutWithBody() async throws {
        let mock = MockTransport([
            HTTPResponse(status: 200, data: Data(#"{"access_token":"T","user":{"id":"u","email":"e","name":"n"}}"#.utf8)),
            HTTPResponse(status: 200, data: Data(#"{"id":"t","account_id":"a","type":"expense","amount":3,"date":"2026-11-08T00:00:00"}"#.utf8)),
            HTTPResponse(status: 204, data: Data()),
        ])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        _ = try await client.login(Credentials(email: "e", password: "p"))
        let tx = try await client.updateTransaction(id: "t", changes: TransactionChanges(amount: 3))
        XCTAssertEqual(tx.amount, 3)
        try await client.deleteTransaction(id: "t")
        XCTAssertEqual(mock.requests[1].method, "PUT")
        XCTAssertEqual(mock.requests[1].headers["Content-Type"], "application/json")
        XCTAssertEqual(mock.requests[2].method, "DELETE")
        XCTAssertEqual(mock.requests[2].url.path, "/api/v1/transactions/t")
    }

    private func json<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try FinanceClient.encode(value)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    func testUnlinkSendsExplicitNullsForProperty() throws {
        let object = try json(TransactionChanges(note: "x", propertyLink: .unlink))
        XCTAssertTrue(object["property_id"] is NSNull)
        XCTAssertTrue(object["property_phase"] is NSNull)
    }

    func testLinkSendsPropertyAndPhase() throws {
        let object = try json(TransactionChanges(propertyLink: .link(id: "p1", phase: "down_payment")))
        XCTAssertEqual(object["property_id"] as? String, "p1")
        XCTAssertEqual(object["property_phase"] as? String, "down_payment")
    }

    func testNoPropertyKeysWhenUntouched() throws {
        let object = try json(TransactionChanges(note: "x"))
        XCTAssertNil(object["property_id"])
    }

    func testAutoColorSendsNullAndSetColorSendsHex() throws {
        XCTAssertTrue(try json(AccountChanges(color: .auto))["color"] is NSNull)
        XCTAssertEqual(try json(AccountChanges(color: .set("#7c6f64")))["color"] as? String, "#7c6f64")
        XCTAssertNil(try json(AccountChanges(name: "A"))["color"])
    }

    func testEditingDraftKeepsPropertyLinkAndUnlinks() {
        let tx = FinanceTransaction(id: "t", accountId: "a", type: "expense", amount: 10, date: "2026-11-01", propertyId: "p", propertyPhase: "furniture")
        var draft = TransactionDraft(editing: tx)
        draft.categoryId = "c"
        XCTAssertEqual(draft.makeChanges()?.propertyLink, .link(id: "p", phase: "furniture"))
        draft.propertyPhase = ""
        XCTAssertEqual(draft.makeChanges()?.propertyLink, .unlink)
    }

    func testReorderBodyIsAListOfIdAndOrder() throws {
        let data = try FinanceClient.encode([OrderItem(id: "a", order: 0), OrderItem(id: "b", order: 1)])
        let list = try JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        XCTAssertEqual(list?.count, 2)
        XCTAssertEqual(list?[1]["order"] as? Int, 1)
    }
}
