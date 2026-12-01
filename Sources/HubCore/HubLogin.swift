import Foundation

public enum HubLogin {
    public static let userLabel = "user"
    public static let passwordLabel = "pass"
    public static let pending = "entrando…"
    public static let errorMark = "✗ "
    public static let incorrect = "Login incorrect"
    public static let exit = "exit"

    public static func email(_ input: String) -> String {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.isEmpty { return "" }
        return value.contains("@") ? value : value + "@gmail.com"
    }

    public static func failure(status: Int?) -> String {
        guard let status else { return "gym: connection refused" }
        return status == 400 || status == 401 ? incorrect : "gym: error \(status)"
    }

    public static func promptUser(name: String?, email: String) -> String {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let local = email.split(separator: "@", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        let base = !trimmed.isEmpty ? trimmed : (!local.isEmpty ? local : HubCatalog.promptUser)
        let first = base.lowercased().split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? base
        return first + "@" + HubCatalog.promptUser
    }
}
