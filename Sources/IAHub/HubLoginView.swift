#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubCore

struct HubLoginView: View {
    @ObservedObject var session: GymAuthSession

    @State private var email = ""
    @State private var password = ""
    @FocusState private var focus: Field?

    private enum Field { case email, password }

    private var canSubmit: Bool {
        !HubLogin.email(email).isEmpty && !password.isEmpty && !session.isWorking
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let error = session.loginError {
                Text(error)
                    .foregroundColor(Theme.error)
                    .padding(.bottom, 12)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(HubCatalog.promptUser).foregroundColor(Theme.sage)
                Text(HubLogin.loginLabel).foregroundColor(Theme.dim)
                TextField("", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focus, equals: .email)
                    .onSubmit(next)
                    .foregroundColor(Theme.fg)
                    .disabled(session.isWorking)
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(HubLogin.passwordLabel).foregroundColor(Theme.dim)
                SecureField("", text: $password)
                    .textContentType(.password)
                    .submitLabel(.go)
                    .focused($focus, equals: .password)
                    .onSubmit(submit)
                    .foregroundColor(Theme.fg)
                    .disabled(session.isWorking)
                Button(action: submit) {
                    Image(systemName: "arrow.right")
                        .font(Theme.monoSmall.weight(.semibold))
                        .foregroundColor(canSubmit ? Theme.tan : Theme.dim)
                        .frame(width: 32, height: 28, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canSubmit)
                .accessibilityLabel("Entrar")
            }
            .padding(.top, 4)
            if session.isWorking {
                Text(HubLogin.pending)
                    .font(Theme.monoNote)
                    .foregroundColor(Theme.dim)
                    .padding(.top, 8)
            }
        }
        .font(Theme.mono)
        .tint(Theme.tan)
        .frame(maxWidth: 416, alignment: .leading)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if email.isEmpty { email = session.savedEmail }
            focus = email.isEmpty ? .email : .password
        }
        .onChange(of: session.loginError) { error in
            guard error != nil else { return }
            email = HubLogin.email(email)
            password = ""
            DispatchQueue.main.async { focus = .password }
        }
    }

    private func next() {
        guard !email.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        focus = .password
    }

    private func submit() {
        guard canSubmit else {
            if HubLogin.email(email).isEmpty { focus = .email } else if password.isEmpty { focus = .password }
            return
        }
        focus = nil
        Task { await session.login(email: HubLogin.email(email), password: password) }
    }
}
#endif
