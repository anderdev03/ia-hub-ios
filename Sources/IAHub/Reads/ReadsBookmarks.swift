#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import SwiftUI
import ReadsKit

@MainActor
final class ReadsBookmarks: ObservableObject {
    @Published private(set) var sets: [String: BookmarkSet]
    private let url = ReadsPaths.support.appendingPathComponent("bookmarks.json")

    init() {
        ReadsPaths.ensureFolders()
        sets = BookmarkStorage.load(from: url)
    }

    func items(for bookID: String) -> [Bookmark] {
        sets[bookID]?.active ?? []
    }

    @discardableResult
    func toggle(bookID: String, xpath: String, percentage: Double, summary: String) -> Bool {
        var set = sets[bookID] ?? BookmarkSet()
        let added = set.toggle(xpath: xpath, percentage: percentage, summary: summary)
        sets[bookID] = set
        persist()
        return added
    }

    func remove(bookID: String, id: String) {
        guard var set = sets[bookID] else { return }
        set.remove(id: id)
        sets[bookID] = set
        persist()
    }

    func sync(book: Book, file: URL, sync: ReadsSync) async -> String? {
        guard sync.isConfigured, let client = sync.client(), let document = sync.documentID(for: book, file: file) else { return nil }
        do {
            var fetched = [RemoteBookmark]()
            var since = sets[book.id]?.cursor ?? 0
            var more = true
            var rounds = 0
            while more && rounds < 20 {
                let page = try await client.fetchBookmarks(document: document, since: since)
                fetched.append(contentsOf: page.items)
                since = page.until
                more = page.more
                rounds += 1
            }
            var current = sets[book.id] ?? BookmarkSet()
            current.merge(fetched)
            current.cursor = since
            sets[book.id] = current
            persist()
            let pending = current.pending
            if !pending.isEmpty {
                try await client.pushBookmarks(document: document, items: pending)
                var after = sets[book.id] ?? current
                after.markPushed(pending.map { $0.id })
                sets[book.id] = after
                persist()
            }
            return nil
        } catch KOSyncError.unauthorized {
            return "El servidor rechazó el usuario o la contraseña."
        } catch {
            return "No se pudieron sincronizar los marcadores."
        }
    }

    func serverCount(book: Book, file: URL, sync: ReadsSync) async -> Int? {
        guard sync.isConfigured, let client = sync.client(), let document = sync.documentID(for: book, file: file) else { return nil }
        guard let page = try? await client.fetchBookmarks(document: document, since: 0) else { return nil }
        return page.items.filter { !$0.deleted }.count
    }

    private func persist() {
        BookmarkStorage.save(sets, to: url)
    }
}
#endif
