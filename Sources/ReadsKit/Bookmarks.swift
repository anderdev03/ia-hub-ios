import Foundation

public struct Bookmark: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var xpath: String
    public var percentage: Double
    public var summary: String
    public var name: String
    public var createdAt: Date
    public var deleted: Bool

    public init(id: String, xpath: String, percentage: Double, summary: String, name: String = "", createdAt: Date = Date(), deleted: Bool = false) {
        self.id = id
        self.xpath = xpath
        self.percentage = percentage
        self.summary = summary
        self.name = name
        self.createdAt = createdAt
        self.deleted = deleted
    }

    public static func makeID(xpath: String) -> String {
        String(SHA256.hex(xpath).prefix(16))
    }
}

public struct RemoteBookmark: Equatable, Sendable {
    public var id: String
    public var xpath: String
    public var percentage: Double
    public var summary: String
    public var name: String
    public var deleted: Bool

    public init(id: String, xpath: String, percentage: Double, summary: String, name: String, deleted: Bool) {
        self.id = id
        self.xpath = xpath
        self.percentage = percentage
        self.summary = summary
        self.name = name
        self.deleted = deleted
    }
}

public struct BookmarkSet: Codable, Equatable, Sendable {
    public var items: [Bookmark] = []
    public var cursor: Int = 0
    public var dirty: Set<String> = []

    public init() {}

    public var active: [Bookmark] {
        items.filter { !$0.deleted }.sorted { $0.percentage < $1.percentage }
    }

    public func contains(xpath: String) -> Bool {
        let id = Bookmark.makeID(xpath: xpath)
        return items.contains { $0.id == id && !$0.deleted }
    }

    @discardableResult
    public mutating func toggle(xpath: String, percentage: Double, summary: String, now: Date = Date()) -> Bool {
        let id = Bookmark.makeID(xpath: xpath)
        if let index = items.firstIndex(where: { $0.id == id }) {
            let wasActive = !items[index].deleted
            items[index].deleted = wasActive
            if !wasActive {
                items[index].xpath = xpath
                items[index].percentage = percentage
                items[index].summary = summary
                items[index].createdAt = now
            }
            dirty.insert(id)
            return !wasActive
        }
        items.append(Bookmark(id: id, xpath: xpath, percentage: percentage, summary: summary, createdAt: now))
        dirty.insert(id)
        return true
    }

    public mutating func remove(id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }), !items[index].deleted else { return }
        items[index].deleted = true
        dirty.insert(id)
    }

    public mutating func merge(_ remote: [RemoteBookmark]) {
        for incoming in remote where !dirty.contains(incoming.id) {
            if let index = items.firstIndex(where: { $0.id == incoming.id }) {
                items[index].deleted = incoming.deleted
                if !incoming.deleted {
                    items[index].xpath = incoming.xpath
                    items[index].percentage = incoming.percentage
                    if !incoming.summary.isEmpty { items[index].summary = incoming.summary }
                    items[index].name = incoming.name
                }
            } else if !incoming.deleted {
                if items.contains(where: { !$0.deleted && $0.xpath == incoming.xpath }) { continue }
                items.append(
                    Bookmark(id: incoming.id, xpath: incoming.xpath, percentage: incoming.percentage, summary: incoming.summary, name: incoming.name)
                )
            }
        }
    }

    public var pending: [Bookmark] {
        items.filter { dirty.contains($0.id) }
    }

    public mutating func markPushed(_ ids: [String]) {
        for id in ids { dirty.remove(id) }
    }
}

public enum BookmarkStorage {
    public static func load(from url: URL) -> [String: BookmarkSet] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([String: BookmarkSet].self, from: data)) ?? [:]
    }

    public static func save(_ sets: [String: BookmarkSet], to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(sets) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
