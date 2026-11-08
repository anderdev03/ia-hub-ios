public struct MenuNavigator: Equatable, Sendable {
    public private(set) var active: Int
    private let enabled: [Int]

    public init(apps: [HubApp]) {
        let indices = apps.indices.filter { apps[$0].isEnabled }
        self.enabled = indices
        self.active = indices.first ?? 0
    }

    public mutating func moveDown() {
        guard let pos = enabled.firstIndex(of: active), !enabled.isEmpty else { return }
        active = enabled[(pos + 1) % enabled.count]
    }

    public mutating func moveUp() {
        guard let pos = enabled.firstIndex(of: active), !enabled.isEmpty else { return }
        active = enabled[(pos - 1 + enabled.count) % enabled.count]
    }

    @discardableResult
    public mutating func select(_ index: Int) -> Bool {
        guard enabled.contains(index) else { return false }
        active = index
        return true
    }

    public func isActive(_ index: Int) -> Bool {
        enabled.contains(index) && active == index
    }
}
