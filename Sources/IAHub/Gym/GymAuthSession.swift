#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit
import GymKit

private enum GymKeychain {
    private static let credentialsAccount = "gym.credentials"
    private static let sessionAccount = "gym.session"

    static func saveCredentials(_ value: Credentials) { KeychainStore.save(value, account: credentialsAccount) }
    static func loadCredentials() -> Credentials? { KeychainStore.load(Credentials.self, account: credentialsAccount) }
    static func saveAuth(_ value: GymAuth) { KeychainStore.save(value, account: sessionAccount) }
    static func loadAuth() -> GymAuth? { KeychainStore.load(GymAuth.self, account: sessionAccount) }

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
        let creds = Credentials(email: email.trimmingCharacters(in: .whitespaces), password: password)
        guard !creds.email.isEmpty, !creds.password.isEmpty else {
            loginError = "Introduce correo y contraseña."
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
            loginError = error.errorDescription
        } catch {
            loginError = "No se pudo iniciar sesión."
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

struct GymLoginView: View {
    @ObservedObject var session: GymAuthSession
    let onClose: () -> Void

    @State private var email = ""
    @State private var password = ""
    @FocusState private var focus: Field?

    private enum Field { case email, password }

    private func prompt(_ text: String) -> Text {
        Text(text).foregroundColor(Palette.textTertiary.opacity(0.7))
    }

    var body: some View {
        ZStack {
            FinanceBackground()
            VStack(spacing: 30) {
                Spacer(minLength: 40)
                VStack(spacing: 10) {
                    BrandMark(size: 30, app: "Gym")
                    Text("Inicia sesión para ver tus entrenamientos")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.textSecondary)
                }
                VStack(spacing: 6) {
                    TextField("Correo", text: $email, prompt: prompt("Correo"))
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                        .multilineTextAlignment(.center)
                        .underlined(active: focus == .email)
                    SecureField("Contraseña", text: $password, prompt: prompt("Contraseña"))
                        .textContentType(.password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(submit)
                        .multilineTextAlignment(.center)
                        .underlined(active: focus == .password)
                }
                .font(.system(size: 16))
                .foregroundStyle(Palette.textPrimary)
                if let error = session.loginError {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(FinanceStyle.expense)
                        .multilineTextAlignment(.center)
                }
                RoundButton(
                    symbol: "arrow.right",
                    label: "Entrar",
                    disabled: email.isEmpty || password.isEmpty,
                    saving: session.isWorking,
                    action: submit
                )
                VStack(spacing: 12) {
                    Button("Volver al Hub", action: onClose)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textTertiary)
                }
                Spacer()
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: 420)
        }
        .onAppear {
            if email.isEmpty { email = session.savedEmail }
        }
    }

    private func submit() {
        focus = nil
        Task { await session.login(email: email, password: password) }
    }
}
#endif
