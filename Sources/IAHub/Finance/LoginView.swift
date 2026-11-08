#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

struct LoginView: View {
    @ObservedObject var session: FinanceSession
    let onClose: () -> Void

    @State private var email = ""
    @State private var password = ""
    @FocusState private var focus: Field?

    private enum Field { case email, password }

    var body: some View {
        ZStack {
            FinanceBackground()
            VStack(spacing: 22) {
                Spacer(minLength: 40)
                VStack(spacing: 6) {
                    Text("Finance")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                    Text("Inicia sesión para ver tus cuentas")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 12) {
                    TextField("Correo", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                        .padding(14)
                        .glassCard(radius: 16)
                    SecureField("Contraseña", text: $password)
                        .textContentType(.password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(submit)
                        .padding(14)
                        .glassCard(radius: 16)
                }

                if let error = session.loginError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(FinanceStyle.expense)
                        .multilineTextAlignment(.center)
                }

                Button(action: submit) {
                    HStack {
                        if session.isWorking { ProgressView() }
                        Text("Entrar").fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .glassCapsule()
                }
                .buttonStyle(.plain)
                .disabled(session.isWorking)

                Button("Volver al Hub", action: onClose)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: 460)
        }
        .onAppear { if email.isEmpty { email = session.savedEmail } }
    }

    private func submit() {
        focus = nil
        Task { await session.login(email: email, password: password) }
    }
}

struct FinanceBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
            LinearGradient(
                colors: scheme == .dark
                    ? [FinanceStyle.liquid.opacity(0.22), FinanceStyle.investment.opacity(0.14), .clear]
                    : [FinanceStyle.liquid.opacity(0.16), FinanceStyle.investment.opacity(0.10), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .ignoresSafeArea()
    }
}
#endif
