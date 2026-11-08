import Foundation

public actor FinanceClient {
    public static let production = URL(string: "https://ia-finance-api.vercel.app/api/v1")!

    private let baseURL: URL
    private let transport: HTTPTransport
    private var token: String?
    private var credentials: Credentials?

    public init(baseURL: URL = FinanceClient.production, transport: HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.transport = transport
    }

    public var isAuthenticated: Bool { token != nil }

    public func login(_ creds: Credentials) async throws -> AuthResponse {
        let body = try JSONEncoder().encode(creds)
        let response = try await transport.send(
            HTTPRequest(
                method: "POST",
                url: makeURL("/auth/login", query: []),
                headers: ["Content-Type": "application/json", "Accept": "application/json"],
                body: body
            )
        )
        try Self.check(response)
        let auth: AuthResponse = try Self.decode(response.data)
        token = auth.accessToken
        credentials = creds
        return auth
    }

    public func logout() {
        token = nil
        credentials = nil
    }

    public func accounts() async throws -> [Account] {
        try await get("/accounts")
    }

    public func categories() async throws -> [FinanceCategory] {
        try await get("/categories")
    }

    public func transactions(from: String?, to: String?, page: Int, pageSize: Int = 200) async throws -> TransactionPage {
        var query = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize)),
        ]
        if let from { query.append(URLQueryItem(name: "date_from", value: from)) }
        if let to { query.append(URLQueryItem(name: "date_to", value: to)) }
        return try await get("/transactions", query: query)
    }

    public func cashflow(from: String, to: String) async throws -> Totals {
        try await get(
            "/transactions/cashflow",
            query: [URLQueryItem(name: "date_from", value: from), URLQueryItem(name: "date_to", value: to)]
        )
    }

    public func property() async throws -> PropertyDetail {
        try await get("/property")
    }

    func get<T: Decodable & Sendable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let first = try await perform(path, query: query)
        if first.status == 401, let creds = credentials {
            _ = try await login(creds)
            let second = try await perform(path, query: query)
            try Self.check(second)
            return try Self.decode(second.data)
        }
        try Self.check(first)
        return try Self.decode(first.data)
    }

    private func perform(_ path: String, query: [URLQueryItem]) async throws -> HTTPResponse {
        var headers = ["Accept": "application/json"]
        if let token { headers["Authorization"] = "Bearer \(token)" }
        return try await transport.send(
            HTTPRequest(method: "GET", url: makeURL(path, query: query), headers: headers)
        )
    }

    private func makeURL(_ path: String, query: [URLQueryItem]) -> URL {
        var components = URLComponents(string: baseURL.absoluteString + path) ?? URLComponents()
        if !query.isEmpty { components.queryItems = query }
        return components.url ?? baseURL
    }

    static func check(_ response: HTTPResponse) throws {
        guard !(200..<300).contains(response.status) else { return }
        let message = detail(from: response.data)
        if response.status == 401 { throw FinanceError.unauthorized(message) }
        throw FinanceError.http(response.status, message.isEmpty ? "Error \(response.status)" : message)
    }

    static func detail(from data: Data) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "" }
        if let text = object["detail"] as? String { return text }
        return ""
    }

    static func decode<T: Decodable>(_ data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw FinanceError.decoding(String(describing: error))
        }
    }
}
