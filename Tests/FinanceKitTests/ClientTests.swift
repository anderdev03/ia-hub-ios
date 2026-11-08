import XCTest
@testable import FinanceKit

final class MockTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [HTTPRequest] = []
    private var queue: [HTTPResponse]

    init(_ responses: [HTTPResponse]) { queue = responses }

    var requests: [HTTPRequest] {
        lock.withLock { _requests }
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        lock.withLock {
            _requests.append(request)
            return queue.isEmpty ? HTTPResponse(status: 500, data: Data()) : queue.removeFirst()
        }
    }
}

final class ClientTests: XCTestCase {
    private func json(_ status: Int, _ text: String) -> HTTPResponse {
        HTTPResponse(status: status, data: Data(text.utf8))
    }

    private let loginOK = """
    {"access_token":"T1","user":{"id":"u","email":"a@b.c","name":"Andia","base_currency":"EUR","locale":"es"}}
    """

    func testLoginStoresTokenAndSendsBearer() async throws {
        let mock = MockTransport([json(200, loginOK), json(200, "[]")])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        let auth = try await client.login(Credentials(email: "a@b.c", password: "pw"))
        XCTAssertEqual(auth.user.name, "Andia")
        let accounts = try await client.accounts()
        XCTAssertTrue(accounts.isEmpty)
        XCTAssertEqual(mock.requests[1].headers["Authorization"], "Bearer T1")
        XCTAssertEqual(mock.requests[1].url.absoluteString, "https://x.test/api/v1/accounts")
    }

    func testReloginOn401ThenRetries() async throws {
        let loginAgain = loginOK.replacingOccurrences(of: "T1", with: "T2")
        let mock = MockTransport([
            json(200, loginOK),
            json(401, #"{"detail":"Invalid token"}"#),
            json(200, loginAgain),
            json(200, "[]"),
        ])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        _ = try await client.login(Credentials(email: "a@b.c", password: "pw"))
        _ = try await client.accounts()
        XCTAssertEqual(mock.requests.count, 4)
        XCTAssertEqual(mock.requests[3].headers["Authorization"], "Bearer T2")
    }

    func testBadLoginThrowsUnauthorizedWithMessage() async {
        let mock = MockTransport([json(401, #"{"detail":"Credenciales incorrectas"}"#)])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        do {
            _ = try await client.login(Credentials(email: "a", password: "b"))
            XCTFail("debía fallar")
        } catch let error as FinanceError {
            XCTAssertEqual(error, .unauthorized("Credenciales incorrectas"))
        } catch {
            XCTFail("error inesperado")
        }
    }

    func testDecodesTransactionPage() async throws {
        let page = """
        {"items":[{"id":"t1","account_id":"a1","type":"expense","amount":12.5,"currency":"EUR","date":"2026-11-08T00:00:00","category_id":null,"note":"Café","extra":1}],
         "total":1,"totals":{"income":0,"expense":12.5,"net":-12.5},"page":1,"page_size":200,"total_pages":1}
        """
        let mock = MockTransport([json(200, loginOK), json(200, page)])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        _ = try await client.login(Credentials(email: "a", password: "b"))
        let result = try await client.transactions(from: "2026-11-01", to: "2026-11-30", page: 1)
        XCTAssertEqual(result.items.first?.note, "Café")
        XCTAssertEqual(result.totals.expense, 12.5)
        let url = mock.requests[1].url.absoluteString
        XCTAssertTrue(url.contains("date_from=2026-11-01"))
        XCTAssertTrue(url.contains("page_size=200"))
    }
}
