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
    let handle: ReaderHandle
    let onPosition: (ReaderPosition) -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        guard let reader = try? EPUBReaderController(book: opened, initialLocator: initialLocator, settings: settings) else {
            return UIViewController()
        }
        reader.onPosition = onPosition
        reader.onTap = { model.onBookTap() }
        handle.reader = reader
        model.onSeek = { [weak reader] value in reader?.seek(toProgression: value) }
        return ReaderContainerController(reader: reader, model: model)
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
    let onClose: () -> Void

    @StateObject private var model: ReaderChromeModel
    @State private var opened: OpenedBook?
    @State private var failed = false
    @State private var showSettings = false
    @State private var offering = false
    @State private var remote: RemoteProgress?
    @State private var showSync = false
    @StateObject private var syncModel = ReaderSyncModel()
    @State private var checkedRemote = false
    @State private var handle = ReaderHandle()
    @State private var coordinator: ReaderSyncCoordinator?
    @Environment(\.scenePhase) private var scenePhase

    init(book: Book, library: ReadsLibrary, prefs: ReaderPrefs, sync: ReadsSync, onClose: @escaping () -> Void) {
        self.book = book
        self.library = library
        self.prefs = prefs
        self.sync = sync
        self.onClose = onClose
        _model = StateObject(wrappedValue: ReaderChromeModel(title: book.title, progress: book.progress))
    }

    private var theme: ReaderTheme { prefs.value.theme }

    var body: some View {
        ZStack {
            Color(hex: theme.background)
                .ignoresSafeArea()
                .sheet(isPresented: $showSync) {
                    ReaderSyncSheet(model: syncModel)
                }
            if let opened {
                ReaderControllerView(
                    opened: opened,
                    initialLocator: library.state.book(id: book.id)?.locator,
                    settings: prefs.value,
                    model: model,
                    handle: handle,
                    onPosition: handlePosition
                )
                .ignoresSafeArea()
            } else if failed {
                failure
            }
        }
        .statusBarHidden(!model.visible)
        .preferredColorScheme(theme.isDark ? ColorScheme.dark : ColorScheme.light)
        .task {
            model.onClose = { closeReader() }
            model.onSettings = {
                model.visible = false
                showSettings = true
            }
            model.onSync = { openSync() }
            model.onBookTap = {
                if showSettings { showSettings = false } else { model.visible.toggle() }
            }
            model.canSync = true
            await open()
        }
        .task(id: opened != nil) { await checkRemote() }
        .alert("Progreso en otro dispositivo", isPresented: $offering) {
            Button("Ir al \(remotePercent)") { goToRemote() }
            Button("Seguir aquí", role: .cancel) {}
        } message: {
            Text("\(remote?.device ?? "Otro dispositivo") va por el \(remotePercent). ¿Quieres ir ahí?")
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { Task { _ = await coordinator?.pushCurrent(force: true) } }
        }
        .onDisappear { library.flush() }
        .sheet(isPresented: $showSettings) {
            ReaderSettingsSheet(prefs: prefs)
        }

    }

    private func open() async {
        guard opened == nil else { return }
        do {
            opened = try await ReadiumEngine.open(library.fileURL(for: book))
            library.markOpened(book.id)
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

    private func openSync() {
        guard sync.isConfigured else {
            syncModel.loading = false
            syncModel.server = "Sin cuenta: configúrala en Ajustes de Reads."
            syncModel.local = PercentFormat.text(model.progress)
            syncModel.canPull = false
            syncModel.message = nil
            model.visible = false
            showSync = true
            return
        }
        syncModel.onPush = { Task { await runPush() } }
        syncModel.onPull = { Task { await runPull() } }
        model.visible = false
        showSync = true
        Task { await refreshSync() }
    }

    private func refreshSync() async {
        syncModel.loading = true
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
            showSync = false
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
        model.update(chapter: value.chapter, progress: value.progress)
        library.recordProgress(id: book.id, progress: value.progress, locator: value.locator)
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
