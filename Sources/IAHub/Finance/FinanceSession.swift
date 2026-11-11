#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

@MainActor
final class FinanceSession: ObservableObject {
    enum State: Equatable {
        case checking
        case loggedOut
        case loggedIn(FinanceUser)
    }

    @Published private(set) var state: State = .checking
    @Published var loginError: String?
    @Published private(set) var isWorking = false

    let client = FinanceClient(transport: CachingTransport(store: DiskResponseStore.shared))
    private var restored = false

    var savedEmail: String { CredentialStore.load()?.email ?? "" }

    func restore() async {
        guard !restored else { return }
        restored = true
        await client.setAuthObserver { auth in
            SessionStore.save(SavedSession(accessToken: auth.accessToken, user: auth.user))
        }
        guard let saved = CredentialStore.load() else {
            state = .loggedOut
            return
        }
        if let session = SessionStore.load() {
            await client.restore(accessToken: session.accessToken, credentials: saved)
            state = .loggedIn(session.user)
            return
        }
        do {
            let auth = try await client.login(saved)
            state = .loggedIn(auth.user)
        } catch let error as FinanceError {
            if case .unauthorized = error {
                CredentialStore.clear()
                SessionStore.clear()
            }
            loginError = error.errorDescription
            state = .loggedOut
        } catch {
            state = .loggedOut
        }
    }

    func login(email: String, password: String) async {
        let creds = Credentials(email: email.trimmingCharacters(in: .whitespaces), password: password)
        guard !creds.email.isEmpty, !creds.password.isEmpty else {
            loginError = "Introduce correo y contraseña."
            return
        }
        isWorking = true
        loginError = nil
        defer { isWorking = false }
        do {
            let auth = try await client.login(creds)
            CredentialStore.save(creds)
            state = .loggedIn(auth.user)
        } catch let error as FinanceError {
            loginError = error.errorDescription
        } catch {
            loginError = "No se pudo iniciar sesión."
        }
    }

    func logout() async {
        CredentialStore.clear()
        SessionStore.clear()
        DiskResponseStore.shared.clear()
        await client.logout()
        loginError = nil
        state = .loggedOut
    }
}
#endif
