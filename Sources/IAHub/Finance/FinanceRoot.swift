#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import FinanceKit

struct FinanceRoot: View {
    let webURL: URL
    let onClose: () -> Void

    @StateObject private var session = FinanceSession()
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
                    onClose: onClose,
                    onOpenWeb: { showWeb = true },
                    onLogout: { Task { await session.logout() } }
                )
                .id(user.id)
            }
        }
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
    let onClose: () -> Void
    let onOpenWeb: () -> Void
    let onLogout: () -> Void

    init(
        client: FinanceClient,
        onClose: @escaping () -> Void,
        onOpenWeb: @escaping () -> Void,
        onLogout: @escaping () -> Void
    ) {
        _store = StateObject(wrappedValue: FinanceStore(client: client))
        self.onClose = onClose
        self.onOpenWeb = onOpenWeb
        self.onLogout = onLogout
    }

    var body: some View {
        TabView {
            HomeView(store: store, onClose: onClose, onOpenWeb: onOpenWeb, onLogout: onLogout)
                .tabItem { Label("Inicio", systemImage: "house") }
            TransactionsView(store: store, onClose: onClose)
                .tabItem { Label("Movimientos", systemImage: "list.bullet") }
            AccountsView(store: store, onClose: onClose)
                .tabItem { Label("Cuentas", systemImage: "creditcard") }
            BudgetsView(store: store, onClose: onClose)
                .tabItem { Label("Presupuestos", systemImage: "chart.pie") }
        }
        .tint(FinanceStyle.liquid)
        .task { await store.loadReference() }
    }
}
#endif
