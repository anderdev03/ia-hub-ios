import Foundation

public struct HubApp: Equatable, Sendable, Identifiable {
    public let name: String
    public let url: URL?
    public let isNative: Bool

    public var id: String { name }
    public var isEnabled: Bool { url != nil }
    public var label: String { name.lowercased() }

    public init(name: String, url: URL?, isNative: Bool = false) {
        self.name = name
        self.url = url
        self.isNative = isNative
    }
}

public enum HubCatalog {
    public static let greeting = "hey there, andia"
    public static let promptUser = "ia-hub"
    public static let promptPath = " ~ "
    public static let promptSign = "$ "

    public static let apps: [HubApp] = [
        HubApp(name: "Finance", url: URL(string: "https://ia-hub-finance.vercel.app"), isNative: true),
        HubApp(name: "Gym", url: URL(string: "https://ia-hub-gym.vercel.app")),
        HubApp(name: "Habits", url: nil),
    ]
}
