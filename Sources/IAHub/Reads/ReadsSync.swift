#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import SwiftUI
import UIKit
import ReadsKit

@MainActor
final class ReadsSync: ObservableObject {
    private enum Keys {
        static let server = "reads.sync.server"
        static let matching = "reads.sync.matching"
        static let device = "reads.sync.deviceID"
        static let account = "reads.kosync"
        static let overrides = "reads.sync.documentOverrides"
        static let hidden = "reads.sync.hiddenDevices"
    }

    @Published var server: String
    @Published var username: String
    @Published var matching: DocumentMatching
    @Published private(set) var credentials: KOSyncCredentials?
    @Published private(set) var status: String?
    @Published private(set) var testing = false
    @Published private(set) var lastCheck: String?
    @Published private(set) var lastPush: String?
    private var throttle = PushThrottle()

    init() {
        let defaults = UserDefaults.standard
        server = defaults.string(forKey: Keys.server) ?? KOSyncClient.defaultServer
        matching = DocumentMatching(rawValue: defaults.string(forKey: Keys.matching) ?? "") ?? .binary
        let saved = KeychainStore.load(KOSyncCredentials.self, account: Keys.account)
        credentials = saved
        username = saved?.username ?? ""
    }

    var isConfigured: Bool { credentials != nil && KOSyncClient.normalize(server) != nil }

    var deviceID: String {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: Keys.device) { return existing }
        let created = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        defaults.set(created, forKey: Keys.device)
        return created
    }

    var deviceName: String { UIDevice.current.model }

    func save(password: String) {
        let defaults = UserDefaults.standard
        defaults.set(server.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.server)
        defaults.set(matching.rawValue, forKey: Keys.matching)
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if user.isEmpty {
            KeychainStore.clear(account: Keys.account)
            credentials = nil
        } else if !password.isEmpty {
            let value = KOSyncCredentials(username: user, password: password)
            KeychainStore.save(value, account: Keys.account)
            credentials = value
        } else if let current = credentials, current.username != user {
            let value = KOSyncCredentials(username: user, key: current.key)
            KeychainStore.save(value, account: Keys.account)
            credentials = value
        }
    }

    func signOut() {
        KeychainStore.clear(account: Keys.account)
        credentials = nil
        username = ""
        status = nil
    }

    func test(password: String) async {
        save(password: password)
        guard let client = client() else {
            status = credentials == nil ? "Falta el usuario o la contraseña." : "La dirección del servidor no es válida."
            return
        }
        testing = true
        defer { testing = false }
        do {
            try await client.authorize()
            status = "Conexión correcta."
        } catch KOSyncError.unauthorized {
            status = "Usuario o contraseña incorrectos."
        } catch KOSyncError.server(let code) {
            status = "El servidor respondió con el error \(code)."
        } catch {
            status = "No se pudo conectar con el servidor."
        }
    }

    func documentID(for book: Book, file: URL) -> String? {
        if let forced = overrides[book.id] { return forced }
        switch matching {
        case .binary: return book.id
        case .filename: return DocumentHash.filenameMD5(of: file)
        }
    }

    enum RemoteResult {
        case found(RemoteProgress)
        case missing
        case failed
    }

    func remoteProgress(for book: Book, file: URL) async -> RemoteProgress? {
        if case .found(let remote) = await remoteResult(for: book, file: file) { return remote }
        return nil
    }

    func remoteResult(for book: Book, file: URL) async -> RemoteResult {
        guard let client = client(), let document = documentID(for: book, file: file) else {
            lastCheck = "Sin cuenta configurada."
            return .failed
        }
        let short = String(document.prefix(8))
        do {
            guard let remote = try await client.fetchProgress(document: document) else {
                lastCheck = "El servidor no tiene este libro (id \(short)…). Si KOReader usa otro método o el archivo es distinto, no coincidirá."
                return .missing
            }
            let device = remote.device.isEmpty ? "otro dispositivo" : remote.device
            let saved = remote.timestamp.map { ", guardado el \(StampFormat.text($0))" } ?? ""
            lastCheck = "Servidor: \(PercentFormat.text(remote.percentage)) desde \(device)\(saved) (id \(short)…)."
            return .found(remote)
        } catch KOSyncError.unauthorized {
            lastCheck = "El servidor rechazó el usuario o la contraseña."
        } catch {
            lastCheck = "No se pudo consultar el servidor."
        }
        return .failed
    }

    private var overrides: [String: String] {
        get { (UserDefaults.standard.dictionary(forKey: Keys.overrides) as? [String: String]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Keys.overrides) }
    }

    func hasOverride(for book: Book) -> Bool {
        overrides[book.id] != nil
    }

    func useDocument(_ document: String, for book: Book) {
        var current = overrides
        current[book.id] = document
        overrides = current
    }

    func clearOverride(for book: Book) {
        var current = overrides
        current.removeValue(forKey: book.id)
        overrides = current
    }

    func devices(for book: Book, file: URL) async -> [DeviceProgress] {
        guard let client = client(), let document = documentID(for: book, file: file) else { return [] }
        let rows = (try? await client.fetchDevices(document: document)) ?? []
        let hidden = Set(UserDefaults.standard.stringArray(forKey: Keys.hidden) ?? [])
        return rows.filter { $0.deviceID == deviceID || !hidden.contains($0.deviceID) }
    }

    func hideDevice(_ id: String) {
        guard id != deviceID else { return }
        var hidden = Set(UserDefaults.standard.stringArray(forKey: Keys.hidden) ?? [])
        hidden.insert(id)
        UserDefaults.standard.set(Array(hidden), forKey: Keys.hidden)
    }

    func candidates(for book: Book) async -> [RemoteDocument] {
        guard let client = client(), let documents = try? await client.listDocuments() else { return [] }
        return BookMatcher.candidates(title: book.title, author: book.author, fileName: book.fileName, in: documents)
    }

    func pushStatus(book: Book, file: URL, finished: Bool?) async {
        guard let client = client(), let document = documentID(for: book, file: file) else { return }
        try? await client.setStatus(document: document, finished: finished)
    }

    func shouldPush(progress: Double, force: Bool) -> Bool {
        isConfigured && throttle.shouldPush(progress: progress, now: Date(), force: force)
    }

    @discardableResult
    func push(book: Book, file: URL, progress: String, percentage: Double) async -> Bool {
        guard let client = client(), let document = documentID(for: book, file: file) else {
            lastPush = "Sin cuenta configurada."
            return false
        }
        do {
            try await client.pushProgress(
                document: document,
                progress: progress,
                percentage: percentage,
                device: deviceName,
                deviceID: deviceID
            )
            throttle.didPush(progress: percentage, at: Date())
            lastPush = "Enviado \(PercentFormat.text(percentage)) el \(StampFormat.text(Date()))."
            return true
        } catch KOSyncError.unauthorized {
            lastPush = "El servidor rechazó el usuario o la contraseña."
        } catch KOSyncError.server(let code) {
            lastPush = "El servidor respondió con el error \(code) al enviar."
        } catch {
            lastPush = "No se pudo enviar el progreso."
        }
        return false
    }

    func client() -> KOSyncClient? {
        guard let credentials else { return nil }
        return try? KOSyncClient(server: server, credentials: credentials)
    }
}
#endif
