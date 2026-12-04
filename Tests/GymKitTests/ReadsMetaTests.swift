import XCTest
import FinanceKit
@testable import GymKit

private func json(_ text: String, status: Int = 200) -> HTTPResponse {
    HTTPResponse(status: status, data: Data(text.utf8))
}

private let loginJSON = #"{"access_token":"tok","expires_at":"2026-12-16T16:15:44.000Z","user":{"id":"u1","email":"a@b.c","name":"A"}}"#
private let itemJSON = #"{"document":"0123456789abcdef0123456789abcdef","rating":7,"started_at":"2026-11-20","finished_at":null,"edited_at":"2026-12-04T10:15:30.120Z","updated_at":"2026-12-04T10:15:31.002Z"}"#

final class ReadsMetaTests: XCTestCase {
    private func client(_ recorder: Recorder, _ handler: @escaping @Sendable (HTTPRequest) -> HTTPResponse) async throws -> GymClient {
        let c = GymClient(baseURL: URL(string: "https://example.com/api/mobile")!, transport: FakeTransport(recorder: recorder, handler: handler))
        _ = try await c.login(Credentials(email: "a@b.c", password: "x"))
        return c
    }

    func testPullSendsCursorAndDecodesItems() async throws {
        let rec = Recorder()
        let c = try await client(rec) { r in
            r.url.path.hasSuffix("/auth/login") ? json(loginJSON) : json(#"{"items":["# + itemJSON + #"],"server_time":"2026-12-04T10:20:00.000Z"}"#)
        }
        let page = try await c.readsMeta(since: "2026-12-04T10:00:00.000Z")
        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.items[0].rating, 7)
        XCTAssertEqual(page.items[0].startedAt, "2026-11-20")
        XCTAssertNil(page.items[0].finishedAt)
        let last = rec.requests.last!
        XCTAssertEqual(last.url.path, "/api/mobile/reads/meta")
        XCTAssertTrue(last.url.absoluteString.contains("since=2026-12-04T10:00:00.000Z"))
        XCTAssertEqual(last.headers["Authorization"], "Bearer tok")
    }

    func testPutSendsOnlyPresentKeysAndNullClears() async throws {
        let rec = Recorder()
        let c = try await client(rec) { r in
            r.url.path.hasSuffix("/auth/login") ? json(loginJSON) : json(#"{"applied":true,"item":"# + itemJSON + "}")
        }
        let result = try await c.putReadsMeta(
            document: "0123456789abcdef0123456789abcdef",
            rating: .set(7),
            startedAt: .clear,
            finishedAt: .omit,
            editedAt: Date(timeIntervalSince1970: 1_780_000_000)
        )
        XCTAssertTrue(result.applied)
        let last = rec.requests.last!
        XCTAssertEqual(last.method, "PUT")
        XCTAssertEqual(last.url.path, "/api/mobile/reads/meta/0123456789abcdef0123456789abcdef")
        let body = try JSONSerialization.jsonObject(with: last.body ?? Data()) as! [String: Any]
        XCTAssertEqual(body["rating"] as? Int, 7)
        XCTAssertTrue(body["started_at"] is NSNull)
        XCTAssertNil(body["finished_at"])
        XCTAssertTrue((body["edited_at"] as? String ?? "").hasSuffix("Z"))
    }

    func testCursorIsTheNewestServerUpdateNotTheClock() {
        let a = ReadsMetaItem(document: "a", rating: nil, startedAt: nil, finishedAt: nil, editedAt: "x", updatedAt: "2026-12-04T10:00:00.500Z")
        let b = ReadsMetaItem(document: "b", rating: nil, startedAt: nil, finishedAt: nil, editedAt: "x", updatedAt: "2026-12-04T10:00:01.250Z")
        XCTAssertEqual(ReadsMetaDates.latest([a, b], current: nil), "2026-12-04T10:00:01.250Z")
        XCTAssertEqual(ReadsMetaDates.latest([], current: "2026-12-01T00:00:00.000Z"), "2026-12-01T00:00:00.000Z")
        XCTAssertEqual(ReadsMetaDates.latest([a], current: "2026-12-05T00:00:00.000Z"), "2026-12-05T00:00:00.000Z")
    }
}
