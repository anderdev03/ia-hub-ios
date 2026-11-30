#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubCore

struct HubLoginView: View {
    @ObservedObject var session: GymAuthSession

    @State private var email = ""
    @State private var password = ""
    @State private var step = Step.email
    @FocusState private var focus: Step?

    private enum Step { case email, password }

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
                if step == .email {
                    TextField("", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focus, equals: .email)
                        .onSubmit(next)
                        .foregroundColor(Theme.fg)
                } else {
                    Text(email.trimmingCharacters(in: .whitespaces))
                        .foregroundColor(Theme.fg)
                        .lineLimit(1)
                        .onTapGesture { edit() }
                }
            }
            if step == .password {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(HubLogin.passwordLabel).foregroundColor(Theme.dim)
                    SecureField("", text: $password)
                        .textContentType(.password)
                        .submitLabel(.go)
                        .focused($focus, equals: .password)
                        .onSubmit(submit)
                        .foregroundColor(Theme.fg)
                        .disabled(session.isWorking)
                }
            }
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
            focus = .email
        }
        .onChange(of: session.loginError) { error in
            guard error != nil else { return }
            email = HubLogin.email(email)
            password = ""
            edit()
        }
    }

    private func next() {
        guard !email.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        step = .password
        DispatchQueue.main.async { focus = .password }
    }

    private func edit() {
        step = .email
        DispatchQueue.main.async { focus = .email }
    }

    private func submit() {
        guard !password.isEmpty, !session.isWorking else { return }
        Task { await session.login(email: email, password: password) }
    }
}
#endif
