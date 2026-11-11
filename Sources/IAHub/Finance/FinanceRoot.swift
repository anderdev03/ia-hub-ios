#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

struct FinanceRoot: View {
    let webURL: URL
    let onClose: () -> Void

    @StateObject private var session = FinanceSession()
    @AppStorage("finance.appearance") private var appearance = "dark"
    @State private var showWeb = false

    var body: some View {
        Group {
            switch session.state {
            case .checking:
                ZStack {
                    FinanceBackground()
                    ProgressView().tint(Palette.accent)
                }
            case .loggedOut:
                LoginView(session: session, onClose: onClose)
            case .loggedIn(let user):
                FinanceTabs(
                    client: session.client,
                    webURL: webURL,
                    onClose: onClose,
                    onOpenWeb: { showWeb = true },
                    onLogout: { Task { await session.logout() } }
                )
                .id(user.id)
            }
        }
        .foregroundStyle(Palette.textPrimary)
        .tint(Palette.accent)
        .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
        .task { await session.restore() }
        .fullScreenCover(isPresented: $showWeb) {
            WebScreen(title: "Finance", url: webURL) { showWeb = false }
        }
    }
}
#endif

#if canImport(SwiftUI) && canImport(UIKit)
struct FinanceTabs: View {
    @StateObject private var store: FinanceStore
    @State private var selection = 0
    @State private var windowWidth: CGFloat = 0
    let webURL: URL
    let onClose: () -> Void
    let onOpenWeb: () -> Void
    let onLogout: () -> Void

    init(
        client: FinanceClient,
        webURL: URL,
        onClose: @escaping () -> Void,
        onOpenWeb: @escaping () -> Void,
        onLogout: @escaping () -> Void
    ) {
        _store = StateObject(wrappedValue: FinanceStore(client: client))
        self.webURL = webURL
        self.onClose = onClose
        self.onOpenWeb = onOpenWeb
        self.onLogout = onLogout
    }

    var body: some View {
        tabs
            .trackingWidth($windowWidth)
            .environment(\.financeWide, windowWidth >= FinanceLayout.webBreakpoint)
            .tint(Palette.accent)
            .task { await store.loadReference() }
    }

    @ViewBuilder
    private var tabs: some View {
        if #available(iOS 18.0, *) {
            TabView(selection: $selection) {
                Tab("Home", systemImage: "house", value: 0) { homePage }
                Tab("Cuentas", systemImage: "creditcard", value: 1) { accountsPage }
                Tab("Histórico", systemImage: "clock", value: 2) { historyPage }
                Tab("Presupuestos", systemImage: "target", value: 3) { budgetsPage }
            }
            .tabViewStyle(.sidebarAdaptable)
            .nativeTabBar()
        } else {
            TabView(selection: $selection) {
                homePage
                    .tabItem { Label("Home", systemImage: "house") }
                    .tag(0)
                accountsPage
                    .tabItem { Label("Cuentas", systemImage: "creditcard") }
                    .tag(1)
                historyPage
                    .tabItem { Label("Histórico", systemImage: "clock") }
                    .tag(2)
                budgetsPage
                    .tabItem { Label("Presupuestos", systemImage: "target") }
                    .tag(3)
            }
        }
    }

    private var homePage: some View {
        HomeView(
            store: store,
            webURL: webURL,
            onClose: onClose,
            onOpenWeb: onOpenWeb,
            onOpenBudgets: { selection = 3 },
            onLogout: onLogout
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
}
#endif
