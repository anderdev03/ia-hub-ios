import XCTest
import FinanceKit
@testable import GymKit

final class GymSessionTests: XCTestCase {
    private let stored = GymAuth(accessToken: "old", expiresAt: nil, user: GymUser(id: "u1", email: "a@b.c", name: "Ander"))
    private let creds = Credentials(email: "a@b.c", password: "x")
    private let login = #"{"access_token":"new","expires_at":null,"user":{"id":"u1","email":"a@b.c","name":"Ander"}}"#
    private let otherLogin = #"{"access_token":"new","expires_at":null,"user":{"id":"u9","email":"a@b.c","name":"Ander"}}"#

    private func client(_ rec: Recorder, _ handler: @escaping @Sendable (HTTPRequest) -> HTTPResponse) -> GymClient {
        GymClient(baseURL: URL(string: "https://example.com/api/mobile")!, transport: FakeTransport(recorder: rec, handler: handler))
    }

    func testValidationDecision() {
        let fresh = GymAuth(accessToken: "new", expiresAt: nil, user: stored.user)
        let other = GymAuth(accessToken: "new", expiresAt: nil, user: GymUser(id: "u9", email: "a@b.c", name: nil))
        XCTAssertEqual(GymSessionValidation(stored: stored, result: .success(fresh)), .valid(fresh))
        XCTAssertEqual(GymSessionValidation(stored: stored, result: .success(other)), .rejected)
        XCTAssertEqual(GymSessionValidation(stored: stored, result: .failure(FinanceError.unauthorized(""))), .rejected)
        XCTAssertEqual(GymSessionValidation(stored: stored, result: .failure(FinanceError.network("x"))), .offline)
        XCTAssertEqual(GymSessionValidation(stored: stored, result: .failure(FinanceError.http(503, "x"))), .offline)
    }

    func testMigrationOnlyWhenLegacyServerKeysExist() {
        XCTAssertFalse(GymSessionMigration.requiresReset { _ in nil })
        XCTAssertTrue(GymSessionMigration.requiresReset { $0 == "gym.apiBase" ? "https://preview" : nil })
        XCTAssertTrue(GymSessionMigration.requiresReset { $0 == "gym.bypass" ? "secret" : nil })
    }

    func testValidateRefreshesTokenForSameUser() async throws {
        let rec = Recorder()
        let body = login
        let c = client(rec) { r in
            HTTPResponse(status: 200, data: Data((r.url.path.hasSuffix("/auth/login") ? body : "[]").utf8))
        }
        let result = await c.validate(stored, credentials: creds)
        guard case .valid(let fresh) = result else { return XCTFail("debería ser válida") }
        XCTAssertEqual(fresh.accessToken, "new")
        _ = try await c.routines()
        XCTAssertEqual(rec.requests.last?.headers["Authorization"], "Bearer new")
    }

    func testValidateRejectsOtherUserAndDropsToken() async {
        let body = otherLogin
        let c = client(Recorder()) { _ in HTTPResponse(status: 200, data: Data(body.utf8)) }
        let result = await c.validate(stored, credentials: creds)
        XCTAssertEqual(result, .rejected)
        let authenticated = await c.isAuthenticated
        XCTAssertFalse(authenticated)
    }

    func testValidateOfflineKeepsSession() async {
        struct Down: HTTPTransport {
            func send(_ request: HTTPRequest) async throws -> HTTPResponse { throw FinanceError.network("offline") }
        }
        let c = GymClient(baseURL: URL(string: "https://example.com/api/mobile")!, transport: Down())
        let result = await c.validate(stored, credentials: creds)
        XCTAssertEqual(result, .offline)
    }

    func testUnauthorizedAfterFailedReloginNotifiesAndLogsOut() async throws {
        let rec = Recorder()
        let logins = Counter()
        let body = login
        let c = client(rec) { r in
            if r.url.path.hasSuffix("/auth/login") {
                return logins.next() == 1
                    ? HTTPResponse(status: 200, data: Data(body.utf8))
                    : HTTPResponse(status: 401, data: Data(#"{"error":"Credenciales no válidas"}"#.utf8))
            }
            return HTTPResponse(status: 401, data: Data("{}".utf8))
        }
        let notified = Counter()
        await c.setUnauthorizedObserver { _ = notified.next() }
        _ = try await c.login(creds)
        do {
            _ = try await c.routines()
            XCTFail("debería fallar")
        } catch {
            XCTAssertEqual(error as? FinanceError, .unauthorized("Credenciales no válidas"))
        }
        XCTAssertEqual(notified.next(), 2)
        let authenticated = await c.isAuthenticated
        XCTAssertFalse(authenticated)
    }

    func testSuccessfulReloginDoesNotNotify() async throws {
        let hits = Counter()
        let body = login
        let c = client(Recorder()) { r in
            if r.url.path.hasSuffix("/auth/login") { return HTTPResponse(status: 200, data: Data(body.utf8)) }
            return hits.next() == 1 ? HTTPResponse(status: 401, data: Data("{}".utf8)) : HTTPResponse(status: 200, data: Data("[]".utf8))
        }
        let notified = Counter()
        await c.setUnauthorizedObserver { _ = notified.next() }
        _ = try await c.login(creds)
        _ = try await c.routines()
        XCTAssertEqual(notified.next(), 1)
    }
}
