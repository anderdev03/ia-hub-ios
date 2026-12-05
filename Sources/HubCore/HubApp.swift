import Foundation

public enum NativeModule: Sendable, Equatable {
    case finance
    case gym
    case reads
}

public struct HubApp: Equatable, Sendable, Identifiable {
    public let name: String
    public let url: URL?
    public let native: NativeModule?
    public let version: String?
    public let commit: String?

    public var isNative: Bool { native != nil }

    public var id: String { name }
    public var isEnabled: Bool { url != nil || native == .reads }
    public var label: String { name.lowercased() }

    public init(name: String, url: URL?, native: NativeModule? = nil, version: String? = nil, commit: String? = nil) {
        self.name = name
        self.url = url
        self.native = native
        self.version = version
        self.commit = commit
    }
}

public enum HubCatalog {
    public static let promptUser = "ia-hub"
    public static let promptPath = " ~ "
    public static let promptSign = "$"

    public static let financeVersion = "0.9.8"
    public static let gymVersion = "0.9.11"
    public static let financeCommit = "a20b961"
    public static let gymCommit = "f08b690"
    public static let habitsVersion = "0.0.1"
    public static let tasksVersion = "0.0.1"
    public static let readsVersion = "0.3.0"

    public static let apps: [HubApp] = [
        HubApp(name: "Finance", url: URL(string: "https://ia-hub-finance.vercel.app"), native: .finance, version: financeVersion, commit: financeCommit),
        HubApp(name: "Gym", url: URL(string: "https://ia-hub-gym.vercel.app"), native: .gym, version: gymVersion, commit: gymCommit),
        HubApp(name: "Habits", url: nil, version: habitsVersion),
        HubApp(name: "Tasks", url: nil, version: tasksVersion),
        HubApp(name: "Reads", url: nil, native: .reads, version: readsVersion),
    ]
}
