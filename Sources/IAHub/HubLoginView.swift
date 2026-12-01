#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubCore
import HubDesign

struct HubLoginView: View {
    @ObservedObject var session: GymAuthSession

    @State private var email = ""
    @State private var password = ""
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Field { case email, password }

    private var hasError: Bool { session.loginError != nil }

    var body: some View {
        GeometryReader { proxy in
            let narrow = proxy.size.width <= 480
            VStack(alignment: .leading, spacing: 20) {
                header
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        row(.email, label: HubLogin.userLabel, invalid: hasError && HubLogin.email(email).isEmpty) {
                            TextField("", text: $email)
                                .textContentType(.username)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.next)
                                .onSubmit(next)
                        } trailing: {
                            Color.clear.frame(width: 32, height: 32)
                        }
                        row(.password, label: HubLogin.passwordLabel, invalid: hasError) {
                            SecureField("", text: $password)
                                .textContentType(.password)
                                .submitLabel(.go)
                                .onSubmit(submit)
                        } trailing: {
                            sendButton
                        }
                    }
                    status
                }
            }
            .frame(maxWidth: 416, alignment: .leading)
            .padding(.horizontal, narrow ? 20 : 32)
            .padding(.top, narrow ? proxy.size.height * 0.22 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: narrow ? .top : .center)
        }
        .font(Theme.mono)
        .tint(Theme.tan)
        .onAppear {
            if email.isEmpty { email = session.savedEmail }
            focus = email.isEmpty ? .email : .password
        }
        .onChange(of: session.loginError) { error in
            guard error != nil else { return }
            email = HubLogin.email(email)
            password = ""
            DispatchQueue.main.async { focus = email.isEmpty ? .email : .password }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text(HubCatalog.promptUser).foregroundColor(Theme.sage)
            Text(HubCatalog.promptPath).foregroundColor(Theme.dim)
            Text(HubCatalog.promptSign).foregroundColor(Theme.muted)
            BlinkingCursor()
        }
        .lineLimit(1)
        .frame(minHeight: 25.6)
    }

    private func row<Input: View, Trailing: View>(
        _ field: Field,
        label: String,
        invalid: Bool,
        @ViewBuilder input: () -> Input,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        let focused = focus == field
        return HStack(alignment: .center, spacing: 14) {
            Text(label)
                .foregroundColor(focused ? Theme.tan : Theme.dim)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: focused)
            input()
                .font(Tokens.Typography.mono(16))
                .foregroundColor(session.isWorking ? Theme.muted : Theme.fg)
                .focused($focus, equals: field)
                .disabled(session.isWorking)
                .padding(.vertical, 3)
                .padding(.horizontal, 9)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.xs, style: .continuous)
                        .fill(focused ? Theme.fieldFocus : Theme.field)
                )
                .overlay(alignment: .leading) {
                    if invalid {
                        Rectangle().fill(Theme.error).frame(width: 2)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.xs, style: .continuous))
                .frame(maxWidth: 272)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: focused)
            trailing()
        }
    }

    private var sendButton: some View {
        Button(action: submit) {
            Image(systemName: "arrow.right")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Theme.bg0)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Theme.tan))
        }
        .buttonStyle(SendButtonStyle(reduceMotion: reduceMotion))
        .disabled(session.isWorking)
        .opacity(session.isWorking ? 0.45 : 1)
        .accessibilityLabel("Entrar")
    }

    @ViewBuilder
    private var status: some View {
        Group {
            if session.isWorking {
                HStack(spacing: 4) {
                    Text(HubLogin.pending).foregroundColor(Theme.dim)
                    StatusCursor()
                }
            } else if let error = session.loginError {
                Text(HubLogin.errorMark + error)
                    .foregroundColor(Theme.error)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(" ").accessibilityHidden(true)
            }
        }
        .font(Theme.monoStatus)
        .frame(minHeight: 22, alignment: .leading)
    }

    private func next() {
        guard !HubLogin.email(email).isEmpty else { return }
        if password.isEmpty { focus = .password } else { submit() }
    }

    private func submit() {
        guard !session.isWorking else { return }
        if HubLogin.email(email).isEmpty { focus = .email; return }
        if password.isEmpty { focus = .password; return }
        focus = nil
        Task { await session.login(email: HubLogin.email(email), password: password) }
    }
}

private struct SendButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct StatusCursor: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.55)) { context in
            let on = reduceMotion || Int(context.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 0
            Rectangle()
                .fill(Theme.dim)
                .frame(width: 7.7, height: 14)
                .opacity(on ? 1 : 0)
                .accessibilityHidden(true)
        }
    }
}
#endif
