import XCTest
@testable import FinanceKit

final class RouteTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [HTTPRequest] = []
    private let routes: [String: String]
    private let delay: UInt64

    init(_ routes: [String: String], delayMillis: UInt64 = 0) {
        self.routes = routes
        self.delay = delayMillis * 1_000_000
    }

    var requests: [HTTPRequest] { lock.withLock { _requests } }

    func paths() -> [String] {
        requests.map { $0.url.path.replacingOccurrences(of: "/api/v1", with: "") }
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        lock.withLock { _requests.append(request) }
        if delay > 0 { try await Task.sleep(nanoseconds: delay) }
        let path = request.url.path.replacingOccurrences(of: "/api/v1", with: "")
        guard let body = routes[path] else { return HTTPResponse(status: 404, data: Data()) }
        return HTTPResponse(status: 200, data: Data(body.utf8))
    }
}

final class LoadingTests: XCTestCase {
    private let base = URL(string: "https://x.test/api/v1")!
    private let page = """
    {"items":[],"total":0,"totals":{"income":0,"expense":0,"net":0},"page":1,"page_size":200,"total_pages":1}
    """
    private let cashflow = #"{"income":10,"expense":4,"net":6}"#

    func testRangeLoadOnlyAsksForRangeData() async throws {
        let transport = RouteTransport(["/transactions": page, "/transactions/cashflow": cashflow])
        let client = FinanceClient(baseURL: base, transport: transport)
        let data = try await client.loadHomeRange(.month, today: Day(year: 2026, month: 11, day: 11))
        XCTAssertEqual(data.totals.net, 6)
        XCTAssertEqual(Set(transport.paths()), ["/transactions", "/transactions/cashflow"])
    }

    func testStaticLoadDoesNotDependOnRange() async throws {
        let transport = RouteTransport([
            "/accounts": "[]",
            "/categories": "[]",
            "/transactions": page,
        ])
        let client = FinanceClient(baseURL: base, transport: transport)
        let data = try await client.loadHomeStatic(now: Date(timeIntervalSince1970: 1_794_000_000))
        XCTAssertTrue(data.accounts.isEmpty)
        XCTAssertFalse(transport.paths().contains("/transactions/cashflow"))
    }

    func testIdenticalConcurrentGetsShareOneRequest() async throws {
        let transport = RouteTransport(["/accounts": "[]"], delayMillis: 60)
        let client = FinanceClient(baseURL: base, transport: transport)
        async let first = client.accounts()
        async let second = client.accounts()
        _ = try await (first, second)
        XCTAssertEqual(transport.paths().filter { $0 == "/accounts" }.count, 1)
    }

    func testSequentialGetsAreNotCached() async throws {
        let transport = RouteTransport(["/accounts": "[]"])
        let client = FinanceClient(baseURL: base, transport: transport)
        _ = try await client.accounts()
        _ = try await client.accounts()
        XCTAssertEqual(transport.paths().filter { $0 == "/accounts" }.count, 2)
    }

    func testRestoredSessionSendsBearerWithoutLogin() async throws {
        let transport = RouteTransport(["/accounts": "[]"])
        let client = FinanceClient(baseURL: base, transport: transport)
        await client.restore(accessToken: "T9", renewal: { throw FinanceError.unauthorized("") })
        _ = try await client.accounts()
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(transport.requests[0].headers["Authorization"], "Bearer T9")
    }

    func testAuthObserverIsCalledOnLogin() async throws {
        let login = #"{"access_token":"T1","user":{"id":"u","email":"a@b.c","name":"Andia"}}"#
        let transport = RouteTransport(["/auth/login": login])
        let client = FinanceClient(baseURL: base, transport: transport)
        let seen = TokenBox()
        await client.setAuthObserver { auth in seen.set(auth.accessToken) }
        _ = try await client.login(Credentials(email: "a@b.c", password: "pw"))
        XCTAssertEqual(seen.value, "T1")
    }
}

final class HandlerTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [HTTPRequest] = []
    private let handler: @Sendable (HTTPRequest) -> HTTPResponse

    init(_ handler: @escaping @Sendable (HTTPRequest) -> HTTPResponse) { self.handler = handler }

    var requests: [HTTPRequest] { lock.withLock { _requests } }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        lock.withLock { _requests.append(request) }
        try await Task.sleep(nanoseconds: 30_000_000)
        return handler(request)
    }
}

final class SessionRefreshTests: XCTestCase {
    func testExpiredTokenWithManyConcurrentRequestsLogsInOnce() async throws {
        let login = #"{"access_token":"NEW","user":{"id":"u","email":"a@b.c","name":"Andia"}}"#
        let transport = HandlerTransport { request in
            if request.url.path.hasSuffix("/auth/login") {
                return HTTPResponse(status: 200, data: Data(login.utf8))
            }
            if request.headers["Authorization"] == "Bearer NEW" {
                return HTTPResponse(status: 200, data: Data("[]".utf8))
            }
            return HTTPResponse(status: 401, data: Data(#"{"detail":"expired"}"#.utf8))
        }
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: transport)
        await client.restore(accessToken: "OLD", renewal: {
            let response = try await transport.send(
                HTTPRequest(method: "POST", url: URL(string: "https://x.test/api/v1/auth/login")!)
            )
            return try FinanceClient.decode(response.data)
        })
        async let a = client.accounts()
        async let b = client.categories()
        async let c = client.currentBudgets()
        async let d = client.categoryTree()
        _ = try await (a, b, c, d)
        let logins = transport.requests.filter { $0.url.path.hasSuffix("/auth/login") }
        XCTAssertEqual(logins.count, 1)
    }
}

final class TokenBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: String?

    func set(_ token: String) { lock.withLock { stored = token } }
    var value: String? { lock.withLock { stored } }
}

final class FlakyTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var failures: Int
    private(set) var calls = 0

    init(failures: Int) { self.failures = failures }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let shouldFail: Bool = lock.withLock {
            calls += 1
            if failures > 0 { failures -= 1; return true }
            return false
        }
        if shouldFail { throw FinanceError.network("connection lost") }
        return HTTPResponse(status: 200, data: Data("[]".utf8))
    }
}

final class RetryTests: XCTestCase {
    func testReadRetriesOnceOnNetworkError() async throws {
        let transport = FlakyTransport(failures: 1)
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: transport)
        _ = try await client.accounts()
        XCTAssertEqual(transport.calls, 2)
    }

    func testReadGivesUpAfterSecondFailure() async {
        let transport = FlakyTransport(failures: 5)
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: transport)
        do {
            _ = try await client.accounts()
            XCTFail("debía fallar")
        } catch {
            XCTAssertEqual(transport.calls, 3)
        }
    }
}

final class ServerErrorTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var failures: Int
    private(set) var calls = 0
    private var active = 0
    private(set) var peak = 0

    private let body: String

    init(failures: Int, body: String = "[]") {
        self.failures = failures
        self.body = body
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let fail: Bool = lock.withLock {
            calls += 1
            active += 1
            peak = max(peak, active)
            if failures > 0 { failures -= 1; return true }
            return false
        }
        try await Task.sleep(nanoseconds: 20_000_000)
        lock.withLock { active -= 1 }
        return fail ? HTTPResponse(status: 500, data: Data()) : HTTPResponse(status: 200, data: Data(body.utf8))
    }
}

final class ServerErrorTests: XCTestCase {
    func testReadRetriesOn500() async throws {
        let transport = ServerErrorTransport(failures: 2)
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: transport)
        _ = try await client.accounts()
        XCTAssertEqual(transport.calls, 3)
    }

    func testPersistent500SurfacesAfterRetries() async {
        let transport = ServerErrorTransport(failures: 10)
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: transport)
        do {
            _ = try await client.accounts()
            XCTFail("debía fallar")
        } catch let error as FinanceError {
            XCTAssertEqual(error, .http(500, "Error 500"))
            XCTAssertEqual(transport.calls, 3)
        } catch {
            XCTFail("error inesperado")
        }
    }

    func testConcurrencyIsLimited() async throws {
        let page = #"{"items":[],"total":0,"totals":{"income":0,"expense":0,"net":0},"page":1,"page_size":200,"total_pages":1}"#
        let transport = ServerErrorTransport(failures: 0, body: page)
        let client = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: transport)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<12 {
                group.addTask { _ = try await client.transactions(from: nil, to: nil, page: index + 1) }
            }
            try await group.waitForAll()
        }
        XCTAssertLessThanOrEqual(transport.peak, 4)
        XCTAssertEqual(transport.calls, 12)
    }
}
