#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import SwiftUI
import FinanceKit
import GymKit
import ReadsKit

@MainActor
final class ReadsMetaSync: ObservableObject {
    enum State: Equatable {
        case idle
        case syncing
        case signedOut
        case offline
        case failed(String)
        case done(Date)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var report = ""

    private enum Keys {
        static let cursor = "reads.meta.cursor"
        static let known = "reads.meta.known"
    }

    private var client: GymClient?
    private var running = false
    private var again = false

    var summary: String {
        switch state {
        case .idle: return "Sin sincronizar todavía."
        case .syncing: return "Sincronizando…"
        case .signedOut: return "Inicia sesión en el hub para sincronizar valoraciones y fechas entre dispositivos."
        case .offline: return "Sin conexión. Los cambios se enviarán cuando vuelva."
        case .failed(let detail): return "No se pudo sincronizar: \(detail)"
        case .done(let date): return "Sincronizado a las \(date.formatted(date: .omitted, time: .shortened))."
        }
    }

    private func prepare() async -> GymClient? {
        guard let saved = GymKeychain.loadCredentials(), let auth = GymKeychain.loadAuth() else {
            client = nil
            return nil
        }
        if let client { return client }
        let created = GymClient()
        await created.restore(accessToken: auth.accessToken, credentials: saved)
        await created.setAuthObserver { GymKeychain.saveAuth($0) }
        client = created
        return created
    }

    func sync(library: ReadsLibrary) async {
        if running {
            again = true
            return
        }
        running = true
        defer { running = false }
        // Tarea independiente: tirar para refrescar cancela la tarea que llama, y eso no debe cortar la petición.
        await Task { [self] in
            repeat {
                again = false
                await run(library)
            } while again
        }.value
    }

    private func field<T: Sendable>(_ present: Bool, _ value: T?) -> ReadsField<T> {
        guard present else { return .omit }
        guard let value else { return .clear }
        return .set(value)
    }

    private func remoteItem(_ item: ReadsLibraryItem) -> RemoteLibraryItem? {
        guard let kind = LibraryItemKind(rawValue: item.kind), let edited = ReadsMetaDates.parse(item.editedAt) else { return nil }
        guard let data = item.data else { return RemoteLibraryItem(kind: kind, key: item.key, data: .deleted, editedAt: edited) }
        switch kind {
        case .collection:
            guard let name = data.name else { return nil }
            return RemoteLibraryItem(kind: kind, key: item.key, data: .collection(name: name, books: data.books ?? []), editedAt: edited)
        case .book:
            guard let title = data.title else { return nil }
            return RemoteLibraryItem(kind: kind, key: item.key, data: .book(title: title, author: data.author ?? ""), editedAt: edited)
        }
    }

    private func payload(_ data: LibraryItemData) -> [String: Any]? {
        switch data {
        case .collection(let name, let books): return ["name": name, "books": books]
        case .book(let title, let author): return ["title": title, "author": author]
        case .deleted: return nil
        }
    }

    private func syncLibrary(_ client: GymClient, _ library: ReadsLibrary) async throws -> (received: Int, sent: Int) {
        let page = try await client.readsLibrary()
        library.applyRemoteLibrary(page.items.compactMap(remoteItem))
        var sent = 0
        for change in library.pendingLibrary() {
            let result = try await client.putReadsLibrary(kind: change.kind.rawValue, key: change.key, data: payload(change.data), editedAt: change.editedAt)
            library.libraryPushed(change)
            if let item = remoteItem(result.item) { library.applyRemoteLibrary([item]) }
            sent += 1
        }
        return (page.items.count, sent)
    }

    private func syncCovers(_ client: GymClient, _ library: ReadsLibrary) async {
        guard let list = try? await client.readsCovers() else { return }
        var onServer = Set(list.items.map { $0.document.lowercased() })
        var uploaded = 0
        for book in library.state.books where library.available.contains(book.id) && !onServer.contains(book.id) {
            guard uploaded < 20, let data = library.coverThumbnail(for: book.id) else { continue }
            if (try? await client.putReadsCover(document: book.id, base64: data.base64EncodedString())) != nil {
                onServer.insert(book.id)
                uploaded += 1
            }
        }
        var downloaded = 0
        for document in onServer.sorted() where downloaded < 30 {
            if library.state.book(id: document) != nil || library.hasRemoteCover(document) { continue }
            guard let file = try? await client.readsCover(document: document), let data = Data(base64Encoded: file.data) else { continue }
            library.storeRemoteCover(data, document: document)
            downloaded += 1
        }
    }

    private func run(_ library: ReadsLibrary) async {
        guard let client = await prepare() else {
            state = .signedOut
            return
        }
        state = .syncing
        let defaults = UserDefaults.standard
        do {
            defaults.removeObject(forKey: Keys.cursor)
            var known = Set(defaults.stringArray(forKey: Keys.known) ?? [])
            let page = try await client.readsMeta(since: nil)
            let matched = page.items.filter { library.hasBook($0.document) }.count
            var sent = 0
            library.applyMeta(page.items.map {
                RemoteMeta(document: $0.document, rating: $0.rating, startedAt: $0.startedAt, finishedAt: $0.finishedAt, editedAt: ReadsMetaDates.parse($0.editedAt))
            })
            known.formUnion(page.items.map(\.document))
            library.backfillMeta(known: known)
            for change in library.pendingMeta() {
                let result = try await client.putReadsMeta(
                    document: change.bookID,
                    rating: field(change.fields.contains(MetaField.rating), change.rating),
                    startedAt: field(change.fields.contains(MetaField.startedAt), change.startedAt),
                    finishedAt: field(change.fields.contains(MetaField.finishedAt), change.finishedAt),
                    editedAt: change.editedAt
                )
                library.metaPushed(bookID: change.bookID, fields: change.fields, editedAt: change.editedAt)
                library.applyMeta([
                    RemoteMeta(document: result.item.document, rating: result.item.rating, startedAt: result.item.startedAt, finishedAt: result.item.finishedAt, editedAt: ReadsMetaDates.parse(result.item.editedAt)),
                ])
                known.insert(change.bookID)
                sent += 1
            }
            defaults.set(Array(known), forKey: Keys.known)
            var shelf: (received: Int, sent: Int) = (0, 0)
            do {
                shelf = try await syncLibrary(client, library)
            } catch FinanceError.http(let status, _) where status == 404 {
                shelf = (0, 0)
            }
            await syncCovers(client, library)
            report = "Recibidos \(page.items.count), de ellos \(matched) coinciden con tus libros. Enviados \(sent). Colecciones y nombres: recibidos \(shelf.received), enviados \(shelf.sent)."
            state = .done(Date())
        } catch FinanceError.unauthorized(_) {
            self.client = nil
            state = .signedOut
        } catch let error as FinanceError {
            switch error {
            case .network: state = .offline
            case .http(let status, let message): state = .failed("el servidor respondió \(status)\(message.isEmpty ? "" : " (\(message))").")
            case .decoding(let detail): state = .failed("respuesta inesperada (\(detail.prefix(160))).")
            case .invalidResponse: state = .failed("respuesta no válida.")
            case .unauthorized: state = .signedOut
            }
        } catch {
            state = .offline
        }
    }
}
#endif
