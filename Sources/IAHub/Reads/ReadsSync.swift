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
    }

    @Published var server: String
    @Published var username: String
    @Published var matching: DocumentMatching
    @Published private(set) var credentials: KOSyncCredentials?
    @Published private(set) var status: String?
    @Published private(set) var testing = false
    @Published private(set) var lastCheck: String?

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
        switch matching {
        case .binary: return book.id
        case .filename: return DocumentHash.filenameMD5(of: file)
        }
    }

    func remoteProgress(for book: Book, file: URL) async -> RemoteProgress? {
        guard let client = client(), let document = documentID(for: book, file: file) else {
            lastCheck = "Sin cuenta configurada."
            return nil
        }
        let short = String(document.prefix(8))
        do {
            guard let remote = try await client.fetchProgress(document: document) else {
                lastCheck = "El servidor no tiene este libro (id \(short)…). Si KOReader usa otro método o el archivo es distinto, no coincidirá."
                return nil
            }
            let device = remote.device.isEmpty ? "otro dispositivo" : remote.device
            let saved = remote.timestamp.map { ", guardado el \(StampFormat.text($0))" } ?? ""
            lastCheck = "Servidor: \(PercentFormat.text(remote.percentage)) desde \(device)\(saved) (id \(short)…)."
            return remote
        } catch KOSyncError.unauthorized {
            lastCheck = "El servidor rechazó el usuario o la contraseña."
        } catch {
            lastCheck = "No se pudo consultar el servidor."
        }
        return nil
    }

    private func client() -> KOSyncClient? {
        guard let credentials else { return nil }
        return try? KOSyncClient(server: server, credentials: credentials)
    }
}
#endif
