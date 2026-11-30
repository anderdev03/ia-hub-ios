import Foundation

public struct HubExchange: Sendable {
    public static let gymPassURL = URL(string: "https://ia-hub-gym.vercel.app/api/mobile/auth/pass")!
    public static let financeTokenURL = URL(string: "https://ia-hub-finance.vercel.app/api/mobile/hub-token")!

    private let transport: HTTPTransport
    private let passURL: URL
    private let tokenURL: URL

    public init(
        transport: HTTPTransport = URLSessionTransport(),
        passURL: URL = HubExchange.gymPassURL,
        tokenURL: URL = HubExchange.financeTokenURL
    ) {
        self.transport = transport
        self.passURL = passURL
        self.tokenURL = tokenURL
    }

    private struct Pass: Codable {
        let pass: String
    }

    public func financeAuth(gymToken: String) async throws -> AuthResponse {
        let passResponse = try await transport.send(
            HTTPRequest(
                method: "POST",
                url: passURL,
                headers: [
                    "Authorization": "Bearer \(gymToken)",
                    "Content-Type": "application/json",
                    "Accept": "application/json",
                ],
                body: Data(#"{"aud":"finance"}"#.utf8)
            )
        )
        try FinanceClient.check(passResponse)
        let pass: Pass = try FinanceClient.decode(passResponse.data)
        let tokenResponse = try await transport.send(
            HTTPRequest(
                method: "POST",
                url: tokenURL,
                headers: ["Content-Type": "application/json", "Accept": "application/json"],
                body: try JSONEncoder().encode(pass)
            )
        )
        try FinanceClient.check(tokenResponse)
        return try FinanceClient.decode(tokenResponse.data)
    }
}
