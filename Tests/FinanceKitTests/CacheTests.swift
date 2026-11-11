import XCTest
@testable import FinanceKit

final class CacheTests: XCTestCase {
    private func makeStore() -> DiskResponseStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cache-" + UUID().uuidString)
        return DiskResponseStore(directory: dir)
    }

    func testStoreRoundtripAndClear() {
        let store = makeStore()
        XCTAssertNil(store.load("a"))
        store.save(Data("hola".utf8), for: "a")
        XCTAssertEqual(store.load("a"), Data("hola".utf8))
        store.clear()
        XCTAssertNil(store.load("a"))
    }

    func testExpiredEntriesAreIgnored() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cache-" + UUID().uuidString)
        let store = DiskResponseStore(directory: dir, maxAge: -1)
        store.save(Data("x".utf8), for: "k")
        XCTAssertNil(store.load("k"))
    }

    func testCachingTransportStoresOnlySuccessfulGets() async throws {
        let store = makeStore()
        let inner = RouteTransport(["/accounts": "[]"])
        let transport = CachingTransport(inner: inner, store: store)
        let ok = HTTPRequest(method: "GET", url: URL(string: "https://x.test/api/v1/accounts")!)
        let missing = HTTPRequest(method: "GET", url: URL(string: "https://x.test/api/v1/nope")!)
        let post = HTTPRequest(method: "POST", url: URL(string: "https://x.test/api/v1/accounts")!)
        _ = try await transport.send(ok)
        _ = try await transport.send(missing)
        _ = try await transport.send(post)
        XCTAssertNotNil(store.load(ok.url.absoluteString))
        XCTAssertNil(store.load(missing.url.absoluteString))
    }

    func testReplayServesCachedHomeWithoutNetwork() async throws {
        let store = makeStore()
        let page = #"{"items":[],"total":0,"totals":{"income":0,"expense":0,"net":0},"page":1,"page_size":200,"total_pages":1}"#
        let routes = ["/accounts": "[]", "/categories": "[]", "/transactions": page, "/transactions/cashflow": #"{"income":1,"expense":2,"net":-1}"#]
        let live = FinanceClient(
            baseURL: URL(string: "https://x.test/api/v1")!,
            transport: CachingTransport(inner: RouteTransport(routes), store: store)
        )
        let now = Date(timeIntervalSince1970: 1_794_000_000)
        let today = Day.today(now: now)
        _ = try await live.loadHomeStatic(now: now)
        _ = try await live.loadHomeRange(.month, today: today)

        let offline = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: ReplayTransport(store: store))
        let base = try await offline.loadHomeStatic(now: now)
        let data = try await offline.loadHomeRange(.month, today: today)
        XCTAssertEqual(data.totals.net, -1)
        XCTAssertTrue(base.accounts.isEmpty)
    }

    func testReplayFailsWhenNothingCached() async {
        let offline = FinanceClient(baseURL: URL(string: "https://x.test/api/v1")!, transport: ReplayTransport(store: makeStore()))
        do {
            _ = try await offline.accounts()
            XCTFail("debía fallar")
        } catch {}
    }
}
