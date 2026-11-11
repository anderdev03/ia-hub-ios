import XCTest
@testable import FinanceKit

final class BanksTests: XCTestCase {
    func testDecodesConnectionAndDetail() async throws {
        let transport = RouteTransport([
            "/bank-connections": #"[{"id":"c1","provider":"p","institution_id":"i","institution_name":"Caixa","status":"LINKED","reference":null,"link":null,"created_at":"2026-11-01T10:00:00"}]"#,
            "/bank-connections/c1": #"{"id":"c1","provider":"p","institution_id":"i","institution_name":"Caixa","status":"LINKED","created_at":"x","accounts":[{"external_account_id":"e1","account_id":null,"iban":"ES1234567890123456","currency":"EUR","last_sync_at":null,"name":"Cuenta"}]}"#,
        ])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: transport)
        let list = try await client.bankConnections()
        XCTAssertEqual(list.first?.institutionName, "Caixa")
        XCTAssertTrue(list.first?.isHealthy == true)
        let detail = try await client.bankConnection(id: "c1")
        XCTAssertEqual(detail.accounts.first?.maskedIban, "ES12 •••• 3456")
        XCTAssertNil(detail.accounts.first?.accountId)
    }

    func testSyncSummary() {
        XCTAssertEqual(BankSyncResult(imported: 0, updated: 0, skippedDuplicates: 3).summary, "Todo al día")
        XCTAssertEqual(BankSyncResult(imported: 2, updated: 1, skippedDuplicates: 0).summary, "2 nuevos · 1 actualizado")
    }

    func testStatusLabels() {
        XCTAssertEqual(BankConnection(id: "a", institutionName: "X", status: "EXPIRED").statusLabel, "Caducado")
        XCTAssertEqual(BankConnection(id: "a", institutionName: "X", status: "pending").statusLabel, "Pendiente")
    }

    func testLinkBodySendsExplicitAccountId() throws {
        let data = try FinanceClient.encode(BankLinkBody(accountId: "acc"))
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(object?["account_id"] as? String, "acc")
    }
}
