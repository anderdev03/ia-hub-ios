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
    @State private var remoteBehind = false
    @State private var remote: RemoteProgress?
    @State private var syncNote: String?
    @State private var checkedRemote = false
    @State private var handle = ReaderHandle()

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
            model.onClose = onClose
            model.onSettings = { showSettings = true }
            model.onSync = { Task { await checkRemote(manual: true) } }
            model.canSync = sync.isConfigured
            await open()
        }
        .task(id: opened != nil) { await checkRemote() }
        .alert("Progreso en otro dispositivo", isPresented: $offering) {
            Button("Ir al \(remotePercent) %") { goToRemote() }
            Button("Seguir aquí", role: .cancel) {}
        } message: {
            Text(remoteBehind
                ? "\(remote?.device ?? "Otro dispositivo") se quedó en el \(remotePercent) %, por detrás de ti. ¿Quieres volver ahí?"
                : "\(remote?.device ?? "Otro dispositivo") va por el \(remotePercent) %. ¿Quieres ir ahí?")
        }
        .alert("Sincronización", isPresented: Binding(get: { syncNote != nil }, set: { if !$0 { syncNote = nil } })) {
            Button("Vale", role: .cancel) {}
        } message: {
            Text(syncNote ?? "")
        }
        .onDisappear { library.flush() }
        .sheet(isPresented: $showSettings) {
            ReaderSettingsSheet(prefs: prefs)
                .presentationDetents([.medium, .large])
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

    private var remotePercent: Int {
        Int(((remote?.percentage ?? 0) * 100).rounded(.down))
    }

    private func checkRemote(manual: Bool = false) async {
        guard opened != nil, sync.isConfigured, manual || !checkedRemote else { return }
        checkedRemote = true
        guard let fetched = await sync.remoteProgress(for: book, file: library.fileURL(for: book)) else {
            if manual { syncNote = sync.lastCheck ?? "No hay progreso en el servidor." }
            return
        }
        guard fetched.deviceID != sync.deviceID else {
            if manual { syncNote = "El último progreso guardado es de este dispositivo." }
            return
        }
        for _ in 0..<30 where !(handle.reader?.hasLocation ?? false) {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        let placement = await handle.reader?.remotePlacement(progress: fetched.progress, percentage: fetched.percentage)
        switch placement {
        case .ahead:
            present(fetched, behind: false)
        case .behind:
            if manual { present(fetched, behind: true) }
        case .same:
            if manual { syncNote = "Ya estás en la misma posición. \(sync.lastCheck ?? "")" }
        case nil:
            let local = library.state.book(id: book.id)?.progress ?? 0
            if SyncDecision.shouldOfferRemote(remote: fetched, localProgress: local, localDeviceID: sync.deviceID) {
                present(fetched, behind: false)
            } else if manual {
                syncNote = "No se pudo comparar la posición. \(sync.lastCheck ?? "")"
            }
        }
    }

    private func present(_ fetched: RemoteProgress, behind: Bool) {
        remote = fetched
        remoteBehind = behind
        offering = true
    }

    private func goToRemote() {
        guard let target = remote else { return }
        let reader = handle.reader
        Task { _ = await reader?.go(toRemote: target.progress, percentage: target.percentage) }
    }

    private func handlePosition(_ value: ReaderPosition) {
        model.update(chapter: value.chapter, progress: value.progress)
        library.recordProgress(id: book.id, progress: value.progress, locator: value.locator)
    }

    private var failure: some View {
        VStack(spacing: 14) {
            Text("No se pudo abrir el libro")
                .hubFont(\.body, design: .serif, italic: true)
                .foregroundStyle(Color(hex: theme.text))
            Button("Volver", action: onClose)
                .tint(Palette.accent)
        }
    }
}
#endif
