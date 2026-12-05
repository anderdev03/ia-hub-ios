#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

enum ReadsRoute: Identifiable, Equatable {
    case detail(String)
    case reader(Book)

    var id: String {
        switch self {
        case .detail(let id): return "d-\(id)"
        case .reader(let book): return "r-\(book.id)"
        }
    }
}

private let readsItems: [HubNavItem] = [
    HubNavItem(id: 0, title: "Inicio", symbol: "house"),
    HubNavItem(id: 1, title: "Biblioteca", symbol: "books.vertical"),
    HubNavItem(id: 2, title: "Estadísticas", symbol: "chart.bar"),
]

struct ReadsRoot: View {
    let onClose: () -> Void

    @StateObject private var library = ReadsLibrary()
    @StateObject private var prefs = ReaderPrefs()
    @StateObject private var sync = ReadsSync()
    @StateObject private var bookmarks = ReadsBookmarks()
    @StateObject private var highlights = ReadsHighlights()
    @StateObject private var sessions = ReadsSessions()
    @StateObject private var meta = ReadsMetaSync()
    @Environment(\.scenePhase) private var scenePhase
    @State private var route: ReadsRoute?
    @State private var selection = 0
    @State private var width: CGFloat = 0
    @State private var showSettings = false
    @State private var lastRefresh = Date.distantPast
    @AppStorage(FontSizeSetting.key) private var fontSize = FontSizeSetting.normal
    @AppStorage("finance.appearance") private var appearance = "dark"

    private var wide: Bool { width >= HubLayout.webBreakpoint }

    var body: some View {
        Group {
            if width == 0 {
                HubBackground()
            } else if wide {
                wideLayout
            } else {
                HubTabView(selection: $selection, items: readsItems) { id in page(id) }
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
        .foregroundStyle(Palette.textPrimary)
        .tint(Palette.accent)
        .hubFontScale(fontSize)
        .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
        .task {
            library.onMetaChanged = { Task { await meta.sync(library: library) } }
            await refreshAll()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active, Date().timeIntervalSince(lastRefresh) > 60 { Task { await refreshAll() } }
        }
        .sheet(isPresented: $showSettings) { ReadsSettingsSheet(sync: sync, meta: meta, library: library) }
        .fullScreenCover(item: $route) { current in
            switch current {
            case .detail(let id):
                ReadsBookDetailView(
                    bookID: id,
                    library: library,
                    sessions: sessions,
                    highlights: highlights,
                    bookmarks: bookmarks,
                    onRead: {
                        if let book = library.state.books.first(where: { $0.id == id }) { route = .reader(book) }
                    },
                    onClose: { route = nil }
                )
                .task { await syncAnnotations(bookID: id) }
                .foregroundStyle(Palette.textPrimary)
                .tint(Palette.accent)
                .hubFontScale(fontSize)
                .preferredColorScheme(appearance == "light" ? ColorScheme.light : ColorScheme.dark)
            case .reader(let book):
                if book.isComic {
                    ComicReaderScreen(book: book, library: library, sync: sync, sessions: sessions, finish: finishHandlers) {
                        library.flush()
                        route = .detail(book.id)
                    }
                } else {
                    ReaderScreen(book: book, library: library, prefs: prefs, sync: sync, bookmarks: bookmarks, highlights: highlights, sessions: sessions, finish: finishHandlers) {
                        library.flush()
                        route = .detail(book.id)
                    }
                }
            }
        }
    }

    private var finishHandlers: FinishHandlers {
        FinishHandlers(
            onLibrary: {
                library.flush()
                selection = 1
                route = nil
            },
            onNext: { next in
                library.flush()
                route = .reader(next)
            }
        )
    }

    private var wideLayout: some View {
        HStack(spacing: 0) {
            HubSidebar(
                app: "Reads",
                version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
                items: readsItems,
                selection: $selection,
                footer: [
                    HubFooterAction(symbol: "gearshape", label: "Ajustes") { showSettings = true },
                    HubFooterAction(symbol: "rectangle.portrait.and.arrow.right", label: "Volver al hub", action: onClose),
                ]
            )
            .padding(16)
            HubPageStack(selection: selection, ids: readsItems.map(\.id)) { id in page(id) }
        }
        .background(HubBackground())
    }

    @ViewBuilder
    private func page(_ id: Int) -> some View {
        let back: (() -> Void)? = wide ? nil : onClose
        switch id {
        case 0:
            ReadsHomeView(
                library: library,
                sync: sync,
                sessions: sessions,
                refresh: { await refreshAll(force: true) },
                onOpen: { route = .detail($0.id) },
                onSettings: { showSettings = true },
                onClose: back
            )
        case 1:
            ReadsLibraryView(
                library: library,
                sync: sync,
                refresh: { await refreshAll(force: true) },
                onOpen: { route = .detail($0.id) },
                onClose: back
            )
        case 2:
            ReadsStatsView(sessions: sessions, library: library, sync: sync, embedded: true, onClose: back, onOpen: { route = .detail($0.id) })
        default:
            EmptyView()
        }
    }

    private func refreshAll(force: Bool = false) async {
        lastRefresh = Date()
        await library.scan()
        await library.syncProgress(using: sync)
        // Lo que no depende de lo demás va en paralelo.
        let annotationsTask = Task { await syncAnnotations(bookID: nil) }
        let sessionsTask = Task {
            await sessions.uploadPending(sync: sync)
            await sessions.refreshRemote(sync: sync, localBookIDs: Set(library.state.books.map(\.id)), force: force)
        }
        let metaTask = Task { await meta.sync(library: library) }
        await annotationsTask.value
        await sessionsTask.value
        await metaTask.value
    }

    private func syncAnnotations(bookID: String?) async {
        guard sync.isConfigured else { return }
        let books = library.state.books.filter { library.available.contains($0.id) && (bookID == nil || $0.id == bookID) }
        for book in books {
            let file = library.fileURL(for: book)
            _ = await highlights.sync(book: book, file: file, sync: sync)
            _ = await bookmarks.sync(book: book, file: file, sync: sync)
        }
    }
}
#endif
