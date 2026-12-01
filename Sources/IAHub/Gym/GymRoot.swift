#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import GymKit
import HubCore
import HubDesign

enum GymStyle {
    static let accent = Palette.accent
    static let fill = Palette.accentFill
    static let onFill = Palette.onAccentFill
    static let done = Palette.sage
    static let overdue = Palette.rose
    static let record = Palette.orange
    static let skipped = Palette.textTertiary
    static let streak = Tokens.Colors.orangeDim
    static let chart = Tokens.Colors.chart4
}

private var gymItems: [HubNavItem] {
    [
        HubNavItem(id: 0, title: "Inicio", symbol: "house"),
        HubNavItem(id: 1, title: "Rutinas", symbol: "list.bullet.rectangle"),
        HubNavItem(id: 2, title: "Histórico", symbol: "clock"),
        HubNavItem(id: 3, title: "Progreso", symbol: "chart.line.uptrend.xyaxis"),
        HubNavItem(id: 4, title: "Ejercicios", symbol: "books.vertical"),
    ]
}

struct GymRoot: View {
    let webURL: URL
    @ObservedObject var session: GymAuthSession
    let onClose: () -> Void

    @AppStorage(FontSizeSetting.key) private var fontSize = FontSizeSetting.normal
    @AppStorage("finance.appearance") private var appearance = "dark"

    var body: some View {
        Group {
            switch session.state {
            case .checking:
                HubLoader(name: "gym")
            case .loggedOut:
                HubLoader(name: "gym")
                    .onAppear(perform: onClose)
            case .loggedIn(let user):
                GymTabs(webURL: webURL, repository: session.client, onClose: onClose)
                    .environment(\.gymUserName, user.name)
                    .id(user.id)
            }
        }
        .foregroundStyle(Palette.textPrimary)
        .tint(Palette.accent)
        .hubFontScale(fontSize)
        .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
    }
}

struct GymTabs: View {
    let webURL: URL
    let onClose: () -> Void

    private let repository: GymRepository
    @StateObject private var store: GymStore
    @State private var showSettings = false
    @State private var selection = 0
    @State private var width: CGFloat = 0
    @AppStorage("finance.appearance") private var appearance = "dark"

    init(webURL: URL, repository: GymRepository, onClose: @escaping () -> Void) {
        self.webURL = webURL
        self.onClose = onClose
        self.repository = repository
        _store = StateObject(wrappedValue: GymStore(repository: repository))
    }

    private var wide: Bool { width >= HubLayout.webBreakpoint }

    var body: some View {
        Group {
            if width == 0 {
                HubBackground()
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
        .environment(\.hubWide, wide)
        .environment(\.gymOpenSettings, { showSettings = true })
        .foregroundStyle(Palette.textPrimary)
        .tint(Palette.accent)
        .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
        .sheet(isPresented: $showSettings) {
            GymSettingsView(webURL: webURL, onClose: onClose)
        }
    }

    private var wideLayout: some View {
        HStack(spacing: 0) {
            HubSidebar(
                app: "Gym",
                version: HubCatalog.gymVersion,
                items: gymItems,
                selection: $selection,
                footer: [
                    HubFooterAction(symbol: "gearshape", label: "Ajustes") { showSettings = true },
                    HubFooterAction(symbol: appearance != "light" ? "moon" : "sun.max", label: "Cambiar tema") {
                        appearance = appearance == "light" ? "dark" : "light"
                    },
                    HubFooterAction(symbol: "rectangle.portrait.and.arrow.right", label: "Volver al hub", action: onClose),
                ]
            )
            .padding(16)
            HubPageStack(selection: selection, ids: gymItems.map(\.id)) { id in page(id) }
        }
        .background(HubBackground())
    }

    private var tabs: some View {
        HubTabView(selection: $selection, items: gymItems) { id in page(id) }
    }

    @ViewBuilder
    private func page(_ id: Int) -> some View {
        switch id {
        case 0: homePage
        case 1: routinesPage
        case 2: historyPage
        case 3: progressPage
        case 4: exercisesPage
        default: EmptyView()
        }
    }

    private var homePage: some View {
        GymHomeView(repository: repository, onClose: onClose)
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

    @Environment(\.hubWide) private var wide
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
                        .hubFont(\.body, weight: .light)
                        .frame(width: 40, height: 40)
                        .glassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Volver al hub")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).pageTitleStyle()
                if let subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(Palette.textSecondary)
                }
            }
            Spacer(minLength: 8)
            trailing
            if !wide {
                Button(action: openSettings) {
                    Image(systemName: "gearshape")
                        .hubFont(\.body, weight: .light)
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
