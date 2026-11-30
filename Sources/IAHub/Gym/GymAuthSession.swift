#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import GymKit
import HubCore

enum GymKeychain {
    private static let credentialsAccount = "gym.credentials"
    private static let sessionAccount = "gym.session"

    static func saveCredentials(_ value: Credentials) { KeychainStore.save(value, account: credentialsAccount) }
    static func loadCredentials() -> Credentials? { KeychainStore.load(Credentials.self, account: credentialsAccount) }
    static func saveAuth(_ value: GymAuth) { KeychainStore.save(value, account: sessionAccount) }
    static func loadAuth() -> GymAuth? { KeychainStore.load(GymAuth.self, account: sessionAccount) }
    static var token: String? { loadAuth()?.accessToken }

    static func clear() {
        KeychainStore.clear(account: credentialsAccount)
        clearSession()
    }

    static func clearSession() { KeychainStore.clear(account: sessionAccount) }
}

@MainActor
final class GymAuthSession: ObservableObject {
    enum State: Equatable {
        case checking
        case loggedOut
        case loggedIn(GymUser)
    }

    @Published private(set) var state: State = .checking
    @Published var loginError: String?
    @Published private(set) var isWorking = false

    private(set) var client: GymClient
    private var restored = false

    init() {
        client = GymAuthSession.makeClient()
    }

    static let responseStore = DiskResponseStore.caches(named: "gym-responses")

    private static func makeClient() -> GymClient {
        let defaults = UserDefaults.standard
        if GymSessionMigration.requiresReset({ defaults.object(forKey: $0) }) {
            GymKeychain.clear()
            responseStore.clear()
            GymSessionMigration.legacyServerKeys.forEach { defaults.removeObject(forKey: $0) }
        }
        return GymClient(transport: OfflineFallbackTransport(store: GymAuthSession.responseStore))
    }

    private func rebuildClient() async {
        client = GymAuthSession.makeClient()
        await observe(client)
    }

    private func observe(_ client: GymClient) async {
        await client.setAuthObserver { auth in GymKeychain.saveAuth(auth) }
        await client.setUnauthorizedObserver { [weak self] in
            Task { @MainActor [weak self] in self?.expire() }
        }
    }

    private func expire() {
        guard case .loggedIn = state else { return }
        GymKeychain.clearSession()
        GymAuthSession.responseStore.clear()
        loginError = "La sesión ha caducado. Vuelve a iniciar sesión."
        state = .loggedOut
    }

    var savedEmail: String { GymKeychain.loadCredentials()?.email ?? "" }

    func restore() async {
        guard !restored else { return }
        restored = true
        await observe(client)
        guard let saved = GymKeychain.loadCredentials() else {
            state = .loggedOut
            return
        }
        if let auth = GymKeychain.loadAuth() {
            switch await client.validate(auth, credentials: saved) {
            case .valid(let fresh):
                state = .loggedIn(fresh.user)
            case .offline:
                await client.restore(accessToken: auth.accessToken, credentials: saved)
                state = .loggedIn(auth.user)
            case .rejected:
                GymKeychain.clear()
                GymAuthSession.responseStore.clear()
                loginError = "La sesión ya no es válida. Vuelve a iniciar sesión."
                state = .loggedOut
            }
            return
        }
        do {
            let auth = try await client.login(saved)
            state = .loggedIn(auth.user)
        } catch let error as FinanceError {
            if case .unauthorized = error { GymKeychain.clear() }
            loginError = error.errorDescription
            state = .loggedOut
        } catch {
            state = .loggedOut
        }
    }

    func login(email: String, password: String) async {
        let creds = Credentials(email: HubLogin.email(email), password: password)
        guard !creds.email.isEmpty, !creds.password.isEmpty else {
            loginError = HubLogin.incorrect
            return
        }
        isWorking = true
        loginError = nil
        defer { isWorking = false }
        await rebuildClient()
        do {
            let auth = try await client.login(creds)
            GymKeychain.saveCredentials(creds)
            state = .loggedIn(auth.user)
        } catch let error as FinanceError {
            loginError = GymAuthSession.failure(error)
        } catch {
            loginError = HubLogin.failure(status: nil)
        }
    }

    private static func failure(_ error: FinanceError) -> String {
        switch error {
        case .unauthorized: return HubLogin.failure(status: 401)
        case .http(let status, _): return HubLogin.failure(status: status)
        case .network: return HubLogin.failure(status: nil)
        case .invalidResponse, .decoding: return error.errorDescription ?? HubLogin.failure(status: nil)
        }
    }

    func logout() async {
        GymKeychain.clear()
        GymAuthSession.responseStore.clear()
        await client.logout()
        loginError = nil
        state = .loggedOut
    }
}
#endif
