import XCTest
import FinanceKit
@testable import GymKit

private final class MemoryStore: ResponseStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data] = [:]

    func load(_ key: String) -> Data? { lock.lock(); defer { lock.unlock() }; return items[key] }
    func save(_ data: Data, for key: String) { lock.lock(); items[key] = data; lock.unlock() }
    func clear() { lock.lock(); items = [:]; lock.unlock() }
}

private struct Flaky: HTTPTransport {
    let behavior: @Sendable (HTTPRequest) throws -> HTTPResponse
    func send(_ request: HTTPRequest) async throws -> HTTPResponse { try behavior(request) }
}

final class OfflineTests: XCTestCase {
    private func request(_ method: String = "GET") -> HTTPRequest {
        HTTPRequest(method: method, url: URL(string: "https://x.test/api/mobile/routines")!, headers: [:], body: nil)
    }

    func testServesLastGoodResponseWhenOffline() async throws {
        let store = MemoryStore()
        let online = OfflineFallbackTransport(inner: Flaky { _ in HTTPResponse(status: 200, data: Data("[1]".utf8)) }, store: store)
        _ = try await online.send(request())
        let offline = OfflineFallbackTransport(inner: Flaky { _ in throw URLError(.notConnectedToInternet) }, store: store)
        let response = try await offline.send(request())
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(String(data: response.data, encoding: .utf8), "[1]")
    }

    func testOfflineWithoutCacheStillThrows() async {
        let offline = OfflineFallbackTransport(inner: Flaky { _ in throw URLError(.notConnectedToInternet) }, store: MemoryStore())
        do {
            _ = try await offline.send(request())
            XCTFail("debía fallar")
        } catch {
            XCTAssertTrue(error is URLError)
        }
    }

    func testServerErrorFallsBackButClientErrorDoesNot() async throws {
        let store = MemoryStore()
        store.save(Data("cached".utf8), for: "https://x.test/api/mobile/routines")
        let broken = OfflineFallbackTransport(inner: Flaky { _ in HTTPResponse(status: 503, data: Data()) }, store: store)
        let fallback = try await broken.send(request())
        XCTAssertEqual(fallback.status, 200)
        let unauthorized = OfflineFallbackTransport(inner: Flaky { _ in HTTPResponse(status: 401, data: Data()) }, store: store)
        let denied = try await unauthorized.send(request())
        XCTAssertEqual(denied.status, 401)
    }

    func testWritesAreNeverCachedNorReplayed() async throws {
        let store = MemoryStore()
        let online = OfflineFallbackTransport(inner: Flaky { _ in HTTPResponse(status: 200, data: Data("{}".utf8)) }, store: store)
        _ = try await online.send(request("PUT"))
        XCTAssertNil(store.load("https://x.test/api/mobile/routines"))
        store.save(Data("cached".utf8), for: "https://x.test/api/mobile/routines")
        let offline = OfflineFallbackTransport(inner: Flaky { _ in throw URLError(.notConnectedToInternet) }, store: store)
        do {
            _ = try await offline.send(request("PUT"))
            XCTFail("una escritura sin red no puede responder desde la caché")
        } catch {
            XCTAssertTrue(error is URLError)
        }
    }

    func testGreetingUsesFirstNameOrFallsBack() {
        XCTAssertEqual(GymGreeting.title(name: "Ander García"), "Hey there, Ander")
        XCTAssertEqual(GymGreeting.title(name: nil), "Hey there")
        XCTAssertEqual(GymGreeting.title(name: "  "), "Hey there")
    }
}
