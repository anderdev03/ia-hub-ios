import Foundation

public struct BankConnection: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let provider: String
    public let institutionId: String
    public let institutionName: String
    public let status: String
    public let reference: String?
    public let link: String?
    public let createdAt: String

    public init(
        id: String,
        provider: String = "",
        institutionId: String = "",
        institutionName: String,
        status: String,
        reference: String? = nil,
        link: String? = nil,
        createdAt: String = ""
    ) {
        self.id = id
        self.provider = provider
        self.institutionId = institutionId
        self.institutionName = institutionName
        self.status = status
        self.reference = reference
        self.link = link
        self.createdAt = createdAt
    }

    public var statusLabel: String {
        switch status.lowercased() {
        case "linked", "authorized", "active", "ready", "ok": return "Conectado"
        case "pending", "created", "initiated": return "Pendiente"
        case "expired": return "Caducado"
        case "failed", "error", "rejected", "suspended": return "Con error"
        default: return status.capitalized
        }
    }

    public var isHealthy: Bool { statusLabel == "Conectado" }
}

public struct BankAccountLink: Decodable, Identifiable, Equatable, Sendable {
    public let externalAccountId: String
    public let accountId: String?
    public let iban: String?
    public let currency: String
    public let lastSyncAt: String?
    public let name: String?

    public var id: String { externalAccountId }

    public init(
        externalAccountId: String,
        accountId: String? = nil,
        iban: String? = nil,
        currency: String = "EUR",
        lastSyncAt: String? = nil,
        name: String? = nil
    ) {
        self.externalAccountId = externalAccountId
        self.accountId = accountId
        self.iban = iban
        self.currency = currency
        self.lastSyncAt = lastSyncAt
        self.name = name
    }

    public var maskedIban: String? {
        guard let iban, iban.count > 8 else { return iban }
        return String(iban.prefix(4)) + " •••• " + String(iban.suffix(4))
    }
}

public struct BankConnectionDetail: Decodable, Equatable, Sendable {
    public let id: String
    public let institutionName: String
    public let status: String
    public let accounts: [BankAccountLink]
}

public struct BankSyncResult: Decodable, Equatable, Sendable {
    public let imported: Int
    public let updated: Int
    public let skippedDuplicates: Int

    public var summary: String {
        if imported == 0 && updated == 0 { return "Todo al día" }
        var parts: [String] = []
        if imported > 0 { parts.append("\(imported) nuevo\(imported == 1 ? "" : "s")") }
        if updated > 0 { parts.append("\(updated) actualizado\(updated == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }
}

struct BankLinkBody: Encodable {
    let accountId: String?
}

extension FinanceClient {
    public func bankConnections() async throws -> [BankConnection] {
        try await get("/bank-connections")
    }

    public func bankConnection(id: String) async throws -> BankConnectionDetail {
        try await get("/bank-connections/\(id)")
    }

    public func syncBankConnection(id: String) async throws -> BankSyncResult {
        try await send("POST", "/bank-connections/\(id)/sync", body: nil)
    }

    public func deleteBankConnection(id: String) async throws {
        try await sendVoid("DELETE", "/bank-connections/\(id)")
    }

    public func linkBankAccount(connectionId: String, externalAccountId: String, accountId: String?) async throws {
        let body = try Self.encode(BankLinkBody(accountId: accountId))
        try await sendVoid("PUT", "/bank-connections/\(connectionId)/accounts/\(externalAccountId)/link", body: body)
    }
}
