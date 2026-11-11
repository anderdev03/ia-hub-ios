#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubCore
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
    @State private var visited: Set<Int> = [0]
    @State private var width: CGFloat = 0
    @State private var showRecurring = false
    @State private var showSettings = false
    @AppStorage("finance.appearance") private var appearance = "dark"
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
        Palette.configureChrome()
        _store = StateObject(wrappedValue: FinanceStore(client: client))
        self.webURL = webURL
        self.onClose = onClose
        self.onOpenWeb = onOpenWeb
        self.onLogout = onLogout
    }

    private var wide: Bool { width >= FinanceLayout.webBreakpoint }

    var body: some View {
        Group {
            if width == 0 {
                FinanceBackground()
            } else if wide {
                wideLayout
            } else {
                compactLayout
            }
        }
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { width = proxy.size.width }
                    .onChange(of: proxy.size.width) { value in width = value }
            }
        )
        .environment(\.financeWide, wide)
        .tint(Palette.accent)
        .onChange(of: selection) { value in visited.insert(value) }
        .task { await store.loadReference() }
    }

    private var wideLayout: some View {
        HStack(spacing: 0) {
            FinanceSidebar(
                selection: $selection,
                range: $store.homeRange,
                loading: store.homeLoading,
                dark: appearance != "light",
                onToggleTheme: { appearance = appearance == "light" ? "dark" : "light" },
                onOpenRecurring: { showRecurring = true },
                onOpenSettings: { showSettings = true },
                onLogout: onLogout
            )
            .padding(16)
            ZStack {
                page(0) { homePage }
                page(1) { accountsPage }
                page(2) { historyPage }
                page(3) { budgetsPage }
            }
            .animation(.easeInOut(duration: 0.18), value: selection)
        }
        .background(FinanceBackground())
        .fullScreenCover(isPresented: $showRecurring) {
            RecurringView(store: store) { showRecurring = false }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(store: store, webURL: webURL, onOpenWeb: onOpenWeb, onLogout: onLogout)
        }
    }

    @ViewBuilder
    private func page<Content: View>(_ index: Int, @ViewBuilder content: () -> Content) -> some View {
        if visited.contains(index) {
            content()
                .opacity(selection == index ? 1 : 0)
                .allowsHitTesting(selection == index)
                .accessibilityHidden(selection != index)
                .zIndex(selection == index ? 1 : 0)
        }
    }

    private var compactLayout: some View {
        ZStack {
            page(0) { homePage }
            page(1) { accountsPage }
            page(2) { historyPage }
            page(3) { budgetsPage }
        }
        .animation(.easeInOut(duration: 0.18), value: selection)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FinanceDock(selection: $selection)
        }
        .background(FinanceBackground())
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

private struct FinanceDock: View {
    @Binding var selection: Int
    @Namespace private var lens

    private let items: [(id: Int, title: String, symbol: String)] = [
        (0, "Home", "house"),
        (1, "Cuentas", "creditcard"),
        (2, "Histórico", "clock"),
        (3, "Presupuestos", "target"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                let active = selection == item.id
                Button {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { selection = item.id }
                } label: {
                    Image(systemName: item.symbol)
                        .font(.system(size: 17))
                        .foregroundStyle(active ? Palette.accent : Palette.textTertiary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background {
                            if active {
                                Capsule()
                                    .fill(Palette.accent.opacity(0.16))
                                    .matchedGeometryEffect(id: "lens", in: lens)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
            }
        }
        .padding(5)
        .glassCapsule()
        .frame(maxWidth: 340)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}

private struct FinanceSidebar: View {
    @Binding var selection: Int
    @Binding var range: HomeRange
    let loading: Bool
    let dark: Bool
    let onToggleTheme: () -> Void
    let onOpenRecurring: () -> Void
    let onOpenSettings: () -> Void
    let onLogout: () -> Void

    private let items: [(id: Int, title: String, symbol: String)] = [
        (0, "Home", "house"),
        (10, "Recurrentes", "repeat"),
        (1, "Cuentas", "creditcard"),
        (2, "Histórico", "clock"),
        (3, "Presupuestos", "target"),
        (11, "Ajustes", "gearshape"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandMark(size: 16)
                .padding(.horizontal, 14)
                .frame(height: 50, alignment: .leading)
            Hairline()
            VStack(spacing: 2) {
                ForEach(items.indices, id: \.self) { index in row(items[index]) }
            }
            .padding(8)
            Spacer(minLength: 0)
            if selection == 0 {
                rangeTimeline
                    .padding(.bottom, 12)
                    .transition(.opacity)
            }
            Hairline()
            HStack(spacing: 4) {
                Text("v" + HubCatalog.financeVersion)
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.leading, 6)
                Spacer(minLength: 0)
                footerButton(dark ? "moon" : "sun.max", label: "Cambiar tema", action: onToggleTheme)
                footerButton("rectangle.portrait.and.arrow.right", label: "Cerrar sesión", action: onLogout)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .frame(width: 208)
        .frame(maxHeight: .infinity)
        .glassCard(radius: 22)
        .animation(.easeInOut(duration: 0.18), value: selection)
    }

    private func footerButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func row(_ item: (id: Int, title: String, symbol: String)) -> some View {
        let active = selection == item.id
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button {
            switch item.id {
            case 10: onOpenRecurring()
            case 11: onOpenSettings()
            default: withAnimation(.easeInOut(duration: 0.18)) { selection = item.id }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .font(.system(size: 14))
                    .frame(width: 18)
                Text(item.title)
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(active ? Palette.liquid : Palette.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(shape.fill(active ? Palette.liquid.opacity(0.14) : Color.clear))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private var rangeTimeline: some View {
        VStack(spacing: 2) {
                ForEach(HomeRange.allCases) { item in
                    let active = item == range
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { range = item }
                    } label: {
                        HStack(spacing: 8) {
                            Text(item.sidebarLabel)
                                .font(.system(size: 12))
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
