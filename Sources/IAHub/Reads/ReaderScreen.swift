#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HubDesign
import ReadsKit

final class ReaderHandle {
    weak var reader: EPUBReaderController?
}

struct ReaderControllerView: UIViewControllerRepresentable {
    let opened: OpenedBook
    let initialLocator: String?
    let settings: ReaderSettings
    let model: ReaderChromeModel
    let prefs: ReaderPrefs
    let syncModel: ReaderSyncModel
    let tocModel: ReaderTocModel
    let searchModel: ReaderSearchModel
    let highlightModel: ReaderHighlightModel
    let handle: ReaderHandle
    let onPosition: (ReaderPosition) -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        guard let reader = try? EPUBReaderController(book: opened, initialLocator: initialLocator, settings: settings) else {
            return UIViewController()
        }
        reader.onPosition = onPosition
        reader.onTap = { model.onBookTap() }
        reader.onHighlightCreated = { draft in model.onHighlightCreated(draft) }
        reader.onHighlightTapped = { id in model.onHighlightTapped(id) }
        reader.onNote = { text in
            model.note = text
            model.visible = false
            model.panel = .note
        }
        handle.reader = reader
        model.onSeek = { [weak reader] value in reader?.seek(toProgression: value) }
        return ReaderContainerController(
            reader: reader,
            model: model,
            prefs: prefs,
            syncModel: syncModel,
            tocModel: tocModel,
            searchModel: searchModel,
            highlightModel: highlightModel
        )
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard let container = controller as? ReaderContainerController else { return }
        container.reader.onPosition = onPosition
        container.reader.apply(settings)
    }
}

struct ReaderScreen: View {
    let book: Book
    @ObservedObject var library: ReadsLibrary
    @ObservedObject var prefs: ReaderPrefs
    @ObservedObject var sync: ReadsSync
    @ObservedObject var bookmarks: ReadsBookmarks
    @ObservedObject var highlights: ReadsHighlights
    @ObservedObject var sessions: ReadsSessions
    let finish: FinishHandlers
    let onClose: () -> Void

    @StateObject private var model: ReaderChromeModel
    @State private var opened: OpenedBook?
    @State private var failed = false
    @State private var offering = false
    @State private var remote: RemoteProgress?
    @StateObject private var syncModel = ReaderSyncModel()
    @StateObject private var tocModel = ReaderTocModel()
    @StateObject private var searchModel = ReaderSearchModel()
    @StateObject private var highlightModel = ReaderHighlightModel()
    @State private var checkedRemote = false
    @State private var handle = ReaderHandle()
    @State private var coordinator: ReaderSyncCoordinator?
    @State private var pageMarkTask: Task<Void, Never>?
    @State private var showFinish = false
    @State private var finishShown = false
    @Environment(\.scenePhase) private var scenePhase

    init(book: Book, library: ReadsLibrary, prefs: ReaderPrefs, sync: ReadsSync, bookmarks: ReadsBookmarks, highlights: ReadsHighlights, sessions: ReadsSessions, finish: FinishHandlers, onClose: @escaping () -> Void) {
        self.book = book
        self.library = library
        self.prefs = prefs
        self.sync = sync
        self.bookmarks = bookmarks
        self.highlights = highlights
        self.sessions = sessions
        self.finish = finish
        self.onClose = onClose
        _model = StateObject(wrappedValue: ReaderChromeModel(title: book.title, progress: book.progress))
    }

    private var theme: ReaderTheme { prefs.value.theme }

    var body: some View {
        ZStack {
            Color(hex: theme.background).ignoresSafeArea()
            if let opened {
                ReaderControllerView(
                    opened: opened,
                    initialLocator: library.state.book(id: book.id)?.locator,
                    settings: prefs.value,
                    model: model,
                    prefs: prefs,
                    syncModel: syncModel,
                    tocModel: tocModel,
                    searchModel: searchModel,
                    highlightModel: highlightModel,
                    handle: handle,
                    onPosition: handlePosition
                )
                .ignoresSafeArea()
            } else if failed {
                failure
            }
        }
        .statusBarHidden(!model.visible)
        .sheet(isPresented: $showFinish) {
            ReadsFinishSheet(bookID: book.id, library: library, sessions: sessions, sync: sync, handlers: finish) { showFinish = false }
        }
        .preferredColorScheme(theme.isDark ? ColorScheme.dark : ColorScheme.light)
        .task {
            model.onClose = { closeReader() }
            model.onSettings = {
                model.visible = false
                model.panel = .settings
            }
            model.onSync = { openSync() }
            model.onToc = { openToc() }
            model.onHighlightCreated = { draft in createHighlight(draft) }
            model.onHighlightTapped = { id in openHighlight(id) }
            tocModel.onSelectHighlight = { id in
                Task {
                    _ = await handle.reader?.goToHighlight(id)
                    model.panel = nil
                }
            }
            model.onBookmark = { Task { await toggleBookmark() } }
            tocModel.onSelectBookmark = { id in
                guard let target = bookmarks.items(for: book.id).first(where: { $0.id == id }) else { return }
                Task {
                    _ = await handle.reader?.go(toRemote: target.xpath, percentage: target.percentage)
                    model.panel = nil
                }
            }
            tocModel.onDeleteBookmark = { id in
                bookmarks.remove(bookID: book.id, id: id)
                refreshBookmarkRows()
                Task { _ = await bookmarks.sync(book: book, file: library.fileURL(for: book), sync: sync) }
            }
            model.onSearch = { openSearch() }
            tocModel.onSelect = { id in
                Task {
                    _ = await handle.reader?.goToToc(id)
                    model.panel = nil
                }
            }
            searchModel.onSearch = { query in Task { await runSearch(query) } }
            searchModel.onSelect = { id in
                Task {
                    _ = await handle.reader?.goToHit(id)
                    model.panel = nil
                }
            }
            model.onBookTap = {
                if model.panel != nil { model.panel = nil } else { model.visible.toggle() }
            }
            model.canSync = true
            await open()
        }
        .task(id: opened != nil) {
            guard opened != nil else { return }
            for _ in 0..<30 where !(handle.reader?.hasLocation ?? false) {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            applyHighlights()
            await checkRemote()
        }
        .alert("Progreso en otro dispositivo", isPresented: $offering) {
            Button("Ir al \(remotePercent)") { goToRemote() }
            Button("Seguir aquí", role: .cancel) {}
        } message: {
            Text("\(remote?.device ?? "Otro dispositivo") va por el \(remotePercent). ¿Quieres ir ahí?")
        }
        .onChange(of: model.panel) { panel in
            if panel == nil, highlightModel.id.isEmpty == false {
                highlightModel.id = ""
                syncHighlights()
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                startSession()
            } else {
                finishSession()
                Task { _ = await coordinator?.pushCurrent(force: true) }
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            finishSession()
            library.flush()
        }

    }

    private func open() async {
        guard opened == nil else { return }
        do {
            opened = try await ReadiumEngine.open(library.fileURL(for: book))
            library.markOpened(book.id)
            startSession()
        } catch {
            failed = true
        }
    }

    private var remotePercent: String {
        PercentFormat.text(remote?.percentage ?? 0)
    }

    private func makeCoordinator() -> ReaderSyncCoordinator {
        if let coordinator { return coordinator }
        let created = ReaderSyncCoordinator(book: book, file: library.fileURL(for: book), sync: sync, handle: handle)
        coordinator = created
        return created
    }

    private func checkRemote() async {
        guard opened != nil, sync.isConfigured, !checkedRemote else { return }
        checkedRemote = true
        let sessionCoordinator = makeCoordinator()
        defer { sessionCoordinator.markReady() }
        Task {
            _ = await bookmarks.sync(book: book, file: library.fileURL(for: book), sync: sync)
            refreshBookmarkRows()
            _ = await highlights.sync(book: book, file: library.fileURL(for: book), sync: sync)
            refreshHighlightRows()
            applyHighlights()
            await refreshPageBookmark()
        }
        let result = await sync.remoteResult(for: book, file: library.fileURL(for: book))
        for _ in 0..<30 where !(handle.reader?.hasLocation ?? false) {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        guard case .found(let fetched) = result, fetched.deviceID != sync.deviceID else { return }
        let placement = await handle.reader?.remotePlacement(progress: fetched.progress, percentage: fetched.percentage)
        switch placement {
        case .ahead?:
            present(fetched)
        case .behind?, .same?:
            break
        case nil:
            let local = library.state.book(id: book.id)?.progress ?? 0
            if SyncDecision.shouldOfferRemote(remote: fetched, localProgress: local, localDeviceID: sync.deviceID) {
                present(fetched)
            }
        }
    }

    private func startSession() {
        guard opened != nil else { return }
        let document = sync.documentID(for: book, file: library.fileURL(for: book)) ?? book.id
        sessions.begin(bookID: book.id, document: document)
    }

    private func finishSession() {
        sessions.end()
        let sessions = sessions
        let sync = sync
        Task { await sessions.uploadPending(sync: sync) }
    }

    private func syncHighlights() {
        Task {
            _ = await highlights.sync(book: book, file: library.fileURL(for: book), sync: sync)
            applyHighlights()
            refreshHighlightRows()
        }
    }

    private func applyHighlights() {
        let list = highlights.decorations(for: book.id)
        guard let reader = handle.reader else { return }
        Task {
            let resolved = await reader.applyHighlightsResolving(list)
            highlights.resolve(bookID: book.id, resolutions: resolved)
        }
    }

    private func refreshHighlightRows() {
        tocModel.highlights = highlights.items(for: book.id).map { item in
            HighlightRow(id: item.id, text: item.text, note: item.note, color: item.color)
        }
    }

    private func createHighlight(_ draft: HighlightDraft) {
        guard highlights.add(bookID: book.id, draft: draft) != nil else { return }
        applyHighlights()
        refreshHighlightRows()
        model.toast = "Subrayado añadido"
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            model.toast = nil
        }
        syncHighlights()
    }

    private func openHighlight(_ id: String) {
        guard let item = highlights.highlight(bookID: book.id, id: id) else { return }
        highlightModel.id = id
        highlightModel.text = item.text
        highlightModel.note = item.note
        highlightModel.color = item.color
        highlightModel.onNote = { note in
            highlights.update(bookID: book.id, id: id, note: note)
            refreshHighlightRows()
        }
        highlightModel.onColor = { color in
            highlights.update(bookID: book.id, id: id, color: color)
            applyHighlights()
            refreshHighlightRows()
        }
        highlightModel.onDelete = {
            highlights.remove(bookID: book.id, id: id)
            applyHighlights()
            refreshHighlightRows()
            model.panel = nil
            syncHighlights()
        }
        model.visible = false
        model.panel = .highlight
    }

    private func refreshBookmarkRows() {
        let reader = handle.reader
        tocModel.bookmarks = bookmarks.items(for: book.id).map { item in
            let label = reader?.bookmarkLabel(xpath: item.xpath, percentage: item.percentage)
            return BookmarkRow(
                id: item.id,
                title: item.name.isEmpty ? (label ?? "Marcador") : item.name,
                detail: PercentFormat.text(item.percentage)
            )
        }
    }

    private func refreshPageBookmark() async {
        let xpaths = bookmarks.items(for: book.id).map { $0.xpath }
        guard !xpaths.isEmpty, let reader = handle.reader else {
            model.pageBookmarked = false
            return
        }
        model.pageBookmarked = await reader.isBookmarkVisible(xpaths: xpaths)
    }

    private func toggleBookmark() async {
        guard let payload = await handle.reader?.currentPushPayload() else { return }
        let label = handle.reader?.bookmarkLabel(xpath: payload.progress, percentage: payload.percentage) ?? payload.summary
        let added = bookmarks.toggle(bookID: book.id, xpath: payload.progress, percentage: payload.percentage, summary: label)
        model.toast = added ? "Marcador añadido" : "Marcador quitado"
        refreshBookmarkRows()
        await refreshPageBookmark()
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            model.toast = nil
        }
        _ = await bookmarks.sync(book: book, file: library.fileURL(for: book), sync: sync)
    }

    private func openToc() {
        refreshBookmarkRows()
        refreshHighlightRows()
        model.visible = false
        model.panel = .toc
        tocModel.loading = true
        Task {
            tocModel.items = await handle.reader?.tableOfContents() ?? []
            tocModel.loading = false
        }
    }

    private func openSearch() {
        model.visible = false
        model.panel = .search
    }

    private func runSearch(_ query: String) async {
        searchModel.searching = true
        searchModel.hits = await handle.reader?.search(query) ?? []
        searchModel.searched = true
        searchModel.searching = false
    }

    private func openSync() {
        guard sync.isConfigured else {
            syncModel.loading = false
            syncModel.server = "Sin cuenta: configúrala en Ajustes de Reads."
            syncModel.local = PercentFormat.text(model.progress)
            syncModel.canPull = false
            syncModel.message = nil
            model.visible = false
            model.panel = .sync
            return
        }
        syncModel.onPush = { Task { await runPush() } }
        syncModel.onPull = { Task { await runPull() } }
        syncModel.onUseCandidate = { id in
            sync.useDocument(id, for: book)
            Task { await refreshSync() }
        }
        syncModel.onHideDevice = { id in
            sync.hideDevice(id)
            Task { await refreshSync() }
        }
        syncModel.onClearForced = {
            sync.clearOverride(for: book)
            Task { await refreshSync() }
        }
        model.visible = false
        model.panel = .sync
        Task { await refreshSync() }
    }

    private func refreshSync() async {
        syncModel.loading = true
        syncModel.failed = false
        syncModel.message = nil
        syncModel.local = PercentFormat.text(model.progress)
        switch await sync.remoteResult(for: book, file: library.fileURL(for: book)) {
        case .found(let fetched):
            remote = fetched
            let device = fetched.device.isEmpty ? "otro dispositivo" : fetched.device
            let saved = fetched.timestamp.map { " · \(StampFormat.text($0))" } ?? ""
            syncModel.server = "\(PercentFormat.text(fetched.percentage)) · \(device)\(saved)"
            syncModel.canPull = true
        case .missing:
            remote = nil
            syncModel.server = "Sin progreso guardado para este libro"
            syncModel.canPull = false
        case .failed:
            remote = nil
            syncModel.server = sync.lastCheck ?? "No se pudo consultar el servidor."
            syncModel.canPull = false
            syncModel.failed = true
        }
        let rows = await sync.devices(for: book, file: library.fileURL(for: book))
        syncModel.devices = rows.map { row in
            let name = row.device.isEmpty ? "Dispositivo" : row.device
            let when = row.timestamp.map { " · \(StampFormat.text($0))" } ?? ""
            let mine = row.deviceID == sync.deviceID
            return ReaderSyncModel.DeviceRow(
                id: row.deviceID + name,
                deviceID: row.deviceID,
                title: mine ? "\(name) (este)" : name,
                detail: "\(PercentFormat.text(row.percentage))\(when)",
                isThisDevice: mine
            )
        }
        syncModel.usingForced = sync.hasOverride(for: book)
        let file = library.fileURL(for: book)
        let bookmarkCount = await bookmarks.serverCount(book: book, file: file, sync: sync)
        let highlightCount = await highlights.serverCount(book: book, file: file, sync: sync)
        if let bookmarkCount, let highlightCount {
            syncModel.annotations = "En el servidor para este libro: \(bookmarkCount) marcadores y \(highlightCount) subrayados."
                + (bookmarkCount + highlightCount == 0 ? " Si el Kindle tiene alguno, falta el plugin de KOReader o el libro no coincide." : "")
        } else {
            syncModel.annotations = ""
        }
        if syncModel.devices.isEmpty {
            let found = await sync.candidates(for: book)
            syncModel.candidates = found.prefix(3).map { document in
                ReaderSyncModel.CandidateRow(
                    id: document.document,
                    title: document.title ?? document.filename ?? document.document,
                    detail: "\(PercentFormat.text(document.percentage)) · \(document.device)"
                )
            }
        } else {
            syncModel.candidates = []
        }
        syncModel.loading = false
    }

    private func runPush() async {
        syncModel.working = true
        syncModel.failed = false
        defer { syncModel.working = false }
        switch await makeCoordinator().pushCurrent(force: true, override: true) {
        case .pushed(let percent):
            syncModel.message = "Enviado: \(percent). El servidor puede ignorarlo si ya tenía un punto más avanzado."
            await refreshSyncKeepingMessage()
        case .failed(let text):
            syncModel.failed = true
            syncModel.message = text
        default:
            syncModel.failed = true
            syncModel.message = "No se pudo leer la posición actual."
        }
    }

    private func refreshSyncKeepingMessage() async {
        let keep = syncModel.message
        await refreshSync()
        syncModel.message = keep
    }

    private func runPull() async {
        guard let target = remote else { return }
        syncModel.working = true
        syncModel.failed = false
        defer { syncModel.working = false }
        let moved = await handle.reader?.go(toRemote: target.progress, percentage: target.percentage) ?? false
        if moved {
            syncModel.message = "Saltado a la posición del servidor."
            model.panel = nil
        } else {
            syncModel.failed = true
            syncModel.message = "No se pudo saltar a esa posición."
        }
    }

    private func present(_ fetched: RemoteProgress) {
        remote = fetched
        offering = true
    }

    private func closeReader() {
        guard let sessionCoordinator = coordinator, sessionCoordinator.ready, let reader = handle.reader else {
            onClose()
            return
        }
        let close = onClose
        Task {
            let payload = await reader.currentPushPayload()
            close()
            if let payload { _ = await sessionCoordinator.push(payload, reader: reader, force: true) }
        }
    }

    private func goToRemote() {
        guard let target = remote else { return }
        let reader = handle.reader
        Task { _ = await reader?.go(toRemote: target.progress, percentage: target.percentage) }
    }

    private func handlePosition(_ value: ReaderPosition) {
        model.update(
            chapter: value.chapter,
            progress: value.progress,
            position: value.position,
            totalPositions: value.totalPositions,
            chapterLeft: value.chapterLeft,
            bookLeft: value.bookLeft
        )
        library.recordProgress(id: book.id, progress: value.progress, locator: value.locator)
        sessions.activity()
        if BookFinish.reachedEnd(progress: value.progress), !finishShown, book.status != .finished {
            finishShown = true
            showFinish = true
        }
        pageMarkTask?.cancel()
        pageMarkTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            await refreshPageBookmark()
        }
        if let sessionCoordinator = coordinator, sessionCoordinator.ready {
            Task { _ = await sessionCoordinator.pushCurrent(force: false) }
        }
    }

    private var failure: some View {
        VStack(spacing: 14) {
            Text("No se pudo abrir el libro")
                .hubFont(\.body, design: .serif, italic: true)
                .foregroundStyle(Color(hex: theme.text))
            Button("Volver", action: { onClose() })
                .tint(Palette.accent)
        }
    }
}
#endif
