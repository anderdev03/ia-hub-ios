import XCTest
@testable import FinanceKit

final class HubExchangeTests: XCTestCase {
    private let auth = #"{"access_token":"F1","user":{"id":"u","email":"hub@x","name":"Hub"}}"#

    func testExchangesGymTokenForFinanceToken() async throws {
        let mock = MockTransport([
            HTTPResponse(status: 200, data: Data(#"{"pass":"body.sig"}"#.utf8)),
            HTTPResponse(status: 200, data: Data(auth.utf8)),
        ])
        let result = try await HubExchange(transport: mock).financeAuth(gymToken: "G1")
        XCTAssertEqual(result.accessToken, "F1")
        XCTAssertEqual(mock.requests[0].url, HubExchange.gymPassURL)
        XCTAssertEqual(mock.requests[0].headers["Authorization"], "Bearer G1")
        let aud = try JSONSerialization.jsonObject(with: mock.requests[0].body ?? Data()) as? [String: String]
        XCTAssertEqual(aud?["aud"], "finance")
        XCTAssertEqual(mock.requests[1].url, HubExchange.financeTokenURL)
        XCTAssertNil(mock.requests[1].headers["Authorization"])
        let pass = try JSONSerialization.jsonObject(with: mock.requests[1].body ?? Data()) as? [String: String]
        XCTAssertEqual(pass?["pass"], "body.sig")
    }

    func testRejectedGymTokenIsUnauthorized() async {
        let mock = MockTransport([HTTPResponse(status: 401, data: Data(#"{"error":"No autorizado"}"#.utf8))])
        do {
            _ = try await HubExchange(transport: mock).financeAuth(gymToken: "G1")
            XCTFail("debería fallar")
        } catch {
            XCTAssertEqual(error as? FinanceError, .unauthorized("No autorizado"))
        }
        XCTAssertEqual(mock.requests.count, 1)
    }

    func testServerErrorKeepsItsMessage() async {
        let mock = MockTransport([
            HTTPResponse(status: 200, data: Data(#"{"pass":"body.sig"}"#.utf8)),
            HTTPResponse(status: 503, data: Data(#"{"error":"Acceso desde el Hub no disponible"}"#.utf8)),
        ])
        do {
            _ = try await HubExchange(transport: mock).financeAuth(gymToken: "G1")
            XCTFail("debería fallar")
        } catch {
            XCTAssertEqual(error as? FinanceError, .http(503, "Acceso desde el Hub no disponible"))
        }
    }

    func testClientRenewsWithExchangeOn401() async throws {
        let mock = MockTransport([
            HTTPResponse(status: 401, data: Data()),
            HTTPResponse(status: 200, data: Data("[]".utf8)),
        ])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        let calls = Counter()
        let fresh = try JSONDecoder.snake.decode(AuthResponse.self, from: Data(auth.utf8))
        await client.restore(accessToken: "OLD", renewal: {
            calls.increment()
            return fresh
        })
        _ = try await client.accounts()
        XCTAssertEqual(calls.value, 1)
        XCTAssertEqual(mock.requests[0].headers["Authorization"], "Bearer OLD")
        XCTAssertEqual(mock.requests[1].headers["Authorization"], "Bearer F1")
    }

    func testLogoutDropsRenewal() async throws {
        let mock = MockTransport([HTTPResponse(status: 401, data: Data())])
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: mock)
        let calls = Counter()
        await client.restore(accessToken: "OLD", renewal: {
            calls.increment()
            throw FinanceError.unauthorized("")
        })
        await client.logout()
        do {
            _ = try await client.accounts()
            XCTFail("debería fallar")
        } catch {
            XCTAssertEqual(error as? FinanceError, .unauthorized(""))
        }
        XCTAssertEqual(calls.value, 0)
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
}

private extension JSONDecoder {
    static var snake: JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }
}
