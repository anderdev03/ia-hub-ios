#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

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
                HomeView(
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
