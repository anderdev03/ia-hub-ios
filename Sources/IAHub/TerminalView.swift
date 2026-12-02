#if canImport(SwiftUI)
import SwiftUI
import HubCore
import HubDesign
import FinanceKit

private struct PresentedApp: Identifiable {
    let id = UUID()
    let name: String
    let url: URL?
    let native: NativeModule?
}

private struct MetaColumns: View {
    let meta: BuildMeta
    var highlighted = false

    var body: some View {
        HStack(spacing: 10.8) {
            Text(meta.versionText)
                .foregroundColor(highlighted ? Theme.muted : Theme.dim)
                .frame(minWidth: 43.2, alignment: .trailing)
            Text(meta.commitText)
                .foregroundColor(Theme.dim)
                .frame(minWidth: 50.4, alignment: .leading)
        }
        .font(Theme.monoSmall)
        .lineLimit(1)
        .fixedSize()
    }
}

struct TerminalView: View {
    @ObservedObject var hub: GymAuthSession
    private let apps = HubCatalog.apps
    private let hubMeta = BuildMeta.hub(info: Bundle.main.infoDictionary ?? [:])
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var navigator = MenuNavigator(apps: HubCatalog.apps)
    @State private var presented: PresentedApp?
    @State private var entered = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            switch hub.state {
            case .checking:
                EmptyView()
            case .loggedOut:
                HubLoginView(session: hub)
            case .loggedIn(let user):
                VStack(alignment: .leading, spacing: 28) {
                    header(prompt: HubLogin.promptUser(name: user.name, email: user.email))
                    menu
                }
                .frame(maxWidth: 416, alignment: .leading)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear { entered = true }
                .onDisappear { entered = false }
            }
        }
        .task { await FinanceClient.warmUp() }
        .fullScreenCover(item: $presented) { item in
            switch item.native {
            case .finance:
                if let url = item.url { FinanceRoot(webURL: url) { presented = nil } }
            case .gym:
                if let url = item.url { GymRoot(webURL: url, session: hub) { presented = nil } }
            case .reads:
                ReadsRoot { presented = nil }
            case nil:
                if let url = item.url { WebScreen(title: item.name, url: url) { presented = nil } }
            }
        }
    }

    private func signOut() {
        Haptics.tap()
        presented = nil
        FinanceSession.clearStored()
        Task { await hub.logout() }
    }

    private func header(prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(prompt).foregroundColor(Theme.sage)
                Text(HubCatalog.promptPath).foregroundColor(Theme.dim)
                Text(HubCatalog.promptSign).foregroundColor(Theme.muted)
                BlinkingCursor()
                Spacer(minLength: 12)
                MetaColumns(meta: hubMeta)
            }
            .font(Theme.mono)
            .lineLimit(1)
            .frame(minHeight: 25.6)
            TimelineView(.everyMinute) { context in
                Text(HubDate.text(context.date))
                    .font(Theme.monoDate)
                    .foregroundColor(Theme.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                row(index: index, app: app)
                    .opacity(entered || reduceMotion ? 1 : 0)
                    .offset(y: entered || reduceMotion ? 0 : 4)
                    .animation(
                        reduceMotion ? nil : .easeOut(duration: 0.36).delay(Double(index) * 0.07 + 0.08),
                        value: entered
                    )
            }
            exitButton
                .padding(.top, 20)
                .opacity(entered || reduceMotion ? 1 : 0)
                .offset(y: entered || reduceMotion ? 0 : 4)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.36).delay(Double(apps.count) * 0.07 + 0.08),
                    value: entered
                )
        }
    }

    private var exitButton: some View {
        Button(action: signOut) {
            HStack(alignment: .firstTextBaseline, spacing: 8.2) {
                Text(">")
                Text(HubLogin.exit)
            }
            .font(Theme.monoNote)
            .foregroundColor(Theme.dim)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Cerrar sesión")
    }

    @ViewBuilder
    private func row(index: Int, app: HubApp) -> some View {
        if app.isEnabled {
            Button {
                guard navigator.select(index) else { return }
                Haptics.tap()
                presented = PresentedApp(name: app.name, url: app.url, native: app.native)
            } label: {
                rowContent(app: app, active: navigator.isActive(index))
            }
            .buttonStyle(.plain)
        } else {
            rowContent(app: app, active: false)
                .accessibilityAddTraits(.isStaticText)
        }
    }

    private func commit(for app: HubApp) -> String? {
        app.native == .reads ? hubMeta.commit : app.commit
    }

    private func rowContent(app: HubApp, active: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9.6) {
            Text(">")
                .foregroundColor(active ? Theme.tan : Theme.dim)
                .offset(x: active ? 3 : 0)
            Text(app.label)
                .foregroundColor(app.isEnabled ? (active ? Theme.fg : Theme.muted) : Theme.dim)
            Spacer(minLength: 12)
            MetaColumns(meta: BuildMeta(version: app.version, commit: commit(for: app)), highlighted: active)
        }
        .font(Theme.mono)
        .lineLimit(1)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.12), value: active)
    }
}
#endif
