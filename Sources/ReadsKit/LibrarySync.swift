import Foundation

public struct CollectionTombstone: Codable, Equatable, Sendable {
    public var id: String
    public var editedAt: Date
    public var dirty: Bool

    public init(id: String, editedAt: Date, dirty: Bool) {
        self.id = id
        self.editedAt = editedAt
        self.dirty = dirty
    }
}

public struct RemoteBookDetails: Codable, Equatable, Sendable {
    public var title: String
    public var author: String
    public var editedAt: Date

    public init(title: String, author: String, editedAt: Date) {
        self.title = title
        self.author = author
        self.editedAt = editedAt
    }
}

public enum LibraryItemKind: String, Sendable {
    case collection
    case book
}

public enum LibraryItemData: Equatable, Sendable {
    case collection(name: String, books: [String])
    case book(title: String, author: String)
    case deleted
}

public struct RemoteLibraryItem: Equatable, Sendable {
    public var kind: LibraryItemKind
    public var key: String
    public var data: LibraryItemData
    public var editedAt: Date

    public init(kind: LibraryItemKind, key: String, data: LibraryItemData, editedAt: Date) {
        self.kind = kind
        self.key = key
        self.data = data
        self.editedAt = editedAt
    }
}

public struct LibraryChange: Equatable, Sendable {
    public var kind: LibraryItemKind
    public var key: String
    public var data: LibraryItemData
    public var editedAt: Date
}

public extension LibraryState {
    /// Fusiona la descarga completa del hub. Gana la edición más reciente; lo local sin enviar solo se pisa si el hub es posterior.
    @discardableResult
    mutating func applyRemoteLibrary(_ items: [RemoteLibraryItem], now: Date = Date()) -> Bool {
        let before = self
        var remoteCollections = Set<String>()
        var remoteBooks = Set<String>()
        for item in items {
            switch item.kind {
            case .collection:
                remoteCollections.insert(item.key)
                mergeCollection(item)
            case .book:
                remoteBooks.insert(item.key)
                mergeBook(item)
            }
        }
        for index in collections.indices where collections[index].editedAt == nil && !remoteCollections.contains(collections[index].id) {
            collections[index].editedAt = now
            collections[index].dirty = true
        }
        for index in books.indices where books[index].detailsEdited == true && books[index].detailsEditedAt == nil && !remoteBooks.contains(books[index].id) {
            books[index].detailsEditedAt = now
            books[index].detailsDirty = true
        }
        return self != before
    }

    private func localWins(dirty: Bool?, editedAt: Date?, remote: Date) -> Bool {
        dirty == true && (editedAt ?? .distantPast) > remote
    }

    private mutating func mergeCollection(_ item: RemoteLibraryItem) {
        if let mark = tombstones?.first(where: { $0.id == item.key }) {
            if mark.editedAt > item.editedAt { return }
            tombstones?.removeAll { $0.id == item.key }
        }
        let index = collections.firstIndex { $0.id == item.key }
        if let index, localWins(dirty: collections[index].dirty, editedAt: collections[index].editedAt, remote: item.editedAt) { return }
        switch item.data {
        case .collection(let name, let ids):
            if let index {
                collections[index].name = name
                collections[index].bookIDs = ids
                collections[index].editedAt = item.editedAt
                collections[index].dirty = false
            } else {
                collections.append(BookCollection(id: item.key, name: name, bookIDs: ids, editedAt: item.editedAt, dirty: false))
            }
        case .deleted:
            if let index { collections.remove(at: index) }
        case .book:
            break
        }
    }

    private mutating func mergeBook(_ item: RemoteLibraryItem) {
        guard case .book(let title, let author) = item.data else { return }
        guard let index = books.firstIndex(where: { $0.id == item.key }) else {
            if (pendingDetails?[item.key]?.editedAt ?? .distantPast) <= item.editedAt {
                var pending = pendingDetails ?? [:]
                pending[item.key] = RemoteBookDetails(title: title, author: author, editedAt: item.editedAt)
                pendingDetails = pending
            }
            return
        }
        if item.editedAt <= Self.announcedAt { return }
        if localWins(dirty: books[index].detailsDirty, editedAt: books[index].detailsEditedAt, remote: item.editedAt) { return }
        books[index].title = title
        books[index].author = author
        books[index].detailsEdited = true
        books[index].detailsEditedAt = item.editedAt
        books[index].detailsDirty = false
    }

    static let announcedAt = Date(timeIntervalSince1970: 1)

    /// Anuncia al hub el título y autor de cada libro sin tocar nada: con una fecha mínima, cualquier edición real gana.
    mutating func announceBooks() {
        for index in books.indices where books[index].detailsEditedAt == nil && books[index].detailsEdited != true {
            books[index].detailsEditedAt = Self.announcedAt
            books[index].detailsDirty = true
        }
    }

    public func knownTitle(for id: String) -> String? {
        if let book = books.first(where: { $0.id == id }) { return book.title }
        let details = pendingDetails?[id] ?? pendingDetails?[id.lowercased()]
        return details?.title
    }

    func pendingLibrary() -> [LibraryChange] {
        var changes = [LibraryChange]()
        for collection in collections where collection.dirty == true {
            guard let editedAt = collection.editedAt else { continue }
            changes.append(LibraryChange(kind: .collection, key: collection.id, data: .collection(name: collection.name, books: collection.bookIDs), editedAt: editedAt))
        }
        for mark in tombstones ?? [] where mark.dirty {
            changes.append(LibraryChange(kind: .collection, key: mark.id, data: .deleted, editedAt: mark.editedAt))
        }
        for book in books where book.detailsDirty == true {
            guard let editedAt = book.detailsEditedAt else { continue }
            changes.append(LibraryChange(kind: .book, key: book.id, data: .book(title: book.title, author: book.author), editedAt: editedAt))
        }
        return changes
    }

    /// Marca como enviado solo si no hubo otra edición mientras tanto.
    mutating func libraryPushed(kind: LibraryItemKind, key: String, editedAt: Date) {
        switch kind {
        case .collection:
            if let index = collections.firstIndex(where: { $0.id == key }), collections[index].editedAt == editedAt {
                collections[index].dirty = false
            }
            tombstones?.removeAll { $0.id == key && $0.editedAt == editedAt }
        case .book:
            if let index = books.firstIndex(where: { $0.id == key }), books[index].detailsEditedAt == editedAt {
                books[index].detailsDirty = false
            }
        }
    }
}
