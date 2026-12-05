import Foundation

public enum ReadingStatus: String, Codable, Sendable, CaseIterable {
    case unread
    case reading
    case finished
}

public struct Book: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var fileName: String
    public var title: String
    public var author: String
    public var addedAt: Date
    public var lastOpenedAt: Date?
    public var progress: Double
    public var locator: String?
    public var markedFinished: Bool
    public var startedAt: Date?
    public var finishedAt: Date?
    public var rating: Int?
    public var pageCount: Int?
    public var metaEditedAt: Date?
    public var metaDirty: [String]?
    public var metaSyncedAt: Date?
    /// Título y autor puestos a mano: el escaneo del EPUB no los pisa.
    public var detailsEdited: Bool?
    public var detailsEditedAt: Date?
    public var detailsDirty: Bool?
    public var kind: BookKind?
    public var comicRTL: Bool?
    public var comicDouble: Bool?
    public var review: String?

    public init(
        id: String,
        fileName: String,
        title: String,
        author: String,
        addedAt: Date = Date(),
        lastOpenedAt: Date? = nil,
        progress: Double = 0,
        locator: String? = nil,
        markedFinished: Bool = false,
        startedAt: Date? = nil,
        finishedAt: Date? = nil,
        rating: Int? = nil,
        pageCount: Int? = nil,
        metaEditedAt: Date? = nil,
        metaDirty: [String]? = nil,
        metaSyncedAt: Date? = nil,
        detailsEdited: Bool? = nil,
        detailsEditedAt: Date? = nil,
        detailsDirty: Bool? = nil,
        kind: BookKind? = nil,
        comicRTL: Bool? = nil,
        comicDouble: Bool? = nil,
        review: String? = nil
    ) {
        self.id = id
        self.fileName = fileName
        self.title = title
        self.author = author
        self.addedAt = addedAt
        self.lastOpenedAt = lastOpenedAt
        self.progress = progress
        self.locator = locator
        self.markedFinished = markedFinished
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.rating = rating
        self.pageCount = pageCount
        self.metaEditedAt = metaEditedAt
        self.metaDirty = metaDirty
        self.metaSyncedAt = metaSyncedAt
        self.detailsEdited = detailsEdited
        self.detailsEditedAt = detailsEditedAt
        self.detailsDirty = detailsDirty
        self.kind = kind
        self.comicRTL = comicRTL
        self.comicDouble = comicDouble
        self.review = review
    }

    public static let finishedThreshold = 0.99

    public var status: ReadingStatus {
        if markedFinished || progress >= Book.finishedThreshold { return .finished }
        return progress > 0 ? .reading : .unread
    }

    public var percentText: String {
        let value = status == .finished ? 100 : Int((progress * 100).rounded(.down))
        return "\(value) %"
    }
}

public struct BookCollection: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var bookIDs: [String]
    public var editedAt: Date?
    public var dirty: Bool?
    public var kind: BookKind?

    public init(id: String = UUID().uuidString, name: String, bookIDs: [String] = [], editedAt: Date? = nil, dirty: Bool? = nil, kind: BookKind? = nil) {
        self.id = id
        self.name = name
        self.bookIDs = bookIDs
        self.editedAt = editedAt
        self.dirty = dirty
        self.kind = kind
    }
}

public enum PercentFormat {
    public static func text(_ fraction: Double, decimals: Int = 1) -> String {
        let clamped = min(max(fraction, 0), 1)
        let scale = pow(10.0, Double(max(decimals, 0)))
        let floored = (clamped * 100 * scale + 1e-6).rounded(.down) / scale
        if decimals <= 0 { return "\(Int(floored)) %" }
        var text = String(format: "%.\(decimals)f", floored)
        text = text.replacingOccurrences(of: ".", with: ",")
        return "\(text) %"
    }
}

public enum StampFormat {
    public static func text(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "Europe/Madrid")
        formatter.dateFormat = "d MMM HH:mm:ss"
        return formatter.string(from: date)
    }
}
