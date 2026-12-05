import Foundation

public struct FinishSummary: Equatable, Sendable {
    public var totalSeconds: Int
    public var sessionCount: Int
    public var readingDays: Int
    public var longestSeconds: Int
    public var calendarDays: Int?
}

public enum BookFinish {
    public static let endProgress = 0.995

    public static func reachedEnd(progress: Double) -> Bool {
        progress >= endProgress
    }

    public static func summary(book: Book, sessions: [ReadingSession], now: Date = Date(), calendar: Calendar = .current) -> FinishSummary {
        let own = sessions.filter { $0.bookID == book.id }
        let days = Set(own.map { calendar.startOfDay(for: $0.startedAt) })
        let first = [book.startedAt, own.map(\.startedAt).min()].compactMap { $0 }.min()
        var span: Int?
        if let first {
            let start = calendar.startOfDay(for: first)
            let end = calendar.startOfDay(for: book.finishedAt ?? now)
            span = max((calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1, 1)
        }
        return FinishSummary(
            totalSeconds: own.reduce(0) { $0 + $1.seconds },
            sessionCount: own.count,
            readingDays: days.count,
            longestSeconds: own.map(\.seconds).max() ?? 0,
            calendarDays: span
        )
    }
}

extension LibraryState {
    public func nextBook(after id: String, available: Set<String>) -> Book? {
        guard let current = books.first(where: { $0.id == id }) else { return nil }
        let kind = current.resolvedKind
        func usable(_ book: Book) -> Bool {
            book.id != id && book.resolvedKind == kind && available.contains(book.id) && book.status != .finished
        }
        for collection in collections where collection.bookIDs.contains(id) {
            guard let position = collection.bookIDs.firstIndex(of: id) else { continue }
            for other in collection.bookIDs[(position + 1)...] {
                if let book = books.first(where: { $0.id == other }), usable(book) { return book }
            }
        }
        let folder = Self.folderTitle(for: current.fileName)
        guard !folder.isEmpty else { return nil }
        let siblings = books
            .filter { Self.folderTitle(for: $0.fileName) == folder && $0.resolvedKind == kind }
            .sorted { $0.fileName.compare($1.fileName, options: [.caseInsensitive, .diacriticInsensitive, .numeric]) == .orderedAscending }
        guard let position = siblings.firstIndex(where: { $0.id == id }) else { return nil }
        return siblings[(position + 1)...].first(where: usable)
    }
}
