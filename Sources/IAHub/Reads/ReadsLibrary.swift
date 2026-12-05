#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import SwiftUI
import UIKit
import ReadsKit

enum ReadsPaths {
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var booksFolder: URL {
        documents.appendingPathComponent("Reads", isDirectory: true)
    }

    static var support: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Reads", isDirectory: true)
    }

    static var libraryFile: URL {
        support.appendingPathComponent("library.json")
    }

    static var covers: URL {
        support.appendingPathComponent("Covers", isDirectory: true)
    }

    static func cover(for id: String) -> URL {
        covers.appendingPathComponent("\(id).jpg")
    }

    static var remoteCovers: URL {
        support.appendingPathComponent("RemoteCovers", isDirectory: true)
    }

    static func remoteCover(for document: String) -> URL {
        remoteCovers.appendingPathComponent("\(document.lowercased()).jpg")
    }

    static func ensureFolders() {
        let manager = FileManager.default
        for folder in [booksFolder, support, covers, remoteCovers] {
            try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }
}

@MainActor
final class ReadsLibrary: ObservableObject {
    @Published private(set) var state: LibraryState
    @Published private(set) var available: Set<String> = []
    @Published private(set) var remoteDocuments: [RemoteDocument] = []
    private var remoteKnown: Set<String> = []
    private var remoteEpubIDs: Set<String> = []

    var remoteOnly: [RemoteDocument] {
        let epubs = remoteDocuments.filter { remoteEpubIDs.contains($0.document) }
        return BookMatcher.unmatched(documents: epubs, books: state.books.filter { available.contains($0.id) }, knownIDs: remoteKnown)
            .sorted { BookMatcher.normalize($0.title ?? $0.filename) < BookMatcher.normalize($1.title ?? $1.filename) }
    }
    @Published private(set) var scanning = false
    @Published private(set) var remoteCoverVersion = 0
    @Published var notice: String?
    var onMetaChanged: (() -> Void)?

    private var saveTask: Task<Void, Never>?
    private let coverCache = NSCache<NSString, UIImage>()

    init() {
        ReadsPaths.ensureFolders()
        state = LibraryStorage.load(from: ReadsPaths.libraryFile)
        refreshAvailability()
    }

    func books(filter: LibraryFilter, sort: LibrarySort, query: String = "", reversed: Bool = false, kind: BookKind? = nil) -> [Book] {
        state.list(filter: filter, sort: sort, query: query, reversed: reversed, kind: kind).filter { available.contains($0.id) }
    }

    func count(_ filter: LibraryFilter, kind: BookKind? = nil) -> Int {
        books(filter: filter, sort: .title, kind: kind).count
    }

    func setComicOptions(_ id: String, rtl: Bool? = nil, double: Bool? = nil) {
        guard let index = state.books.firstIndex(where: { $0.id == id }) else { return }
        if let rtl { state.books[index].comicRTL = rtl }
        if let double { state.books[index].comicDouble = double }
        persist()
    }

    func fileURL(for book: Book) -> URL {
        ReadsPaths.booksFolder.appendingPathComponent(book.fileName)
    }

    func scan() async {
        guard !scanning else { return }
        scanning = true
        defer { scanning = false }
        ReadsPaths.ensureFolders()
        for relative in Self.relativeBookFiles(in: ReadsPaths.booksFolder) {
            if state.book(fileName: relative) != nil { continue }
            await register(relative)
        }
        refreshAvailability()
        persist()
    }

    private static func relativeBookFiles(in root: URL) -> [String] {
        let base = root.resolvingSymlinksInPath().path
        guard let walker = FileManager.default.enumerator(
            at: root.resolvingSymlinksInPath(),
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var result = [String]()
        for case let url as URL in walker {
            guard BookKind.allExtensions.contains(url.pathExtension.lowercased()) else { continue }
            let path = url.resolvingSymlinksInPath().path
            guard path.hasPrefix(base + "/") else { continue }
            result.append(String(path.dropFirst(base.count + 1)))
        }
        return result.sorted()
    }

    func syncProgress(using sync: ReadsSync) async {
        guard let client = sync.client(), let documents = try? await client.listDocuments(limit: 500) else { return }
        var changed = false
        for book in state.books {
            guard let document = sync.documentID(for: book, file: fileURL(for: book)),
                  let remote = documents.first(where: { $0.document == document }) else { continue }
            if state.adoptRemoteProgress(id: book.id, progress: remote.percentage, remoteDate: remote.timestamp) { changed = true }
        }
        let listedFirst = (try? await client.listLibrary()) ?? []
        for book in state.books {
            guard let document = sync.documentID(for: book, file: fileURL(for: book)),
                  let remote = (documents + listedFirst).filter({ $0.document == document && $0.status != nil }).max(by: { ($0.statusAt ?? .distantPast) < ($1.statusAt ?? .distantPast) }) else { continue }
            if state.adoptRemoteStatus(id: book.id, status: remote.status, at: remote.statusAt) { changed = true }
        }
        if changed { persist() }
        let known = Set(state.books.compactMap { sync.documentID(for: $0, file: fileURL(for: $0)) })
        let listed = listedFirst
        let progressIDs = Set(documents.map(\.document))
        let everything = documents + listed.filter { !progressIDs.contains($0.document) }
        remoteKnown = known
        remoteEpubIDs = Set((documents + listed).filter { ($0.filename ?? "").lowercased().hasSuffix(".epub") }.map(\.document))
        remoteDocuments = everything
    }

    func importFiles(_ urls: [URL]) async {
        ReadsPaths.ensureFolders()
        var failed = 0
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let folder = BookKind.from(fileName: url.lastPathComponent) == .comic ? "Comics" : "Books"
            let directory = ReadsPaths.booksFolder.appendingPathComponent(folder, isDirectory: true)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let target = directory.appendingPathComponent(url.lastPathComponent)
            if target.standardizedFileURL != url.standardizedFileURL {
                if FileManager.default.fileExists(atPath: target.path) {
                    try? FileManager.default.removeItem(at: target)
                }
                do {
                    try FileManager.default.copyItem(at: url, to: target)
                } catch {
                    failed += 1
                }
            }
        }
        await scan()
        if failed > 0 { notice = "No se pudieron importar \(failed) archivos." }
    }

    func cover(for id: String) async -> UIImage? {
        if let cached = coverCache.object(forKey: id as NSString) { return cached }
        let url = ReadsPaths.cover(for: id)
        let image = await Task.detached(priority: .utility) { UIImage(contentsOfFile: url.path) }.value
        if let image { coverCache.setObject(image, forKey: id as NSString) }
        return image
    }

    func remoteCover(for document: String) async -> UIImage? {
        let key = document.lowercased()
        if let local = state.book(id: key), available.contains(local.id) { return await cover(for: local.id) }
        if let cached = coverCache.object(forKey: "remote-\(key)" as NSString) { return cached }
        let url = ReadsPaths.remoteCover(for: key)
        let image = await Task.detached(priority: .utility) { UIImage(contentsOfFile: url.path) }.value
        if let image { coverCache.setObject(image, forKey: "remote-\(key)" as NSString) }
        return image
    }

    func hasRemoteCover(_ document: String) -> Bool {
        FileManager.default.fileExists(atPath: ReadsPaths.remoteCover(for: document).path)
    }

    func storeRemoteCover(_ data: Data, document: String) {
        guard UIImage(data: data) != nil else { return }
        try? data.write(to: ReadsPaths.remoteCover(for: document), options: .atomic)
        coverCache.removeObject(forKey: "remote-\(document.lowercased())" as NSString)
        remoteCoverVersion += 1
    }

    func coverThumbnail(for id: String) -> Data? {
        guard let image = UIImage(contentsOfFile: ReadsPaths.cover(for: id).path) else { return nil }
        let height: CGFloat = 300
        let scale = min(height / max(image.size.height, 1), 1)
        let size = CGSize(width: max((image.size.width * scale).rounded(), 1), height: max((image.size.height * scale).rounded(), 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return small.jpegData(compressionQuality: 0.7)
    }

    func markOpened(_ id: String) {
        state.markOpened(id: id)
        persist()
    }

    func recordProgress(id: String, progress: Double, locator: String?) {
        state.recordProgress(id: id, progress: progress, locator: locator)
        scheduleSave()
    }

    func setRating(_ id: String, _ rating: Int?) {
        state.setRating(id: id, rating)
        persist()
        onMetaChanged?()
    }

    func resetReading(_ id: String) {
        state.resetReading(id: id)
        persist()
        onMetaChanged?()
    }

    func setDates(_ id: String, started: Date?, finished: Date?) {
        state.setDates(id: id, started: started, finished: finished)
        persist()
        onMetaChanged?()
    }

    func hasBook(_ id: String) -> Bool {
        state.books.contains { $0.id == id }
    }

    func applyMeta(_ items: [RemoteMeta]) {
        var changed = false
        for item in items {
            if state.applyRemoteMeta(item) { changed = true }
        }
        if changed { persist() }
    }

    func backfillMeta(known: Set<String>) {
        let before = state.pendingMeta().count
        state.backfillMeta(knownDocuments: known)
        if state.pendingMeta().count != before { persist() }
    }

    func pendingMeta() -> [MetaChange] {
        state.pendingMeta()
    }

    func metaPushed(bookID: String, fields: [String], editedAt: Date) {
        state.metaPushed(bookID: bookID, fields: fields, editedAt: editedAt)
        persist()
    }

    func applyRemoteLibrary(_ items: [RemoteLibraryItem]) {
        if state.applyRemoteLibrary(items) { persist() }
    }

    func pendingLibrary() -> [LibraryChange] {
        state.announceBooks()
        return state.pendingLibrary()
    }

    func libraryPushed(_ change: LibraryChange) {
        state.libraryPushed(kind: change.kind, key: change.key, editedAt: change.editedAt)
        persist()
    }

    func setPageCount(_ id: String, _ count: Int) {
        state.setPageCount(id: id, count)
        persist()
    }

    func flush() {
        saveTask?.cancel()
        saveTask = nil
        persist()
    }

    func setFinished(_ id: String, _ finished: Bool) {
        state.setFinished(id: id, finished)
        persist()
    }

    func delete(_ book: Book) {
        try? FileManager.default.removeItem(at: fileURL(for: book))
        try? FileManager.default.removeItem(at: ReadsPaths.cover(for: book.id))
        coverCache.removeObject(forKey: book.id as NSString)
        state.remove(id: book.id)
        refreshAvailability()
        persist()
    }

    @discardableResult
    func addCollection(_ name: String, kind: BookKind? = nil) -> String? {
        let id = state.addCollection(name: name, kind: kind)
        persist()
        onMetaChanged?()
        return id
    }

    func rename(_ bookID: String, title: String, author: String) {
        state.rename(book: bookID, title: title, author: author)
        persist()
        onMetaChanged?()
    }

    func add(_ bookID: String, to collectionID: String) {
        state.add(book: bookID, to: collectionID)
        persist()
        onMetaChanged?()
    }

    func remove(_ bookID: String, from collectionID: String) {
        state.remove(book: bookID, from: collectionID)
        persist()
        onMetaChanged?()
    }

    func moveBooks(in collectionID: String, fromOffsets offsets: [Int], toOffset destination: Int) {
        state.moveBooks(in: collectionID, fromOffsets: offsets, toOffset: destination)
        persist()
        onMetaChanged?()
    }

    func renameCollection(_ id: String, to name: String) {
        state.renameCollection(id: id, to: name)
        persist()
        onMetaChanged?()
    }

    func deleteCollection(_ id: String) {
        state.deleteCollection(id: id)
        persist()
        onMetaChanged?()
    }

    func toggle(_ bookID: String, in collectionID: String) {
        state.toggle(book: bookID, in: collectionID)
        persist()
        onMetaChanged?()
    }

    private func register(_ relative: String) async {
        let file = ReadsPaths.booksFolder.appendingPathComponent(relative)
        guard let id = DocumentHash.partialMD5(of: file) else { return }
        if let existing = state.books.first(where: { $0.id == id }) {
            if existing.fileName != relative, !FileManager.default.fileExists(atPath: fileURL(for: existing).path) {
                state.setFileName(id: id, relative)
            }
            return
        }
        let meta = await ReadiumEngine.metadata(of: file)
        let fallback = file.deletingPathExtension().lastPathComponent
        let title = meta?.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        var book = Book(
            id: id,
            fileName: relative,
            title: (title?.isEmpty == false ? title : nil) ?? fallback,
            author: meta?.author ?? ""
        )
        book.kind = BookKind.from(fileName: relative)
        if book.kind == .comic, meta?.rtl == true { book.comicRTL = true }
        if let data = meta?.cover?.jpegData(compressionQuality: 0.82) {
            try? data.write(to: ReadsPaths.cover(for: id), options: .atomic)
            coverCache.removeObject(forKey: id as NSString)
        }
        state.upsert(book)
    }

    private func refreshAvailability() {
        let manager = FileManager.default
        available = Set(state.books.filter { manager.fileExists(atPath: fileURL(for: $0).path) }.map(\.id))
    }

    private func persist() {
        LibraryStorage.save(state, to: ReadsPaths.libraryFile)
    }

    private func scheduleSave() {
        guard saveTask == nil else { return }
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            self?.saveTask = nil
            self?.persist()
        }
    }
}

@MainActor
final class ReaderPrefs: ObservableObject {
    private static let key = "reads.reader.settings"

    @Published var value: ReaderSettings {
        didSet { UserDefaults.standard.set(value.encoded(), forKey: ReaderPrefs.key) }
    }

    init() {
        value = ReaderSettings.decode(UserDefaults.standard.string(forKey: ReaderPrefs.key))
    }
}
#endif
