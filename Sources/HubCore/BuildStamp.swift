import Foundation

public struct BuildMeta: Equatable, Sendable {
    public let version: String?
    public let commit: String?

    public init(version: String?, commit: String?) {
        self.version = BuildMeta.clean(version)
        self.commit = BuildMeta.clean(commit)
    }

    public var versionText: String { version.map { "v" + $0 } ?? "" }
    public var commitText: String { commit ?? "" }

    public static func hub(info: [String: Any]) -> BuildMeta {
        let commit = clean(info["IAHubCommit"] as? String)
        return BuildMeta(
            version: info["CFBundleShortVersionString"] as? String,
            commit: commit ?? "dev"
        )
    }

    static func clean(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix("$(") { return nil }
        return trimmed
    }
}

public enum HubDate {
    public static func text(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "Europe/Madrid")
        formatter.dateFormat = "EEEE, d 'de' MMMM 'de' y"
        return formatter.string(from: date)
    }
}
