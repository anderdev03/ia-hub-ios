import Foundation

public enum MetaField {
    public static let rating = "rating"
    public static let startedAt = "started_at"
    public static let finishedAt = "finished_at"
}

public enum MetaDay {
    public static func string(_ date: Date?, calendar: Calendar = .current) -> String? {
        guard let date else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    public static func date(_ text: String?, calendar: Calendar = .current) -> Date? {
        guard let text else { return nil }
        let pieces = text.split(separator: "-").compactMap { Int($0) }
        guard pieces.count == 3 else { return nil }
        var parts = DateComponents()
        parts.year = pieces[0]
        parts.month = pieces[1]
        parts.day = pieces[2]
        parts.hour = 12
        return calendar.date(from: parts)
    }
}

public struct RemoteMeta: Equatable, Sendable {
    public var document: String
    public var rating: Int?
    public var startedAt: String?
    public var finishedAt: String?
    public var editedAt: Date?

    public init(document: String, rating: Int?, startedAt: String?, finishedAt: String?, editedAt: Date? = nil) {
        self.document = document
        self.rating = rating
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.editedAt = editedAt
    }
}

public struct MetaChange: Equatable, Sendable {
    public var bookID: String
    public var fields: [String]
    public var rating: Int?
    public var startedAt: String?
    public var finishedAt: String?
    public var editedAt: Date
}

extension LibraryState {
    @discardableResult
    public mutating func applyRemoteMeta(_ remote: RemoteMeta, calendar: Calendar = .current, at date: Date = Date()) -> Bool {
        guard let index = books.firstIndex(where: { $0.id == remote.document }) else { return false }
        var changed = false
        var dirty = Set(books[index].metaDirty ?? [])
        let before = books[index]
        let synced = books[index].metaSyncedAt
        let remoteIsNewer: Bool = {
            guard let edited = remote.editedAt, let synced else { return false }
            return edited > synced
        }()
        if !dirty.contains(MetaField.rating), books[index].rating != remote.rating {
            if remote.rating != nil || remoteIsNewer {
                books[index].rating = remote.rating
                changed = true
            } else {
                dirty.insert(MetaField.rating)
            }
        }
        let localStart = MetaDay.string(books[index].startedAt, calendar: calendar)
        if !dirty.contains(MetaField.startedAt), localStart != remote.startedAt {
            if let value = MetaDay.date(remote.startedAt, calendar: calendar) {
                books[index].startedAt = value
                changed = true
            } else if remoteIsNewer {
                books[index].startedAt = nil
                changed = true
            } else {
                dirty.insert(MetaField.startedAt)
            }
        }
        let localFinish = MetaDay.string(books[index].finishedAt, calendar: calendar)
        if !dirty.contains(MetaField.finishedAt), localFinish != remote.finishedAt {
            if let value = MetaDay.date(remote.finishedAt, calendar: calendar) {
                books[index].finishedAt = value
                changed = true
            } else if remoteIsNewer {
                books[index].finishedAt = nil
                changed = true
            } else {
                dirty.insert(MetaField.finishedAt)
            }
        }
        if dirty != Set(before.metaDirty ?? []) {
            books[index].metaDirty = dirty.sorted()
            books[index].metaEditedAt = books[index].metaEditedAt ?? date
            changed = true
        }
        if let edited = remote.editedAt, synced == nil || edited > synced! {
            books[index].metaSyncedAt = edited
            changed = true
        }
        return changed
    }

    public mutating func backfillMeta(knownDocuments: Set<String>, calendar: Calendar = .current, at date: Date = Date()) {
        for index in books.indices where !knownDocuments.contains(books[index].id) {
            var dirty = Set(books[index].metaDirty ?? [])
            if books[index].rating != nil { dirty.insert(MetaField.rating) }
            if books[index].startedAt != nil { dirty.insert(MetaField.startedAt) }
            if books[index].finishedAt != nil { dirty.insert(MetaField.finishedAt) }
            guard !dirty.isEmpty, dirty != Set(books[index].metaDirty ?? []) else { continue }
            books[index].metaDirty = dirty.sorted()
            books[index].metaEditedAt = books[index].metaEditedAt ?? date
        }
    }

    public func pendingMeta(calendar: Calendar = .current) -> [MetaChange] {
        books.compactMap { book in
            guard let dirty = book.metaDirty, !dirty.isEmpty, book.id.count == 32 else { return nil }
            return MetaChange(
                bookID: book.id,
                fields: dirty,
                rating: book.rating,
                startedAt: MetaDay.string(book.startedAt, calendar: calendar),
                finishedAt: MetaDay.string(book.finishedAt, calendar: calendar),
                editedAt: book.metaEditedAt ?? Date()
            )
        }
    }

    public mutating func metaPushed(bookID: String, fields: [String], editedAt: Date) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        if books[index].metaSyncedAt == nil || editedAt > books[index].metaSyncedAt! { books[index].metaSyncedAt = editedAt }
        guard books[index].metaEditedAt == nil || books[index].metaEditedAt == editedAt else { return }
        let remaining = Set(books[index].metaDirty ?? []).subtracting(fields)
        books[index].metaDirty = remaining.isEmpty ? nil : remaining.sorted()
        if remaining.isEmpty { books[index].metaEditedAt = nil }
    }
}
