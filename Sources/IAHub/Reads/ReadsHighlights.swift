#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import SwiftUI
import ReadsKit

struct HighlightDraft {
    let locator: String
    let spine: Int
    let chapter: String
    let text: String
}

struct HighlightDecoration {
    let id: String
    let locator: String?
    let spine: Int
    let chapter: String
    let text: String
    let color: HighlightColor
}

struct HighlightResolution {
    let id: String
    let locator: String
    let spine: Int
}

@MainActor
final class ReadsHighlights: ObservableObject {
    @Published private(set) var sets: [String: HighlightSet]
    private let url = ReadsPaths.support.appendingPathComponent("highlights.json")

    init() {
        ReadsPaths.ensureFolders()
        sets = HighlightStorage.load(from: url)
    }

    func items(for bookID: String) -> [Highlight] {
        sets[bookID]?.active ?? []
    }

    func highlight(bookID: String, id: String) -> Highlight? {
        sets[bookID]?.highlight(id: id)
    }

    func decorations(for bookID: String) -> [HighlightDecoration] {
        items(for: bookID).map { item in
            HighlightDecoration(
                id: item.id,
                locator: item.locator.isEmpty ? nil : item.locator,
                spine: item.spine,
                chapter: item.chapter,
                text: item.text,
                color: item.color
            )
        }
    }

    @discardableResult
    func add(bookID: String, draft: HighlightDraft) -> Highlight? {
        var set = sets[bookID] ?? HighlightSet()
        let created = set.add(locator: draft.locator, spine: draft.spine, chapter: draft.chapter, text: draft.text)
        sets[bookID] = set
        persist()
        return created
    }

    func resolve(bookID: String, resolutions: [HighlightResolution]) {
        guard !resolutions.isEmpty, var set = sets[bookID] else { return }
        for item in resolutions { set.resolve(id: item.id, locator: item.locator, spine: item.spine) }
        sets[bookID] = set
        persist()
    }

    func update(bookID: String, id: String, note: String? = nil, color: HighlightColor? = nil) {
        guard var set = sets[bookID] else { return }
        set.update(id: id, note: note, color: color)
        sets[bookID] = set
        persist()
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
            var fetched = [RemoteHighlight]()
            var since = sets[book.id]?.cursor ?? 0
            var more = true
            var rounds = 0
            while more && rounds < 20 {
                let page = try await client.fetchHighlights(document: document, since: since)
                fetched.append(contentsOf: page.items)
                since = page.until
                more = page.more
                rounds += 1
            }
            var current = sets[book.id] ?? HighlightSet()
            current.merge(fetched)
            current.cursor = since
            sets[book.id] = current
            persist()
            let pending = current.pending
            if !pending.isEmpty {
                try await client.pushHighlights(document: document, items: pending)
                var after = sets[book.id] ?? current
                after.markPushed(pending.map { $0.id })
                sets[book.id] = after
                persist()
            }
            return nil
        } catch KOSyncError.unauthorized {
            return "El servidor rechazó el usuario o la contraseña."
        } catch {
            return "No se pudieron sincronizar los subrayados."
        }
    }

    func serverCount(book: Book, file: URL, sync: ReadsSync) async -> Int? {
        guard sync.isConfigured, let client = sync.client(), let document = sync.documentID(for: book, file: file) else { return nil }
        guard let page = try? await client.fetchHighlights(document: document, since: 0) else { return nil }
        return page.items.filter { !$0.deleted }.count
    }

    private func persist() {
        HighlightStorage.save(sets, to: url)
    }
}
#endif
