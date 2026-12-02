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
        reader.onTap = { model.visible.toggle() }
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
    @State private var syncNote: String?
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
            Color(hex: theme.background).ignoresSafeArea()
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
            model.onSync = { Task { await checkRemote(manual: true) } }
            model.canSync = sync.isConfigured
            await open()
        }
        .task(id: opened != nil) { await checkRemote() }
        .alert("Progreso en otro dispositivo", isPresented: $offering) {
            Button("Ir al \(remotePercent)") { goToRemote() }
            Button("Seguir aquí", role: .cancel) {}
        } message: {
            Text("\(remote?.device ?? "Otro dispositivo") va por el \(remotePercent). ¿Quieres ir ahí?")
        }
        .alert("Sincronización", isPresented: Binding(get: { syncNote != nil }, set: { if !$0 { syncNote = nil } })) {
            Button("Vale", role: .cancel) {}
        } message: {
            Text(syncNote ?? "")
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

    private func checkRemote(manual: Bool = false) async {
        guard opened != nil, sync.isConfigured, manual || !checkedRemote else { return }
        checkedRemote = true
        let sessionCoordinator = coordinator ?? ReaderSyncCoordinator(
            book: book, file: library.fileURL(for: book), sync: sync, handle: handle
        )
        coordinator = sessionCoordinator
        defer { sessionCoordinator.markReady() }
        let result = await sync.remoteResult(for: book, file: library.fileURL(for: book))
        for _ in 0..<30 where !(handle.reader?.hasLocation ?? false) {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        switch result {
        case .failed:
            if manual { syncNote = sync.lastCheck ?? "No se pudo consultar el servidor." }
        case .missing:
            if manual { await pushNote(sessionCoordinator) }
        case .found(let fetched):
            if fetched.deviceID == sync.deviceID {
                if manual { await pushNote(sessionCoordinator) }
                return
            }
            let placement = await handle.reader?.remotePlacement(progress: fetched.progress, percentage: fetched.percentage)
            switch placement {
            case .ahead?:
                present(fetched)
            case .behind?:
                if manual { await pushNote(sessionCoordinator) }
            case .same?:
                if manual { syncNote = "Ya estás en la misma posición. \(sync.lastCheck ?? "")" }
            case nil:
                let local = library.state.book(id: book.id)?.progress ?? 0
                if SyncDecision.shouldOfferRemote(remote: fetched, localProgress: local, localDeviceID: sync.deviceID) {
                    present(fetched)
                } else if manual {
                    await pushNote(sessionCoordinator)
                }
            }
        }
    }

    private func pushNote(_ sessionCoordinator: ReaderSyncCoordinator) async {
        switch await sessionCoordinator.pushCurrent(force: true) {
        case .pushed(let percent): syncNote = "Progreso enviado: \(percent). Ya puedes sincronizar desde el Kindle."
        case .throttled: syncNote = "No hay cambios desde el último envío."
        case .remoteAhead: syncNote = "El servidor va por delante de ti: no se envía nada."
        case .same: syncNote = "Ya estás en la misma posición que el servidor."
        case .failed(let message): syncNote = message
        case .unavailable: syncNote = "No se pudo leer la posición actual."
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
