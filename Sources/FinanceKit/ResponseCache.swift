import Foundation

public protocol ResponseStore: Sendable {
    func load(_ key: String) -> Data?
    func save(_ data: Data, for key: String)
    func clear()
}

public final class DiskResponseStore: ResponseStore, @unchecked Sendable {
    public static let shared = DiskResponseStore.caches()

    private let directory: URL
    private let maxAge: TimeInterval
    private let lock = NSLock()

    public init(directory: URL, maxAge: TimeInterval = 7 * 24 * 3600) {
        self.directory = directory
        self.maxAge = maxAge
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public static func caches(named name: String = "finance-responses") -> DiskResponseStore {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return DiskResponseStore(directory: base.appendingPathComponent(name, isDirectory: true))
    }

    static func name(for key: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16) + ".json"
    }

    private func file(_ key: String) -> URL {
        directory.appendingPathComponent(Self.name(for: key))
    }

    public func load(_ key: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        let url = file(key)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attributes[.modificationDate] as? Date,
              Date().timeIntervalSince(modified) <= maxAge
        else { return nil }
        return try? Data(contentsOf: url)
    }

    public func save(_ data: Data, for key: String) {
        lock.lock()
        defer { lock.unlock() }
        try? data.write(to: file(key), options: .atomic)
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        guard let items = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for item in items { try? FileManager.default.removeItem(at: item) }
    }
}

public struct CachingTransport: HTTPTransport {
    private let inner: HTTPTransport
    private let store: ResponseStore

    public init(inner: HTTPTransport = URLSessionTransport(), store: ResponseStore) {
        self.inner = inner
        self.store = store
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let response = try await inner.send(request)
        if request.method == "GET", response.status == 200 {
            store.save(response.data, for: request.url.absoluteString)
        }
        return response
    }
}

public struct ReplayTransport: HTTPTransport {
    private let store: ResponseStore

    public init(store: ResponseStore) {
        self.store = store
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        guard request.method == "GET", let data = store.load(request.url.absoluteString) else {
            return HTTPResponse(status: 404, data: Data())
        }
        return HTTPResponse(status: 200, data: data)
    }
}
