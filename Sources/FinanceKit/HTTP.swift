import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum FinanceError: Error, Equatable, Sendable {
    case invalidResponse
    case unauthorized(String)
    case http(Int, String)
    case decoding(String)
    case network(String)
}

extension FinanceError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Respuesta no válida del servidor."
        case .unauthorized(let m): return m.isEmpty ? "Credenciales no válidas." : m
        case .http(_, let m): return m
        case .decoding: return "No se pudieron leer los datos del servidor."
        case .network: return "Sin conexión con el servidor."
        }
    }
}

public struct HTTPRequest: Sendable {
    public let method: String
    public let url: URL
    public let headers: [String: String]
    public let body: Data?

    public init(method: String, url: URL, headers: [String: String] = [:], body: Data? = nil) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
    }
}

public struct HTTPResponse: Sendable {
    public let status: Int
    public let data: Data

    public init(status: Int, data: Data) {
        self.status = status
        self.data = data
    }
}

public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

public struct URLSessionTransport: HTTPTransport {
    public init() {}

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var r = URLRequest(url: request.url)
        r.httpMethod = request.method
        r.httpBody = request.body
        r.timeoutInterval = 25
        for (k, v) in request.headers { r.setValue(v, forHTTPHeaderField: k) }
        do {
            let (data, response) = try await URLSession.shared.data(for: r)
            guard let http = response as? HTTPURLResponse else { throw FinanceError.invalidResponse }
            return HTTPResponse(status: http.statusCode, data: data)
        } catch let error as FinanceError {
            throw error
        } catch {
            throw FinanceError.network(String(describing: error))
        }
    }
}
