#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubCore
import FinanceKit

struct FinanceRoot: View {
    let webURL: URL
    let onClose: () -> Void

    @StateObject private var session = FinanceSession()
    @StateObject private var lock = AppLock()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("finance.appearance") private var appearance = "dark"
    @State private var showWeb = false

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
                    onOpenWeb: { showWeb = true },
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
        .fullScreenCover(isPresented: $showWeb) {
            WebScreen(title: "Finance", url: webURL) { showWeb = false }
        }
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
            FinanceBackground()
            VStack(spacing: 18) {
                Text("finance")
                    .font(.system(size: 15, design: .monospaced))
                    .foregroundStyle(Palette.sage)
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 22) {
                    Button("Reintentar", action: onRetry)
                        .foregroundStyle(Palette.textSecondary)
                    Button("← ia-hub", action: onClose)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundStyle(Palette.textTertiary)
                }
                .font(.system(size: 14, weight: .medium))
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
    @State private var visited: Set<Int> = [0]
    @State private var width: CGFloat = 0
    @State private var showSettings = false
    @AppStorage("finance.appearance") private var appearance = "dark"
    let webURL: URL
    let onClose: () -> Void
    let onOpenWeb: () -> Void
    let onExpired: () -> Void

    init(
        client: FinanceClient,
        webURL: URL,
        onClose: @escaping () -> Void,
        onOpenWeb: @escaping () -> Void,
        onExpired: @escaping () -> Void
    ) {
        _store = StateObject(wrappedValue: FinanceStore(client: client))
        self.webURL = webURL
        self.onClose = onClose
        self.onOpenWeb = onOpenWeb
        self.onExpired = onExpired
    }

    private var wide: Bool { width >= FinanceLayout.webBreakpoint }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if width == 0 {
                    FinanceBackground()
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
        .environment(\.financeWide, wide)
        .tint(Palette.accent)
        .onChange(of: selection) { value in visited.insert(value) }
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
            FinanceSidebar(
                selection: $selection,
                range: $store.homeRange,
                loading: store.homeLoading,
                dark: appearance != "light",
                onToggleTheme: { appearance = appearance == "light" ? "dark" : "light" },
                onOpenSettings: { showSettings = true },
                onClose: onClose
            )
            .padding(16)
            ZStack {
                page(0) { homePage }
                page(1) { accountsPage }
                page(2) { historyPage }
                page(3) { budgetsPage }
                page(4) { recurringPage }
            }
            .animation(.easeInOut(duration: 0.18), value: selection)
        }
        .background(FinanceBackground())
        .sheet(isPresented: $showSettings) {
            SettingsView(store: store, webURL: webURL, onOpenWeb: onOpenWeb, onClose: onClose)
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

    @ViewBuilder
    private var tabs: some View {
        if #available(iOS 18.0, *) {
            TabView(selection: $selection) {
                Tab(value: 0) { homePage } label: { Label(thin: "Home", symbol: "house") }
                Tab(value: 1) { accountsPage } label: { Label(thin: "Cuentas", symbol: "creditcard") }
                Tab(value: 2) { historyPage } label: { Label(thin: "Histórico", symbol: "clock") }
                Tab(value: 3) { budgetsPage } label: { Label(thin: "Presupuestos", symbol: "target") }
            }
            .tabViewStyle(.sidebarAdaptable)
            .nativeTabBar()
            .environment(\.symbolVariants, .none)
        } else {
            TabView(selection: $selection) {
                homePage
                    .tabItem { Label(thin: "Home", symbol: "house") }
                    .tag(0)
                accountsPage
                    .tabItem { Label(thin: "Cuentas", symbol: "creditcard") }
                    .tag(1)
                historyPage
                    .tabItem { Label(thin: "Histórico", symbol: "clock") }
                    .tag(2)
                budgetsPage
                    .tabItem { Label(thin: "Presupuestos", symbol: "target") }
                    .tag(3)
            }
            .environment(\.symbolVariants, .none)
        }
    }

    private var homePage: some View {
        HomeView(
            store: store,
            webURL: webURL,
            onClose: onClose,
            onOpenWeb: onOpenWeb,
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

private struct FinanceSidebar: View {
    @Binding var selection: Int
    @Binding var range: HomeRange
    let loading: Bool
    let dark: Bool
    let onToggleTheme: () -> Void
    let onOpenSettings: () -> Void
    let onClose: () -> Void

    private let items: [(id: Int, title: String, symbol: String)] = [
        (0, "Home", "house"),
        (4, "Recurrentes", "repeat"),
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
                footerButton("rectangle.portrait.and.arrow.right", label: "Volver al hub", action: onClose)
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
                .font(.system(size: 14, weight: .light))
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
            case 11: onOpenSettings()
            default: withAnimation(.easeInOut(duration: 0.18)) { selection = item.id }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: .light))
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
                        Haptics.selection()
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
