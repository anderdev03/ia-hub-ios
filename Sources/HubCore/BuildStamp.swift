import Foundation

public enum BuildStamp {
    public static func text(version: String?, build: String?, commit: String?) -> String {
        var parts: [String] = []
        if let version = clean(version) { parts.append("v" + version) }
        if let build = clean(build) { parts.append("#" + build) }
        if let commit = clean(commit) { parts.append(commit) }
        return parts.joined(separator: " · ")
    }

    private static func clean(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix("$(") { return nil }
        return trimmed
    }
}
