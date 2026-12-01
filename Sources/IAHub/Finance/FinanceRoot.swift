#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import HubCore
import FinanceKit

struct FinanceRoot: View {
    let webURL: URL
    let onClose: () -> Void

    @StateObject private var session = FinanceSession()
    @StateObject private var lock = AppLock()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(FontSizeSetting.key) private var fontSize = FontSizeSetting.normal
    @AppStorage("finance.appearance") private var appearance = "dark"

    private var isLoggedIn: Bool {
        if case .loggedIn = session.state { return true }
        return false
    }

    var body: some View {
        Group {
            switch session.state {
            case .checking:
                HubLoader(name: "finance")
            case .noHub:
                HubLoader(name: "finance")
                    .onAppear(perform: onClose)
            case .unavailable(let message):
                FinanceUnavailable(
                    message: message,
                    onRetry: { Task { await session.retry() } },
                    onClose: onClose
                )
            case .loggedIn(let user):
                FinanceTabs(
                    client: session.client,
                    webURL: webURL,
                    onClose: onClose,
                    onExpired: { session.expire() }
                )
                .id(user.id)
            }
        }
        .foregroundStyle(Palette.textPrimary)
        .tint(Palette.accent)
        .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
        .overlay {
            if isLoggedIn && (lock.locked || lock.shielded) {
                LockScreen(locked: lock.locked) { Task { await lock.authenticate() } }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: lock.shielded)
        .onChange(of: scenePhase) { phase in lock.handle(phase) }
        .task(id: isLoggedIn) { if isLoggedIn { await lock.authenticate() } }
        .onDisappear { AppLock.touch() }
        .task { await session.restore() }
        .hubFontScale(fontSize)
    }
}
#endif

#if canImport(SwiftUI) && canImport(UIKit)
struct FinanceUnavailable: View {
    let message: String
    let onRetry: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            HubBackground()
            VStack(spacing: 18) {
                Text("finance")
                    .hubFont(\.body, design: .monospaced)
                    .foregroundStyle(Palette.sage)
                Text(message)
                    .hubFont(\.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 22) {
                    Button("Reintentar", action: onRetry)
                        .foregroundStyle(Palette.textSecondary)
                    Button("← ia-hub", action: onClose)
                        .hubFont(\.subhead, design: .monospaced)
                        .foregroundStyle(Palette.textTertiary)
                }
                .hubFont(\.subhead, weight: .medium)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: 420)
        }
    }
}

struct FinanceTabs: View {
    @StateObject private var store: FinanceStore
    @State private var selection = 0
    @State private var width: CGFloat = 0
    @State private var showSettings = false
    @AppStorage("finance.appearance") private var appearance = "dark"
    let webURL: URL
    let onClose: () -> Void
    let onExpired: () -> Void

    init(
        client: FinanceClient,
        webURL: URL,
        onClose: @escaping () -> Void,
        onExpired: @escaping () -> Void
    ) {
        _store = StateObject(wrappedValue: FinanceStore(client: client))
        self.webURL = webURL
        self.onClose = onClose
        self.onExpired = onExpired
    }

    private var wide: Bool { width >= HubLayout.webBreakpoint }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if width == 0 {
                    HubBackground()
                } else if wide {
                    wideLayout
                } else {
                    tabs
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onAppear { width = proxy.size.width }
            .onChange(of: proxy.size.width) { value in width = value }
        }
        .environment(\.hubWide, wide)
        .tint(Palette.accent)
        .onChange(of: store.historyRequest) { value in
            if value != nil { selection = 2 }
        }
        .task {
            await store.primeFromCache()
            await store.loadReference()
        }
    }

    private var wideLayout: some View {
        HStack(spacing: 0) {
            HubSidebar(
                app: "Finance App",
                version: HubCatalog.financeVersion,
                items: sidebarItems,
                selection: $selection,
                footer: [
                    HubFooterAction(symbol: appearance != "light" ? "moon" : "sun.max", label: "Cambiar tema") {
                        appearance = appearance == "light" ? "dark" : "light"
                    },
                    HubFooterAction(symbol: "rectangle.portrait.and.arrow.right", label: "Volver al hub", action: onClose),
                ]
            ) {
                if selection == 0 {
                    FinanceRangeTimeline(range: $store.homeRange, loading: store.homeLoading)
                        .padding(.bottom, 12)
                        .transition(.opacity)
                }
            }
            .padding(16)
            HubPageStack(selection: selection, ids: [0, 1, 2, 3, 4]) { id in page(id) }
        }
        .background(HubBackground())
        .sheet(isPresented: $showSettings) {
            SettingsView(store: store, webURL: webURL, onClose: onClose)
        }
    }

    private var sidebarItems: [HubNavItem] {
        [
            HubNavItem(id: 0, title: "Home", symbol: "house"),
            HubNavItem(id: 4, title: "Recurrentes", symbol: "repeat"),
            HubNavItem(id: 1, title: "Cuentas", symbol: "creditcard"),
            HubNavItem(id: 2, title: "Histórico", symbol: "clock"),
            HubNavItem(id: 3, title: "Presupuestos", symbol: "target"),
            HubNavItem(id: 11, title: "Ajustes", symbol: "gearshape") { showSettings = true },
        ]
    }

    private var tabItems: [HubNavItem] {
        [
        HubNavItem(id: 0, title: "Home", symbol: "house"),
            HubNavItem(id: 1, title: "Cuentas", symbol: "creditcard"),
            HubNavItem(id: 2, title: "Histórico", symbol: "clock"),
            HubNavItem(id: 3, title: "Presupuestos", symbol: "target"),
        ]
    }

    private var tabs: some View {
        HubTabView(selection: $selection, items: tabItems) { id in page(id) }
    }

    @ViewBuilder
    private func page(_ id: Int) -> some View {
        switch id {
        case 0: homePage
        case 1: accountsPage
        case 2: historyPage
        case 3: budgetsPage
        case 4: recurringPage
        default: EmptyView()
        }
    }

    private var homePage: some View {
        HomeView(
            store: store,
            webURL: webURL,
            onClose: onClose,
            onOpenBudgets: { selection = 3 },
            onExpired: onExpired
        )
    }

    private var accountsPage: some View {
        AccountsView(store: store, onClose: onClose)
    }

    private var historyPage: some View {
        TransactionsView(store: store, onClose: onClose)
    }

    private var budgetsPage: some View {
        BudgetsView(store: store, onClose: onClose)
    }

    private var recurringPage: some View {
        RecurringView(store: store, onClose: onClose)
    }
}

private struct FinanceRangeTimeline: View {
    @Binding var range: HomeRange
    let loading: Bool

    var body: some View {
        VStack(spacing: 2) {
                ForEach(HomeRange.allCases) { item in
                    let active = item == range
                    Button {
                        Haptics.selection()
                        withAnimation(.easeInOut(duration: 0.15)) { range = item }
                    } label: {
                        HStack(spacing: 8) {
                            Text(item.sidebarLabel)
                                .hubFont(\.caption)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                            ZStack {
                                PulseDot(
                                    color: active ? Palette.liquid : Palette.textTertiary.opacity(0.25),
                                    size: 5,
                                    loading: active && loading
                                )
                            }
                            .frame(width: 12, height: 12)
                        }
                        .foregroundStyle(active ? Palette.liquid : Palette.textSecondary.opacity(0.75))
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Palette.textTertiary.opacity(0.12))
                .frame(width: 1)
                .padding(.vertical, 6)
                .padding(.trailing, 5.5)
        }
        .padding(.horizontal, 14)
    }
}
#endif
