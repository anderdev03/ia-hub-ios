#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

@MainActor
final class FinanceSession: ObservableObject {
    enum State: Equatable {
        case checking
        case noHub
        case unavailable(String)
        case loggedIn(FinanceUser)
    }

    @Published private(set) var state: State = .checking

    let client = FinanceClient(transport: CachingTransport(store: DiskResponseStore.shared))
    private var restored = false

    private static let renewal: FinanceClient.Renewal = {
        guard let token = GymKeychain.token else {
            throw FinanceError.unauthorized("")
        }
        return try await HubExchange().financeAuth(gymToken: token)
    }

    func restore() async {
        guard !restored else { return }
        restored = true
        FinanceSession.clearLegacyCredentials()
        await client.setAuthObserver { auth in
            SessionStore.save(SavedSession(accessToken: auth.accessToken, user: auth.user))
        }
        guard GymKeychain.token != nil else {
            state = .noHub
            return
        }
        if let session = SessionStore.load() {
            await client.restore(accessToken: session.accessToken, renewal: FinanceSession.renewal)
            state = .loggedIn(session.user)
            return
        }
        await connect()
    }

    func retry() async {
        state = .checking
        await connect()
    }

    func expire() {
        SessionStore.clear()
        DiskResponseStore.shared.clear()
        state = .unavailable("La sesión de Finance ha caducado.")
    }

    private func connect() async {
        do {
            let auth = try await client.connect(FinanceSession.renewal)
            state = .loggedIn(auth.user)
        } catch let error as FinanceError {
            state = .unavailable(FinanceSession.message(error))
        } catch {
            state = .unavailable("No se pudo abrir Finance.")
        }
    }

    private static func message(_ error: FinanceError) -> String {
        switch error {
        case .unauthorized: return "El Hub no ha podido abrir Finance."
        case .http(404, _): return "Finance todavía no acepta el acceso desde el Hub."
        case .network: return "Sin conexión con el servidor."
        default: return error.errorDescription ?? "No se pudo abrir Finance."
        }
    }

    static func clearStored() {
        clearLegacyCredentials()
        SessionStore.clear()
        DiskResponseStore.shared.clear()
    }

    private static func clearLegacyCredentials() {
        KeychainStore.clear(account: "credentials")
    }
}
#endif
