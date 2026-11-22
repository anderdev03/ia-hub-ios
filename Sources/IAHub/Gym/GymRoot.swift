#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import GymKit
import HubCore

enum GymStyle {
    static let accent = Palette.accent
    static let fill = Palette.accentFill
    static let onFill = Palette.onAccentFill
    static let done = Palette.sage
    static let overdue = Palette.rose
    static let record = Palette.orange
    static let skipped = Palette.textTertiary
    static let streak = Color(light: 0x7D4C2F, dark: 0xB8795A)
    static let chart = Color(light: 0xA89984, dark: 0xA89984)
}

private let gymNames = ["Inicio", "Rutinas", "Histórico", "Progreso", "Ejercicios"]
private let gymSymbols = ["house", "list.bullet.rectangle", "clock", "chart.line.uptrend.xyaxis", "books.vertical"]

struct GymRoot: View {
    let webURL: URL
    let onClose: () -> Void

    @StateObject private var session = GymAuthSession()
    @AppStorage("finance.appearance") private var appearance = "dark"

    var body: some View {
        Group {
            switch session.state {
            case .checking:
                ZStack {
                    FinanceBackground()
                    ProgressView().tint(Palette.accent)
                }
            case .loggedOut:
                GymLoginView(session: session, onClose: onClose)
            case .loggedIn(let user):
                GymTabs(
                    webURL: webURL,
                    repository: session.client,
                    onClose: onClose,
                    onLogout: { Task { await session.logout() } }
                )
                .environment(\.gymUserName, user.name)
                .id(user.id)
            }
        }
        .foregroundStyle(Palette.textPrimary)
        .tint(Palette.accent)
        .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
        .task { await session.restore() }
    }
}

struct GymTabs: View {
    let webURL: URL
    let onClose: () -> Void
    let onLogout: () -> Void

    private let repository: GymRepository
    @StateObject private var store: GymStore
    @State private var showSettings = false
    @State private var selection = 0
    @State private var visited: Set<Int> = [0]
    @State private var width: CGFloat = 0
    @State private var showWeb = false
    @AppStorage("finance.appearance") private var appearance = "dark"

    init(webURL: URL, repository: GymRepository, onClose: @escaping () -> Void, onLogout: @escaping () -> Void) {
        self.webURL = webURL
        self.onClose = onClose
        self.onLogout = onLogout
        self.repository = repository
        _store = StateObject(wrappedValue: GymStore(repository: repository))
    }

    private var wide: Bool { width >= FinanceLayout.webBreakpoint }

    var body: some View {
        Group {
            if width == 0 {
                FinanceBackground()
            } else if wide {
                wideLayout
            } else {
                tabs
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
        .environment(\.gymOpenSettings, { showSettings = true })
        .foregroundStyle(Palette.textPrimary)
        .tint(Palette.accent)
        .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
        .onChange(of: selection) { value in visited.insert(value) }
        .sheet(isPresented: $showSettings) {
            GymSettingsView(webURL: webURL, onOpenWeb: { showWeb = true }, onLogout: onLogout)
        }
        .fullScreenCover(isPresented: $showWeb) {
            WebScreen(title: "Gym", url: webURL) { showWeb = false }
        }
    }

    private var wideLayout: some View {
        HStack(spacing: 0) {
            GymSidebar(
                selection: $selection,
                dark: appearance != "light",
                onToggleTheme: { appearance = appearance == "light" ? "dark" : "light" },
                onOpenSettings: { showSettings = true },
                onClose: onClose
            )
            .padding(16)
            ZStack {
                page(0) { homePage }
                page(1) { routinesPage }
                page(2) { historyPage }
                page(3) { progressPage }
                page(4) { exercisesPage }
            }
            .animation(.easeInOut(duration: 0.18), value: selection)
        }
        .background(FinanceBackground())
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
                Tab(value: 0) { homePage } label: { Label(thin: gymNames[0], symbol: gymSymbols[0]) }
                Tab(value: 1) { routinesPage } label: { Label(thin: gymNames[1], symbol: gymSymbols[1]) }
                Tab(value: 2) { historyPage } label: { Label(thin: gymNames[2], symbol: gymSymbols[2]) }
                Tab(value: 3) { progressPage } label: { Label(thin: gymNames[3], symbol: gymSymbols[3]) }
                Tab(value: 4) { exercisesPage } label: { Label(thin: gymNames[4], symbol: gymSymbols[4]) }
            }
            .tabViewStyle(.sidebarAdaptable)
            .nativeTabBar()
            .environment(\.symbolVariants, .none)
        } else {
            TabView(selection: $selection) {
                homePage
                    .tabItem { Label(thin: gymNames[0], symbol: gymSymbols[0]) }
                    .tag(0)
                routinesPage
                    .tabItem { Label(thin: gymNames[1], symbol: gymSymbols[1]) }
                    .tag(1)
                historyPage
                    .tabItem { Label(thin: gymNames[2], symbol: gymSymbols[2]) }
                    .tag(2)
                progressPage
                    .tabItem { Label(thin: gymNames[3], symbol: gymSymbols[3]) }
                    .tag(3)
                exercisesPage
                    .tabItem { Label(thin: gymNames[4], symbol: gymSymbols[4]) }
                    .tag(4)
            }
            .environment(\.symbolVariants, .none)
        }
    }

    private var homePage: some View {
        GymHomeView(repository: repository, onClose: onClose, onOpenWeb: { showWeb = true })
    }

    private var routinesPage: some View {
        RoutinesView(repository: repository, onClose: onClose)
    }

    private var historyPage: some View {
        GymHistoryView(store: store, onClose: onClose)
    }

    private var progressPage: some View {
        GymProgressView(store: store, onClose: onClose)
    }

    private var exercisesPage: some View {
        GymExercisesView(store: store, onClose: onClose)
    }
}

private struct GymSidebar: View {
    @Binding var selection: Int
    let dark: Bool
    let onToggleTheme: () -> Void
    let onOpenSettings: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandMark(size: 16, app: "Gym")
                .padding(.horizontal, 14)
                .frame(height: 50, alignment: .leading)
            Hairline()
            VStack(spacing: 2) {
                ForEach(gymNames.indices, id: \.self) { index in row(index) }
            }
            .padding(8)
            Spacer(minLength: 0)
            Hairline()
            HStack(spacing: 4) {
                Text("v" + HubCatalog.gymVersion)
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.textTertiary)
                    .padding(.leading, 6)
                Spacer(minLength: 0)
                footerButton("gearshape", label: "Ajustes", action: onOpenSettings)
                footerButton(dark ? "moon" : "sun.max", label: "Cambiar tema", action: onToggleTheme)
                footerButton("rectangle.portrait.and.arrow.right", label: "Volver al hub", action: onClose)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .frame(width: 208)
        .frame(maxHeight: .infinity)
        .glassCard(radius: 22)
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

    private func row(_ index: Int) -> some View {
        let active = selection == index
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { selection = index }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: gymSymbols[index])
                    .font(.system(size: 14, weight: .light))
                    .frame(width: 18)
                Text(gymNames[index])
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
}

private struct GymSettingsKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

private struct GymUserNameKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    var gymUserName: String? {
        get { self[GymUserNameKey.self] }
        set { self[GymUserNameKey.self] = newValue }
    }

    var gymOpenSettings: () -> Void {
        get { self[GymSettingsKey.self] }
        set { self[GymSettingsKey.self] = newValue }
    }
}

struct GymHeader<Trailing: View>: View {
    let title: String
    let subtitle: String?
    let onClose: () -> Void
    var showBack = true
    let trailing: Trailing

    @Environment(\.financeWide) private var wide
    @Environment(\.gymOpenSettings) private var openSettings

    init(title: String, subtitle: String?, onClose: @escaping () -> Void, showBack: Bool = true, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.onClose = onClose
        self.showBack = showBack
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            if showBack && !wide {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .light))
                        .frame(width: 40, height: 40)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Volver al hub")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).pageTitleStyle(size: wide ? 32 : 26)
                if let subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(Palette.textSecondary)
                }
            }
            Spacer(minLength: 8)
            trailing
            if !wide {
                Button(action: openSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .light))
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 40, height: 40)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ajustes")
            }
        }
        .padding(.top, 8)
    }
}

extension GymHeader where Trailing == EmptyView {
    init(title: String, subtitle: String?, onClose: @escaping () -> Void, showBack: Bool = true) {
        self.init(title: title, subtitle: subtitle, onClose: onClose, showBack: showBack, trailing: { EmptyView() })
    }
}
#endif
