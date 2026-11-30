import Foundation

public actor FinanceClient {
    public typealias Renewal = @Sendable () async throws -> AuthResponse

    public static let production = URL(string: "https://ia-finance-api.vercel.app/api/v1")!

    private let baseURL: URL
    private let transport: HTTPTransport
    private var token: String?
    private var renewal: Renewal?
    private var authObserver: (@Sendable (AuthResponse) -> Void)?
    private var inflight: [String: Task<HTTPResponse, Error>] = [:]
    private var relogin: Task<AuthResponse, Error>?
    private let maxConcurrent = 4
    private var running = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(baseURL: URL = FinanceClient.production, transport: HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.transport = transport
    }

    public var isAuthenticated: Bool { token != nil }

    public func setAuthObserver(_ observer: @escaping @Sendable (AuthResponse) -> Void) {
        authObserver = observer
    }

    public func restore(accessToken: String, renewal: @escaping Renewal) {
        token = accessToken
        self.renewal = renewal
    }

    public func connect(_ renewal: @escaping Renewal) async throws -> AuthResponse {
        self.renewal = renewal
        return try await renew()
    }

    public static func warmUp(transport: HTTPTransport = URLSessionTransport()) async {
        guard let root = URL(string: "/health/db", relativeTo: production)?.absoluteURL else { return }
        _ = try? await transport.send(HTTPRequest(method: "GET", url: root, headers: ["Accept": "application/json"]))
    }

    public func login(_ creds: Credentials) async throws -> AuthResponse {
        let transport = transport
        let url = makeURL("/auth/login", query: [])
        return try await connect {
            let response = try await transport.send(
                HTTPRequest(
                    method: "POST",
                    url: url,
                    headers: ["Content-Type": "application/json", "Accept": "application/json"],
                    body: try JSONEncoder().encode(creds)
                )
            )
            try FinanceClient.check(response)
            return try FinanceClient.decode(response.data)
        }
    }

    public func logout() {
        token = nil
        renewal = nil
        relogin?.cancel()
        relogin = nil
    }

    public func accounts() async throws -> [Account] {
        try await get("/accounts")
    }

    public func categoryTree() async throws -> [FinanceCategory] {
        try await get("/categories")
    }

    public func categories() async throws -> [FinanceCategory] {
        FinanceCategory.flatten(try await categoryTree())
    }

    public func transactions(from: String?, to: String?, page: Int, pageSize: Int = 200) async throws -> TransactionPage {
        try await transactionPage(filter: TransactionFilter(from: from, to: to), page: page, pageSize: pageSize)
    }

    public func transactionPage(filter: TransactionFilter, page: Int, pageSize: Int = 200) async throws -> TransactionPage {
        var query = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize)),
        ]
        if let v = filter.from { query.append(URLQueryItem(name: "date_from", value: v)) }
        if let v = filter.to { query.append(URLQueryItem(name: "date_to", value: v)) }
        if let v = filter.accountId { query.append(URLQueryItem(name: "account_id", value: v)) }
        if let v = filter.type { query.append(URLQueryItem(name: "type", value: v)) }
        if let v = filter.categoryId { query.append(URLQueryItem(name: "category_id", value: v)) }
        if let v = filter.search, !v.isEmpty { query.append(URLQueryItem(name: "search", value: v)) }
        if let v = filter.amountMin, !v.isEmpty { query.append(URLQueryItem(name: "amount_min", value: v)) }
        if let v = filter.amountMax, !v.isEmpty { query.append(URLQueryItem(name: "amount_max", value: v)) }
        if let v = filter.sortBy { query.append(URLQueryItem(name: "sort_by", value: v)) }
        if let v = filter.sortOrder { query.append(URLQueryItem(name: "sort_order", value: v)) }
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

    public func budgets(year: Int, month: Int) async throws -> [Budget] {
        try await get(
            "/budgets",
            query: [URLQueryItem(name: "year", value: String(year)), URLQueryItem(name: "month", value: String(month))]
        )
    }

    @discardableResult
    public func createTransaction(_ new: NewTransaction) async throws -> FinanceTransaction {
        try await send("POST", "/transactions", body: Self.encode(new))
    }

    @discardableResult
    public func updateTransaction(id: String, changes: TransactionChanges) async throws -> FinanceTransaction {
        try await send("PUT", "/transactions/\(id)", body: Self.encode(changes))
    }

    public func deleteTransaction(id: String) async throws {
        try await sendVoid("DELETE", "/transactions/\(id)")
    }

    @discardableResult
    public func createAccount(_ new: NewAccount) async throws -> Account {
        try await send("POST", "/accounts", body: Self.encode(new))
    }

    @discardableResult
    public func updateAccount(id: String, changes: AccountChanges) async throws -> Account {
        try await send("PUT", "/accounts/\(id)", body: Self.encode(changes))
    }

    public func reorderAccounts(_ items: [OrderItem]) async throws {
        try await sendVoid("PUT", "/accounts/reorder", body: Self.encode(items))
    }

    public func reorderCategories(_ items: [OrderItem]) async throws {
        try await sendVoid("PUT", "/categories/reorder", body: Self.encode(items))
    }

    public func deleteAccount(id: String) async throws {
        try await sendVoid("DELETE", "/accounts/\(id)")
    }

    func get<T: Decodable & Sendable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let key = path + "?" + query.map { "\($0.name)=\($0.value ?? "")" }.joined(separator: "&")
        let response: HTTPResponse
        if let running = inflight[key] {
            response = try await running.value
        } else {
            let task = Task { try await self.execute("GET", path, query: query, body: nil) }
            inflight[key] = task
            defer { inflight[key] = nil }
            response = try await task.value
        }
        try Self.check(response)
        return try Self.decode(response.data)
    }

    func send<T: Decodable & Sendable>(_ method: String, _ path: String, body: Data?) async throws -> T {
        let response = try await execute(method, path, query: [], body: body)
        try Self.check(response)
        return try Self.decode(response.data)
    }

    func sendVoid(_ method: String, _ path: String, body: Data? = nil) async throws {
        let response = try await execute(method, path, query: [], body: body)
        try Self.check(response)
    }

    private func execute(_ method: String, _ path: String, query: [URLQueryItem], body: Data?) async throws -> HTTPResponse {
        let usedToken = token
        let first = try await performRetryingReads(method, path, query: query, body: body)
        if first.status == 401, renewal != nil {
            if token == usedToken { _ = try await renew() }
            return try await perform(method, path, query: query, body: body)
        }
        return first
    }

    private func performRetryingReads(_ method: String, _ path: String, query: [URLQueryItem], body: Data?) async throws -> HTTPResponse {
        guard method == "GET" else { return try await perform(method, path, query: query, body: body) }
        var delay: UInt64 = 450_000_000
        var attempt = 0
        while true {
            do {
                let response = try await perform(method, path, query: query, body: body)
                if response.status >= 500, attempt < 2 {
                    attempt += 1
                    try await Task.sleep(nanoseconds: delay)
                    delay *= 2
                    continue
                }
                return response
            } catch let error as FinanceError {
                guard case .network = error, attempt < 2 else { throw error }
                attempt += 1
                try await Task.sleep(nanoseconds: delay)
                delay *= 2
            }
        }
    }

    private func acquire() async {
        if running < maxConcurrent {
            running += 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func release() {
        if waiters.isEmpty {
            running -= 1
        } else {
            waiters.removeFirst().resume()
        }
    }

    private func renew() async throws -> AuthResponse {
        if let running = relogin { return try await running.value }
        guard let renewal else { throw FinanceError.unauthorized("") }
        let task = Task { try await self.apply(renewal()) }
        relogin = task
        defer { relogin = nil }
        return try await task.value
    }

    private func apply(_ auth: AuthResponse) throws -> AuthResponse {
        guard renewal != nil else { throw FinanceError.unauthorized("") }
        token = auth.accessToken
        authObserver?(auth)
        return auth
    }

    private func perform(_ method: String, _ path: String, query: [URLQueryItem], body: Data?) async throws -> HTTPResponse {
        await acquire()
        defer { release() }
        var headers = ["Accept": "application/json"]
        if body != nil { headers["Content-Type"] = "application/json" }
        if let token { headers["Authorization"] = "Bearer \(token)" }
        return try await transport.send(
            HTTPRequest(method: method, url: makeURL(path, query: query), headers: headers, body: body)
        )
    }

    private func makeURL(_ path: String, query: [URLQueryItem]) -> URL {
        var components = URLComponents(string: baseURL.absoluteString + path) ?? URLComponents()
        if !query.isEmpty { components.queryItems = query }
        return components.url ?? baseURL
    }

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return try encoder.encode(value)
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
