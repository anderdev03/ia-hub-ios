import Foundation

public enum LibraryFilter: Hashable, Sendable {
    case all
    case status(ReadingStatus)
    case collection(String)
}

public enum LibrarySort: String, Codable, Sendable, CaseIterable {
    case recent
    case added
    case title
    case author
    case progress
    case rating
    case finished
    case manual

    public var label: String {
        switch self {
        case .recent: return "Reciente"
        case .added: return "Añadido"
        case .title: return "Título"
        case .author: return "Autor"
        case .progress: return "Progreso"
        case .rating: return "Valoración"
        case .finished: return "Fecha de fin"
        case .manual: return "Mi orden"
        }
    }
}

public struct LibraryState: Codable, Equatable, Sendable {
    public var books: [Book]
    public var collections: [BookCollection]
    public var tombstones: [CollectionTombstone]?
    public var pendingDetails: [String: RemoteBookDetails]?

    public init(books: [Book] = [], collections: [BookCollection] = []) {
        self.books = books
        self.collections = collections
    }

    public func book(id: String) -> Book? {
        books.first { $0.id == id }
    }

    public func book(fileName: String) -> Book? {
        books.first { $0.fileName == fileName }
    }

    /// Colecciones que se muestran en un tipo: las que tienen algún libro de ese tipo; las vacías, según donde se crearon.
    public func collections(for kind: BookKind) -> [BookCollection] {
        collections.filter { collection in
            let members = collection.bookIDs.compactMap { id in books.first { $0.id == id } }
            if members.isEmpty { return collection.kind == nil || collection.kind == kind }
            return members.contains { $0.resolvedKind == kind }
        }
    }

    public func collection(id: String) -> BookCollection? {
        collections.first { $0.id == id }
    }

    public func list(filter: LibraryFilter, sort: LibrarySort, query: String = "", reversed: Bool = false, kind: BookKind? = nil) -> [Book] {
        var result = books
        if let kind { result = result.filter { $0.resolvedKind == kind } }
        switch filter {
        case .all:
            break
        case .status(let status):
            result = result.filter { $0.status == status }
        case .collection(let id):
            let ids = Set(collection(id: id)?.bookIDs ?? [])
            result = result.filter { ids.contains($0.id) }
        }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !needle.isEmpty {
            result = result.filter {
                $0.title.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                    || $0.author.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
        let sorted: [Book]
        if sort == .manual, case .collection(let id) = filter, let order = collection(id: id)?.bookIDs {
            let position = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
            sorted = result.sorted { (position[$0.id] ?? .max) < (position[$1.id] ?? .max) }
        } else {
            sorted = result.sorted { LibraryState.ordered($0, $1, by: sort == .manual ? .title : sort) }
        }
        return reversed ? Array(sorted.reversed()) : sorted
    }

    public func count(filter: LibraryFilter, kind: BookKind? = nil) -> Int {
        list(filter: filter, sort: .title, kind: kind).count
    }

    public mutating func upsert(_ book: Book) {
        if let index = books.firstIndex(where: { $0.id == book.id }) {
            var merged = book
            merged.addedAt = books[index].addedAt
            merged.lastOpenedAt = books[index].lastOpenedAt
            merged.progress = books[index].progress
            merged.locator = books[index].locator
            merged.markedFinished = books[index].markedFinished
            merged.comicRTL = books[index].comicRTL
            merged.comicDouble = books[index].comicDouble
            if books[index].detailsEdited == true {
                merged.title = books[index].title
                merged.author = books[index].author
                merged.detailsEdited = true
                merged.detailsEditedAt = books[index].detailsEditedAt
                merged.detailsDirty = books[index].detailsDirty
            }
            books[index] = merged
        } else {
            var added = book
            if let pending = pendingDetails?[book.id] {
                added.title = pending.title
                added.author = pending.author
                added.detailsEdited = true
                added.detailsEditedAt = pending.editedAt
                added.detailsDirty = false
                pendingDetails?[book.id] = nil
            }
            books.append(added)
        }
    }

    public mutating func recordProgress(id: String, progress: Double, locator: String?, at date: Date = Date()) {
        guard let index = books.firstIndex(where: { $0.id == id }) else { return }
        books[index].progress = min(max(progress, 0), 1)
        if let locator { books[index].locator = locator }
        books[index].lastOpenedAt = date
        if progress < Book.finishedThreshold { books[index].markedFinished = false }
        if progress > 0, books[index].startedAt == nil { books[index].startedAt = date }
        if books[index].status == .finished {
            if books[index].finishedAt == nil { books[index].finishedAt = date }
        } else {
            books[index].finishedAt = nil
        }
    }

    @discardableResult
    public mutating func adoptRemoteProgress(id: String, progress: Double, remoteDate: Date?) -> Bool {
        guard let index = books.firstIndex(where: { $0.id == id }), let remoteDate else { return false }
        let reference = books[index].lastOpenedAt ?? books[index].addedAt
        let value = min(max(progress, 0), 1)
        guard remoteDate > reference, abs(value - books[index].progress) > 0.005 else { return false }
        books[index].progress = value
        if value < Book.finishedThreshold { books[index].markedFinished = false }
        if value > 0, books[index].startedAt == nil { books[index].startedAt = remoteDate }
        if books[index].status == .finished {
            if books[index].finishedAt == nil { books[index].finishedAt = remoteDate }
        } else {
            books[index].finishedAt = nil
        }
        return true
    }

    @discardableResult
    public mutating func adoptRemoteStatus(id: String, status: String?, at date: Date?) -> Bool {
        guard status == "finished", let date, let index = books.firstIndex(where: { $0.id == id }),
              books[index].status != .finished else { return false }
        let reference = books[index].lastOpenedAt ?? books[index].addedAt
        guard date > reference else { return false }
        setFinished(id: id, true, at: date)
        return true
    }

    public mutating func markOpened(id: String, at date: Date = Date()) {
        guard let index = books.firstIndex(where: { $0.id == id }) else { return }
        books[index].lastOpenedAt = date
    }

    public mutating func setFinished(id: String, _ finished: Bool, at date: Date = Date()) {
        guard let index = books.firstIndex(where: { $0.id == id }) else { return }
        books[index].markedFinished = finished
        if finished {
            if books[index].finishedAt == nil { books[index].finishedAt = date }
            if books[index].startedAt == nil { books[index].startedAt = books[index].finishedAt }
        } else {
            books[index].progress = 0
            books[index].locator = nil
            books[index].finishedAt = nil
        }
    }

    public mutating func resetReading(id: String, at date: Date = Date(), calendar: Calendar = .current) {
        guard books.contains(where: { $0.id == id }) else { return }
        setDates(id: id, started: nil, finished: nil, at: date, calendar: calendar)
        guard let index = books.firstIndex(where: { $0.id == id }) else { return }
        books[index].progress = 0
        books[index].locator = nil
        books[index].markedFinished = false
        books[index].lastOpenedAt = date
    }

    public mutating func setRating(id: String, _ rating: Int?, at date: Date = Date(), calendar: Calendar = .current) {
        guard let index = books.firstIndex(where: { $0.id == id }) else { return }
        let value = rating.map { min(max($0, 0), 10) }
        guard books[index].rating != value else { return }
        books[index].rating = value
        markMeta(index, MetaField.rating, at: date)
    }

    public mutating func setDates(id: String, started: Date?, finished: Date?, at date: Date = Date(), calendar: Calendar = .current) {
        guard let index = books.firstIndex(where: { $0.id == id }) else { return }
        if MetaDay.string(books[index].startedAt, calendar: calendar) != MetaDay.string(started, calendar: calendar) {
            markMeta(index, MetaField.startedAt, at: date)
        }
        if MetaDay.string(books[index].finishedAt, calendar: calendar) != MetaDay.string(finished, calendar: calendar) {
            markMeta(index, MetaField.finishedAt, at: date)
        }
        books[index].startedAt = started
        books[index].finishedAt = finished
    }

    private mutating func markMeta(_ index: Int, _ field: String, at date: Date) {
        var dirty = Set(books[index].metaDirty ?? [])
        dirty.insert(field)
        books[index].metaDirty = dirty.sorted()
        books[index].metaEditedAt = date
    }

    public mutating func setPageCount(id: String, _ count: Int) {
        guard let index = books.firstIndex(where: { $0.id == id }), count > 0 else { return }
        books[index].pageCount = count
    }

    public mutating func remove(id: String) {
        books.removeAll { $0.id == id }
        for index in collections.indices {
            collections[index].bookIDs.removeAll { $0 == id }
        }
    }

    @discardableResult
    public mutating func addCollection(name: String, kind: BookKind? = nil, at date: Date = Date()) -> String? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        if let existing = collections.first(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
            return existing.id
        }
        let collection = BookCollection(name: clean, editedAt: Self.wholeSecond(date), dirty: true, kind: kind)
        collections.append(collection)
        return collection.id
    }

    public mutating func renameCollection(id: String, to name: String, at date: Date = Date()) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let index = collections.firstIndex(where: { $0.id == id }) else { return }
        collections[index].name = clean
        stamp(index, date)
    }

    public mutating func deleteCollection(id: String, at date: Date = Date()) {
        guard collections.contains(where: { $0.id == id }) else { return }
        collections.removeAll { $0.id == id }
        var marks = tombstones ?? []
        marks.removeAll { $0.id == id }
        marks.append(CollectionTombstone(id: id, editedAt: Self.wholeSecond(date), dirty: true))
        tombstones = marks
    }

    mutating func stamp(_ index: Int, _ date: Date) {
        collections[index].editedAt = Self.wholeSecond(date)
        collections[index].dirty = true
    }

    static func wholeSecond(_ date: Date) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
    }

    public mutating func toggle(book bookID: String, in collectionID: String, at date: Date = Date()) {
        guard let index = collections.firstIndex(where: { $0.id == collectionID }) else { return }
        if let position = collections[index].bookIDs.firstIndex(of: bookID) {
            collections[index].bookIDs.remove(at: position)
        } else {
            collections[index].bookIDs.append(bookID)
        }
        stamp(index, date)
    }

    public mutating func setFileName(id: String, _ fileName: String) {
        guard let index = books.firstIndex(where: { $0.id == id }) else { return }
        books[index].fileName = fileName
    }

    public mutating func rename(book id: String, title: String, author: String, at date: Date = Date()) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, let index = books.firstIndex(where: { $0.id == id }) else { return }
        books[index].title = cleanTitle
        books[index].author = author.trimmingCharacters(in: .whitespacesAndNewlines)
        books[index].detailsEdited = true
        books[index].detailsEditedAt = Self.wholeSecond(date)
        books[index].detailsDirty = true
    }

    public mutating func add(book bookID: String, to collectionID: String, at date: Date = Date()) {
        guard let index = collections.firstIndex(where: { $0.id == collectionID }),
              !collections[index].bookIDs.contains(bookID) else { return }
        collections[index].bookIDs.append(bookID)
        stamp(index, date)
    }

    public mutating func remove(book bookID: String, from collectionID: String, at date: Date = Date()) {
        guard let index = collections.firstIndex(where: { $0.id == collectionID }) else { return }
        collections[index].bookIDs.removeAll { $0 == bookID }
        stamp(index, date)
    }

    /// Mueve los libros en las posiciones `offsets` para que queden antes de la posición `destination` (como `onMove` de SwiftUI).
    public mutating func moveBooks(in collectionID: String, fromOffsets offsets: [Int], toOffset destination: Int, at date: Date = Date()) {
        guard let index = collections.firstIndex(where: { $0.id == collectionID }) else { return }
        var ids = collections[index].bookIDs
        let valid = Set(offsets.filter { ids.indices.contains($0) })
        let moving = ids.enumerated().filter { valid.contains($0.offset) }.map(\.element)
        let before = valid.filter { $0 < destination }.count
        ids = ids.enumerated().filter { !valid.contains($0.offset) }.map(\.element)
        ids.insert(contentsOf: moving, at: min(max(destination - before, 0), ids.count))
        collections[index].bookIDs = ids
        stamp(index, date)
    }

    public var currentlyReading: Book? {
        books
            .filter { $0.status == .reading }
            .max { ($0.lastOpenedAt ?? $0.addedAt) < ($1.lastOpenedAt ?? $1.addedAt) }
    }

    public var readingBooks: [Book] {
        books
            .filter { $0.status == .reading }
            .sorted {
                let left = $0.lastOpenedAt ?? $0.addedAt
                let right = $1.lastOpenedAt ?? $1.addedAt
                return left == right ? Self.titleBefore($0, $1) : left > right
            }
    }

    public var lastFinished: Book? {
        books
            .filter { $0.status == .finished }
            .max { ($0.lastOpenedAt ?? $0.addedAt) < ($1.lastOpenedAt ?? $1.addedAt) }
    }

    public var unreadBooks: [Book] {
        books.filter { $0.status == .unread }.sorted { Self.titleBefore($0, $1) }
    }

    public func isBook(_ bookID: String, in collectionID: String) -> Bool {
        collection(id: collectionID)?.bookIDs.contains(bookID) ?? false
    }

    private static func ordered(_ a: Book, _ b: Book, by sort: LibrarySort) -> Bool {
        switch sort {
        case .recent:
            let left = a.lastOpenedAt ?? a.addedAt
            let right = b.lastOpenedAt ?? b.addedAt
            return left == right ? titleBefore(a, b) : left > right
        case .added:
            return a.addedAt == b.addedAt ? titleBefore(a, b) : a.addedAt > b.addedAt
        case .title, .manual:
            return titleBefore(a, b)
        case .author:
            let order = a.author.compare(b.author, options: [.caseInsensitive, .diacriticInsensitive, .numeric])
            return order == .orderedSame ? titleBefore(a, b) : order == .orderedAscending
        case .progress:
            return a.progress == b.progress ? titleBefore(a, b) : a.progress > b.progress
        case .rating:
            let left = a.rating ?? -1
            let right = b.rating ?? -1
            return left == right ? titleBefore(a, b) : left > right
        case .finished:
            switch (a.finishedAt, b.finishedAt) {
            case let (left?, right?): return left == right ? titleBefore(a, b) : left > right
            case (nil, nil): return titleBefore(a, b)
            case (_?, nil): return true
            case (nil, _?): return false
            }
        }
    }

    private static func titleBefore(_ a: Book, _ b: Book) -> Bool {
        a.title.compare(b.title, options: [.caseInsensitive, .diacriticInsensitive, .numeric]) == .orderedAscending
    }
}

public enum LibraryStorage {
    public static func load(from url: URL) -> LibraryState {
        guard let data = try? Data(contentsOf: url) else { return LibraryState() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(LibraryState.self, from: data)) ?? LibraryState()
    }

    public static func save(_ state: LibraryState, to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(state) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
