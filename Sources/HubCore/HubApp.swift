import Foundation

public enum NativeModule: Sendable, Equatable {
    case finance
    case gym
}

public struct HubApp: Equatable, Sendable, Identifiable {
    public let name: String
    public let url: URL?
    public let native: NativeModule?
    public let version: String?

    public var isNative: Bool { native != nil }

    public var id: String { name }
    public var isEnabled: Bool { url != nil }
    public var label: String { name.lowercased() }

    public init(name: String, url: URL?, native: NativeModule? = nil, version: String? = nil) {
        self.name = name
        self.url = url
        self.native = native
        self.version = version
    }
}

public enum HubCatalog {
    public static let greeting = "hey there, andia"
    public static let promptUser = "ia-hub"
    public static let promptPath = " ~ "
    public static let promptSign = "$ "

    public static let financeVersion = "0.8.3"
    public static let gymVersion = "0.7.0"

    public static let apps: [HubApp] = [
        HubApp(name: "Finance", url: URL(string: "https://ia-hub-finance.vercel.app"), native: .finance, version: financeVersion),
        HubApp(name: "Gym", url: URL(string: "https://ia-hub-gym.vercel.app"), version: gymVersion),
        HubApp(name: "Gym beta", url: URL(string: "https://ia-hub-gym.vercel.app"), native: .gym, version: gymVersion),
        HubApp(name: "Habits", url: nil),
    ]
}
