#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

struct LoginView: View {
    @ObservedObject var session: FinanceSession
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
                    BrandMark(size: 30)
                    Text("Inicia sesión para ver tus cuentas")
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

                Button("Volver al Hub", action: onClose)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textTertiary)
                Spacer()
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: 420)
        }
        .onAppear { if email.isEmpty { email = session.savedEmail } }
    }

    private func submit() {
        focus = nil
        Task { await session.login(email: email, password: password) }
    }
}

struct FinanceBackground: View {
    var body: some View {
        Palette.bg0.ignoresSafeArea()
    }
}
#endif
