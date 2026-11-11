#if canImport(SwiftUI)
import SwiftUI
import HubCore
import FinanceKit

private struct PresentedApp: Identifiable {
    let id = UUID()
    let name: String
    let url: URL
    let native: NativeModule?
}

struct TerminalView: View {
    private let apps = HubCatalog.apps
    @State private var navigator = MenuNavigator(apps: HubCatalog.apps)
    @State private var presented: PresentedApp?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 28) {
                prompt
                menu
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task { await FinanceClient.warmUp() }
        .overlay(alignment: .bottomLeading) {
            Text(buildStamp)
                .font(Theme.monoSmall)
                .foregroundColor(Theme.dim)
                .padding(.horizontal, 32)
                .padding(.bottom, 20)
        }
        .fullScreenCover(item: $presented) { item in
            switch item.native {
            case .finance:
                FinanceRoot(webURL: item.url) { presented = nil }
            case .gym:
                GymRoot(webURL: item.url) { presented = nil }
            case nil:
                WebScreen(title: item.name, url: item.url) { presented = nil }
            }
        }
    }

    private var buildStamp: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return BuildStamp.text(
            version: info["CFBundleShortVersionString"] as? String,
            build: info["CFBundleVersion"] as? String,
            commit: info["IAHubCommit"] as? String
        )
    }

    private var prompt: some View {
        HStack(spacing: 0) {
            Text(HubCatalog.promptUser).foregroundColor(Theme.sage)
            Text(HubCatalog.promptPath).foregroundColor(Theme.dim)
            Text(HubCatalog.promptSign).foregroundColor(Theme.muted)
            TypedText(text: HubCatalog.greeting, duration: 0.9)
            BlinkingCursor()
        }
        .font(Theme.mono)
        .lineLimit(1)
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                row(index: index, app: app)
            }
        }
    }

    private func row(index: Int, app: HubApp) -> some View {
        let active = navigator.isActive(index)
        return Button {
            guard navigator.select(index), let url = app.url else { return }
            Haptics.tap()
            presented = PresentedApp(name: app.name, url: url, native: app.native)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(">")
                    .foregroundColor(active ? Theme.tan : Theme.dim)
                    .offset(x: active ? 3 : 0)
                Text(app.label)
                    .foregroundColor(app.isEnabled ? (active ? Theme.fg : Theme.muted) : Theme.dim)
                if let version = app.version {
                    Text("v\(version)")
                        .font(Theme.monoSmall)
                        .foregroundColor(Theme.dim)
                        .padding(.leading, 4)
                }
                if !app.isEnabled {
                    Text("pronto")
                        .font(Theme.monoSmall)
                        .foregroundColor(Theme.dim)
                        .padding(.leading, 8)
                }
            }
            .font(Theme.mono)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.12), value: active)
        }
        .buttonStyle(.plain)
        .disabled(!app.isEnabled)
    }
}
#endif
