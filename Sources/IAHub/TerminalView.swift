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
    private let apps = HubCatalog.apps
    private let hub = BuildMeta.hub(info: Bundle.main.infoDictionary ?? [:])
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var navigator = MenuNavigator(apps: HubCatalog.apps)
    @State private var presented: PresentedApp?
    @State private var entered = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 28) {
                header
                menu
            }
            .frame(maxWidth: 416, alignment: .leading)
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task { await FinanceClient.warmUp() }
        .onAppear { entered = true }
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(HubCatalog.promptUser).foregroundColor(Theme.sage)
                Text(HubCatalog.promptPath).foregroundColor(Theme.dim)
                Text(HubCatalog.promptSign).foregroundColor(Theme.muted)
                BlinkingCursor()
                Spacer(minLength: 12)
                MetaColumns(meta: hub)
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
        }
    }

    @ViewBuilder
    private func row(index: Int, app: HubApp) -> some View {
        if app.isEnabled {
            Button {
                guard navigator.select(index), let url = app.url else { return }
                Haptics.tap()
                presented = PresentedApp(name: app.name, url: url, native: app.native)
            } label: {
                rowContent(app: app, active: navigator.isActive(index))
            }
            .buttonStyle(.plain)
        } else {
            rowContent(app: app, active: false)
                .accessibilityAddTraits(.isStaticText)
        }
    }

    private func rowContent(app: HubApp, active: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9.6) {
            Text(">")
                .foregroundColor(active ? Theme.tan : Theme.dim)
                .offset(x: active ? 3 : 0)
            Text(app.label)
                .foregroundColor(app.isEnabled ? (active ? Theme.fg : Theme.muted) : Theme.dim)
            Spacer(minLength: 12)
            MetaColumns(meta: BuildMeta(version: app.version, commit: app.commit), highlighted: active)
        }
        .font(Theme.mono)
        .lineLimit(1)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.12), value: active)
    }
}
#endif
