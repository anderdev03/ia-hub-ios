import Foundation

public enum LibraryGroup: String, Codable, Sendable, CaseIterable {
    case none
    case author
    case collection
    case status
    case year
    case folder

    public var label: String {
        switch self {
        case .none: return "Sin agrupar"
        case .author: return "Autor"
        case .collection: return "Colección"
        case .status: return "Estado"
        case .year: return "Año de lectura"
        case .folder: return "Carpeta"
        }
    }
}

public struct LibrarySection: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var books: [Book]

    public init(id: String, title: String, books: [Book]) {
        self.id = id
        self.title = title
        self.books = books
    }
}

public extension LibraryState {
    /// Parte una lista ya filtrada y ordenada en secciones, conservando el orden de los libros dentro de cada una.
    func sections(of books: [Book], group: LibraryGroup, manualOrder: Bool = false, calendar: Calendar = .current) -> [LibrarySection] {
        switch group {
        case .none:
            return books.isEmpty ? [] : [LibrarySection(id: "all", title: "", books: books)]
        case .author:
            return authorSections(books)
        case .collection:
            return collectionSections(books, manualOrder: manualOrder)
        case .status:
            return statusSections(books)
        case .year:
            return yearSections(books, calendar: calendar)
        case .folder:
            return folderSections(books)
        }
    }

    private func authorSections(_ books: [Book]) -> [LibrarySection] {
        var order = [String]()
        var titles = [String: String]()
        var bucket = [String: [Book]]()
        for book in books {
            let name = book.author.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = name.isEmpty ? "" : BookMatcher.normalize(name)
            if bucket[key] == nil {
                order.append(key)
                titles[key] = name.isEmpty ? "Sin autor" : name
            }
            bucket[key, default: []].append(book)
        }
        let sorted = order.sorted {
            if $0.isEmpty != $1.isEmpty { return !$0.isEmpty }
            return (titles[$0] ?? "").compare(titles[$1] ?? "", options: [.caseInsensitive, .diacriticInsensitive]) == .orderedAscending
        }
        return sorted.map { LibrarySection(id: "author-\($0)", title: titles[$0] ?? "", books: bucket[$0] ?? []) }
    }

    private func collectionSections(_ books: [Book], manualOrder: Bool) -> [LibrarySection] {
        var sections = [LibrarySection]()
        var placed = Set<String>()
        for collection in collections {
            let ids = Set(collection.bookIDs)
            var members = books.filter { ids.contains($0.id) }
            if manualOrder {
                let position = Dictionary(collection.bookIDs.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
                members.sort { (position[$0.id] ?? .max) < (position[$1.id] ?? .max) }
            }
            guard !members.isEmpty else { continue }
            placed.formUnion(members.map(\.id))
            sections.append(LibrarySection(id: "collection-\(collection.id)", title: collection.name, books: members))
        }
        let rest = books.filter { !placed.contains($0.id) }
        if !rest.isEmpty { sections.append(LibrarySection(id: "collection-none", title: "Sin colección", books: rest)) }
        return sections
    }

    private func statusSections(_ books: [Book]) -> [LibrarySection] {
        let parts: [(ReadingStatus, String)] = [(.reading, "Leyendo"), (.unread, "Sin empezar"), (.finished, "Terminados")]
        return parts.compactMap { status, title in
            let members = books.filter { $0.status == status }
            return members.isEmpty ? nil : LibrarySection(id: "status-\(status)", title: title, books: members)
        }
    }

    static func folderTitle(for fileName: String) -> String {
        var parts = fileName.split(separator: "/").map(String.init)
        guard parts.count > 1 else { return "" }
        parts.removeLast()
        if let first = parts.first, ["books", "comics"].contains(first.lowercased()) { parts.removeFirst() }
        return parts.joined(separator: " · ")
    }

    private func folderSections(_ books: [Book]) -> [LibrarySection] {
        var order = [String]()
        var bucket = [String: [Book]]()
        for book in books {
            let title = Self.folderTitle(for: book.fileName)
            if bucket[title] == nil { order.append(title) }
            bucket[title, default: []].append(book)
        }
        let sorted = order.sorted {
            if $0.isEmpty != $1.isEmpty { return !$0.isEmpty }
            return $0.compare($1, options: [.caseInsensitive, .diacriticInsensitive, .numeric]) == .orderedAscending
        }
        return sorted.map { LibrarySection(id: "folder-\($0)", title: $0.isEmpty ? "Sin carpeta" : $0, books: bucket[$0] ?? []) }
    }

    private func yearSections(_ books: [Book], calendar: Calendar) -> [LibrarySection] {
        var bucket = [Int: [Book]]()
        var rest = [Book]()
        for book in books {
            if book.status == .finished, let date = book.finishedAt {
                bucket[calendar.component(.year, from: date), default: []].append(book)
            } else {
                rest.append(book)
            }
        }
        var sections = bucket.keys.sorted(by: >).map { LibrarySection(id: "year-\($0)", title: String($0), books: bucket[$0] ?? []) }
        if !rest.isEmpty { sections.append(LibrarySection(id: "year-none", title: "Sin terminar", books: rest)) }
        return sections
    }
}
