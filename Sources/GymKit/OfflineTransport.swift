import Foundation
import FinanceKit

public struct OfflineFallbackTransport: HTTPTransport {
    private let inner: HTTPTransport
    private let store: ResponseStore

    public init(inner: HTTPTransport = URLSessionTransport(), store: ResponseStore) {
        self.inner = inner
        self.store = store
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let isRead = request.method == "GET"
        let key = request.url.absoluteString
        let response: HTTPResponse
        do {
            response = try await inner.send(request)
        } catch {
            if isRead, let cached = store.load(key) { return HTTPResponse(status: 200, data: cached) }
            throw error
        }
        guard isRead else { return response }
        if response.status == 200 {
            store.save(response.data, for: key)
        } else if response.status >= 500, let cached = store.load(key) {
            return HTTPResponse(status: 200, data: cached)
        }
        return response
    }
}

public enum GymGreeting {
    public static func title(name: String?) -> String {
        let first = name?.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? "Hey there" : "Hey there, \(first)"
    }
}
