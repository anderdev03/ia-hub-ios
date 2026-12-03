import Foundation

public enum HighlightColor: String, Codable, CaseIterable, Sendable {
    case yellow
    case green
    case blue
    case rose
    case orange
    case purple
    case aqua
    case beigeLight
    case beige
    case beigeDark

    public static let tones: [HighlightColor] = [.yellow, .green, .blue, .rose, .orange, .purple, .aqua]
    public static let neutrals: [HighlightColor] = [.beigeLight, .beige, .beigeDark]

    public var label: String {
        switch self {
        case .yellow: return "Amarillo"
        case .green: return "Verde"
        case .blue: return "Azul"
        case .rose: return "Rosa"
        case .orange: return "Naranja"
        case .purple: return "Morado"
        case .aqua: return "Turquesa"
        case .beigeLight: return "Beige claro"
        case .beige: return "Beige"
        case .beigeDark: return "Beige oscuro"
        }
    }

    public func hex(for theme: ReaderTheme) -> UInt32 {
        switch theme {
        case .sepia:
            switch self {
            case .yellow: return 0xD2B258
            case .green: return 0xA3AC76
            case .blue: return 0x86A3A6
            case .rose: return 0xC48F8C
            case .orange: return 0xD09A68
            case .purple: return 0xAB92A5
            case .aqua: return 0x92AD96
            case .beigeLight: return 0xD9CAA6
            case .beige: return 0xC2B08A
            case .beigeDark: return 0xA48F66
            }
        case .dark, .black:
            switch self {
            case .yellow: return 0xC9A85C
            case .green: return 0x9AA36A
            case .blue: return 0x7B9AA0
            case .rose: return 0xB97F86
            case .orange: return 0xC48A5A
            case .purple: return 0x9C7E96
            case .aqua: return 0x86A38A
            case .beigeLight: return 0xDCCFB0
            case .beige: return 0xBFAF8C
            case .beigeDark: return 0x8F8068
            }
        }
    }

    public init(server: String?) {
        let wanted = server?.lowercased()
        if let match = HighlightColor.allCases.first(where: { $0.rawValue.lowercased() == wanted }) {
            self = match
            return
        }
        switch wanted {
        case "gray", "grey", "": self = .beige
        case "red", "pink": self = .rose
        case "olive", "lime": self = .green
        case "cyan", "teal": self = .aqua
        case "violet", "magenta": self = .purple
        default: self = .yellow
        }
    }
}

public struct Highlight: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var locator: String
    public var spine: Int
    public var chapter: String
    public var text: String
    public var note: String
    public var color: HighlightColor
    public var createdAt: Date
    public var deleted: Bool

    public init(
        id: String,
        locator: String,
        spine: Int,
        chapter: String,
        text: String,
        note: String = "",
        color: HighlightColor = .yellow,
        createdAt: Date = Date(),
        deleted: Bool = false
    ) {
        self.id = id
        self.locator = locator
        self.spine = spine
        self.chapter = chapter
        self.text = text
        self.note = note
        self.color = color
        self.createdAt = createdAt
        self.deleted = deleted
    }

    public static func makeID(createdAt: Date, text: String) -> String {
        String(SHA256.hex("\(Int(createdAt.timeIntervalSince1970))\(text)").prefix(16))
    }
}

public struct RemoteHighlight: Equatable, Sendable {
    public var id: String
    public var spine: Int
    public var chapter: String
    public var text: String
    public var note: String
    public var color: String?
    public var createdAt: Date
    public var deleted: Bool

    public init(id: String, spine: Int, chapter: String, text: String, note: String, color: String?, createdAt: Date, deleted: Bool) {
        self.id = id
        self.spine = spine
        self.chapter = chapter
        self.text = text
        self.note = note
        self.color = color
        self.createdAt = createdAt
        self.deleted = deleted
    }
}

public struct HighlightSet: Codable, Equatable, Sendable {
    public var items: [Highlight] = []
    public var cursor: Int = 0
    public var dirty: Set<String> = []

    public init() {}

    public var active: [Highlight] {
        items.filter { !$0.deleted }.sorted {
            $0.spine == $1.spine ? $0.createdAt < $1.createdAt : $0.spine < $1.spine
        }
    }

    public func highlight(id: String) -> Highlight? {
        items.first { $0.id == id && !$0.deleted }
    }

    @discardableResult
    public mutating func add(locator: String, spine: Int, chapter: String, text: String, color: HighlightColor = .yellow, now: Date = Date()) -> Highlight? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        if let existing = items.first(where: { !$0.deleted && $0.spine == spine && $0.text == clean }) {
            return existing
        }
        let highlight = Highlight(
            id: Highlight.makeID(createdAt: now, text: clean),
            locator: locator,
            spine: spine,
            chapter: chapter,
            text: clean,
            color: color,
            createdAt: now
        )
        items.append(highlight)
        dirty.insert(highlight.id)
        return highlight
    }

    public mutating func resolve(id: String, locator: String, spine: Int) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].locator = locator
        items[index].spine = spine
    }

    public mutating func update(id: String, note: String? = nil, color: HighlightColor? = nil) {
        guard let index = items.firstIndex(where: { $0.id == id && !$0.deleted }) else { return }
        if let note { items[index].note = note }
        if let color { items[index].color = color }
        dirty.insert(id)
    }

    public mutating func remove(id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }), !items[index].deleted else { return }
        items[index].deleted = true
        dirty.insert(id)
    }

    public static func normalized(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    public mutating func merge(_ remote: [RemoteHighlight]) {
        for incoming in remote where !dirty.contains(incoming.id) {
            if let index = items.firstIndex(where: { $0.id == incoming.id }) {
                items[index].deleted = incoming.deleted
                if !incoming.deleted {
                    items[index].note = incoming.note
                    items[index].color = HighlightColor(server: incoming.color)
                }
            } else if !incoming.deleted, !incoming.text.isEmpty {
                let wanted = HighlightSet.normalized(incoming.text)
                if items.contains(where: { !$0.deleted && HighlightSet.normalized($0.text) == wanted }) { continue }
                items.append(
                    Highlight(
                        id: incoming.id,
                        locator: "",
                        spine: incoming.spine,
                        chapter: incoming.chapter,
                        text: incoming.text,
                        note: incoming.note,
                        color: HighlightColor(server: incoming.color),
                        createdAt: incoming.createdAt
                    )
                )
            }
        }
    }

    public var pending: [Highlight] {
        items.filter { dirty.contains($0.id) }
    }

    public mutating func markPushed(_ ids: [String]) {
        for id in ids { dirty.remove(id) }
    }
}

public enum HighlightStorage {
    public static func load(from url: URL) -> [String: HighlightSet] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([String: HighlightSet].self, from: data)) ?? [:]
    }

    public static func save(_ sets: [String: HighlightSet], to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(sets) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
