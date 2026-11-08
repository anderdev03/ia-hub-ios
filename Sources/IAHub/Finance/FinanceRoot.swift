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
                    ProgressView()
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
        TabView(selection: $selection) {
            HomeView(
                store: store,
                webURL: webURL,
                onClose: onClose,
                onOpenWeb: onOpenWeb,
                onOpenBudgets: { selection = 3 },
                onLogout: onLogout
            )
            .tabItem { Label("Home", systemImage: "house") }
            .tag(0)
            AccountsView(store: store, onClose: onClose)
                .tabItem { Label("Cuentas", systemImage: "creditcard") }
                .tag(1)
            TransactionsView(store: store, onClose: onClose)
                .tabItem { Label("Histórico", systemImage: "clock") }
                .tag(2)
            BudgetsView(store: store, onClose: onClose)
                .tabItem { Label("Presupuestos", systemImage: "target") }
                .tag(3)
        }
        .tint(FinanceStyle.liquid)
        .task { await store.loadReference() }
    }
}
#endif
